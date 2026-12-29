require "test_helper"

class ClientTest < SteamApiClient::Test
  Client = SteamApiClient::Client
  API_KEY = "random-api-key-value"

  def test_configure_allows_configuring_the_client_through_a_block
    configured = Client.configure { |config| config.api_token = API_KEY }

    assert_equal API_KEY, configured.config.api_token
  end

  def test_api_token_returns_the_token_given_to_the_instance
    assert_equal API_KEY, Client.new(api_token: API_KEY).api_token
  end

  def test_subclasses_share_the_global_configuration
    subclass = Class.new(Client)
    subclass.configure { |config| config.api_token = API_KEY }

    assert_same Client.config, subclass.config
    assert_equal API_KEY, subclass.new.api_token
    subclass.reset_config!
    assert_nil Client.config.api_token
  end

  def test_api_token_falls_back_to_the_configured_token
    Client.configure { |config| config.api_token = API_KEY }

    assert_equal API_KEY, Client.new.api_token
  end

  def test_api_token_prefers_the_instance_token_over_the_configured_one
    Client.configure { |config| config.api_token = "configured" }

    assert_equal API_KEY, Client.new(api_token: API_KEY).api_token
  end

  def test_timeouts_default_to_10s_total_and_5s_to_connect
    assert_attributes Client.new, timeout: 10, connect_timeout: 5
  end

  def test_timeouts_fall_back_to_the_configured_ones
    Client.configure do |config|
      config.timeout = 30
      config.connect_timeout = 2
    end

    assert_attributes Client.new, timeout: 30, connect_timeout: 2
  end

  def test_timeouts_prefer_the_ones_given_to_the_instance
    Client.configure { |config| config.timeout = 30 }

    assert_attributes Client.new(timeout: 1.5, connect_timeout: 0.5), timeout: 1.5, connect_timeout: 0.5
  end

  def test_rejects_invalid_timeouts_at_construction
    [0, -1, "10"].each do |bad|
      error = assert_raises(ArgumentError) { Client.new(timeout: bad) }
      assert_equal "timeout must be a positive number of seconds, got #{bad.inspect}", error.message

      error = assert_raises(ArgumentError) { Client.new(connect_timeout: bad) }
      assert_equal "connect_timeout must be a positive number of seconds, got #{bad.inspect}", error.message
    end
  end

  def test_rejects_invalid_timeouts_set_globally
    error = assert_raises(ArgumentError) { Client.configure { |config| config.timeout = "10" } }
    assert_equal 'timeout must be a positive number of seconds, got "10"', error.message
  end

  def test_timeout_writers_validate_and_nil_falls_back_to_the_configured_one
    Client.configure do |config|
      config.timeout = 30
      config.connect_timeout = 2
    end
    client = Client.new(timeout: 1.5, connect_timeout: 0.5)

    error = assert_raises(ArgumentError) { client.timeout = "10" }
    assert_equal 'timeout must be a positive number of seconds, got "10"', error.message
    error = assert_raises(ArgumentError) { client.connect_timeout = -1 }
    assert_equal "connect_timeout must be a positive number of seconds, got -1", error.message
    assert_attributes client, timeout: 1.5, connect_timeout: 0.5

    client.timeout = nil
    client.connect_timeout = nil

    assert_attributes client, timeout: 30, connect_timeout: 2
    assert_attributes Client.new(timeout: nil, connect_timeout: nil), timeout: 30, connect_timeout: 2
  end

  def test_adapter_defaults_to_faradays_net_http_adapter
    assert_equal :net_http, Client.new.adapter
  end

  def test_adapter_falls_back_to_the_configured_one
    Client.configure { |config| config.adapter = :test }

    assert_equal :test, Client.new.adapter
  end

  def test_adapter_prefers_the_one_given_to_the_instance
    Client.configure { |config| config.adapter = :test }

    assert_equal :net_http, Client.new(adapter: :net_http).adapter
  end

  def test_builds_one_faraday_connection_with_that_adapter
    client = Client.new

    assert_kind_of Faraday::Connection, client.connection
    assert_same client.connection, client.connection
    assert_equal Faraday::Adapter::NetHttp, client.connection.builder.adapter.klass
  end

  def test_retries_default_to_none_with_a_30s_cap
    assert_attributes Client.new, retries: 0, max_retry_wait: 30
  end

  def test_retries_fall_back_to_the_configured_ones
    Client.configure do |config|
      config.retries = 2
      config.max_retry_wait = 5
    end

    assert_attributes Client.new, retries: 2, max_retry_wait: 5
  end

  def test_retries_prefer_the_ones_given_to_the_instance_even_zero
    Client.configure { |config| config.retries = 2 }

    assert_attributes Client.new(retries: 0, max_retry_wait: 1), retries: 0, max_retry_wait: 1
  end

  def test_base_url_defaults_to_steams_web_api_and_falls_back_to_the_configured_one
    assert_equal "https://api.steampowered.com", Client.new.base_url

    Client.configure { |config| config.base_url = "https://steam-proxy.example/api" }

    assert_equal "https://steam-proxy.example/api", Client.new.base_url
  end

  def test_store_url_defaults_to_steams_storefront_api_and_falls_back_to_the_configured_one
    assert_equal "https://store.steampowered.com/api/", Client.new.store_url

    Client.configure { |config| config.store_url = "https://store-proxy.example/api/" }

    assert_equal "https://store-proxy.example/api/", Client.new.store_url
  end

  def test_base_url_and_store_url_prefer_the_ones_given_to_the_instance
    Client.configure do |config|
      config.base_url = "https://steam-proxy.example/api"
      config.store_url = "https://store-proxy.example/api/"
    end
    client = Client.new(base_url: "https://instance.example/api", store_url: "https://store-instance.example/api/")

    assert_equal "https://instance.example/api", client.base_url
    assert_equal "https://store-instance.example/api/", client.store_url
  end

  def test_base_endpoint
    assert_equal "https://api.steampowered.com", Client.new.base_endpoint
  end

  def test_storefront_endpoint
    assert_equal "https://store.steampowered.com/api/", Client.new.storefront_endpoint
  end

  def test_subclass_overriding_base_endpoint_builds_web_api_requests_against_it
    subclass = Class.new(Client) do
      def base_endpoint = "https://mine.example/"
    end
    client = subclass.new(api_token: "test_api_key")

    stub_request(:get, "https://mine.example/ISteamUser/GetPlayerSummaries/v0002/?key=test_api_key&steamids=123")
      .to_return(status: 200, body: "{}")

    client.player_summaries.retrieve(steamids: [123])

    assert_requested :get, "https://mine.example/ISteamUser/GetPlayerSummaries/v0002/?key=test_api_key&steamids=123"
  end

  def test_subclass_overriding_storefront_endpoint_builds_store_requests_against_it
    subclass = Class.new(Client) do
      def storefront_endpoint = "https://mine.example/"
    end
    client = subclass.new

    stub_request(:get, "https://mine.example/appdetails/?appids=123&cc=US&l=en")
      .to_return(status: 200, body: '{"123":{"success":true,"data":{"type":"game","name":"Dota 2"}}}')

    client.app_details.retrieve(appid: 123)

    assert_requested :get, "https://mine.example/appdetails/?appids=123&cc=US&l=en"
  end

  def test_rejects_base_and_store_urls_with_credentials_without_showing_them
    [
      "https://user:SECRET@proxy.example/api",
      "https://user:SECRET@proxy.example/api/"
    ].each do |url|
      [:base_url, :store_url].each do |setting|
        error = assert_raises(ArgumentError) { Client.new(setting => url) }
        refute_includes error.message, "SECRET"
        refute_includes error.message, url

        client = Client.new
        error = assert_raises(ArgumentError) { client.public_send(:"#{setting}=", url) }
        refute_includes error.message, "SECRET"

        error = assert_raises(ArgumentError) { Client.configure { |config| config.public_send(:"#{setting}=", url) } }
        refute_includes error.message, "SECRET"
      end
    end
  end

  def test_rejects_an_invalid_base_or_store_url_without_showing_it
    [
      "https://user:SECRET@proxy.example/",
      "https://user:SE/CRET@proxy.example/",
      "proxy.example",
      "",
      "https://",
      "ftp://x/"
    ].each do |url|
      [:base_url, :store_url].each do |setting|
        error = assert_raises(ArgumentError) { Client.new(setting => url) }
        refute_includes error.message, "SECRET"
        refute_includes error.full_message, "SECRET"
        next if url.empty?

        refute_includes error.message, url
        refute_includes error.full_message, url
      end
    end
  end
end
