require "test_helper"

# Real IStoreService/GetAppList responses, trimmed (see test/fixtures/steam/README.md)
class AppListFixtureTest < SteamApiClient::Test
  def test_parses_a_page_and_where_the_next_one_starts
    page = parse_steam_fixture("app_list", :app_list)

    assert_kind_of SteamApiClient::AppList, page
    assert_attributes page, have_more_results: true, last_app_id: 30
    assert_equal SteamApiClient::AppList::App.new(app_id: 10, name: "Counter-Strike", last_modified: 1745368572, price_change_number: 39636801), page.apps.first
  end

  def test_has_no_next_page_on_the_last_one
    page = parse_steam_fixture("app_list_last_page", :app_list)

    assert_attributes page, have_more_results: false, last_app_id: nil
    assert_all_kind_of SteamApiClient::AppList::App, page.apps
  end

  def test_returns_nil_past_the_last_page_or_when_nothing_changed
    assert_nil parse_steam_fixture("app_list_empty", :app_list)
  end
end
