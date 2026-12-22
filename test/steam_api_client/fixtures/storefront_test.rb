require "test_helper"

# Real Storefront responses (packagedetails, dlcforapp, storesearch), trimmed
# (see test/fixtures/steam/README.md)
class StorefrontFixtureTest < SteamApiClient::Test
  def test_packagedetails_unwraps_a_packages_data_into_package_details
    package = parse_steam_fixture("package_details", :package_details)

    assert_kind_of SteamApiClient::PackageDetails, package
    assert_attributes package, package_id: 469, name: "The Orange Box", purchase_text: nil
    assert package.page_content.start_with?("<p>")
    assert package.header_image.start_with?("https://")
    assert package.small_logo.start_with?("https://")
    assert_includes package.apps, SteamApiClient::PackageDetails::App.new(id: 440, name: "Team Fortress 2")
    assert_equal SteamApiClient::PackageDetails::Price.new(currency: "USD", initial: 1999, final: 1999, discount_percent: 0, individual: 1998), package.price
    assert_equal SteamApiClient::AppDetails::Platforms.new(windows: true, mac: false, linux: true), package.platforms
    assert_equal SteamApiClient::PackageDetails::Controller.new(full_gamepad: false), package.controller
    assert_equal SteamApiClient::AppDetails::ReleaseDate.new(coming_soon: false, date: ""), package.release_date
  end

  def test_packagedetails_has_no_price_for_a_free_package
    assert_attributes parse_steam_fixture("package_details_free", :package_details), package_id: 197845, price: nil, header_image: nil
  end

  def test_packagedetails_returns_nil_for_an_unavailable_package
    assert_nil parse_steam_fixture("package_details_unavailable", :package_details)
  end

  [["empty", "[]"], ["null", "null"]].each do |label, data|
    define_method(:"test_packagedetails_reads_#{label}_data_as_no_fields") do
      package = parse_steam_body(%({"469": {"success": true, "data": #{data}}}), :package_details)

      assert_attributes package, package_id: 469, name: nil, price: nil
    end
  end

  def test_packagedetails_raises_a_parse_error_when_data_is_not_an_object
    assert_raises(SteamApiClient::Errors::ResponseParseError) do
      parse_steam_body(%({"469": {"success": true, "data": "x"}}), :package_details)
    end
  end

  # The same parts in every store response: one function can read any of them
  def test_every_store_response_shares_the_same_price_platforms_and_release_date
    app = parse_steam_fixture("app_details_paid", :app_details)
    package = parse_steam_fixture("package_details", :package_details)
    dlc = parse_steam_fixture("app_dlc", :app_dlc).dlc.last
    result = parse_steam_fixture("store_search", :store_search).first

    prices = [app.price_overview, package.price, dlc.price_overview, result.price]
    assert_all_kind_of SteamApiClient::Price, prices
    assert_equal [["USD", 999, 0], ["USD", 1999, 0], ["USD", 1099, 0], ["USD", 999, nil]],
      prices.map { |price| [price.currency, price.final, price.discount_percent] }
    assert_equal [nil, 1998, nil, nil], prices.map(&:individual)
    [app, package, dlc, result].each { |item| assert_instance_of SteamApiClient::Platforms, item.platforms }
    [app, package].each { |item| assert_instance_of SteamApiClient::ReleaseDate, item.release_date }
  end

  # An empty object means "nothing there", as in Endpoint#result
  def test_every_store_response_reads_an_empty_price_as_nil
    package = parse_steam_body('{"469": {"success": true, "data": {"price": {}}}}', :package_details)
    dlc = parse_steam_body('{"status": 1, "appid": 1, "name": "x", "dlc": [{"id": 2, "name": "y", "price_overview": {}}]}', :app_dlc).dlc.first
    result = parse_steam_body('{"items": [{"id": 1, "type": "app", "name": "x", "price": {}}]}', :store_search).first

    assert_equal [nil, nil, nil], [package.price, dlc.price_overview, result.price]
  end

  def test_dlcforapp_parses_the_apps_dlc
    result = parse_steam_fixture("app_dlc", :app_dlc)

    assert_kind_of SteamApiClient::AppDlc, result
    assert_equal 292030, result.app_id
    assert result.name.start_with?("The Witcher 3")
    assert_all_kind_of SteamApiClient::AppDlc::Dlc, result.dlc
    assert_attributes result.dlc.last,
      id: 1229320, controller_support: "full",
      price_overview: SteamApiClient::AppDlc::Price.new(currency: "USD", initial: 1099, final: 1099, discount_percent: 0),
      release_date: SteamApiClient::AppDlc::ReleaseDates.new(steam: 1581374766, mac: 1581374752, linux: 1581374752)
    assert result.dlc.last.header_image.start_with?("https://")
  end

  def test_dlcforapp_reads_unpriced_dlc_and_unknown_release_dates_as_nil
    dlc = parse_steam_fixture("app_dlc", :app_dlc).dlc.first

    assert_nil dlc.price_overview
    assert_attributes dlc.release_date, steam: nil, mac: nil, linux: nil
  end

  def test_dlcforapp_keeps_release_time_milliseconds_and_reads_a_missing_release_date_as_nil
    no_date, with_millis = parse_steam_fixture("app_dlc_timestamps", :app_dlc).dlc

    assert_attributes no_date, release_date: nil, controller_support: nil
    assert_attributes with_millis.release_date, steam: 1382631650.585, mac: 1382631725
  end

  def test_dlcforapp_returns_nil_for_an_unknown_app
    assert_nil parse_steam_fixture("app_dlc_unknown", :app_dlc)
  end

  def test_dlcforapp_accepts_a_numeric_string_status
    result = parse_steam_body(%({"status": "1", "appid": 292030, "name": "The Witcher 3", "dlc": []}), :app_dlc)

    assert_kind_of SteamApiClient::AppDlc, result
    assert_equal 292030, result.app_id
  end

  def test_dlcforapp_raises_a_parse_error_for_an_unknown_status_without_leaking_its_value
    error = assert_raises(SteamApiClient::Errors::ResponseParseError) do
      parse_steam_body(%({"status": "secret_bogus", "appid": 292030, "name": "The Witcher 3", "dlc": []}), :app_dlc)
    end
    assert_equal "status: expected 1 or 2, got String", error.cause.message
    refute_includes error.full_message, "secret_bogus"
  end

  def test_dlcforapp_rejects_non_decimal_string_status
    error = assert_raises(SteamApiClient::Errors::ResponseParseError) do
      parse_steam_body(%({"status": "0x1", "appid": 292030, "name": "The Witcher 3", "dlc": []}), :app_dlc)
    end
    assert_equal "status: expected 1 or 2, got String", error.cause.message
  end

  def test_dlcforapp_raises_a_parse_error_when_the_status_is_missing
    error = assert_raises(SteamApiClient::Errors::ResponseParseError) do
      parse_steam_body(%({"appid": 292030, "name": "The Witcher 3", "dlc": []}), :app_dlc)
    end
    assert_equal "status: expected 1 or 2, got NilClass", error.cause.message
  end

  def test_dlcforapp_unwrap_rejects_non_object_payloads
    error = assert_raises(SteamApiClient::Model::Error) { SteamApiClient::AppDlc.unwrap("not-a-hash") }
    assert_equal "expected an object, got String", error.message
  end

  def test_storesearch_parses_the_results
    results = parse_steam_fixture("store_search", :store_search)

    assert_all_kind_of SteamApiClient::StoreSearchResult, results
    assert_attributes results.first,
      id: 620, type: "app", name: "Portal 2", metascore: 95, streaming_video: false, controller_support: "full",
      price: SteamApiClient::StoreSearchResult::Price.new(currency: "USD", initial: 999, final: 999),
      platforms: SteamApiClient::AppDetails::Platforms.new(windows: true, mac: false, linux: true)
  end

  def test_storesearch_reads_a_free_apps_missing_price_and_steams_empty_metascore_as_nil
    results = parse_steam_fixture("store_search", :store_search)

    assert_attributes results[1], price: nil, metascore: nil
    assert_nil results[2].metascore
    assert_equal 99, results[2].price.final
  end

  def test_storesearch_returns_empty_when_nothing_matches
    assert_equal [], parse_steam_fixture("store_search_no_results", :store_search)
  end

  def test_storesearch_returns_empty_when_steam_leaves_the_items_out
    assert_equal [], SteamApiClient::Endpoints::ALL[:store_search].result({})
  end

  def test_storesearch_raises_a_parse_error_when_items_is_not_a_list
    assert_raises(SteamApiClient::Errors::ResponseParseError) do
      parse_steam_body(%({"items": "x"}), :store_search)
    end
  end

  def test_storesearch_raises_a_parse_error_when_an_item_is_not_an_object
    assert_raises(SteamApiClient::Errors::ResponseParseError) do
      parse_steam_body(%({"items": [1]}), :store_search)
    end
  end
end
