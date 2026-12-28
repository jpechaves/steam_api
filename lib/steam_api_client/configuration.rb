# frozen_string_literal: true

module SteamApiClient
  # Global defaults for every Client, set with `SteamApiClient::Client.configure`.
  # Values given to Client.new override them.
  class Configuration
    DEFAULT_BASE_URL = "https://api.steampowered.com"
    DEFAULT_STORE_URL = "https://store.steampowered.com/api/"
    DEFAULT_TIMEOUT = 10
    DEFAULT_CONNECT_TIMEOUT = 5
    DEFAULT_ADAPTER = :net_http
    DEFAULT_RETRIES = 0
    DEFAULT_MAX_RETRY_WAIT = 30

    # Steam Web API token, sent on the endpoints that need one
    attr_accessor :api_token
    # Where the Steam Web API's paths start, e.g. a proxy or mirror
    attr_reader :base_url
    # Where the Storefront API's paths start
    attr_reader :store_url
    # How long to wait for Steam's answer, in seconds. With :net_http this limits each read,
    # not the whole request: an answer that arrives slowly, in pieces, can take longer.
    attr_reader :timeout
    # Maximum time, in seconds, to establish the connection
    attr_reader :connect_timeout
    # Faraday adapter used for the requests, e.g. :net_http (default) or any
    # adapter gem the app installs
    attr_accessor :adapter
    # How many times to retry a request Steam answers with 429, 502, 503 or 504
    # (0, the default, never retries)
    attr_accessor :retries
    # The longest wait, in seconds, before a retry. Steam's Retry-After is
    # followed when it is shorter; a longer one raises the error at once.
    attr_accessor :max_retry_wait

    def initialize
      @api_token = nil
      @base_url = DEFAULT_BASE_URL
      @store_url = DEFAULT_STORE_URL
      @timeout = DEFAULT_TIMEOUT
      @connect_timeout = DEFAULT_CONNECT_TIMEOUT
      @adapter = DEFAULT_ADAPTER
      @retries = DEFAULT_RETRIES
      @max_retry_wait = DEFAULT_MAX_RETRY_WAIT
      @connection = nil
    end

    # Customizes the Faraday connection of every client (middleware, adapter
    # options...). It runs after the adapter is set, so it can replace it.
    # Without a block, only returns the one already set.
    # @example
    #   config.connection { |faraday| faraday.proxy = "http://localhost:8080" }
    # @yieldparam [Faraday::Connection] faraday
    # @return [Proc, nil] the block, nil when none is set
    def connection(&block)
      block ? @connection = block : @connection
    end

    # @raise [ArgumentError] if it isn't a positive number of seconds
    # @raise [ArgumentError] if it has credentials, or isn't a URL
    def base_url=(url)
      @base_url = self.class.checked_url(:base_url, url)
    end

    # @raise [ArgumentError] if it has credentials, or isn't a URL
    def store_url=(url)
      @store_url = self.class.checked_url(:store_url, url)
    end

    def timeout=(seconds)
      @timeout = self.class.checked_seconds(:timeout, seconds)
    end

    # @raise [ArgumentError] if it isn't a positive number of seconds
    def connect_timeout=(seconds)
      @connect_timeout = self.class.checked_seconds(:connect_timeout, seconds)
    end

    # Tells whether a usable API token is configured
    # @return [Boolean]
    def token?
      !api_token.to_s.empty?
    end

    # @return [Hash{Symbol => Object}] the settings, with the token redacted. The connection block is left out.
    def to_h
      {
        api_token: token? ? "[REDACTED]" : nil, base_url: base_url, store_url: store_url, timeout: timeout,
        connect_timeout: connect_timeout, adapter: adapter, retries: retries, max_retry_wait: max_retry_wait
      }
    end

    # Keeps the token out of logs, consoles and error trackers
    # @return [String]
    def inspect
      self.class.inspect_settings(self)
    end

    # @api private
    # @param [Symbol] name the setting, for the error message
    # @param [Object] value
    # @return [Numeric] the value, when it is a positive number of seconds
    # @raise [ArgumentError] if it isn't a positive number of seconds
    def self.checked_seconds(name, value)
      return value if value.is_a?(::Numeric) && value.real? && value.finite? && value.positive?

      raise ArgumentError, "#{name} must be a positive number of seconds, got #{value.inspect}"
    end

    # @api private
    # @param [Symbol] name the setting, for the error message
    # @param [String] url a URL without credentials
    # @return [String] the URL, when it is valid and has no credentials
    # @raise [ArgumentError] if it isn't a URL or has a user or password, without showing the URL
    def self.checked_url(name, url)
      parsed = begin
        URI.parse(url)
      rescue URI::InvalidURIError, TypeError
        nil
      end
      raise ArgumentError, "#{name} must be a valid URL without credentials" unless parsed && !parsed.userinfo

      url
    end

    # The settings of a Configuration or a Client, with the token redacted
    # @param [SteamApiClient::Configuration, SteamApiClient::Client] object
    # @return [String]
    def self.inspect_settings(object)
      token = object.api_token.to_s.empty? ? "nil" : "[REDACTED]"
      settings = "base_url=#{object.base_url.inspect} store_url=#{object.store_url.inspect} " \
        "timeout=#{object.timeout} connect_timeout=#{object.connect_timeout} adapter=#{object.adapter.inspect} " \
        "retries=#{object.retries} max_retry_wait=#{object.max_retry_wait}"
      "#<#{object.class.name} api_token=#{token} #{settings}>"
    end
  end
end
