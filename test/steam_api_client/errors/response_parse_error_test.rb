require "test_helper"

class ResponseParseErrorTest < SteamApiClient::Test
  FakeResponse = Struct.new(:status_code)

  def setup
    @response = FakeResponse.new(200)
    @error = SteamApiClient::Errors::ResponseParseError.new(@response, SteamApiClient::Endpoints::ALL[:player_level])
  end

  def test_exposes_the_response
    assert_same @response, @error.response
  end

  def test_describes_the_endpoint_and_status_code
    assert_equal "Unable to read the player_level result from the API response (status code: 200)", @error.message
  end
end
