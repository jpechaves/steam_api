require "test_helper"

# Real responses of the keyless news, global achievements and current players
# endpoints for Team Fortress 2, trimmed (see test/fixtures/steam/README.md)
class AppStatsNewsFixtureTest < SteamApiClient::Test
  def test_app_news_parses_every_field_of_an_item
    items = parse_steam_fixture("app_news", :app_news)

    assert_all_kind_of SteamApiClient::NewsItem, items
    assert_attributes items.first,
      gid: "1851729137108504",
      title: "Team Fortress 2 Update Released",
      url: "https://steamstore-a.akamaihd.net/news/externalpost/steam_community_announcements/1851729137108504",
      is_external_url: true,
      author: "Example Author",
      feed_label: "Community Announcements",
      date: 1796776477,
      feed_name: "steam_community_announcements",
      feed_type: 1,
      app_id: 440,
      tags: ["patchnotes"]
    assert_match(/\AAn update to Team Fortress 2 has been released\./, items.first.contents)
  end

  def test_app_news_items_differ_by_feed
    _, blog, updates = parse_steam_fixture("app_news", :app_news)

    assert_attributes blog, feed_name: "tf2_blog", author: "", is_external_url: true, tags: nil
    assert_attributes updates, feed_name: "steam_updates", author: "Valve", is_external_url: false, tags: nil
  end

  def test_app_global_achievements_converts_the_percentages_steam_sends_as_strings
    achievements = parse_steam_fixture("app_global_achievements", :app_global_achievements)

    assert_all_kind_of SteamApiClient::GlobalAchievement, achievements
    assert_equal 3, achievements.size
    assert_equal SteamApiClient::GlobalAchievement.new(name: "TF_SCOUT_LONG_DISTANCE_RUNNER", percent: 49.4), achievements.first
  end

  def test_game_current_players_returns_the_count
    assert_equal 110571, parse_steam_fixture("game_current_players", :game_current_players)
  end
end
