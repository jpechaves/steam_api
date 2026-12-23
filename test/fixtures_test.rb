require "test_helper"

# Guards test/fixtures/steam/: valid JSON, all of it used, every endpoint
# covered, and none of the private data its README promises to leave out
class FixturesTest < SteamApiClient::Test
  FIXTURES = Dir[File.join(SteamFixtures::DIR, "*.json")].to_h { |path| [File.basename(path, ".json"), File.read(path)] }
  TESTS = Dir[File.join(__dir__, "**/*_test.rb")].map { |path| File.read(path) }.join("\n")

  # Steam's documented example profile, and the fake IDs (players', then groups')
  ALLOWED_IDS = /\A(?:76561197960435530|7656119800000000\d|10358279140000000\d)\z/

  def test_every_fixture_is_valid_json
    refute_empty FIXTURES
    FIXTURES.each do |name, text|
      JSON.parse(text)
    rescue JSON::ParserError => e
      flunk "#{name}.json isn't valid JSON: #{e.message}"
    end
  end

  def test_every_fixture_is_used_by_a_test
    assert_empty FIXTURES.keys - TESTS.scan(/steam_fixture\("(\w+)"/).flatten
  end

  def test_every_endpoint_has_a_fixture
    covered = TESTS.scan(/parse_steam_fixture\("\w+", :(\w+)/).flatten.map(&:to_sym)

    assert_empty SteamApiClient::Endpoints::ALL.keys - covered
  end

  def test_no_fixture_contains_an_api_key
    # A key is 32 hex digits
    assert_none_match(/[?&]key=|(?<!\h)\h{32}(?!\h)/i)
  end

  def test_every_steam_id_is_a_fake_one
    assert_none_match(/(?<!\d)(?:7656119\d{10}|103582791\d{9})(?!\d)/) { |id| id.match?(ALLOWED_IDS) }
  end

  def test_every_player_avatar_is_a_placeholder
    assert_none_match(%r{avatars[^"]*?/\h{40}|"avatarhash":"\h{40}}) { |avatar| avatar.end_with?("0" * 40) }
  end

  private

  # Searches the parsed JSON written back compactly, so escapes (& as \u0026)
  # and spacing can't hide a match. The block tells which matches are fine.
  def assert_none_match(pattern, &allowed)
    found = FIXTURES.transform_values do |text|
      matches = JSON.generate(JSON.parse(text)).scan(pattern)
      allowed ? matches.reject(&allowed) : matches
    end

    # Only the names: the failure message mustn't print a key in CI's public log
    assert_empty found.reject { |_, matches| matches.empty? }.keys, "Private data in these fixtures"
  end
end
