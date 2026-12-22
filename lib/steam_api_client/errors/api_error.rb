# frozen_string_literal: true

module SteamApiClient
  # The errors a call to Steam can raise
  module Errors
    # Raised when Steam answers with an error status. The statuses below have their own
    # subclass; any other is a plain ApiError.
    class ApiError < ::StandardError
      # The most characters of the body shown in the message
      BODY_LIMIT = 512
      TRUNCATION_MARKER = "... (truncated)"

      # @param [SteamApiClient::Response, nil] response Steam's answer, nil when there was
      #   none (the request timed out)
      # @param [String, nil] message replaces the message built from the response
      def initialize(response = nil, message = nil)
        @http_status_code = response&.status_code
        @response = response
        @request = response&.request

        super(message || build_description_message)
      end

      private

      attr_accessor :http_status_code, :response

      def build_description_message
        body = response&.body.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?")
        # Before truncating, which could cut the token in two
        body = @request.is_a?(Request) ? @request.redact(body) : Request.redact_key(body)
        body = "#{body[0, BODY_LIMIT - TRUNCATION_MARKER.length]}#{TRUNCATION_MARKER}" if body.length > BODY_LIMIT
        "A request failed with the following status code: #{http_status_code} and body: #{body}".split.join(" ")
      end
    end

    # Raised when the request times out (no response), or when Steam answers 408
    class HttpTimeout < ApiError; end

    # Steam answered 400 (Bad Request)
    class HttpBadRequest < ApiError; end

    # Steam answered 401 (Unauthorized)
    class HttpUnauthorized < ApiError; end

    # Steam answered 403 (Forbidden)
    class HttpForbidden < ApiError; end

    # Steam answered 404 (Not Found)
    class HttpNotFound < ApiError; end

    # Steam answered 500 (Internal Server Error)
    class HttpInternalServerError < ApiError; end

    # Reads the Retry-After header of 429 and 503 answers
    module RetryAfter
      # Seconds to wait before retrying. Retry-After is either a number of
      # seconds or an HTTP date.
      # @return [Integer, nil] nil when there's no response, or its header is missing or invalid
      def retry_after
        value = response&.headers&.[]("Retry-After").to_s.strip
        return Integer(value, 10) if value.match?(/\A\d+\z/)
        return if value.empty?

        [(Time.httpdate(value) - Time.now).ceil, 0].max
      rescue ArgumentError
        nil
      end
    end

    # Steam answered 429 (Too Many Requests): it rate limits frequent requests
    class HttpTooManyRequests < ApiError
      include RetryAfter
    end

    # Steam answered 451 (Unavailable For Legal Reasons)
    class HttpUnavailableForLegalReasons < ApiError; end

    # Steam answered 502 (Bad Gateway)
    class HttpBadGateway < ApiError; end

    # Steam answered 503 (Service Unavailable)
    class HttpServiceUnavailable < ApiError
      include RetryAfter
    end

    # Steam answered 504 (Gateway Timeout): a gateway or proxy timed out waiting for Steam
    class HttpGatewayTimeout < ApiError; end
  end
end
