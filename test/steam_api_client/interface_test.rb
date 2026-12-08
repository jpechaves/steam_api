require "test_helper"

class SteamApiClientTest < SteamApiClient::Test
  def test_has_a_version_number
    refute_nil SteamApiClient::VERSION
  end
end
