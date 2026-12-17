require "test_helper"

class FailureHandlerTest < SteamApiClient::Test
  FakeResponse = Struct.new(:fail?, :body, :request, :status_code)

  Errors = SteamApiClient::Errors

  # status code => [error class, body]
  FAILURES = {
    408 => [Errors::HttpTimeout, '{response: "A timeout ocurred!"}'],
    523 => [Errors::ApiError, '{response: "An unmapped error code"}'],
    418 => [Errors::ApiError, '{response: "I am a teapot"}'],
    302 => [Errors::ApiError, "Moved"],
    400 => [Errors::HttpBadRequest, '{response: "400 bad request"}'],
    401 => [Errors::HttpUnauthorized, '{response: "401 unauthorized"}'],
    403 => [Errors::HttpForbidden, '{response: "403 forbidden"}'],
    404 => [Errors::HttpNotFound, '{response: "404 not_found"}'],
    429 => [Errors::HttpTooManyRequests, "Too Many Requests"],
    451 => [Errors::HttpUnavailableForLegalReasons, "Unavailable For Legal Reasons"],
    500 => [Errors::HttpInternalServerError, '{response: "500 bad_request"}'],
    502 => [Errors::HttpBadGateway, "Bad Gateway"],
    503 => [Errors::HttpServiceUnavailable, "Service Unavailable"],
    504 => [Errors::HttpGatewayTimeout, "Gateway Timeout"]
  }.freeze

  def call(response) = SteamApiClient::FailureHandler.instance.call(response)

  def test_returns_nil_when_the_response_is_successful
    assert_nil call(FakeResponse.new(false, "{}", Object.new, 200))
  end

  FAILURES.each do |status_code, (error_class, body)|
    define_method(:"test_raises_#{error_class.name.split("::").last}_for_#{status_code}") do
      error = assert_raises(error_class) { call(FakeResponse.new(true, body, Object.new, status_code)) }

      assert_equal error_class, error.class
      assert_equal "A request failed with the following status code: #{status_code} and body: #{body}", error.message
    end
  end
end
