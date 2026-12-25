# frozen_string_literal: true

require_relative "base"
require_relative "featured_item"

module SteamApiClient
  # Built first, then named under FeaturedCategories below
  spotlight = Model.define(
    name: :string,
    header_image: :string,
    body: :string,
    url: :string
  )
  spotlight_category = Model.define(
    # e.g. "cat_spotlight"
    id: :string,
    name: :string,
    items: [[spotlight], default: []]
  )
  category = Model.define(
    # e.g. "cat_specials"
    id: :string,
    name: :string,
    items: [[FeaturedItem], default: []]
  )

  # The store front page's lists, from `featured_categories`. The numeric
  # categories hold the spotlights ("0") and the daily deal ("6"). Genres and
  # trailers Steam also sends vary in shape, so they're left to `retrieve_raw`.
  # @see https://wiki.teamfortress.com/wiki/User:RJackson/StorefrontAPI#featuredcategories
  FeaturedCategories = Model.define(
    specials: [category, optional: true],
    coming_soon: [category, optional: true],
    top_sellers: [category, optional: true],
    new_releases: [category, optional: true],
    spotlights: [spotlight_category, from: :"0", optional: true],
    daily_deal: [category, from: :"6", optional: true]
  )
  FeaturedCategories.const_set(:Category, category)
  FeaturedCategories.const_set(:Spotlight, spotlight)
  FeaturedCategories.const_set(:SpotlightCategory, spotlight_category)
end
