require "test_helper"

# Real GetPlayerBans and GetBadges responses, anonymized and trimmed (see test/fixtures/steam/README.md)
class PlayerBansBadgesFixtureTest < SteamApiClient::Test
  def bans = parse_steam_fixture("player_bans", :player_bans)

  def badges = parse_steam_fixture("player_badges", :player_badges)

  def test_get_player_bans_parses_each_players_ban_status
    assert_all_kind_of SteamApiClient::PlayerBan, bans
    assert_equal SteamApiClient::PlayerBan.new(
      steam_id: 76561197960435530, community_banned: false, vac_banned: false, number_of_vac_bans: 0,
      days_since_last_ban: 0, number_of_game_bans: 0, economy_ban: "none"
    ), bans.first
  end

  def test_get_player_bans_parses_vac_game_and_community_bans
    result = bans

    assert_attributes result[1], steam_id: 76561198000000001, vac_banned: true, number_of_vac_bans: 1, days_since_last_ban: 2032
    assert_attributes result[2], community_banned: true, vac_banned: false, number_of_game_bans: 1, days_since_last_ban: 2695
  end

  def test_get_badges_parses_the_level_progress
    result = badges

    assert_kind_of SteamApiClient::PlayerBadges, result
    assert_attributes result, player_level: 157, player_xp: 131270, player_xp_needed_current_level: 131200, player_xp_needed_to_level_up: 1530
  end

  def test_get_badges_parses_community_and_game_badges
    community, game = badges.badges

    assert_equal SteamApiClient::PlayerBadges::Badge.new(
      badge_id: 13, level: 1280, completion_time: 1787785402, xp: 1530, scarcity: 251922,
      app_id: nil, community_item_id: nil, border_color: nil
    ), community
    assert_attributes game, badge_id: 1, app_id: 440, community_item_id: 1000000000000000001, border_color: 0
  end

  def test_get_badges_returns_nil_for_a_private_profile
    assert_nil parse_steam_fixture("player_badges_private", :player_badges)
  end
end
