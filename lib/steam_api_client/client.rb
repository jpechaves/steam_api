# frozen_string_literal: true

module SteamApiClient
  # The entry point of the gem: one method per endpoint, each with #retrieve.
  #
  #   client = SteamApiClient::Client.new(api_token: "...")
  #   client.player_level.retrieve(steamid: 76561197960435530) # => 42
  #
  # Settings given to Client.new win over the global ones:
  #
  #   SteamApiClient::Client.configure { |config| config.api_token = "..." }
  #
  # Endpoints come from two APIs, always as JSON:
  #
  # - The Steam Web API: `https://api.steampowered.com/<interface>/<method>/<version>/`, with the
  #   token as `?key=` on the endpoints that need one
  # - The Storefront API, unofficial and without a key: `https://store.steampowered.com/api/<method>/`
  #
  # @see SteamApiClient::Endpoints
  # @see https://partner.steamgames.com/doc/webapi
  # @see https://wiki.teamfortress.com/wiki/User:RJackson/StorefrontAPI
  class Client
    # Where the Steam Web API's paths start
    BASE_ENDPOINT = "https://api.steampowered.com"
    # Where the Storefront API's paths start
    STOREFRONT_API_ENDPOINT = "https://store.steampowered.com/api/"
    DEFAULT_TIMEOUT = Configuration::DEFAULT_TIMEOUT
    DEFAULT_CONNECT_TIMEOUT = Configuration::DEFAULT_CONNECT_TIMEOUT
    DEFAULT_ADAPTER = Configuration::DEFAULT_ADAPTER
    DEFAULT_RETRIES = Configuration::DEFAULT_RETRIES
    DEFAULT_MAX_RETRY_WAIT = Configuration::DEFAULT_MAX_RETRY_WAIT
    # Steam's answers that can succeed later: rate limited, bad gateway, unavailable, gateway timeout
    RETRY_STATUSES = [429, 502, 503, 504].freeze

    # Sent with every request; a connection block can override them
    DEFAULT_HEADERS = {"User-Agent" => "steam_api_client/#{VERSION}", "Accept" => "application/json"}.freeze

    # Built eagerly, so threads never race to create it
    @config = Configuration.new

    class << self
      # The global settings shared by every client, subclasses included
      # @return [SteamApiClient::Configuration]
      def config
        equal?(Client) ? @config : Client.config
      end

      # Changes the global settings
      # @example
      #   SteamApiClient::Client.configure { |config| config.api_token = "..." }
      # @yieldparam [SteamApiClient::Configuration] config
      # @return [Class] the client class
      def configure
        yield config
        self
      end

      # Restores the default settings (e.g. between tests)
      # @return [SteamApiClient::Configuration] the new settings
      def reset_config!
        return Client.reset_config! unless equal?(Client)

        @config = Configuration.new
      end
    end

    attr_writer :api_token

    # @raise [ArgumentError] if it has credentials, or isn't a URL, or nil to use the global one
    def base_url=(url)
      @base_url = url.nil? ? nil : Configuration.checked_url(:base_url, url)
    end

    # @raise [ArgumentError] if it has credentials, or isn't a URL, or nil to use the global one
    def store_url=(url)
      @store_url = url.nil? ? nil : Configuration.checked_url(:store_url, url)
    end

    # One method per endpoint, e.g. `client.player_level.retrieve(steamid: ...)`
    # @see SteamApiClient::Endpoints
    Endpoints::ALL.each_key do |name|
      define_method(name) { @requestors.fetch(name) }
    end

    # Every setting left out, or nil, falls back to the global one (see {Configuration}).
    # The block customizes this client's connection (middleware, adapter options...). It runs
    # when the connection is built, after the global `config.connection` block.
    # @param [String, nil] api_token the Steam Web API token
    # @param [String, nil] base_url where the Steam Web API's paths start. Must not include credentials.
    # @param [String, nil] store_url where the Storefront API's paths start. Must not include credentials.
    # @param [Numeric, nil] timeout how long to wait for Steam's answer, in seconds. Must be positive.
    # @param [Numeric, nil] connect_timeout how long to wait to connect, in seconds. Must be positive.
    # @param [Symbol, nil] adapter the Faraday adapter
    # @param [Integer, nil] retries how many times to retry a 429, 502, 503 or 504 answer
    # @param [Numeric, nil] max_retry_wait the longest wait before a retry, in seconds
    # @yieldparam [Faraday::Connection] faraday
    def initialize(api_token: nil, base_url: nil, store_url: nil, timeout: nil, connect_timeout: nil, adapter: nil,
      retries: nil, max_retry_wait: nil, &connection_block)
      @api_token = api_token
      @base_url = base_url.nil? ? nil : Configuration.checked_url(:base_url, base_url)
      @store_url = store_url.nil? ? nil : Configuration.checked_url(:store_url, store_url)
      @timeout = timeout
      @connect_timeout = connect_timeout
      @adapter = adapter
      @retries = retries
      @max_retry_wait = max_retry_wait
      @connection_block = connection_block
      @connection_lock = Mutex.new
      validate_timeouts

      @requestors = Endpoints::ALL.transform_values { |endpoint| Requestor.new(self, endpoint) }
    end

    # @raise [ArgumentError] if it isn't a positive number of seconds, or nil to use the global one
    def timeout=(seconds)
      @timeout = seconds.nil? ? nil : Configuration.checked_seconds(:timeout, seconds)
    end

    # @raise [ArgumentError] if it isn't a positive number of seconds, or nil to use the global one
    def connect_timeout=(seconds)
      @connect_timeout = seconds.nil? ? nil : Configuration.checked_seconds(:connect_timeout, seconds)
    end

    # The token sent to the endpoints that need one. Falls back to the global one, set
    # with `SteamApiClient::Client.configure`, when the client was given none.
    # @return [String, nil]
    def api_token
      @api_token || config.api_token
    end

    # @return [String] where the Steam Web API's paths start
    def base_url
      @base_url || config.base_url
    end

    # @return [String] where the Storefront API's paths start
    def store_url
      @store_url || config.store_url
    end

    # @return [Numeric] how long to wait for Steam's answer, in seconds (see {Configuration#timeout})
    def timeout
      @timeout || config.timeout
    end

    # @return [Numeric] how long to wait to connect, in seconds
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
    # `config.connection` block, then the block given to Client.new.
    # Built on the first request, with the settings of that moment, and again on
    # the first one after #close. Whether its sockets are reused depends on the
    # adapter: :net_http opens a new one for each request.
    # Threads sharing the client share it too: the blocks run once.
    # @return [Faraday::Connection]
    # @raise [ArgumentError] on invalid retries or max_retry_wait
    def connection
      @connection || @connection_lock.synchronize { @connection ||= build_connection }
    end

    # The connection a request is sent through, with its middleware stack built. Faraday
    # builds the stack on the first request without a lock, so threads sending theirs
    # together would each create the middleware and the adapter.
    # @api private
    # @return [Faraday::Connection]
    def request_connection
      connection.tap { |connection| @connection_lock.synchronize { connection.app } }
    end

    # Closes the connection's idle sockets (the pool of a persistent adapter) and
    # forgets it: the next request builds a new one, so the client stays usable.
    # Does nothing when there is no connection or its adapter has nothing to close.
    #
    # Call it when no other thread is using the client. With net_http_persistent, a
    # request already being answered finishes and then closes its socket, but one
    # about to take a socket (e.g. waiting for a retry) raises
    # `ConnectionPool::PoolShuttingDownError`.
    # @return [nil]
    def close
      # Forgotten first: a closed pool can't be used again
      connection = @connection_lock.synchronize { @connection.tap { @connection = nil } }
      # Faraday passes #close down its middleware to the adapter, and either can lack it
      app = connection&.app
      app.close if app.respond_to?(:close)
      nil
    end

    # The global settings this client falls back to
    # @return [SteamApiClient::Configuration]
    def config
      self.class.config
    end

    # Keeps the token out of logs, consoles and error trackers
    # @return [String]
    def inspect
      Configuration.inspect_settings(self)
    end

    # @return [String] where the Steam Web API's paths start
    def base_endpoint
      base_url
    end

    # @return [String] where the Storefront API's paths start
    def storefront_endpoint
      store_url
    end

    private

    def validate_timeouts
      Configuration.checked_seconds(:timeout, timeout)
      Configuration.checked_seconds(:connect_timeout, connect_timeout)
    end

    def build_connection
      ::Faraday.new do |faraday|
        faraday.adapter(adapter)
        faraday.headers.update(DEFAULT_HEADERS)
        # The default encoder rewrites ids[0]=1 as ids[]=1, which Steam ignores
        faraday.options.params_encoder = ::Faraday::FlatParamsEncoder
        options = retry_options
        faraday.request(:retry, options) if options
        [config.connection, @connection_block].compact.each { |block| block.call(faraday) }
      end
    end

    # faraday-retry's options: retries of RETRY_STATUSES only (not timeouts),
    # waiting Retry-After or 1s, 2s, 4s..., at most max_retry_wait. A longer
    # Retry-After isn't waited: the error is raised at once.
    # @return [Hash, nil] nil when the client doesn't retry
    def retry_options
      count = retries
      max_wait = max_retry_wait
      unless count.is_a?(Integer) && count >= 0
        raise ArgumentError, "retries must be an Integer of 0 or more, got #{count.inspect}"
      end
      unless max_wait.is_a?(Numeric) && max_wait >= 0
        raise ArgumentError, "max_retry_wait must be a number of seconds of 0 or more, got #{max_wait.inspect}"
      end
      return if count.zero?

      {
        max: count, interval: 1, backoff_factor: 2, max_interval: max_wait,
        retry_statuses: RETRY_STATUSES, exceptions: [::Faraday::RetriableResponse]
      }
    end
  end
end
