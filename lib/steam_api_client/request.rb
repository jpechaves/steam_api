# frozen_string_literal: true

module SteamApiClient
  # One call to an endpoint: builds the URL from the arguments and sends it
  # through the client's Faraday connection
  class Request
    # The API token in a request URL's query string
    API_KEY_PARAM = /(?<=[?&]key=)[^&\s"'<>]*/

    # Redacts any API token query parameter in text
    # @param [String] text
    # @return [String]
    def self.redact_key(text)
      text.gsub(API_KEY_PARAM, "[REDACTED]")
    end

    # @param [SteamApiClient::Endpoint] endpoint
    # @param [Hash] params the keyword arguments given to #retrieve
    # @param [SteamApiClient::Client] client
    # @raise [ArgumentError] on missing, unknown or invalid params
    # @raise [SteamApiClient::Errors::MissingApiToken] if the endpoint needs a token and the client has none
    def initialize(endpoint:, params:, client:)
      @failure_handler = SteamApiClient::FailureHandler.instance
      @endpoint = endpoint
      @client = client

      query = endpoint.query(params)
      ensure_api_token!
      @url = build_url(query)
    end

    # Sends the request (the connection retries Steam's transient errors when the client has retries)
    # @return [SteamApiClient::Response] a successful response
    # @raise [SteamApiClient::Errors::ApiError, SteamApiClient::Errors::ConnectionError]
    def run
      freeze

      Response.new(raw_response: perform, endpoint: endpoint, request: self).tap do |response|
        failure_handler.call(response)
      end
    end

    # Shows the method and the URL, with the API token redacted
    # @return [String]
    def inspect
      "#<#{self.class.name} GET #{url.sub(API_KEY_PARAM, "[REDACTED]")}>"
    end

    private

    attr_reader :endpoint, :client, :url, :failure_handler

    # Sends the request through the client's Faraday connection, turning
    # Faraday's network errors into the gem's errors (the original is #cause).
    # Every Steam endpoint is a GET, with its params in the query string.
    def perform
      client.connection.run_request(:get, url, nil, nil) do |request|
        request_options.each { |option, value| request.options.public_send(:"#{option}=", value) }
      end
    rescue ::Faraday::TimeoutError => error
      raise_timeout(error)
    rescue ::Faraday::ConnectionFailed => error
      # Faraday reports a connect timeout (Net::OpenTimeout) as ConnectionFailed
      raise_timeout(error) if error.wrapped_exception.is_a?(::Timeout::Error)
      raise_connection_error(error)
    rescue ::Faraday::SSLError => error
      raise_connection_error(error)
    end

    def raise_timeout(error)
      raise SteamApiClient::Errors::HttpTimeout.new(
        nil, "The request to Steam timed out (timeout: #{client.timeout}s, connect_timeout: #{client.connect_timeout}s)"
      ), cause: sanitized_cause(error)
    end

    def raise_connection_error(error)
      redacted = self.class.redact_key(error.message)
      raise SteamApiClient::Errors::ConnectionError,
        "Could not connect to Steam (endpoint: #{endpoint.name}): #{redacted}",
        cause: sanitized_cause(error, redacted)
    end

    def sanitized_cause(error, redacted = self.class.redact_key(error.message))
      return error if redacted == error.message

      error.class.new(redacted).tap { |copy| copy.set_backtrace(error.backtrace) }
    end

    def request_options
      {timeout: client.timeout, open_timeout: client.connect_timeout}
    end

    def ensure_api_token!
      return unless endpoint.key?
      return unless client.api_token.to_s.empty?

      raise SteamApiClient::Errors::MissingApiToken
    end

    # The API key goes first, then the endpoint's params
    def build_url(query)
      query = {key: client.api_token}.merge(query) if endpoint.key?
      base = (endpoint.api == :store) ? client.storefront_endpoint : client.base_endpoint

      url = URI.join(base, endpoint.path)
      url.query = URI.encode_www_form(query)
      url.to_s
    end
  end
end
