require "test_helper"

# Real responses of the endpoints that need an API key (see test/fixtures/steam/README.md)
class AuthenticatedEndpointsFixtureTest < SteamApiClient::Test
  def player = parse_steam_fixture("player_summaries", :player_summaries).first

  def game_stats = parse_steam_fixture("player_game_stats", :player_game_stats)

  def test_get_player_summaries_returns_the_players_as_player_summary
    assert_all_kind_of SteamApiClient::PlayerSummary, parse_steam_fixture("player_summaries", :player_summaries)
  end

  def test_get_player_summaries_parses_a_public_profile
    summary = player

    assert_attributes summary,
      steam_id: 76561198000000001, persona_name: "Example Player", community_visibility_state: 3,
      profile_state: 1, persona_state: 0, comment_permission: 1
    assert summary.avatar_full.end_with?("_full.jpg")
  end

  def test_get_player_summaries_exposes_the_extra_fields_steam_sends_for_public_profiles
    assert_attributes player,
      real_name: "Example Name", time_created: 1262304000, country_code: "US",
      avatar_hash: "0" * 40, primary_clan_id: 103582791400000000, persona_state_flags: 0
  end

  def test_get_player_summaries_exposes_the_game_being_played_and_the_location
    assert_attributes parse_steam_fixture("player_summaries_in_game", :player_summaries).first,
      game_id: 440, game_extra_info: "Team Fortress 2", game_server_ip: "192.0.2.10:27015",
      lobby_steam_id: 109775240000000001, state_code: "CA", city_id: 1
  end

  # Non-Steam games have 64 bit IDs, and some state codes are digits with a leading zero
  def test_get_player_summaries_keeps_non_steam_game_ids_and_numeric_state_codes
    assert_attributes parse_steam_fixture("player_summaries_in_game", :player_summaries).last,
      game_id: 12345678901234567890, game_extra_info: "A Non-Steam Game", game_server_ip: nil,
      lobby_steam_id: nil, state_code: "05", city_id: nil
  end

  def test_get_player_summaries_reads_the_game_and_location_steam_leaves_out_as_nil
    assert_attributes player,
      game_id: nil, game_extra_info: nil, game_server_ip: nil, lobby_steam_id: nil, state_code: nil, city_id: nil
  end

  def test_resolve_vanity_url_resolves_a_vanity_url_to_a_steam_id
    assert_equal 76561197960435530, parse_steam_fixture("player_steamid", :player_steamid)
  end

  def test_resolve_vanity_url_returns_nil_for_a_vanity_url_with_no_match
    assert_nil parse_steam_fixture("player_steamid_no_match", :player_steamid)
  end

  def test_get_friend_list_parses_friends_with_integer_steam_ids
    friends = parse_steam_fixture("player_friends", :player_friends)

    assert_equal [76561198000000002, 76561198000000003, 76561198000000004], friends.map(&:steam_id)
    assert_all_kind_of SteamApiClient::Friend, friends
    friends.each { |friend| assert_attributes friend, relationship: "friend", friend_since: 0 }
  end

  def test_get_steam_level_returns_the_level
    assert_equal 22, parse_steam_fixture("player_level", :player_level)
  end

  def test_get_recently_played_games_parses_recently_played_games
    recent = parse_steam_fixture("player_recent_games", :player_recent_games)

    assert_kind_of SteamApiClient::RecentGames, recent
    assert_equal 1, recent.total_count
    assert_attributes recent.games.first, app_id: 2868840, playtime_2weeks: 922, playtime_forever: 8357, name: "Slay the Spire 2"
  end

  def test_get_recently_played_games_returns_nil_for_a_private_profile
    assert_nil parse_steam_fixture("player_recent_games_private", :player_recent_games)
  end

  def test_get_player_achievements_parses_unlocked_and_locked_achievements
    stats = parse_steam_fixture("player_achievements", :player_achievements)
    achieved = stats.achievements.map { |a| [a.api_name, a.achieved] }

    assert_attributes stats, steam_id: 76561198000000001, game_name: "Team Fortress 2"
    assert_all_kind_of SteamApiClient::PlayerAchievements::Achievement, stats.achievements
    assert_includes achieved, ["TF_PLAY_GAME_EVERYCLASS", true]
    assert_includes achieved, ["TF_HEAVY_ACHIEVE_PROGRESS1", false]
  end

  def test_get_player_achievements_raises_http_forbidden_with_steams_reason_for_a_private_profile
    error = assert_raises(SteamApiClient::Errors::HttpForbidden) do
      parse_steam_fixture("player_achievements_private", :player_achievements, status: 403)
    end
    assert_match(/Profile is not public/, error.message)
  end

  def test_get_user_stats_for_game_parses_the_games_achievements
    stats = game_stats

    assert_attributes stats, steam_id: 76561198000000001, game_name: "Team Fortress 2"
    assert_equal SteamApiClient::PlayerGameStats::Achievement.new(name: "TF_PLAY_GAME_EVERYCLASS", achieved: true), stats.achievements.first
  end

  def test_get_user_stats_for_game_exposes_the_games_stats_as_name_value_pairs
    stats = game_stats

    assert_equal SteamApiClient::PlayerGameStats::Stat.new(name: "Scout.accum.iBuildingsDestroyed", value: 1), stats.stats.first
    assert_all_kind_of Integer, stats.stats.map(&:value)
  end

  def test_get_user_stats_for_game_raises_http_bad_request_for_a_private_profile
    assert_raises(SteamApiClient::Errors::HttpBadRequest) do
      parse_steam_fixture("player_game_stats_private", :player_game_stats, status: 400)
    end
  end
end
