# frozen_string_literal: true

require "bundler/setup"

require "simplecov"
SimpleCov.start do
  # Measure the gem only (lib/), including files no test loads
  cover "lib/**/*.rb"
  # Loaded by Bundler (through the gemspec) before SimpleCov starts, so it always reads 0%
  skip "lib/steam_api_client/version.rb"
  enable_coverage :branch
  # Only in CI: running a single test file locally would fail the gate
  minimum_coverage line: 98, branch: 95 if ENV["CI"]
end

require "steam_api_client"
require "debug"

require "minitest/autorun"
require "webmock/minitest"

# Tests must never reach the network: unstubbed requests raise WebMock::NetConnectNotAllowedError
WebMock.disable_net_connect!

Dir[File.expand_path("support/**/*.rb", __dir__)].sort.each { |file| require file }

module SteamApiClient
  class Test < Minitest::Test
    include SteamFixtures

    # Client.configure is global: start every test from the defaults
    def teardown
      SteamApiClient::Client.reset_config!
      super
    end

    # Checks the given readers of an object, reporting every mismatch at once
    def assert_attributes(object, **expected)
      actual = expected.keys.to_h { |name| [name, object.public_send(name)] }

      assert_equal expected, actual, "Unexpected attributes on #{object.class}"
    end

    def assert_all_kind_of(klass, list)
      refute_empty list
      list.each { |item| assert_kind_of klass, item }
    end

    # Records Kernel.sleep calls instead of sleeping, while the block runs
    def with_sleep_stubbed(slept)
      original = Kernel.method(:sleep)
      Kernel.define_singleton_method(:sleep) { |seconds| slept << seconds }
      yield
    ensure
      Kernel.define_singleton_method(:sleep, original)
    end

    # Records the calls of object.name while the block runs, still calling the original
    def spy_on(object, name)
      calls = []
      object.define_singleton_method(name) do |*args, **kwargs, &block|
        calls << args
        super(*args, **kwargs, &block)
      end
      yield calls
    ensure
      object.singleton_class.send(:remove_method, name)
    end
  end
end
