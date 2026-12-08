module SteamApiClient
  # Retries a request on Steam's transient errors (429, 502 and 503), up to
  # the client's `retries`. It waits as long as Steam's Retry-After header
  # asks, and otherwise backs off exponentially (1s, 2s, 4s...), never longer
  # than `max_retry_wait`. When Steam asks for a longer wait than that, the
  # error is raised at once instead of retrying too early.
  class Retrier
    RETRYABLE = [Errors::HttpTooManyRequests, Errors::HttpBadGateway, Errors::HttpServiceUnavailable].freeze
    SLEEP = ->(seconds) { Kernel.sleep(seconds) }

    # @param [Integer] retries how many times to retry, after the first attempt
    # @param [Numeric] max_wait the longest wait, in seconds, before a retry
    # @param [#call] wait waits the given seconds
    # @raise [ArgumentError] on invalid settings
    def initialize(retries:, max_wait:, wait: SLEEP)
      unless retries.is_a?(Integer) && retries >= 0
        raise ArgumentError, "retries must be an Integer of 0 or more, got #{retries.inspect}"
      end
      unless max_wait.is_a?(Numeric) && max_wait >= 0
        raise ArgumentError, "max_retry_wait must be a number of seconds of 0 or more, got #{max_wait.inspect}"
      end

      @retries = retries
      @max_wait = max_wait
      @wait = wait
    end

    # Runs the block, again after each retryable error while retries are left
    # @return the block's result
    # @raise the last error when no retry is left, or Steam asks for a longer wait than max_wait
    def call
      attempt = 0
      begin
        yield
      rescue *RETRYABLE => error
        delay = delay_for(error, attempt)
        raise if attempt >= retries || delay.nil?

        attempt += 1
        wait.call(delay)
        retry
      end
    end

    private

    attr_reader :retries, :max_wait, :wait

    # @return [Numeric, nil] nil when Steam asks for a longer wait than max_wait
    def delay_for(error, attempt)
      retry_after = error.retry_after if error.respond_to?(:retry_after)
      return [2**attempt, max_wait].min unless retry_after

      retry_after if retry_after <= max_wait
    end
  end
end
