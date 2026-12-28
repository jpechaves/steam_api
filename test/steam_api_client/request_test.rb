require "test_helper"
require "open3"
require "rbconfig"
require "tmpdir"

class RequestTest < SteamApiClient::Test
  URL = "https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v0002/?key=test_api_key&steamids=123"
  ROOT_LIB = File.expand_path("../../lib", __dir__)

  # Requires the gem with no Bundler, test helper or Faraday, so URI must come from its own require
  STANDALONE_SCRIPT = <<~RUBY
    require "steam_api_client"
    client = SteamApiClient::Client.new(api_token: "standalone-key")
    request = SteamApiClient::Request.new(
      endpoint: SteamApiClient::Endpoints::ALL[:player_level],
      params: {steamid: 76561197960435530},
      client: client
    )
    print request.send(:url)
  RUBY

  def endpoint = SteamApiClient::Endpoints::ALL[:player_summaries]

  def build(endpoint: self.endpoint, params: {steamids: [123]}, client: SteamApiClient::Client.new(api_token: "test_api_key"))
    SteamApiClient::Request.new(endpoint: endpoint, params: params, client: client)
  end

  def test_builds_the_full_web_api_url_as_a_string_with_the_key_first
    assert_equal URL, build.send(:url)
  end

  def test_builds_the_storefront_url_without_the_key
    request = build(endpoint: SteamApiClient::Endpoints::ALL[:app_details], params: {appid: 123})

    assert_equal "https://store.steampowered.com/api/appdetails/?appids=123&cc=US&l=en", request.send(:url)
  end

  def test_builds_urls_from_configured_base_and_store_urls
    client = SteamApiClient::Client.new(
      api_token: "test_api_key", base_url: "https://steam-proxy.example/api/", store_url: "https://store-proxy.example/api/"
    )

    assert_equal "https://steam-proxy.example/api/ISteamUser/GetPlayerSummaries/v0002/?key=test_api_key&steamids=123",
      build(client: client).send(:url)
    assert_equal "https://store-proxy.example/api/appdetails/?appids=123&cc=US&l=en",
      build(endpoint: SteamApiClient::Endpoints::ALL[:app_details], params: {appid: 123}, client: client).send(:url)
  end

  def test_builds_urls_from_base_and_store_urls_without_a_trailing_slash
    client = SteamApiClient::Client.new(
      api_token: "test_api_key", base_url: "https://proxy.example/api", store_url: "https://store-proxy.example/api"
    )

    assert_equal "https://proxy.example/api/ISteamUser/GetPlayerSummaries/v0002/?key=test_api_key&steamids=123",
      build(client: client).send(:url)
    assert_equal "https://store-proxy.example/api/appdetails/?appids=123&cc=US&l=en",
      build(endpoint: SteamApiClient::Endpoints::ALL[:app_details], params: {appid: 123}, client: client).send(:url)
  end

  def test_loads_alone_and_builds_a_url_without_faraday_loading_uri
    Dir.mktmpdir do |stubs|
      File.write(File.join(stubs, "faraday.rb"), "")
      Dir.mkdir(File.join(stubs, "faraday"))
      File.write(File.join(stubs, "faraday", "retry.rb"), "")
      env = {"RUBYOPT" => nil, "RUBYLIB" => nil}

      output, errors, status = Open3.capture3(
        env, RbConfig.ruby, "--disable-gems", "-I#{ROOT_LIB}", "-I#{stubs}", "-e", STANDALONE_SCRIPT
      )

      assert_empty errors
      assert_predicate status, :success?, output
      assert_equal "https://api.steampowered.com/IPlayerService/GetSteamLevel/v0001/?key=standalone-key&steamid=76561197960435530", output
    end
  end

  def test_checks_the_params_before_anything_else
    error = assert_raises(ArgumentError) { build(params: {}, client: SteamApiClient::Client.new) }
    assert_equal "missing keyword: :steamids", error.message
  end

  def test_raises_missing_api_token_when_the_endpoint_needs_a_key_and_the_client_has_none
    assert_raises(SteamApiClient::Errors::MissingApiToken) { build(client: SteamApiClient::Client.new) }
  end

  def test_run_accepts_a_body_parsed_by_faraday_json_middleware
    url = "https://api.steampowered.com/IPlayerService/GetSteamLevel/v0001/?key=test_api_key&steamid=123"
    stub_request(:get, url).to_return(
      status: 200,
      body: '{"response":{"player_level":9}}',
      headers: {"Content-Type" => "application/json"}
    )
    client = SteamApiClient::Client.new(api_token: "test_api_key") { |faraday| faraday.response :json }

    assert_equal 9, client.player_level.retrieve(steamid: 123)
  end

  def test_run_executes_the_request_and_returns_a_checked_response
    stub_request(:get, URL).to_return(status: 200, body: "{}")

    spy_on(SteamApiClient::FailureHandler.instance, :call) do |calls|
      response = build.run

      assert_kind_of SteamApiClient::Response, response
      assert_equal 200, response.status_code
      assert_equal [[response]], calls
    end
  end

  def test_run_builds_the_response_with_the_endpoint
    stub_request(:get, URL).to_return(status: 200, body: "{}")

    assert_same endpoint, build.run.send(:endpoint)
  end

  def test_run_sends_a_get_without_a_body_or_a_json_content_type
    stub = stub_request(:get, URL).with { |req| req.body.to_s.empty? && !req.headers.key?("Content-Type") }

    build.run

    assert_requested stub
  end

  def test_passes_the_clients_timeouts_to_faraday_in_seconds
    client = SteamApiClient::Client.new(api_token: "test_api_key", timeout: 1.5, connect_timeout: 0.25)

    assert_equal({timeout: 1.5, open_timeout: 0.25}, build(client: client).send(:request_options))
  end

  def test_applies_the_timeouts_to_the_faraday_request
    stub_request(:get, URL).to_return(status: 200, body: "{}")
    client = SteamApiClient::Client.new(api_token: "test_api_key", timeout: 1.5, connect_timeout: 0.25)
    options = nil
    client.connection.define_singleton_method(:run_request) do |*args, &block|
      super(*args) do |req|
        block.call(req)
        options = req.options
      end
    end

    build(client: client).run

    assert_attributes options, timeout: 1.5, open_timeout: 0.25
  end

  # Some adapters and proxies put the URL, which has the key, in their errors
  def test_connection_errors_name_the_endpoint_and_redact_the_key
    [Faraday::ConnectionFailed, Faraday::SSLError].each do |error_class|
      client = SteamApiClient::Client.new(api_token: "test_api_key")
      client.connection.define_singleton_method(:run_request) { |_, url, *| raise error_class, "GET #{url} failed" }

      error = assert_raises(SteamApiClient::Errors::ConnectionError) { build(client: client).run }
      assert_equal "Could not connect to Steam (endpoint: player_summaries): " \
        "GET https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v0002/?key=[REDACTED]&steamids=123 failed", error.message
    end
  end
end
