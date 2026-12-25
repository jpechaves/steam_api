require "test_helper"

# Real Storefront responses (featured, featuredcategories), trimmed
# (see test/fixtures/steam/README.md)
class FeaturedFixtureTest < SteamApiClient::Test
  def featured = parse_steam_fixture("featured", :featured)

  def categories = parse_steam_fixture("featured_categories", :featured_categories)

  def test_featured_parses_the_lists_per_platform
    result = featured

    assert_kind_of SteamApiClient::Featured, result
    assert_attributes result, large_capsules: [], layout: "defcon1"
    assert_equal 2, result.featured_win.size
    assert_all_kind_of SteamApiClient::FeaturedItem, result.featured_mac + result.featured_linux
  end

  def test_featured_parses_a_discounted_app
    item = featured.featured_win.first

    assert_attributes item,
      id: 3447280, type: 0, name: "Fantasy World Manager", discounted: true, discount_percent: 10,
      original_price: 1499, final_price: 1349, currency: "USD", discount_expiration: 1794416432,
      windows_available: true, mac_available: false, streaming_video_available: false, controller_support: nil
    assert item.header_image.start_with?("https://")
  end

  def test_featured_has_no_discount_expiration_for_an_app_at_full_price
    assert_attributes featured.featured_win.last,
      id: 2124120, discounted: false, original_price: 2999, final_price: 2999, discount_expiration: nil, controller_support: "full"
  end

  def test_featured_categories_parses_the_named_lists_and_leaves_genres_and_trailers_to_retrieve_raw
    result = categories

    assert_kind_of SteamApiClient::FeaturedCategories, result
    assert_equal %i[specials coming_soon top_sellers new_releases spotlights daily_deal], result.to_h.keys
    assert_kind_of SteamApiClient::FeaturedCategories::Category, result.specials
    assert_attributes result.specials, id: "cat_specials", name: "Specials"
    assert_equal 1, result.specials.items.size
    assert_attributes result.specials.items.first, id: 4348910, discounted: true
    [result.coming_soon, result.top_sellers].each { |category| assert_all_kind_of SteamApiClient::FeaturedItem, category.items }
  end

  def test_featured_categories_parses_the_numeric_spotlights_and_daily_deal
    result = categories

    assert_kind_of SteamApiClient::FeaturedCategories::SpotlightCategory, result.spotlights
    assert_attributes result.spotlights, id: "cat_spotlight", name: "Spotlights"
    assert_all_kind_of SteamApiClient::FeaturedCategories::Spotlight, result.spotlights.items
    spotlight = result.spotlights.items.first
    assert_attributes spotlight, name: "MIDWEEK DEAL", body: "Offer ends %1$s."
    assert spotlight.header_image.start_with?("https://")
    assert spotlight.url.start_with?("https://store.steampowered.com/")

    assert_kind_of SteamApiClient::FeaturedCategories::Category, result.daily_deal
    assert_attributes result.daily_deal, id: "cat_dailydeal", name: "Daily Deal"
    assert_all_kind_of SteamApiClient::FeaturedItem, result.daily_deal.items
    assert_attributes result.daily_deal.items.first,
      id: 1167950, name: "Vampire's Fall: Origins", discounted: true, original_price: 1299, final_price: 129, discount_percent: 90
  end

  def test_featured_item_reads_headline_when_steam_sends_it
    item = SteamApiClient::FeaturedItem.from_json({id: 440, headline: "Weekend Deal"})

    assert_attributes item, id: 440, headline: "Weekend Deal"
  end

  def test_featured_categories_reads_a_free_apps_original_price_as_nil
    free, paid = categories.new_releases.items

    assert_attributes free, original_price: nil, final_price: 0
    assert_attributes paid, original_price: 399, final_price: 399
  end
end
