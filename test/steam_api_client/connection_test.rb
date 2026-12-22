require "test_helper"

class ConnectionTest < SteamApiClient::Test
  URL = "https://api.steampowered.com/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/?appid=440"

  def setup
    stub_request(:get, URL).to_return(status: 200, body: '{"response":{"player_count":5,"result":1}}')
  end

  # Records the URL of every request, like a logging or instrumentation middleware would
  def recorder
    Class.new(Faraday::Middleware) do
      def self.urls = (@urls ||= [])

      def on_request(env) = self.class.urls << env.url.to_s
    end
  end

  def test_runs_the_block_given_to_client_new_on_the_connection
    middleware = recorder
    client = SteamApiClient::Client.new { |faraday| faraday.use middleware }

    client.game_current_players.retrieve(appid: 440)

    assert_equal [URL], middleware.urls
  end

  # Faraday's default encoder turns ids[0]=1 into ids[]=1, which Steam ignores. WebMock's
  # stubs match both forms, so this checks the URL that is sent.
  def test_sends_indexed_lists_with_their_indexes
    middleware = recorder
    stub_request(:get, /GetOwnedGames/).to_return(status: 200, body: '{"response":{}}')
    client = SteamApiClient::Client.new(api_token: "test-key") { |faraday| faraday.use middleware }

    client.player_owned_games.retrieve(steamid: 1, appids_filter: [440, 570])

    assert_includes middleware.urls.first, "appids_filter%5B0%5D=440&appids_filter%5B1%5D=570"
  end

  def test_runs_the_block_set_with_config_connection_on_every_client
    middleware = recorder
    SteamApiClient::Client.configure { |config| config.connection { |faraday| faraday.use middleware } }

    SteamApiClient::Client.new.game_current_players.retrieve(appid: 440)
    SteamApiClient::Client.new.game_current_players.retrieve(appid: 440)

    assert_equal [URL, URL], middleware.urls
  end

  def test_runs_the_global_block_first_then_the_clients
    calls = []
    SteamApiClient::Client.configure { |config| config.connection { calls << :global } }

    SteamApiClient::Client.new { calls << :client }.connection

    assert_equal %i[global client], calls
  end

  def test_lets_the_block_replace_the_adapter_with_its_options
    stubs = Faraday::Adapter::Test::Stubs.new do |stub|
      stub.get("/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/") { [200, {}, '{"response":{"player_count":7,"result":1}}'] }
    end
    client = SteamApiClient::Client.new { |faraday| faraday.adapter :test, stubs }

    assert_equal 7, client.game_current_players.retrieve(appid: 440)
    assert_equal Faraday::Adapter::Test, client.connection.builder.adapter.klass
    stubs.verify_stubbed_calls
  end

  def test_still_uses_the_configured_adapter_when_the_block_does_not_set_one
    client = SteamApiClient::Client.new(adapter: :test) { |faraday| faraday.headers["X-Test"] = "1" }

    assert_equal Faraday::Adapter::Test, client.connection.builder.adapter.klass
    assert_equal "1", client.connection.headers["X-Test"]
  end

  def test_supports_the_readmes_logging_recipe_which_redacts_the_api_token
    require "logger"
    log = StringIO.new
    token_url = "https://api.steampowered.com/IPlayerService/GetSteamLevel/v0001/?key=SECRET-TOKEN-123&steamid=1"
    stub_request(:get, token_url).to_return(status: 200, body: '{"response":{"player_level":1}}')
    client = SteamApiClient::Client.new(api_token: "SECRET-TOKEN-123") do |faraday|
      faraday.response :logger, Logger.new(log), headers: false do |logger|
        logger.filter(/(key=)[^&\s]+/, '\1[REDACTED]')
      end
    end

    client.player_level.retrieve(steamid: 1)

    assert_includes log.string, "GetSteamLevel/v0001/?key=[REDACTED]&steamid=1"
    refute_includes log.string, "SECRET-TOKEN-123"
  end

  # Counts its instances. The pause gives other threads time to build theirs too.
  def slow_middleware(built)
    Class.new(Faraday::Middleware) do
      define_method(:initialize) do |app, options = {}|
        super(app, options)
        built << self
        sleep 0.01
      end
    end
  end

  def test_threads_sharing_a_client_build_one_connection_and_one_middleware_stack
    blocks, built = Queue.new, Queue.new
    middleware = slow_middleware(built)
    client = SteamApiClient::Client.new do |faraday|
      blocks << 1
      sleep 0.01
      faraday.use middleware
    end

    results = Array.new(8) { Thread.new { client.game_current_players.retrieve(appid: 440) } }.map(&:value)

    assert_equal [5] * 8, results
    assert_equal [1, 1], [blocks.size, built.size]
  end

  def test_threads_reading_the_connection_get_the_same_one
    client = SteamApiClient::Client.new { sleep 0.01 }

    assert_equal 1, Array.new(8) { Thread.new { client.connection } }.map(&:value).uniq(&:object_id).size
  end

  def test_a_block_that_raises_does_not_leave_the_client_locked
    attempts = 0
    client = SteamApiClient::Client.new { raise IOError, "broken" if (attempts += 1) == 1 }

    assert_raises(IOError) { client.connection }
    assert_equal 5, client.game_current_players.retrieve(appid: 440)
  end

  def test_middleware_can_still_be_added_to_the_connection_before_the_first_request
    middleware = recorder
    client = SteamApiClient::Client.new
    client.connection.use middleware

    client.game_current_players.retrieve(appid: 440)

    assert_equal [URL], middleware.urls
  end

  def test_has_no_connection_block_by_default
    assert_nil SteamApiClient::Client.config.connection
  end
end
