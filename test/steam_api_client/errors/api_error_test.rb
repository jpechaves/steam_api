require "test_helper"

class ApiErrorTest < SteamApiClient::Test
  FakeResponse = Struct.new(:status_code, :request, :body)

  def test_builds_the_error_message_with_the_response_body_content
    response = FakeResponse.new(status_code: 100, request: {}.to_json, body: {message: "error"}.to_json)
    error = SteamApiClient::Errors::ApiError.new(response)

    assert_equal 'A request failed with the following status code: 100 and body: {"message":"error"}', error.message
    assert_equal SteamApiClient::Errors::ApiError, error.class
  end
end
