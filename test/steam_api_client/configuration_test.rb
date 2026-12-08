require "test_helper"

class ConfigurationTest < SteamApiClient::Test
  def setup
    @config = SteamApiClient::Configuration.new
  end

  def test_has_no_token_default_timeouts_and_the_net_http_adapter
    assert_attributes @config, api_token: nil, timeout: 10, connect_timeout: 5, adapter: :net_http
  end

  def test_lets_every_setting_be_changed
    @config.api_token = "token"
    @config.timeout = 30
    @config.connect_timeout = 2
    @config.adapter = :test

    assert_attributes @config, api_token: "token", timeout: 30, connect_timeout: 2, adapter: :test
  end

  def test_returns_the_settings_as_a_hash
    assert_equal({api_token: nil, timeout: 10, connect_timeout: 5, adapter: :net_http}, @config.to_h)
  end

  def test_keeps_the_token_out_of_inspect
    @config.api_token = "SECRET-TOKEN-123"

    assert_equal "#<SteamApiClient::Configuration api_token=[REDACTED] timeout=10 connect_timeout=5 adapter=:net_http>", @config.inspect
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
  end

  def test_no_longer_depends_on_dry_configurable
    refute_includes Client.singleton_class.ancestors.map(&:name), "Dry::Configurable"
  end
end
