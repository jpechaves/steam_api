require "test_helper"

class PlayerOwnedGamesFixtureTest < SteamApiClient::Test
  def test_parses_games_without_per_platform_playtimes_or_rtime_last_played
    result = parse_steam_fixture("player_owned_games", :player_owned_games)

    assert_kind_of SteamApiClient::OwnedGames, result
    assert_equal 375, result.game_count
    assert_all_kind_of SteamApiClient::Game, result.games
    assert_empty [440, 10, 2868840] - result.games.map(&:app_id)
  end

  def test_exposes_the_optional_fields_steam_sends
    games = parse_steam_fixture("player_owned_games", :player_owned_games).games.to_h { |game| [game.app_id, game] }

    assert_attributes games[440], name: "Team Fortress 2", has_community_visible_stats: true, has_leaderboards: true
    assert_attributes games[10], content_descriptor_ids: [2, 5], has_community_visible_stats: nil, playtime_windows_forever: nil
    assert_kind_of Integer, games[2868840].playtime_2weeks
  end

  def test_returns_nil_for_a_private_library
    assert_nil parse_steam_fixture("player_owned_games_private", :player_owned_games)
  end
end
