require "test_helper"
require "faraday/net_http_persistent"

# Client#close and the default headers (#158), end to end through WebMock
class ConnectionReuseTest < SteamApiClient::Test
  Client = SteamApiClient::Client
  URL = "https://api.steampowered.com/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/?appid=440"
  BODY = '{"response":{"player_count":5,"result":1}}'
  GEM_HEADERS = {"User-Agent" => "steam_api_client/#{SteamApiClient::VERSION}", "Accept" => "application/json"}.freeze

  # A Faraday adapter that counts how many times each instance is closed
  class ClosableAdapter < Faraday::Adapter
    def self.closed = (@closed ||= [])

    def call(env)
      super
      save_response(env, 200, BODY)
      @app.call(env)
    end

    def close = self.class.closed << self
  end

  # Like an adapter that isn't a Faraday::Adapter: it has no #close
  class AdapterWithoutClose
    def initialize(_app = nil) = nil

    def call(env)
      env.update(status: 200, body: BODY, response_headers: {})
      Faraday::Response.new.finish(env)
    end
  end

  def setup
    ClosableAdapter.closed.clear
    stub_request(:get, URL).to_return(status: 200, body: BODY)
  end

  def players(client) = client.game_current_players.retrieve(appid: 440)

  def closable_client(**settings, &block)
    Client.new(**settings) do |faraday|
      faraday.adapter ClosableAdapter
      block&.call(faraday)
    end
  end

  def test_requests_carry_the_gems_user_agent_and_accept_json
    players(Client.new)

    assert_requested :get, URL, headers: GEM_HEADERS
  end

  def test_the_connection_blocks_can_override_the_headers
    Client.configure { |config| config.connection { |faraday| faraday.headers["User-Agent"] = "my-app/1.0" } }

    players(Client.new { |faraday| faraday.headers["Accept"] = "*/*" })

    assert_requested :get, URL, headers: {"User-Agent" => "my-app/1.0", "Accept" => "*/*"}
  end

  def test_the_connection_blocks_can_add_headers_and_keep_the_gems
    players(Client.new { |faraday| faraday.headers["X-Test"] = "1" })

    assert_requested :get, URL, headers: GEM_HEADERS.merge("X-Test" => "1")
  end

  def test_close_closes_the_adapter_and_the_next_call_builds_a_new_connection
    client = closable_client
    players(client)
    connection = client.connection

    assert_nil client.close
    assert_equal 1, ClosableAdapter.closed.size
    assert_equal 5, players(client)
    refute_same connection, client.connection
  end

  def test_the_rebuilt_connection_has_the_headers_and_the_connection_block_again
    client = Client.new { |faraday| faraday.headers["X-Test"] = "1" }
    players(client)
    client.close
    players(client)

    assert_requested :get, URL, headers: GEM_HEADERS.merge("X-Test" => "1"), times: 2
  end

  def test_the_rebuilt_connection_reads_the_settings_again
    client = Client.new
    client.connection
    Client.configure { |config| config.adapter = :test }
    client.close

    assert_equal Faraday::Adapter::Test, client.connection.builder.adapter.klass
  end

  def test_close_reaches_the_adapter_through_the_retry_and_user_middleware
    client = closable_client(retries: 2) { |faraday| faraday.response :raise_error }
    players(client)
    client.close

    assert_equal 1, ClosableAdapter.closed.size
  end

  def test_close_before_any_request_does_nothing
    client = closable_client

    assert_nil client.close
    assert_empty ClosableAdapter.closed
  end

  def test_closing_twice_closes_the_adapter_once
    client = closable_client
    players(client)
    2.times { client.close }

    assert_equal 1, ClosableAdapter.closed.size
  end

  def test_threads_closing_a_client_close_the_adapter_once
    client = closable_client
    players(client)
    Array.new(8) { Thread.new { client.close } }.each(&:join)

    assert_equal 1, ClosableAdapter.closed.size
  end

  def test_close_only_affects_its_own_client
    client = closable_client
    other = closable_client
    [client, other].each { |each_client| players(each_client) }
    connection = other.connection
    client.close

    assert_equal 1, ClosableAdapter.closed.size
    assert_same connection, other.connection
  end

  def test_close_works_with_the_default_adapter
    client = Client.new
    players(client)

    assert_nil client.close
    assert_equal 5, players(client)
  end

  def test_close_works_with_an_adapter_that_does_not_support_it
    client = Client.new { |faraday| faraday.adapter AdapterWithoutClose }

    assert_equal 5, players(client)
    assert_nil client.close
    assert_equal 5, players(client)
  end

  def test_close_forgets_the_connection_even_when_the_adapter_fails_to_close
    adapter = Class.new(ClosableAdapter) { def close = raise(IOError, "broken") }
    client = Client.new { |faraday| faraday.adapter adapter }
    connection = client.connection

    assert_raises(IOError) { client.close }
    refute_same connection, client.connection
  end

  def test_close_shuts_down_the_net_http_persistent_pool_and_the_next_call_gets_a_new_one
    pools = []
    client = Client.new(retries: 1) do |faraday|
      faraday.adapter(:net_http_persistent, pool_size: 2) { |http| pools |= [http] }
    end
    2.times { players(client) }

    assert_equal 1, pools.size
    spy_on(pools.first, :shutdown) do |shutdowns|
      client.close

      assert_equal 1, shutdowns.size
    end
    assert_equal 5, players(client)
    assert_equal 2, pools.size
  end
end
