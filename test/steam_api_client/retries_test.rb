require "test_helper"

# Opt-in retries of 429, 502, 503 and 504 through faraday-retry (#86), end to end:
# WebMock answers each request in turn, and the waits are recorded, not slept
class RetriesTest < SteamApiClient::Test
  Errors = SteamApiClient::Errors
  URL = "https://api.steampowered.com/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/?appid=440"
  OK = {status: 200, body: {response: {player_count: 5, result: 1}}.to_json}.freeze

  def answers(*responses)
    stub = stub_request(:get, URL)
    responses.each_with_index { |response, index| (index.zero? ? stub : stub.then).to_return(response) }
    stub
  end

  def status(code, retry_after: nil)
    {status: code, body: "error #{code}", headers: retry_after ? {"Retry-After" => retry_after.to_s} : {}}
  end

  # Calls the endpoint with the given settings, recording the waits in @waits
  def retrieve(**settings)
    @waits = []
    with_sleep_stubbed(@waits) { SteamApiClient::Client.new(**settings).game_current_players.retrieve(appid: 440) }
  end

  def test_retries_429_502_503_and_504_waiting_retry_after_or_backing_off
    stub = answers(status(429, retry_after: 3), status(502), status(503), status(504), OK)

    assert_equal 5, retrieve(retries: 4)
    assert_backoff 3, 2, 4, 8
    assert_requested stub, times: 5
  end

  def test_rate_limit_reset_does_not_cancel_retry_after
    response = status(429, retry_after: 3)
    response[:headers]["RateLimit-Reset"] = "300"
    stub = answers(response, OK)

    assert_equal 5, retrieve(retries: 1)
    assert_equal [3], @waits
    assert_requested stub, times: 2
  end

  def test_rate_limit_reset_alone_does_not_cancel_a_retry
    stub = answers({status: 429, headers: {"RateLimit-Reset" => "300"}}, OK)

    assert_equal 5, retrieve(retries: 10, max_retry_wait: 0.25)
    assert_equal [0.25], @waits
    assert_requested stub, times: 2
  end

  def test_retry_after_at_the_limit_is_allowed
    answers(status(503, retry_after: 1), OK)

    assert_equal 5, retrieve(retries: 1, max_retry_wait: 1)
    assert_equal [1], @waits
  end

  def test_zero_wait_allows_immediate_retry
    answers(status(502), OK)

    assert_equal 5, retrieve(retries: 1, max_retry_wait: 0)
    assert_equal [0], @waits
  end

  def test_retry_after_http_date_beyond_limit_stops_retries
    stub = answers(status(429, retry_after: (Time.now + 3600).httpdate), OK)

    assert_raises(Errors::HttpTooManyRequests) { retrieve(retries: 1) }
    assert_empty @waits
    assert_requested stub, times: 1
  end

  def test_rejects_excessive_retries_at_construction
    assert_raises(ArgumentError) { SteamApiClient::Client.new(retries: 11) }
  end

  def assert_backoff(*expected)
    assert_equal expected.size, @waits.size
    expected.zip(@waits).each do |base, wait|
      assert_includes base..(base + 0.5), wait
    end
  end

  def test_retries_a_gateway_timeout
    stub = answers(status(504), OK)

    assert_equal 5, retrieve(retries: 1)
    assert_backoff 1
    assert_requested stub, times: 2
  end

  def test_backs_off_exponentially_without_retry_after
    answers(status(502), status(502), status(502), OK)

    assert_equal 5, retrieve(retries: 3)
    assert_backoff 1, 2, 4
  end

  def test_caps_the_backoff_at_max_retry_wait
    answers(status(502), status(502), status(502), OK)

    retrieve(retries: 3, max_retry_wait: 3)

    assert_backoff 1, 2, 3
    assert_equal 3, @waits.last
  end

  def test_raises_at_once_when_retry_after_is_longer_than_max_retry_wait
    stub = answers(status(429, retry_after: 60), OK)

    error = assert_raises(Errors::HttpTooManyRequests) { retrieve(retries: 2, max_retry_wait: 10) }
    assert_equal 60, error.retry_after
    assert_equal [], @waits
    assert_requested stub, times: 1
  end

  def test_raises_the_last_error_after_the_retries
    stub = answers(status(503), status(503), status(503), OK)

    assert_raises(Errors::HttpServiceUnavailable) { retrieve(retries: 2) }
    assert_backoff 1, 2
    assert_requested stub, times: 3
  end

  def test_does_not_retry_by_default
    stub = answers(status(503), OK)

    assert_raises(Errors::HttpServiceUnavailable) { retrieve }
    assert_requested stub, times: 1
  end

  def test_does_not_retry_other_statuses
    {400 => Errors::HttpBadRequest, 404 => Errors::HttpNotFound, 451 => Errors::HttpUnavailableForLegalReasons, 500 => Errors::HttpInternalServerError}.each do |code, klass|
      WebMock.reset!
      stub = answers(status(code), OK)

      assert_raises(klass) { retrieve(retries: 2) }
      assert_requested stub, times: 1
    end
  end

  def test_does_not_retry_timeouts_or_connection_failures
    {to_timeout: Errors::HttpTimeout, to_raise: Errors::ConnectionError}.each do |how, klass|
      WebMock.reset!
      stub = stub_request(:get, URL)
      (how == :to_timeout) ? stub.to_timeout : stub.to_raise(Errno::ECONNREFUSED)

      assert_raises(klass) { retrieve(retries: 2) }
      assert_requested stub, times: 1
    end
  end

  def test_retries_retrieve_raw_too
    answers(status(502), OK)

    raw = with_sleep_stubbed([]) { SteamApiClient::Client.new(retries: 1).game_current_players.retrieve_raw(appid: 440) }

    assert_equal({response: {player_count: 5, result: 1}}, raw)
  end

  def test_uses_the_configured_retries
    SteamApiClient::Client.configure { |config| config.retries = 1 }
    stub = answers(status(502), OK)

    assert_equal 5, retrieve
    assert_requested stub, times: 2
  end

  def test_rejects_invalid_settings_before_any_request
    [-1, 11, 1.5, "2"].each do |retries|
      error = assert_raises(ArgumentError) { retrieve(retries: retries) }
      assert_equal "retries must be an Integer from 0 to 10, got #{retries.inspect}", error.message
    end
    [-1, "30"].each do |max_wait|
      error = assert_raises(ArgumentError) { retrieve(retries: 1, max_retry_wait: max_wait) }
      assert_equal "max_retry_wait must be a number of seconds of 0 or more, got #{max_wait.inspect}", error.message
    end
    assert_not_requested :get, URL
  end
end
