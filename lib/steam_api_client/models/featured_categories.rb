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

      categories = json.values.grep(Hash)
      json.slice(:specials, :coming_soon, :top_sellers, :new_releases).merge(
        spotlights: spotlights(categories),
        daily_deal: categories.find { |category| category[:id] == "cat_dailydeal" }
      )
    end

    # Older responses send each spotlight as its own "cat_spotlight" category
    # under its position ("0", "1", ...), newer ones send one category whose
    # items are all the spotlights. Their items are joined into one category so
    # every spotlight is returned.
    # @param [Array<Hash>] categories the response's category objects
    # @return [Hash, nil] one SpotlightCategory's JSON, or nil when there's none
    # @raise [Model::Error] if a category's items isn't a list
    def self.spotlights(categories)
      found = categories.select { |category| category[:id] == "cat_spotlight" }
      return if found.empty?

      lists = found.map do |category|
        items = category[:items]
        next [] if items.nil?
        raise Model::Error, "spotlights: items: expected a list, got #{items.class}" unless items.is_a?(Array)

        items
      end
      first = found.first
      found.one? ? first : first.merge(items: lists.flatten(1))
    end
    private_class_method :spotlights
  end
  FeaturedCategories.const_set(:Category, category)
  FeaturedCategories.const_set(:Spotlight, spotlight)
  FeaturedCategories.const_set(:SpotlightCategory, spotlight_category)
end
