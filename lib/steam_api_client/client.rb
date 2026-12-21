# frozen_string_literal: true

module SteamApiClient
  # Main class to interact with the Steam Api.

  # Before using this client, you need to configure the
  # credentials through the 'SteamApiClient::Client.configure' method:
  #
  # ```ruby
  # SteamApiClient::Client.configure do |config|
  #   config.api_token = 'token-value'
  # end
  # ```
  #
  # All API calls take the form:
  # http://api.steampowered.com/<interface name>/<method name>/<version>/?key=<api key>&format=<format>.
  # Format can be any of:
  #   json - The output will be returned in the JSON format
  #   xml - Output is returned as an XML document
  #   vdf - Output is returned as a VDF file.
  # If you do not specify a format, your results will be returns in the JSON format.
  #
  # As we dive deeper into the implementation and find more endpoints to include in this
  # gem, some changes were needed to support the storefront API which is what Steam's
  # Big Picture Mode uses.
  # All API calls take the form:
  # https://store.steampowered.com/api/<method>?appids=1,2,3&filters=basic,recommendations
  # For more information, vist: https://wiki.teamfortress.com/wiki/User:RJackson/StorefrontAPI
  class Client
    BASE_ENDPOINT = "https://api.steampowered.com"
    STOREFRONT_API_ENDPOINT = "https://store.steampowered.com/api/"
    DEFAULT_TIMEOUT = Configuration::DEFAULT_TIMEOUT
    DEFAULT_CONNECT_TIMEOUT = Configuration::DEFAULT_CONNECT_TIMEOUT
    DEFAULT_ADAPTER = Configuration::DEFAULT_ADAPTER
    DEFAULT_RETRIES = Configuration::DEFAULT_RETRIES
    DEFAULT_MAX_RETRY_WAIT = Configuration::DEFAULT_MAX_RETRY_WAIT
    MAX_RETRIES = 10

    # faraday-retry 2.4 adds jitter after capping the exponential interval.
    class BoundedRetry < ::Faraday::Retry::Middleware
      def calculate_sleep_amount(retries, env)
        wait = super
        [wait, @options.max_interval].min if wait
      end
    end
    private_constant :BoundedRetry

    # Steam's answers that can succeed later: rate limited, bad gateway, unavailable, gateway timeout
    RETRY_STATUSES = [429, 502, 503, 504].freeze

    # Sent with every request; a connection block can override them
    DEFAULT_HEADERS = {"User-Agent" => "steam_api_client/#{VERSION}", "Accept" => "application/json"}.freeze

    # Built eagerly, so threads never race to create it
    @config = Configuration.new

    class << self
      # The global settings shared by every client
      # @return [SteamApiClient::Configuration]
      attr_reader :config

      # SteamApiClient::Client.configure { |config| config.api_token = "..." }
      # @yieldparam [SteamApiClient::Configuration] config
      # @return [Class] the client class
      def configure
        yield config
        self
      end

      # Restores the default settings (e.g. between specs)
      # @return [SteamApiClient::Configuration]
      def reset_config!
        @config = Configuration.new
      end
    end

    attr_writer :api_token, :timeout, :connect_timeout

    # One method per endpoint, e.g. client.player_level.retrieve(steamid: ...)
    # @see SteamApiClient::Endpoints
    Endpoints::ALL.each_key do |name|
      define_method(name) { @requestors.fetch(name) }
    end

    # Initialize the client
    # @param [String] api_token - An existing api token.
    # @param [Numeric] timeout - Request timeout in seconds. Defaults to the configured value.
    # @param [Numeric] connect_timeout - Connection timeout in seconds. Defaults to the configured value.
    # @param [Symbol] adapter - Faraday adapter. Defaults to the configured value (:net_http).
    # @param [Integer] retries - How many times to retry a 429, 502, 503 or 504 answer. Defaults to the
    #   configured value (0: never). Accepts integers from 0 through 10.
    # @param [Numeric] max_retry_wait - The longest wait before a retry, in seconds. Defaults to the
    #   configured value (30).
    # @yieldparam [Faraday::Connection] faraday - Customizes this client's connection (middleware,
    #   adapter options...), after the global 'config.connection' block.
    # @return [SteamApiClient::Client] - A new class instance.
    def initialize(api_token: nil, timeout: nil, connect_timeout: nil, adapter: nil, retries: nil, max_retry_wait: nil,
      &connection_block)
      @api_token = api_token
      @timeout = timeout
      @connect_timeout = connect_timeout
      @adapter = adapter
      validate_retries(retries) unless retries.nil?
      @retries = retries
      @max_retry_wait = max_retry_wait
      @connection_block = connection_block

      @requestors = Endpoints::ALL.transform_values { |endpoint| Requestor.new(self, endpoint) }
    end

    # The token sent on authorized requests. Falls back to the value set
    # through 'SteamApiClient::Client.configure' when none was given to the instance.
    # @return [String, nil]
    def api_token
      @api_token || config.api_token
    end

    # @return [Numeric] the request timeout in seconds
    def timeout
      @timeout || config.timeout
    end

    # @return [Numeric] the connection timeout in seconds
    def connect_timeout
      @connect_timeout || config.connect_timeout
    end

    # @return [Symbol] the Faraday adapter used for the requests
    def adapter
      @adapter || config.adapter
    end

    # @return [Integer] how many times a 429, 502, 503 or 504 answer is retried
    def retries
      @retries || config.retries
    end

    # @return [Numeric] the longest wait before a retry, in seconds
    def max_retry_wait
      @max_retry_wait || config.max_retry_wait
    end

    # The Faraday connection shared by this client's requests: the adapter, the
    # retry middleware when the client has retries, then the global
    # 'config.connection' block, then the block given to Client.new.
    # Built on the first request, with the settings of that moment, and again on
    # the first one after #close. Whether its sockets are reused depends on the
    # adapter: :net_http opens a new one for each request.
    # @return [Faraday::Connection]
    # @raise [ArgumentError] on invalid retries or max_retry_wait
    def connection
      @connection ||= ::Faraday.new do |faraday|
        faraday.adapter(adapter)
        faraday.headers.update(DEFAULT_HEADERS)
        options = retry_options
        faraday.use(BoundedRetry, options) if options
        [config.connection, @connection_block].compact.each { |block| block.call(faraday) }
      end
    end

    # Closes the connection's idle sockets (the pool of a persistent adapter) and
    # forgets it: the next request builds a new one, so the client stays usable.
    # Does nothing when there is no connection or its adapter has nothing to close.
    #
    # Call it when no other thread is using the client. With net_http_persistent, a
    # request already being answered finishes and then closes its socket, but one
    # about to take a socket (e.g. waiting for a retry) raises
    # ConnectionPool::PoolShuttingDownError.
    # @return [nil]
    def close
      connection = @connection
      # Forgotten first: a closed pool can't be used again
      @connection = nil
      # Faraday passes #close down its middleware to the adapter, and either can lack it
      app = connection&.app
      app.close if app.respond_to?(:close)
      nil
    end

    def config
      self.class.config
    end

    # Keeps the token out of logs, consoles and error trackers
    # @return [String]
    def inspect
      Configuration.inspect_settings(self)
    end

    def base_endpoint
      BASE_ENDPOINT
    end

    def storefront_endpoint
      STOREFRONT_API_ENDPOINT
    end

    private

    def validate_retries(count)
      return if count.is_a?(Integer) && count.between?(0, MAX_RETRIES)

      raise ArgumentError, "retries must be an Integer from 0 to #{MAX_RETRIES}, got #{count.inspect}"
    end

    # faraday-retry's options: retries of RETRY_STATUSES only (not timeouts),
    # waiting Retry-After or 1s, 2s, 4s..., at most max_retry_wait. A longer
    # Retry-After isn't waited: the error is raised at once.
    # @return [Hash, nil] nil when the client doesn't retry
    def retry_options
      count = retries
      max_wait = max_retry_wait
      validate_retries(count)
      unless max_wait.is_a?(Numeric) && max_wait >= 0
        raise ArgumentError, "max_retry_wait must be a number of seconds of 0 or more, got #{max_wait.inspect}"
      end
      return if count.zero?

      {
        max: count, interval: 1, interval_randomness: 0.5, backoff_factor: 2, max_interval: max_wait,
        # Both header slots use the same parser. Only Retry-After should affect the wait.
        rate_limit_reset_header: "Retry-After",
        retry_statuses: RETRY_STATUSES, exceptions: [::Faraday::RetriableResponse]
      }
    end
  end
end
