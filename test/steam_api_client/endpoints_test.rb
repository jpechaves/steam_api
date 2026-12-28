require "test_helper"

# Calls every endpoint through the client against a WebMock stub registered
# for the exact URL Steam documents. Real connections are blocked in
# test_helper, so a wrong interface, method, version, query param or API key
# fails with WebMock::NetConnectNotAllowedError.
#
# List params are comma-joined and sent percent-encoded (%2C), which Steam
# decodes the same as a literal comma.
class SteamApiEndpointsTest < SteamApiClient::Test
  WEB_API = "https://api.steampowered.com"
  STORE_API = "https://store.steampowered.com/api"

  def client = @client ||= SteamApiClient::Client.new(api_token: "test-key")

  def stub_steam(url, body)
    stub_request(:get, url).to_return(status: 200, body: body.to_json)
  end

  # Asserts a one-item list and the attributes of that item, returning it
  def assert_single(list, **attributes)
    assert_equal 1, list.size, "expected exactly one item"
    assert_attributes list.first, **attributes
    list.first
  end

  def test_player_summaries_calls_get_player_summaries_v0002_with_comma_separated_steamids
    stub_steam("#{WEB_API}/ISteamUser/GetPlayerSummaries/v0002/?key=test-key&steamids=76561197960435530%2C76561197960265731", {
      response: {players: [{
        steamid: "76561197960435530", personaname: "Robin", profileurl: "https://steamcommunity.com/id/robinwalker/",
        avatar: "a.jpg", avatarmedium: "a_medium.jpg", avatarfull: "a_full.jpg",
        personastate: 0, communityvisibilitystate: 3, profilestate: 1
      }]}
    })

    result = client.player_summaries.retrieve(steamids: [76561197960435530, 76561197960265731])

    assert_single result, steam_id: 76561197960435530, persona_name: "Robin"
  end

  def test_player_bans_calls_get_player_bans_v1_with_comma_separated_steamids
    stub_steam("#{WEB_API}/ISteamUser/GetPlayerBans/v1/?key=test-key&steamids=76561197960435530%2C76561197960265731", {
      players: [{SteamId: "76561197960435530", CommunityBanned: false, VACBanned: true, NumberOfVACBans: 1,
                 DaysSinceLastBan: 10, NumberOfGameBans: 0, EconomyBan: "none"}]
    })

    result = client.player_bans.retrieve(steamids: [76561197960435530, 76561197960265731])

    assert_single result, steam_id: 76561197960435530, vac_banned: true, days_since_last_ban: 10
  end

  # Null entries in Steam's list are left out as a precaution
  def test_player_bans_leaves_out_a_deleted_player_steam_sends_as_null
    stub_steam("#{WEB_API}/ISteamUser/GetPlayerBans/v1/?key=test-key&steamids=76561197960435530%2C76561198000000001", {
      players: [{SteamId: "76561197960435530", CommunityBanned: false, VACBanned: false, NumberOfVACBans: 0,
                 DaysSinceLastBan: 0, NumberOfGameBans: 0, EconomyBan: "none"}, nil]
    })

    result = client.player_bans.retrieve(steamids: [76561197960435530, 76561198000000001])

    assert_single result, steam_id: 76561197960435530
  end

  # Steam silently ignores IDs after the 100th (#132)
  %i[player_summaries player_bans].each do |name|
    define_method(:"test_#{name}_takes_100_steamids_and_raises_on_101_without_calling_steam") do
      ids = Array.new(101) { |index| 76561197960265729 + index }
      stub = stub_request(:get, /steampowered/).to_return(status: 200, body: "{}")

      client.public_send(name).retrieve(steamids: ids.first(100))
      assert_requested stub, times: 1

      error = assert_raises(ArgumentError) { client.public_send(name).retrieve(steamids: ids) }
      assert_equal "steamids must have at most 100 items, got 101", error.message
      assert_requested stub, times: 1
    end
  end

  # An empty list would send ?steamids= to Steam
  %i[player_summaries player_bans].each do |name|
    define_method(:"test_#{name}_rejects_empty_steamids_without_calling_steam") do
      stub = stub_request(:get, /steampowered/).to_return(status: 200, body: "{}")

      error = assert_raises(ArgumentError) { client.public_send(name).retrieve(steamids: []) }
      assert_equal "steamids must have at least 1 item, got 0", error.message
      assert_not_requested stub
    end
  end

  def test_player_badges_calls_get_badges_v1
    stub_steam("#{WEB_API}/IPlayerService/GetBadges/v1/?key=test-key&steamid=76561197960435530", {
      response: {badges: [{badgeid: 13, level: 5, completion_time: 1700000000, xp: 100, scarcity: 1000}],
                 player_xp: 100, player_level: 1, player_xp_needed_to_level_up: 100, player_xp_needed_current_level: 0}
    })

    result = client.player_badges.retrieve(steamid: 76561197960435530)

    assert_equal 1, result.player_level
    assert_single result.badges, badge_id: 13, app_id: nil
  end

  def test_player_steamid_calls_resolve_vanity_url_v0001
    stub_steam("#{WEB_API}/ISteamUser/ResolveVanityURL/v0001/?key=test-key&vanityurl=gabelogannewell",
      {response: {steamid: "76561197960287930", success: 1}})

    assert_equal 76561197960287930, client.player_steamid.retrieve(vanityurl: "gabelogannewell")
  end

  def test_player_steamid_resolves_groups_with_url_type
    stub_steam("#{WEB_API}/ISteamUser/ResolveVanityURL/v0001/?key=test-key&vanityurl=valve&url_type=2",
      {response: {steamid: "103582791429521412", success: 1}})

    assert_equal 103582791429521412, client.player_steamid.retrieve(vanityurl: "valve", url_type: 2)
    error = assert_raises(ArgumentError) { client.player_steamid.retrieve(vanityurl: "valve", url_type: 4) }
    assert_equal "url_type must be one of 1, 2, 3, got 4", error.message
  end

  def test_player_friends_calls_get_friend_list_v0001_with_the_relationship
    stub_steam("#{WEB_API}/ISteamUser/GetFriendList/v0001/?key=test-key&steamid=76561197960435530&relationship=all",
      {friendslist: {friends: [{steamid: "76561197960265731", relationship: "friend", friend_since: 0}]}})

    assert_equal [SteamApiClient::Friend.new(steam_id: 76561197960265731, relationship: "friend", friend_since: 0)],
      client.player_friends.retrieve(steamid: 76561197960435530)
  end

  def test_player_level_calls_get_steam_level_v0001
    stub_steam("#{WEB_API}/IPlayerService/GetSteamLevel/v0001/?key=test-key&steamid=76561197960435530",
      {response: {player_level: 42}})

    assert_equal 42, client.player_level.retrieve(steamid: 76561197960435530)
  end

  def test_player_owned_games_calls_get_owned_games_v0001_with_the_include_flags
    stub_steam("#{WEB_API}/IPlayerService/GetOwnedGames/v0001/?key=test-key&steamid=76561197960435530&include_appinfo=true&include_played_free_games=false", {
      response: {game_count: 1, games: [{
        appid: 440, name: "Team Fortress 2", playtime_forever: 120, img_icon_url: "icon",
        playtime_windows_forever: 120, playtime_mac_forever: 0, playtime_linux_forever: 0, rtime_last_played: 1700000000
      }]}
    })

    result = client.player_owned_games.retrieve(steamid: 76561197960435530, include_appinfo: true)

    assert_equal 1, result.game_count
    assert_single result.games, app_id: 440, name: "Team Fortress 2", rtime_last_played: 1700000000
  end

  def test_player_owned_games_sends_appids_filter_as_an_indexed_list
    stub_steam("#{WEB_API}/IPlayerService/GetOwnedGames/v0001/?key=test-key&steamid=76561197960435530&include_appinfo=false&include_played_free_games=false&appids_filter%5B0%5D=440&appids_filter%5B1%5D=570", {
      response: {game_count: 1, games: [{appid: 440, playtime_forever: 120}]}
    })

    result = client.player_owned_games.retrieve(steamid: 76561197960435530, appids_filter: [440, 570])

    assert_single result.games, app_id: 440, playtime_forever: 120
  end

  def test_player_recent_games_calls_get_recently_played_games_v0001_with_count
    stub_steam("#{WEB_API}/IPlayerService/GetRecentlyPlayedGames/v0001/?key=test-key&steamid=76561197960435530&count=5", {
      response: {total_count: 1, games: [{appid: 570, name: "Dota 2", playtime_2weeks: 60, playtime_forever: 600, img_icon_url: "icon"}]}
    })

    assert_attributes client.player_recent_games.retrieve(steamid: 76561197960435530).games.first, app_id: 570, playtime_2weeks: 60
  end

  def test_player_achievements_calls_get_player_achievements_v0001
    stub_steam("#{WEB_API}/ISteamUserStats/GetPlayerAchievements/v0001/?key=test-key&appid=440&steamid=76561197960435530", {
      playerstats: {steamID: "76561197960435530", gameName: "Team Fortress 2", success: true,
                    achievements: [{apiname: "TF_PLAY_GAME_EVERYCLASS", achieved: 1, unlocktime: 1700000000}]}
    })

    result = client.player_achievements.retrieve(appid: 440, steamid: 76561197960435530)

    assert_equal "Team Fortress 2", result.game_name
    assert_single result.achievements, api_name: "TF_PLAY_GAME_EVERYCLASS", achieved: true, name: nil, description: nil
  end

  def test_player_achievements_returns_names_and_descriptions_in_the_locale
    stub_steam("#{WEB_API}/ISteamUserStats/GetPlayerAchievements/v0001/?key=test-key&appid=440&steamid=76561197960435530&l=english", {
      playerstats: {achievements: [{apiname: "TF_PLAY_GAME_EVERYCLASS", achieved: 1, unlocktime: 0, name: "Head of the Class", description: "Play a complete round with every class."}]}
    })

    result = client.player_achievements.retrieve(appid: 440, steamid: 76561197960435530, locale: "english")

    assert_single result.achievements, name: "Head of the Class", description: "Play a complete round with every class."
  end

  def test_player_game_stats_calls_get_user_stats_for_game_v0002
    stub_steam("#{WEB_API}/ISteamUserStats/GetUserStatsForGame/v0002/?key=test-key&appid=440&steamid=76561197960435530", {
      playerstats: {steamID: "76561197960435530", gameName: "Team Fortress 2", achievements: [{name: "TF_PLAY_GAME_EVERYCLASS", achieved: 1}]}
    })

    assert_attributes client.player_game_stats.retrieve(appid: 440, steamid: 76561197960435530),
      game_name: "Team Fortress 2", steam_id: 76561197960435530
  end

  def test_player_wishlist_calls_get_wishlist_v1_without_the_api_key
    stub_steam("#{WEB_API}/IWishlistService/GetWishlist/v1/?steamid=76561197960435530",
      {response: {items: [{appid: 440, priority: 1, date_added: 1700000000}]}})

    assert_equal [SteamApiClient::WishlistItem.new(app_id: 440, priority: 1, date_added: 1700000000)],
      client.player_wishlist.retrieve(steamid: 76561197960435530)
  end

  def test_player_wishlist_count_calls_get_wishlist_item_count_v1_without_the_api_key
    stub_steam("#{WEB_API}/IWishlistService/GetWishlistItemCount/v1/?steamid=76561197960435530", {response: {count: 19}})

    assert_equal 19, client.player_wishlist_count.retrieve(steamid: 76561197960435530)
  end

  def test_player_followed_games_calls_get_games_followed_v1_without_the_api_key
    stub_steam("#{WEB_API}/IStoreService/GetGamesFollowed/v1/?steamid=76561197960435530", {response: {appids: [400, 440]}})

    assert_equal [400, 440], client.player_followed_games.retrieve(steamid: 76561197960435530)
  end

  def test_app_news_calls_get_news_for_app_v0002_without_the_api_key
    stub_steam("#{WEB_API}/ISteamNews/GetNewsForApp/v0002/?appid=440&count=2&maxlength=300", {
      appnews: {appid: 440, count: 1, newsitems: [{
        gid: "1", title: "Update", url: "https://example.com", is_external_url: false, author: "Valve",
        contents: "Notes", feedlabel: "Community", date: 1700000000, feedname: "steam_community", feed_type: 1, appid: 440
      }]}
    })

    assert_single client.app_news.retrieve(appid: 440, count: 2), title: "Update", feed_label: "Community", app_id: 440
  end

  def test_app_news_defaults_count_and_filters_by_date_and_feed
    default = stub_steam("#{WEB_API}/ISteamNews/GetNewsForApp/v0002/?appid=440&count=20&maxlength=300", {appnews: {newsitems: []}})
    filtered = stub_steam("#{WEB_API}/ISteamNews/GetNewsForApp/v0002/?appid=440&count=20&maxlength=300&enddate=1700000000&feeds=tf2_blog,steam_updates",
      {appnews: {newsitems: []}})

    assert_empty client.app_news.retrieve(appid: 440)
    assert_empty client.app_news.retrieve(appid: 440, enddate: 1700000000, feeds: %w[tf2_blog steam_updates])
    assert_requested default
    assert_requested filtered
  end

  def test_app_list_filters_by_description_language
    stub = stub_steam("#{WEB_API}/IStoreService/GetAppList/v1/?key=test-key&include_games=true&include_dlc=false&include_software=false" \
      "&include_videos=false&include_hardware=false&if_modified_since=0&last_appid=0&max_results=10000&have_description_language=portuguese", {response: {}})

    assert_nil client.app_list.retrieve(have_description_language: "portuguese")
    assert_requested stub
  end

  def test_app_list_calls_get_app_list_v1_with_the_filters_and_paging
    stub_steam("#{WEB_API}/IStoreService/GetAppList/v1/?key=test-key&include_games=true&include_dlc=false&include_software=false" \
      "&include_videos=false&include_hardware=false&if_modified_since=0&last_appid=0&max_results=10000", {
        response: {apps: [{appid: 10, name: "Counter-Strike", last_modified: 1745368572, price_change_number: 1}], have_more_results: true, last_appid: 10}
      })

    result = client.app_list.retrieve

    assert_attributes result, have_more_results: true, last_app_id: 10
    assert_single result.apps, app_id: 10
  end

  def test_app_list_asks_for_the_next_page_from_last_appid
    stub_steam("#{WEB_API}/IStoreService/GetAppList/v1/?key=test-key&include_games=true&include_dlc=true&include_software=false" \
      "&include_videos=false&include_hardware=false&if_modified_since=0&last_appid=10&max_results=2", {response: {apps: [{appid: 20, name: "TFC"}]}})

    result = client.app_list.retrieve(include_dlc: true, last_appid: 10, max_results: 2)

    assert_equal false, result.have_more_results
    assert_single result.apps, app_id: 20, last_modified: nil
  end

  def test_app_global_achievements_calls_get_global_achievement_percentages_for_app_v0002_without_the_api_key
    stub_steam("#{WEB_API}/ISteamUserStats/GetGlobalAchievementPercentagesForApp/v0002/?gameid=440",
      {achievementpercentages: {achievements: [{name: "TF_SCOUT_LONG_DISTANCE_RUNNER", percent: "49.6"}]}})

    assert_equal [SteamApiClient::GlobalAchievement.new(name: "TF_SCOUT_LONG_DISTANCE_RUNNER", percent: 49.6)],
      client.app_global_achievements.retrieve(appid: 440)
  end

  def test_app_schema_calls_get_schema_for_game_v0002_with_the_language
    stub_steam("#{WEB_API}/ISteamUserStats/GetSchemaForGame/v0002/?key=test-key&appid=620&l=english", {
      game: {gameName: "Portal 2", gameVersion: "1", availableGameStats: {
        achievements: [{name: "ACH.WAKE_UP", defaultvalue: 0, displayName: "You Monster", hidden: 0, description: "Reunite with GLaDOS"}]
      }}
    })

    result = client.app_schema.retrieve(appid: 620)

    assert_attributes result, game_name: "Portal 2", stats: []
    assert_single result.achievements, name: "ACH.WAKE_UP", display_name: "You Monster", hidden: false
  end

  def test_game_current_players_calls_get_number_of_current_players_v0001_without_the_api_key
    stub_steam("#{WEB_API}/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/?appid=440", {response: {player_count: 83494, result: 1}})

    assert_equal 83494, client.game_current_players.retrieve(appid: 440)
  end

  def test_app_details_calls_the_storefront_appdetails_endpoint_without_the_api_key
    stub_steam("#{STORE_API}/appdetails/?cc=BR&l=pt&appids=570&filters=basic%2Cprice_overview",
      {"570": {success: true, data: {type: "game", name: "Dota 2", is_free: true}}})

    result = client.app_details.retrieve(appid: 570, filters: ["basic", "price_overview"], country_code: "BR", locale: "pt")

    assert_kind_of SteamApiClient::AppDetails, result
    assert_attributes result, app_id: 570, name: "Dota 2", is_free: true
  end

  def test_package_details_calls_the_storefront_packagedetails_endpoint_without_the_api_key
    stub_steam("#{STORE_API}/packagedetails/?packageids=469&cc=BR&l=pt",
      {"469": {success: true, data: {name: "The Orange Box", apps: [{id: 440, name: "Team Fortress 2"}]}}})

    result = client.package_details.retrieve(packageid: 469, country_code: "BR", locale: "pt")

    assert_kind_of SteamApiClient::PackageDetails, result
    assert_attributes result, package_id: 469, name: "The Orange Box"
  end

  def test_app_dlc_calls_the_storefront_dlcforapp_endpoint_without_the_api_key
    stub_steam("#{STORE_API}/dlcforapp/?appid=440&cc=US&l=en",
      {status: 1, appid: "440", name: "Team Fortress 2", dlc: [{id: 629330, name: "Fight Songs"}]})

    result = client.app_dlc.retrieve(appid: 440)

    assert_equal 440, result.app_id
    assert_single result.dlc, id: 629330, name: "Fight Songs"
  end

  def test_store_search_calls_the_storefront_storesearch_endpoint_with_the_term_encoded
    stub_steam("#{STORE_API}/storesearch/?term=half%20life&cc=US&l=en",
      {total: 1, items: [{type: "app", name: "Half-Life", id: 70, metascore: "96"}]})

    assert_single client.store_search.retrieve(term: "half life"), id: 70, name: "Half-Life", metascore: 96
  end

  def test_featured_calls_the_storefront_featured_endpoint_without_the_api_key
    stub_steam("#{STORE_API}/featured/?cc=BR&l=portuguese",
      {featured_win: [{id: 440, name: "Team Fortress 2", final_price: 0}], status: 1})

    result = client.featured.retrieve(country_code: "BR", locale: "portuguese")

    assert_equal [], result.featured_mac
    assert_single result.featured_win, id: 440, final_price: 0
  end

  def test_featured_categories_calls_the_storefront_featuredcategories_endpoint_without_the_api_key
    stub_steam("#{STORE_API}/featuredcategories/?cc=US&l=en",
      {specials: {id: "cat_specials", name: "Specials", items: [{id: 440}]}, status: 1})

    result = client.featured_categories.retrieve

    assert_nil result.top_sellers
    assert_single result.specials.items, id: 440
  end

  def test_retrieve_raw_returns_steams_json_untouched
    stub_steam("#{WEB_API}/IPlayerService/GetSteamLevel/v0001/?key=test-key&steamid=76561197960435530",
      {response: {player_level: 42, new_field: "x"}})

    assert_equal({response: {player_level: 42, new_field: "x"}}, client.player_level.retrieve_raw(steamid: 76561197960435530))
  end

  def test_retrieve_raw_raises_response_parse_error_when_the_body_is_not_a_json_object
    stub_request(:get, "#{WEB_API}/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/?appid=440").to_return(status: 200, body: "[]")

    assert_raises(SteamApiClient::Errors::ResponseParseError) { client.game_current_players.retrieve_raw(appid: 440) }
  end

  def test_returns_empty_for_lists_steam_leaves_out
    stub_steam("#{WEB_API}/ISteamUser/GetFriendList/v0001/?key=test-key&steamid=1&relationship=all", {friendslist: {}})

    assert_equal [], client.player_friends.retrieve(steamid: 1)
  end

  def test_app_details_omits_filters_when_unset
    stub_steam("#{STORE_API}/appdetails/?appids=570&cc=US&l=en", {"570" => {success: true, data: {type: "game", name: "Dota 2", is_free: true}}})

    result = client.app_details.retrieve(appid: 570)

    assert_attributes result, app_id: 570, name: "Dota 2"
  end

  def test_app_list_requires_max_results_between_1_and_50000_without_calling_steam
    stub = stub_request(:get, /steampowered/).to_return(status: 200, body: "{}")

    [0, -1, 50_001].each do |bad|
      error = assert_raises(ArgumentError) { client.app_list.retrieve(max_results: bad) }
      assert_equal "max_results must be between 1 and 50000, got #{bad}", error.message
    end
    assert_not_requested stub
  end

  def test_returns_nil_for_an_unavailable_app
    stub_steam("#{STORE_API}/appdetails/?appids=1&cc=US&l=en", {"1": {success: false}})

    assert_nil client.app_details.retrieve(appid: 1)
  end

  def test_returns_nil_when_the_profile_is_not_visible
    stub_steam("#{WEB_API}/IPlayerService/GetSteamLevel/v0001/?key=test-key&steamid=1", {response: {}})

    assert_nil client.player_level.retrieve(steamid: 1)
  end

  def test_raises_http_too_many_requests_with_the_retry_after_delay
    stub_request(:get, "#{WEB_API}/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/?appid=440")
      .to_return(status: 429, body: "Too Many Requests", headers: {"Retry-After" => "30"})

    error = assert_raises(SteamApiClient::Errors::HttpTooManyRequests) { client.game_current_players.retrieve(appid: 440) }
    assert_equal 30, error.retry_after
  end

  CURRENT_PLAYERS_URL = "#{WEB_API}/ISteamUserStats/GetNumberOfCurrentPlayers/v0001/?appid=440"

  def test_raises_http_timeout_when_steam_does_not_answer_in_time
    stub_request(:get, CURRENT_PLAYERS_URL).to_raise(Net::ReadTimeout)

    error = assert_raises(SteamApiClient::Errors::HttpTimeout) { client.game_current_players.retrieve(appid: 440) }
    assert_match(/timed out/, error.message)
    assert_kind_of Faraday::TimeoutError, error.cause
  end

  def test_raises_http_timeout_when_the_connection_cannot_be_opened_in_time
    stub_request(:get, CURRENT_PLAYERS_URL).to_timeout

    assert_raises(SteamApiClient::Errors::HttpTimeout) { client.game_current_players.retrieve(appid: 440) }
  end

  def test_raises_connection_error_when_steam_cannot_be_reached
    stub_request(:get, CURRENT_PLAYERS_URL).to_raise(Errno::ECONNREFUSED)

    error = assert_raises(SteamApiClient::Errors::ConnectionError) { client.game_current_players.retrieve(appid: 440) }
    assert_match(/Could not connect to Steam/, error.message)
    assert_kind_of Faraday::ConnectionFailed, error.cause
  end

  def test_raises_connection_error_on_tls_errors
    stub_request(:get, CURRENT_PLAYERS_URL).to_raise(OpenSSL::SSL::SSLError)

    assert_raises(SteamApiClient::Errors::ConnectionError) { client.game_current_players.retrieve(appid: 440) }
  end

  def test_raises_response_parse_error_when_a_value_cannot_be_coerced_to_its_declared_type
    stub_steam("#{WEB_API}/IPlayerService/GetSteamLevel/v0001/?key=test-key&steamid=76561197960435530",
      {response: {player_level: "not a number"}})

    assert_raises(SteamApiClient::Errors::ResponseParseError) { client.player_level.retrieve(steamid: 76561197960435530) }
  end

  def test_requires_keyword_arguments_so_ids_cannot_be_swapped_by_position
    assert_raises(ArgumentError) { client.player_achievements.retrieve(440, 76561197960435530) }
    error = assert_raises(ArgumentError) { client.player_achievements.retrieve(appid: 440) }
    assert_match(/missing keyword: :steamid/, error.message)
  end

  [nil, ""].each do |token|
    label = token.nil? ? "nil" : "empty"

    define_method(:"test_#{label}_token_raises_missing_api_token_for_endpoints_that_need_one_before_any_request") do
      client = SteamApiClient::Client.new(api_token: token)

      error = assert_raises(SteamApiClient::Errors::MissingApiToken) { client.player_level.retrieve(steamid: 76561197960435530) }
      assert_match(/Client\.configure/, error.message)
    end

    define_method(:"test_#{label}_token_still_calls_endpoints_that_do_not_need_one") do
      client = SteamApiClient::Client.new(api_token: token)
      stub_steam(CURRENT_PLAYERS_URL, {response: {player_count: 1, result: 1}})

      assert_equal 1, client.game_current_players.retrieve(appid: 440)
    end
  end
end
