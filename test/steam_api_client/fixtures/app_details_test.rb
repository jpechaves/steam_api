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
  end

  def test_unwraps_the_review_count
    assert_equal 48123, @app.recommendations
  end

  def test_has_no_price_for_a_free_game
    assert_nil @app.price_overview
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

  def test_converts_to_a_plain_hash
    hash = @app.to_h

    assert_equal 440, hash[:app_id]
    assert_equal({windows: true, mac: false, linux: true}, hash[:platforms])
    assert_includes hash[:genres], {id: 1, description: "Action"}
  end
end
