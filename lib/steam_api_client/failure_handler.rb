# frozen_string_literal: true

module SteamApiClient
  # Class that checks an Api response and raise the correct exception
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

    # Perform the check
    # @param [SteamApiClient::Response] the response received from the Api
    # @return [NilClass] if response was successful
    # @raise [SteamApiClient::Errors::ApiError] if response was a failure.
    def call(response)
      return unless response.fail?

      raise ERRORS.fetch(response.status_code, Errors::ApiError), response
    end
  end
end
