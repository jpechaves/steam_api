require "test_helper"

class ApiErrorTest < SteamApiClient::Test
  FakeResponse = Struct.new(:status_code, :request, :body)

  def test_builds_the_error_message_with_the_response_body_content
    response = FakeResponse.new(status_code: 100, request: {}.to_json, body: {message: "error"}.to_json)
    error = SteamApiClient::Errors::ApiError.new(response)

    assert_equal 'A request failed with the following status code: 100 and body: {"message":"error"}', error.message
    assert_equal SteamApiClient::Errors::ApiError, error.class
  end

  def test_keeps_invalid_utf8_bodies_encoding_safe
    body = +"bad \xFF\xFE body"
    body.force_encoding(Encoding::UTF_8)
    response = FakeResponse.new(status_code: 400, request: {}.to_json, body: body)
    error = SteamApiClient::Errors::HttpBadRequest.new(response)

    assert_equal SteamApiClient::Errors::HttpBadRequest, error.class
    assert_predicate error.message, :valid_encoding?
    assert_equal "A request failed with the following status code: 400 and body: bad ?? body", error.message
  end

  def test_caps_long_bodies_and_marks_them_truncated
    body = "x" * 5000
    response = FakeResponse.new(status_code: 500, request: {}.to_json, body: body)
    error = SteamApiClient::Errors::HttpInternalServerError.new(response)

    assert_includes error.message, "... (truncated)"
    assert_operator error.message.length, :<=, 600
  end
end
