# frozen_string_literal: true

module SteamApiClient
  # One call to an endpoint: builds the URL from the arguments and sends it
  # through the client's Faraday connection
  class Request
    # The API token in a request URL's query string
    API_KEY_PARAM = /(?<=[?&]key=)[^&\s"'<>]*/

    # Redacts the API token in text: any `key=` parameter of a URL, and the token itself
    # wherever it appears (as it is or URL-encoded)
    # @param [String] text
    # @param [String, nil] token
    # @return [String]
    def self.redact_key(text, token = nil)
      token = token.to_s
      unless token.empty?
        text = text.gsub(Regexp.union(token, URI.encode_www_form_component(token)), "[REDACTED]")
      end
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

    # Redacts the client's API token in text that can echo the request
    # @param [String] text
    # @return [String]
    def redact(text)
      self.class.redact_key(text, client.api_token)
    end

    # Shows the method and the URL, with the API token redacted
    # @return [String]
    def inspect
      "#<#{self.class.name} GET #{url.sub(API_KEY_PARAM, "[REDACTED]")}>"
    end

    private

    attr_reader :endpoint, :client, :url, :failure_handler

    # Sends the request through the client's Faraday connection, turning
    # Faraday's network errors into the gem's errors (the original is #cause,
    # or a redacted copy when it shows the API token).
    # Every endpoint of the gem is a GET, with its params in the query string.
    def perform
      client.request_connection.run_request(:get, url, nil, nil) do |request|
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
      raise SteamApiClient::Errors::ConnectionError,
        "Could not connect to Steam (endpoint: #{endpoint.name}): #{redact(error.message)}",
        cause: sanitized_cause(error)
    end

    # Exception#full_message prints the whole chain of causes. When any of them shows
    # the token, the error is replaced with a redacted copy that has no cause of its own.
    def sanitized_cause(error)
      messages = Enumerator.produce(error, &:cause).take_while(&:itself).map(&:message)
      return error if messages.all? { |message| redact(message) == message }

      error.class.new(redact(error.message)).tap { |copy| copy.set_backtrace(error.backtrace) }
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
      base = "#{base}/" unless base.to_s.end_with?("/")

      url = URI.join(base, endpoint.path)
      url.query = URI.encode_www_form(query)
      url.to_s
    end
  end
end
