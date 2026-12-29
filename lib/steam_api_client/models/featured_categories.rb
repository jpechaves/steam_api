# frozen_string_literal: true

require_relative "base"
require_relative "featured_item"

module SteamApiClient
  # Built first, then named under FeaturedCategories below
  optional_string = [:string, optional: true].freeze
  spotlight = Model.define(name: :string, header_image: :string, body: optional_string, url: optional_string)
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

  # The store front page's lists, from `featured_categories`. Steam files the
  # spotlights and the daily deal under keys that are their list position ("0",
  # "6", ...), which varies between responses, so {unwrap} finds them by their
  # id (e.g. "cat_spotlight") instead. Genres and trailers Steam also sends vary
  # in shape, so they're left to `retrieve_raw`.
  # @see https://wiki.teamfortress.com/wiki/User:RJackson/StorefrontAPI#featuredcategories
  FeaturedCategories = Model.define(
    specials: [category, optional: true],
    coming_soon: [category, optional: true],
    top_sellers: [category, optional: true],
    new_releases: [category, optional: true],
    spotlights: [spotlight_category, optional: true],
    daily_deal: [category, optional: true]
  ) do
    # The spotlights and the daily deal are the categories whose id is
    # "cat_spotlight" and "cat_dailydeal", wherever Steam puts them. Returns the
    # JSON with those two added under :spotlights and :daily_deal (nil when Steam
    # doesn't send them), so {from_json} reads them like the named lists.
    # @param [Hash] json
    # @return [Hash, nil] the JSON, or nil when it's empty (nothing is visible)
    # @raise [Model::Error] if the JSON isn't an object
    def self.unwrap(json)
      raise Model::Error, "expected an object, got #{json.class}" unless json.is_a?(Hash)
      return if json.empty?

      by_id = json.values.grep(Hash).group_by { |category| category[:id] }
      # Older responses send each spotlight as its own "cat_spotlight" category
      # under its position ("0", "1", ...), newer ones send one category whose
      # items are all the spotlights. Their items are joined into one category so
      # every spotlight is returned.
      spotlights = by_id.fetch("cat_spotlight", [])
      json.merge(
        spotlights: spotlights.first&.merge(items: spotlights.flat_map { |category| category[:items] || [] }),
        daily_deal: by_id["cat_dailydeal"]&.first
      )
    end
  end
  FeaturedCategories.const_set(:Category, category)
  FeaturedCategories.const_set(:Spotlight, spotlight)
  FeaturedCategories.const_set(:SpotlightCategory, spotlight_category)
end
