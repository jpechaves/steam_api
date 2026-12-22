require "test_helper"

class ErrorTest < SteamApiClient::Test
  Errors = SteamApiClient::Errors

  def error_classes
    Errors.constants.map { |name| Errors.const_get(name) }.grep(Class) + [SteamApiClient::Model::Error]
  end

  def test_every_error_of_the_gem_is_an_errors_error
    assert_includes error_classes, Errors::HttpNotFound
    error_classes.each { |error_class| assert_operator error_class, :<=, Errors::Error }
    assert_operator Errors::Error, :<, StandardError
  end

  def test_one_rescue_catches_what_a_call_raises
    url = "https://api.steampowered.com/IPlayerService/GetSteamLevel/v0001/?key=test-key&steamid=1"
    client = SteamApiClient::Client.new(api_token: "test-key")
    stub_request(:get, url).to_return(status: 404).then.to_return(status: 200, body: "<html>").then.to_timeout.then.to_raise(Errno::ECONNREFUSED)

    raised = [client, client, client, client, SteamApiClient::Client.new].map do |caller|
      caller.player_level.retrieve(steamid: 1)
    rescue Errors::Error => error
      error.class
    end

    assert_equal [Errors::HttpNotFound, Errors::ResponseParseError, Errors::HttpTimeout, Errors::ConnectionError, Errors::MissingApiToken], raised
  end
end
