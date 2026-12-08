require "test_helper"

class RetrierTest < SteamApiClient::Test
  Errors = SteamApiClient::Errors
  FakeResponse = Struct.new(:status_code, :request, :body, :headers)

  def error(klass, retry_after: nil)
    headers = retry_after ? {"Retry-After" => retry_after.to_s} : {}
    klass.new(FakeResponse.new(0, nil, "", headers))
  end

  def retrier(retries: 2, max_wait: 30)
    @waits = []
    SteamApiClient::Retrier.new(retries: retries, max_wait: max_wait, wait: ->(seconds) { @waits << seconds })
  end

  # Raises the given errors in turn, then returns :ok
  def failing(*errors)
    @attempts = 0
    -> {
      @attempts += 1
      raise errors.shift if errors.any?
      :ok
    }
  end

  def test_returns_the_result_without_waiting_when_the_block_succeeds
    assert_equal :ok, retrier.call(&failing)
    assert_equal [], @waits
  end

  def test_retries_429_502_and_503
    [Errors::HttpTooManyRequests, Errors::HttpBadGateway, Errors::HttpServiceUnavailable].each do |klass|
      assert_equal :ok, retrier.call(&failing(error(klass))), klass.name
      assert_equal 2, @attempts
    end
  end

  def test_backs_off_exponentially_without_retry_after
    assert_equal :ok, retrier(retries: 3).call(&failing(*Array.new(3) { error(Errors::HttpBadGateway) }))
    assert_equal [1, 2, 4], @waits
  end

  def test_waits_steams_retry_after
    assert_equal :ok, retrier.call(&failing(error(Errors::HttpTooManyRequests, retry_after: 7)))
    assert_equal [7], @waits
  end

  def test_caps_the_backoff_at_max_wait
    retrier(retries: 3, max_wait: 3).call(&failing(*Array.new(3) { error(Errors::HttpBadGateway) }))

    assert_equal [1, 2, 3], @waits
  end

  def test_raises_without_waiting_when_retry_after_is_longer_than_max_wait
    assert_raises(Errors::HttpTooManyRequests) do
      retrier(max_wait: 10).call(&failing(error(Errors::HttpTooManyRequests, retry_after: 60)))
    end
    assert_equal [], @waits
    assert_equal 1, @attempts
  end

  def test_raises_the_last_error_after_the_retries
    errors = Array.new(3) { error(Errors::HttpServiceUnavailable) }

    raised = assert_raises(Errors::HttpServiceUnavailable) { retrier(retries: 2).call(&failing(*errors)) }
    assert_same errors.last, raised
    assert_equal 3, @attempts
    assert_equal [1, 2], @waits
  end

  def test_does_not_retry_with_zero_retries
    assert_raises(Errors::HttpBadGateway) { retrier(retries: 0).call(&failing(error(Errors::HttpBadGateway))) }
    assert_equal 1, @attempts
  end

  def test_does_not_retry_other_errors
    [Errors::HttpBadRequest, Errors::HttpNotFound, Errors::HttpInternalServerError, Errors::HttpTimeout].each do |klass|
      assert_raises(klass) { retrier.call(&failing(error(klass))) }
      assert_equal 1, @attempts, klass.name
    end
    assert_raises(Errors::ConnectionError) { retrier.call(&failing(Errors::ConnectionError.new("down"))) }
    assert_equal 1, @attempts
  end

  def test_rejects_invalid_settings
    [-1, 1.5, "2", nil].each do |retries|
      error = assert_raises(ArgumentError) { retrier(retries: retries) }
      assert_equal "retries must be an Integer of 0 or more, got #{retries.inspect}", error.message
    end
    [-1, "30", nil].each do |max_wait|
      error = assert_raises(ArgumentError) { retrier(max_wait: max_wait) }
      assert_equal "max_retry_wait must be a number of seconds of 0 or more, got #{max_wait.inspect}", error.message
    end
  end

  def test_sleeps_by_default
    slept = []
    with_sleep_stubbed(slept) do
      SteamApiClient::Retrier.new(retries: 1, max_wait: 30).call(&failing(error(Errors::HttpBadGateway)))
    end
    assert_equal [1], slept
  end
end
