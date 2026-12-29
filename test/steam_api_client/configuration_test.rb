require "test_helper"

class ConfigurationTest < SteamApiClient::Test
  def setup
    @config = SteamApiClient::Configuration.new
  end

  def test_has_no_token_default_timeouts_the_net_http_adapter_and_no_retries
    assert_attributes @config, api_token: nil, base_url: "https://api.steampowered.com", store_url: "https://store.steampowered.com/api/", timeout: 10, connect_timeout: 5, adapter: :net_http, retries: 0, max_retry_wait: 30
  end

  def test_lets_every_setting_be_changed
    @config.api_token = "token"
    @config.base_url = "https://steam-proxy.example/api"
    @config.store_url = "https://store-proxy.example/api/"
    @config.timeout = 30
    @config.connect_timeout = 2
    @config.adapter = :test
    @config.retries = 3
    @config.max_retry_wait = 10

    assert_attributes @config, api_token: "token", base_url: "https://steam-proxy.example/api", store_url: "https://store-proxy.example/api/", timeout: 30, connect_timeout: 2, adapter: :test, retries: 3, max_retry_wait: 10
  end

  def test_rejects_timeouts_that_are_not_positive_numbers_of_seconds
    [0, -1, "10", nil, Float::INFINITY].each do |bad|
      error = assert_raises(ArgumentError) { @config.timeout = bad }
      assert_equal "timeout must be a positive number of seconds, got #{bad.inspect}", error.message

      error = assert_raises(ArgumentError) { @config.connect_timeout = bad }
      assert_equal "connect_timeout must be a positive number of seconds, got #{bad.inspect}", error.message
    end
  end

  def test_returns_the_settings_as_a_hash
    assert_equal({api_token: nil, base_url: "https://api.steampowered.com", store_url: "https://store.steampowered.com/api/", timeout: 10, connect_timeout: 5, adapter: :net_http, retries: 0, max_retry_wait: 30}, @config.to_h)
  end

  def test_keeps_the_token_out_of_inspect
    @config.api_token = "SECRET-TOKEN-123"

    assert_equal "#<SteamApiClient::Configuration api_token=[REDACTED] base_url=\"https://api.steampowered.com\" store_url=\"https://store.steampowered.com/api/\" timeout=10 connect_timeout=5 adapter=:net_http retries=0 max_retry_wait=30>", @config.inspect
  end

  def test_redacts_a_configured_token_in_to_h
    @config.api_token = "SECRET-TOKEN-123"

    assert_equal({api_token: "[REDACTED]", base_url: "https://api.steampowered.com", store_url: "https://store.steampowered.com/api/", timeout: 10, connect_timeout: 5, adapter: :net_http, retries: 0, max_retry_wait: 30}, @config.to_h)
  end

  def test_rejects_base_and_store_urls_with_credentials_without_showing_them
    ["https://user:SECRET@proxy.example/", "https://user:SECRET@proxy.example/api"].each do |url|
      [:base_url, :store_url].each do |setting|
        error = assert_raises(ArgumentError) { @config.public_send(:"#{setting}=", url) }
        refute_includes error.message, "SECRET"
        refute_includes error.message, url
      end
    end
  end

  def test_shows_an_empty_token_as_none_in_to_h_and_inspect
    ["", nil].each do |token|
      @config.api_token = token

      assert_nil @config.to_h[:api_token]
      assert_includes @config.inspect, "api_token=nil"
      assert_includes SteamApiClient::Client.new(api_token: token).inspect, "api_token=nil"
    end
  end

  def test_token_predicate_reports_whether_a_usable_token_is_configured
    refute @config.token?

    @config.api_token = ""
    refute @config.token?

    @config.api_token = "SECRET-TOKEN-123"
    assert @config.token?
  end
end

class ClientConfigurationTest < SteamApiClient::Test
  Client = SteamApiClient::Client

  def test_config_is_a_configuration_shared_by_every_client
    assert_kind_of SteamApiClient::Configuration, Client.config
    assert_same Client.config, Client.config
  end

  def test_configure_yields_the_configuration_and_returns_the_class
    yielded = []

    assert_same Client, Client.configure { |config| yielded << config }
    assert_equal [Client.config], yielded
  end

  def test_reset_config_restores_the_defaults
    Client.configure do |config|
      config.api_token = "token"
      config.timeout = 30
    end

    Client.reset_config!

    assert_attributes Client.config, api_token: nil, timeout: 10
  end

  def test_keeps_the_default_constants
    assert_equal 10, Client::DEFAULT_TIMEOUT
    assert_equal 5, Client::DEFAULT_CONNECT_TIMEOUT
    assert_equal :net_http, Client::DEFAULT_ADAPTER
    assert_equal 0, Client::DEFAULT_RETRIES
    assert_equal 30, Client::DEFAULT_MAX_RETRY_WAIT
  end

  def test_no_longer_depends_on_dry_configurable
    refute_includes Client.singleton_class.ancestors.map(&:name), "Dry::Configurable"
  end
end
