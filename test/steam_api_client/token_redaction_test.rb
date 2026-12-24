require "test_helper"
require "pp"

class TokenRedactionTest < SteamApiClient::Test
  TOKEN = "SECRET-TOKEN-123"
  URL = "https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v0002/?key=#{TOKEN}&steamids=123"

  def client = SteamApiClient::Client.new(api_token: TOKEN)

  def request(client = self.client)
    SteamApiClient::Request.new(endpoint: SteamApiClient::Endpoints::ALL[:player_summaries], params: {steamids: [123]}, client: client)
  end

  def assert_redacted(text)
    refute_includes text, TOKEN
    assert_includes text, "[REDACTED]"
  end

  def test_client_hides_the_token_in_inspect_and_pretty_inspect
    assert_redacted client.inspect
    assert_redacted client.pretty_inspect
  end

  def test_client_keeps_the_other_settings_visible
    assert_equal "#<SteamApiClient::Client api_token=[REDACTED] base_url=\"https://api.steampowered.com\" store_url=\"https://store.steampowered.com/api/\" timeout=10 connect_timeout=5 adapter=:net_http retries=0 max_retry_wait=30>", client.inspect
  end

  def test_client_hides_a_token_set_through_client_configure
    SteamApiClient::Client.configure { |config| config.api_token = TOKEN }

    assert_redacted SteamApiClient::Client.new.inspect
    assert_redacted SteamApiClient::Client.config.inspect
  end

  def test_client_shows_a_missing_token_as_nil
    assert_includes SteamApiClient::Client.new.inspect, "api_token=nil"
  end

  def test_request_hides_the_key_in_the_url
    assert_equal "#<SteamApiClient::Request GET https://api.steampowered.com/ISteamUser/GetPlayerSummaries/v0002/?key=[REDACTED]&steamids=123>",
      request.inspect
    assert_redacted request.pretty_inspect
  end

  def test_request_shows_urls_without_a_key_as_they_are
    storefront = SteamApiClient::Request.new(endpoint: SteamApiClient::Endpoints::ALL[:app_details], params: {appid: 570}, client: client)

    assert_equal "#<SteamApiClient::Request GET https://store.steampowered.com/api/appdetails/?appids=570&filters=&cc=US&l=en>", storefront.inspect
  end

  def test_response_hides_the_key_of_the_request_it_holds
    stub_request(:get, URL).to_return(status: 200, body: "{}")

    response = request.run

    assert response.inspect.start_with?("#<SteamApiClient::Response status=200 request=#<SteamApiClient::Request GET")
    assert_redacted response.inspect
    assert_redacted response.pretty_inspect
  end

  def test_errors_never_show_the_token_nor_through_the_response_they_hold
    stub_request(:get, URL).to_return(status: 403, body: "Forbidden for #{URL}")

    error = assert_raises(SteamApiClient::Errors::HttpForbidden) { request.run }

    [error.inspect, error.full_message, error.message].each { |text| refute_includes text, TOKEN }
    assert_includes error.message, "key=[REDACTED]&steamids=123"
    # ApiError#response is private, but error trackers can still capture the instance variable
    assert_redacted error.response.inspect
  end

  def test_api_error_redacts_a_key_at_the_end_of_a_url_without_swallowing_trailing_text
    stub_request(:get, URL).to_return(status: 502, body: "<p>Bad gateway for https://api.steampowered.com/Foo?key=#{TOKEN} failed</p>")

    error = assert_raises(SteamApiClient::Errors::HttpBadGateway) { request.run }

    refute_includes error.message, TOKEN
    assert_includes error.message, "https://api.steampowered.com/Foo?key=[REDACTED] failed</p>"
  end

  def test_connection_and_timeout_errors_redact_the_key_from_cause_and_full_message
    [Faraday::ConnectionFailed, Faraday::SSLError, Faraday::TimeoutError].each do |error_class|
      client = self.client
      client.connection.define_singleton_method(:run_request) { |_, _url, *| raise error_class, "GET https://api.steampowered.com/Foo?key=#{TOKEN} failed" }

      expected_error = (error_class == Faraday::TimeoutError) ? SteamApiClient::Errors::HttpTimeout : SteamApiClient::Errors::ConnectionError
      error = assert_raises(expected_error) { request(client).run }

      assert_kind_of error_class, error.cause
      [error.message, error.cause.message, error.full_message].each { |text| refute_includes text, TOKEN }
      assert_includes error.cause.message, "https://api.steampowered.com/Foo?key=[REDACTED] failed"
    end
  end

  def test_api_errors_redact_the_token_wherever_the_body_echoes_it
    [
      "Invalid key #{TOKEN}", %({"key":"#{TOKEN}"}), "https://x.test/?a=1&amp;key=#{TOKEN}",
      "/login?next=%2Fx%3Fkey%3D#{TOKEN}%26a%3D1", "#{"a" * 490}#{TOKEN}"
    ].each do |body|
      stub_request(:get, URL).to_return(status: 403, body: body)

      error = assert_raises(SteamApiClient::Errors::HttpForbidden) { request.run }

      refute_includes error.full_message, "SECRET", body
    end
  end

  def test_redact_hides_the_url_encoded_token_too
    client = SteamApiClient::Client.new(api_token: "se/cret")

    assert_equal "[REDACTED] and [REDACTED]", request(client).redact("se/cret and se%2Fcret")
  end

  def test_connection_and_timeout_errors_redact_the_token_from_nested_causes
    [Faraday::ConnectionFailed, Faraday::TimeoutError].each do |error_class|
      client = self.client
      client.connection.define_singleton_method(:run_request) do |*|
        raise IOError, "GET #{URL} failed"
      rescue IOError
        raise error_class, "failed"
      end

      error = assert_raises(SteamApiClient::Errors::ConnectionError, SteamApiClient::Errors::HttpTimeout) { request(client).run }

      assert_instance_of error_class, error.cause
      assert_equal "failed", error.cause.message
      refute_includes error.full_message, TOKEN
    end
  end

  def test_connection_errors_keep_the_original_cause_when_it_has_no_token
    original = Faraday::ConnectionFailed.new(Errno::ECONNREFUSED.new)
    client = self.client
    client.connection.define_singleton_method(:run_request) { |*| raise original }

    error = assert_raises(SteamApiClient::Errors::ConnectionError) { request(client).run }

    assert_same original, error.cause
  end

  def test_parse_errors_never_show_the_token
    stub_request(:get, URL).to_return(status: 200, body: "not json")

    error = assert_raises(SteamApiClient::Errors::ResponseParseError) { request.run.result }

    refute_includes error.full_message, TOKEN
    assert_redacted error.response.inspect
  end

  def test_parse_errors_hide_the_parser_message_when_the_body_has_the_token
    [TOKEN, %({"a": #{TOKEN}}), %({"a":1 #{TOKEN}}), "Invalid key #{TOKEN}", "\xFF#{TOKEN}"].each do |body|
      stub_request(:get, URL).to_return(status: 200, body: body)

      error = assert_raises(SteamApiClient::Errors::ResponseParseError) { request.run.result }

      assert_kind_of JSON::ParserError, error.cause
      assert_equal "invalid JSON (details hidden: the body shows the API token)", error.cause.message
      refute_includes error.full_message, "SECRET", body
    end
  end

  def test_parse_errors_keep_the_parser_message_when_the_body_has_no_token
    stub_request(:get, URL).to_return(status: 200, body: "not json")

    error = assert_raises(SteamApiClient::Errors::ResponseParseError) { request.run.result }

    assert_equal assert_raises(JSON::ParserError) { JSON.parse("not json") }.message, error.cause.message
  end
end
