require "test_helper"

# Real GetSchemaForGame responses, trimmed (see test/fixtures/steam/README.md)
class AppSchemaFixtureTest < SteamApiClient::Test
  def test_parses_the_achievements_and_stats
    schema = parse_steam_fixture("app_schema", :app_schema)
    achievement = schema.achievements.first

    assert_kind_of SteamApiClient::AppSchema, schema
    assert_attributes schema, game_name: "Portal 2", game_version: "1108170007"
    assert_kind_of SteamApiClient::AppSchema::Achievement, achievement
    assert_attributes achievement,
      name: "ACH.SURVIVE_CONTAINER_RIDE", display_name: "Wake Up Call", description: "Survive the manual override",
      hidden: false, default_value: 0
    assert achievement.icon.end_with?(".jpg")
    assert achievement.icon_gray.end_with?(".jpg")
    assert_equal SteamApiClient::AppSchema::Stat.new(name: "PS3.SP.progress", display_name: nil, default_value: 0), schema.stats.first
  end

  def test_reads_a_hidden_achievements_missing_description_as_nil_and_missing_stats_as_empty
    schema = parse_steam_fixture("app_schema_hidden", :app_schema)

    assert_attributes schema.achievements.last, name: "TheFool", hidden: true, description: nil
    assert_equal [], schema.stats
  end

  def test_returns_nil_for_an_app_without_stats_or_achievements
    assert_nil parse_steam_fixture("app_schema_no_stats", :app_schema)
  end

  def test_raises_http_bad_request_for_an_unknown_app
    assert_raises(SteamApiClient::Errors::HttpBadRequest) { parse_steam_fixture("app_schema_unknown", :app_schema, status: 400) }
  end
end
