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

  def test_featured_categories_parses_spotlights_and_the_daily_deal_by_id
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

  # Steam files the spotlights and the daily deal under keys that are their list
  # position ("0", "6", ...), which moves between responses (and a response can
  # have neither). The fixture is trimmed to one spotlight at "0" and the deal at
  # "6", so these tests build their own bodies to move them around.
  def test_featured_categories_returns_every_spotlight_when_steam_sends_several
    result = parse_categories({
      "3": {id: "cat_spotlight", name: "Spotlights", items: [spotlight_json("MIDWEEK DEAL"), spotlight_json("WEEKEND DEAL"), spotlight_json("FRANCHISE SALE")]},
      "4": {id: "cat_dailydeal", name: "Daily Deal", items: [{id: 1167950, name: "Vampire's Fall: Origins", final_price: 129}]},
      specials: {id: "cat_specials", name: "Specials", items: [{id: 440, name: "Team Fortress 2"}]},
      genres: {id: "cat_genres", name: "Genres"},
      status: 1
    })

    assert_kind_of SteamApiClient::FeaturedCategories::SpotlightCategory, result.spotlights
    assert_attributes result.spotlights, id: "cat_spotlight", name: "Spotlights"
    assert_all_kind_of SteamApiClient::FeaturedCategories::Spotlight, result.spotlights.items
    assert_equal ["MIDWEEK DEAL", "WEEKEND DEAL", "FRANCHISE SALE"], result.spotlights.items.map(&:name)

    assert_attributes result.daily_deal, id: "cat_dailydeal", name: "Daily Deal"
    assert_attributes result.daily_deal.items.first, id: 1167950, final_price: 129
    assert_attributes result.specials, id: "cat_specials"
    assert_equal [440], result.specials.items.map(&:id)
    assert_nil result.top_sellers
  end

  # Steam's archived 2024-01-24 response sent each spotlight as its own
  # "cat_spotlight" category at "0" to "3", with the daily deal at "4"
  def test_featured_categories_joins_spotlights_steam_sends_as_separate_categories
    result = parse_categories({
      "0": {id: "cat_spotlight", name: "Spotlights", items: [spotlight_json("FIRST OFFER")]},
      "1": {id: "cat_spotlight", name: "Spotlights", items: [spotlight_json("SECOND OFFER")]},
      "2": {id: "cat_spotlight", name: "Spotlights", items: [spotlight_json("THIRD OFFER")]},
      "3": {id: "cat_spotlight", name: "Spotlights", items: [spotlight_json("FOURTH OFFER")]},
      "4": {id: "cat_dailydeal", name: "Daily Deal", items: [{id: 1167950, name: "Vampire's Fall: Origins", final_price: 129}]},
      "5": {id: "cat_spotlight", name: "Spotlights"}
    })

    assert_kind_of SteamApiClient::FeaturedCategories::SpotlightCategory, result.spotlights
    assert_attributes result.spotlights, id: "cat_spotlight", name: "Spotlights"
    assert_all_kind_of SteamApiClient::FeaturedCategories::Spotlight, result.spotlights.items
    assert_equal ["FIRST OFFER", "SECOND OFFER", "THIRD OFFER", "FOURTH OFFER"], result.spotlights.items.map(&:name)
    assert_attributes result.daily_deal, id: "cat_dailydeal"
    assert_attributes result.daily_deal.items.first, id: 1167950, final_price: 129
  end

  def test_featured_categories_raises_a_parse_error_for_a_malformed_spotlight_list
    error = assert_raises(SteamApiClient::Errors::ResponseParseError) do
      parse_categories({
        "0": {id: "cat_spotlight", name: "Spotlights", items: [spotlight_json("FIRST OFFER")]},
        "1": {id: "cat_spotlight", name: "Spotlights", items: "x"}
      })
    end
    assert_equal "spotlights: items: expected an object, got String", error.cause.message
  end

  def test_featured_categories_allows_a_spotlight_without_body_or_url
    result = parse_categories({
      "0": {id: "cat_spotlight", name: "Spotlights", items: [{name: "MIDWEEK DEAL", header_image: "https://cdn.example/a.jpg"}]},
      "6": {id: "cat_dailydeal", name: "Daily Deal", items: [{id: 1167950, name: "Vampire's Fall: Origins", final_price: 129}]}
    })

    assert_attributes result.spotlights.items.first, name: "MIDWEEK DEAL", body: nil, url: nil
  end

  def test_featured_categories_finds_a_spotlight_away_from_0_and_a_daily_deal_away_from_6
    result = parse_categories({
      "0": {id: "cat_dailydeal", name: "Daily Deal", items: [{id: 1167950, name: "Vampire's Fall: Origins", final_price: 129}]},
      "1": {id: "cat_comingsoon", name: "Coming Soon", items: [{id: 5233670, name: "Just One More Coin"}]},
      "6": {id: "cat_spotlight", name: "Spotlights", items: [spotlight_json("MIDWEEK DEAL"), spotlight_json("WEEKEND DEAL")]}
    })

    assert_attributes result.daily_deal, id: "cat_dailydeal", name: "Daily Deal"
    assert_attributes result.daily_deal.items.first, id: 1167950, final_price: 129
    assert_equal ["MIDWEEK DEAL", "WEEKEND DEAL"], result.spotlights.items.map(&:name)
    assert_nil result.specials
  end

  def test_featured_categories_leaves_spotlights_and_daily_deal_nil_when_steam_sends_no_numbered_categories
    result = parse_categories({
      specials: {id: "cat_specials", name: "Specials", items: [{id: 440, name: "Team Fortress 2"}]},
      top_sellers: {id: "cat_topsellers", name: "Top Sellers", items: [{id: 570, name: "Dota 2"}]},
      genres: {id: "cat_genres", name: "Genres"},
      status: 1
    })

    assert_attributes result.specials, id: "cat_specials"
    assert_attributes result.top_sellers, id: "cat_topsellers"
    assert_nil result.spotlights
    assert_nil result.daily_deal
  end

  def test_featured_categories_reads_an_empty_response_as_nil
    assert_nil parse_categories({})
  end

  def test_featured_categories_unwrap_rejects_non_object_payloads
    error = assert_raises(SteamApiClient::Model::Error) { SteamApiClient::FeaturedCategories.unwrap("not-a-hash") }
    assert_equal "expected an object, got String", error.message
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

  def parse_categories(json)
    parse_steam_body(JSON.generate(json), :featured_categories)
  end

  def spotlight_json(name)
    {
      name: name, header_image: "https://cdn.example.com/#{name.tr(" ", "_")}.png",
      body: "Offer ends %1$s.", url: "https://store.steampowered.com/app/440"
    }
  end
end
