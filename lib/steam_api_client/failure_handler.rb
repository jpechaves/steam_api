# frozen_string_literal: true

module SteamApiClient
  # Raises the error that matches a failed response's status
  class FailureHandler
    include Singleton

    # The error for each status. Any other failure is a plain ApiError.
    ERRORS = {
      400 => Errors::HttpBadRequest,
      401 => Errors::HttpUnauthorized,
      403 => Errors::HttpForbidden,
      404 => Errors::HttpNotFound,
      408 => Errors::HttpTimeout,
      429 => Errors::HttpTooManyRequests,
      451 => Errors::HttpUnavailableForLegalReasons,
      500 => Errors::HttpInternalServerError,
      502 => Errors::HttpBadGateway,
      503 => Errors::HttpServiceUnavailable,
      504 => Errors::HttpGatewayTimeout
    }.freeze
    private_constant :ERRORS

    # @param [SteamApiClient::Response] response Steam's answer
    # @return [nil] when the response is successful
    # @raise [SteamApiClient::Errors::ApiError] when it isn't
    def call(response)
      return unless response.fail?

      raise ERRORS.fetch(response.status_code, Errors::ApiError).new(response)
    end
  end
end
