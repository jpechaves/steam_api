require "test_helper"

# A real Storefront response (Team Fortress 2), trimmed (see test/fixtures/steam/README.md)
class AppDetailsFixtureTest < SteamApiClient::Test
  def setup
    @app = parse_steam_fixture("app_details", :app_details)
  end

  def test_unwraps_the_apps_data_into_app_details
    assert_kind_of SteamApiClient::AppDetails, @app
    assert_attributes @app,
      app_id: 440, type: "game", name: "Team Fortress 2", is_free: true, required_age: 0,
      developers: ["Valve"], publishers: ["Valve"], website: "http://www.teamfortress.com/"
  end

  def test_builds_the_nested_parts
    assert_equal SteamApiClient::AppDetails::Platforms.new(windows: true, mac: false, linux: true), @app.platforms
    assert_kind_of SteamApiClient::AppDetails::Requirements, @app.pc_requirements
    assert @app.pc_requirements.minimum.start_with?("<strong>")
    assert_equal 92, @app.metacritic.score
    assert @app.metacritic.url.start_with?("https://www.metacritic.com/")
    assert_attributes @app.release_date, coming_soon: false, date: "Oct 10, 2007"
    assert_kind_of SteamApiClient::AppDetails::SupportInfo, @app.support_info
    assert_equal SteamApiClient::AppDetails::ContentDescriptors.new(ids: [], notes: nil), @app.content_descriptors
  end

  def test_builds_the_lists_converting_steams_string_ids
    movie = @app.movies.first
    package = @app.package_groups.first.subs.first

    assert_equal SteamApiClient::AppDetails::Genre.new(id: 1, description: "Action"), @app.genres.first
    assert_all_kind_of SteamApiClient::AppDetails::Category, @app.categories
    assert_equal 0, @app.screenshots.first.id
    assert @app.screenshots.first.path_full.start_with?("https://")
    assert_kind_of SteamApiClient::AppDetails::Movie, movie
    assert_includes movie.hls_h264, ".m3u8"
    assert movie.highlight
    assert_kind_of SteamApiClient::AppDetails::Package, package
    assert_attributes package, package_id: 197845, is_free_license: true
    assert_equal 520, @app.achievements.total
    assert_all_kind_of SteamApiClient::AppDetails::HighlightedAchievement, @app.achievements.highlighted
    achievement = @app.achievements.highlighted.first
    assert_attributes achievement, name: "Head of the Class", hidden: false, archived: false
    assert achievement.path.start_with?("https://")
  end

  # Elden Ring, with the "basic" filter
  def test_exposes_the_controller_support_capsules_reviews_and_legal_notice
    app = parse_steam_fixture("app_details_basic", :app_details)

    assert_attributes app, app_id: 1245620, controller_support: "full", reviews: "“Put a ring on it.”<br>10/10 – IGN"
    assert_includes app.capsule_image, "capsule_231x87.jpg"
    assert_includes app.capsule_image_v5, "capsule_184x69.jpg"
    assert app.legal_notice.start_with?("ELDEN RING™")
  end

  def test_reads_the_controller_support_reviews_and_legal_notice_steam_leaves_out_as_nil
    assert_attributes @app, controller_support: nil, reviews: nil, legal_notice: nil
  end

  def test_unwraps_the_review_count
    assert_equal 48123, @app.recommendations
  end

  def test_has_no_price_for_a_free_game
    assert_nil @app.price_overview
  end

  # Portal 2, at full price: Steam sends "" as the formatted initial price
  def test_parses_a_paid_apps_price
    app = parse_steam_fixture("app_details_paid", :app_details)

    assert_attributes app, app_id: 620, name: "Portal 2", is_free: false
    assert_kind_of SteamApiClient::AppDetails::Price, app.price_overview
    assert_attributes app.price_overview,
      currency: "USD", initial: 999, final: 999, discount_percent: 0, initial_formatted: "", final_formatted: "$9.99"
  end

  # Every field has its own value here, so a swapped one can't go unnoticed
  def test_parses_a_discounted_apps_price
    price = parse_steam_fixture("app_details_discounted", :app_details).price_overview

    assert_equal(
      {currency: "USD", initial: 3999, final: 1999, discount_percent: 50, initial_formatted: "$39.99", final_formatted: "$19.99"},
      price.to_h
    )
  end

  def parse_price(json)
    parse_steam_body(%({"620": {"success": true, "data": {"price_overview": #{json}}}}), :app_details).price_overview
  end

  # An empty object means "nothing there", as in Endpoint#result
  def test_reads_an_empty_price_as_nil
    ["{}", "[]", "null"].each { |json| assert_nil parse_price(json), json }
  end

  def test_reads_the_extras_a_partial_price_leaves_out_as_nil
    assert_attributes parse_price('{"currency": "USD", "initial": 999, "final": "499"}'),
      currency: "USD", initial: 999, final: 499, discount_percent: nil, initial_formatted: nil, final_formatted: nil
  end

  %i[currency initial final].each do |field|
    define_method(:"test_raises_a_parse_error_for_a_price_without_#{field}") do
      json = JSON.generate({currency: "USD", initial: 999, final: 999, discount_percent: 0}.except(field))

      error = assert_raises(SteamApiClient::Errors::ResponseParseError) { parse_price(json) }
      assert_equal "price_overview: #{field}: missing key #{field.inspect}", error.cause.message
    end
  end
  def test_reads_the_empty_array_steam_sends_for_missing_requirements_as_nil
    json = JSON.parse(steam_fixture("app_details"), symbolize_names: true)
    json[:"440"][:data][:mac_requirements] = []

    assert_nil SteamApiClient::Endpoints::ALL[:app_details].result(json).mac_requirements
  end

  def test_returns_nil_for_an_unavailable_app
    assert_nil parse_steam_fixture("app_details_unavailable", :app_details)
  end

  # Steam's answer when the filters leave nothing, e.g. price_overview of a free app
  def test_reads_the_empty_data_steam_sends_when_the_filters_leave_nothing_as_no_fields
    app = parse_steam_fixture("app_details_filtered_out", :app_details)

    assert_attributes app, app_id: 440, name: nil, price_overview: nil
  end

  [["null", "null"], ["missing", nil]].each do |label, data|
    define_method(:"test_reads_#{label}_data_as_no_fields") do
      entry = data ? %("success": true, "data": #{data}) : %("success": true)

      assert_attributes parse_steam_body(%({"440": {#{entry}}}), :app_details), app_id: 440, name: nil
    end
  end

  [["a string", %("x")], ["a list of values", "[1]"], ["a number", "1"]].each do |label, data|
    define_method(:"test_raises_a_parse_error_when_data_is_#{label.tr(" ", "_")}") do
      error = assert_raises(SteamApiClient::Errors::ResponseParseError) do
        parse_steam_body(%({"440": {"success": true, "data": #{data}}}), :app_details)
      end
      assert_kind_of SteamApiClient::Model::Error, error.cause
    end
  end

  [["an empty envelope", "{}"], ["a non-object entry", '{"440": "error"}'], ["a non-boolean success", '{"440": {"success": "yes"}}'], ["a missing success", '{"440": {}}']].each do |label, body|
    define_method(:"test_raises_a_parse_error_for_#{label.tr(" ", "_")}") do
      error = assert_raises(SteamApiClient::Errors::ResponseParseError) do
        parse_steam_body(body, :app_details)
      end
      assert_kind_of SteamApiClient::Model::Error, error.cause
    end
  end

  def test_keeps_the_outer_id_when_data_has_a_null_steam_appid
    app = parse_steam_body('{"440": {"success": true, "data": {"steam_appid": null, "name": "TF2"}}}', :app_details)

    assert_attributes app, app_id: 440, name: "TF2"
  end

  def test_converts_to_a_plain_hash
    hash = @app.to_h

    assert_equal 440, hash[:app_id]
    assert_equal({windows: true, mac: false, linux: true}, hash[:platforms])
    assert_includes hash[:genres], {id: 1, description: "Action"}
  end
end
