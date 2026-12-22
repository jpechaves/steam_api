require "test_helper"

# Retry-After on rate limit and unavailable errors
class RetryAfterTest < SteamApiClient::Test
  FakeResponse = Struct.new(:status_code, :request, :body, :headers)

  ERROR_CLASSES = [SteamApiClient::Errors::HttpTooManyRequests, SteamApiClient::Errors::HttpServiceUnavailable].freeze

  def retry_after(error_class, headers)
    error_class.new(FakeResponse.new(429, nil, "slow down", headers)).retry_after
  end

  def test_errors_are_api_errors
    ERROR_CLASSES.each { |error_class| assert_operator error_class, :<, SteamApiClient::Errors::ApiError }
  end

  def test_reads_a_number_of_seconds
    ERROR_CLASSES.each { |error_class| assert_equal 120, retry_after(error_class, {"Retry-After" => "120"}) }
  end

  def test_returns_the_seconds_until_an_http_date
    ERROR_CLASSES.each do |error_class|
      assert_in_delta 30, retry_after(error_class, {"Retry-After" => (Time.now + 30).httpdate}), 2
    end
  end

  def test_returns_zero_for_a_date_in_the_past
    ERROR_CLASSES.each { |error_class| assert_equal 0, retry_after(error_class, {"Retry-After" => (Time.now - 30).httpdate}) }
  end

  def test_returns_nil_without_a_usable_header
    ERROR_CLASSES.product([{}, {"Retry-After" => "soon"}, nil]).each do |error_class, headers|
      assert_nil retry_after(error_class, headers), "#{error_class} with #{headers.inspect}"
    end
  end

  def test_returns_nil_for_an_error_without_a_response
    ERROR_CLASSES.each { |error_class| assert_nil error_class.new(nil, "rate limited").retry_after, error_class }
  end

  def test_reads_the_header_from_a_faraday_response_case_insensitively
    raw = Faraday::Response.new(status: 429, body: "slow down", response_headers: Faraday::Utils::Headers.new("retry-after" => "7"))
    response = SteamApiClient::Response.new(raw_response: raw, endpoint: nil, request: nil)

    assert_equal 7, SteamApiClient::Errors::HttpTooManyRequests.new(response).retry_after
  end
end
