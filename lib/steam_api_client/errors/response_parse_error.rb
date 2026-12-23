# frozen_string_literal: true

require_relative "error"

module SteamApiClient
  module Errors
    # Raised when Steam's answer can't be read into the endpoint's result,
    # e.g. the body isn't a JSON object or doesn't match the result's model.
    # The JSON::ParserError or SteamApiClient::Model::Error behind it is #cause.
    class ResponseParseError < Error
      # @return [SteamApiClient::Response] Steam's answer
      attr_reader :response

      # @param [SteamApiClient::Response] response Steam's answer
      # @param [SteamApiClient::Endpoint] endpoint the endpoint called
      def initialize(response, endpoint)
        @response = response

        super("Unable to read the #{endpoint.name} result from the API response (status code: #{response.status_code})")
      end
    end
  end
end
