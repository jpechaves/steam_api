require "test_helper"

class NetworkErrorsTest < SteamApiClient::Test
  def test_http_timeout_can_be_raised_without_an_http_response
    error = SteamApiClient::Errors::HttpTimeout.new(nil, "The request to Steam timed out")

    assert_kind_of SteamApiClient::Errors::ApiError, error
    assert_equal "The request to Steam timed out", error.message
  end

  def test_connection_error_is_not_an_api_error_since_there_is_no_http_response
    refute_kind_of SteamApiClient::Errors::ApiError, SteamApiClient::Errors::ConnectionError.new("Could not connect to Steam")
  end
end
