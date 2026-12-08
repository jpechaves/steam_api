require "test_helper"

# Guards the SimpleCov setup in test_helper: only the gem's lib/ is measured
class CoverageConfigTest < SteamApiClient::Test
  # A file is reported when it matches a `cover` pattern and no `skip` filter
  def measured?(path)
    source_file = SimpleCov::SourceFile.new(File.expand_path(path, SimpleCov.root), {"lines" => []})
    SimpleCov.cover_filters.any? { |filter| filter.matches?(source_file) } &&
      SimpleCov.filters.none? { |filter| filter.matches?(source_file) }
  end

  def test_measures_the_gems_code
    assert measured?("lib/steam_api_client/request.rb")
  end

  def test_ignores_tests_and_bin_tooling
    refute measured?("test/steam_api_client/request_test.rb")
    refute measured?("bin/_release.rb")
  end

  def test_ignores_version_rb_which_bundler_loads_before_simplecov_starts
    refute measured?("lib/steam_api_client/version.rb")
  end
end
