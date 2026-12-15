# frozen_string_literal: true

require_relative "base"
require_relative "shared"

module SteamApiClient
  # Built first, then named StoreSearchResult::Price below
  price = Price.define

  # One result of a store search, from `store_search`
  StoreSearchResult = Model.define(
    id: :integer,
    # "app"
    type: :string,
    name: :string,
    # Not sent for free apps
    price: [price, optional: true],
    tiny_image: [:string, optional: true],
    # nil when the app has no Metacritic score
    metascore: [:integer, optional: true],
    platforms: [Platforms, optional: true],
    streaming_video: [:boolean, from: :streamingvideo, optional: true],
    # "full", "partial", or nil
    controller_support: [:string, optional: true]
  ) do
    # The results. Steam sends "" as the metascore of apps without one.
    # @param [Hash] json
    # @return [Array<Hash>, nil]
    # @raise [Model::Error] when the payload is not shaped like a store search
    def self.unwrap(json)
      raise Model::Error, "expected an object, got #{json.class}" unless json.is_a?(Hash)

      items = json[:items]
      return if items.nil?
      raise Model::Error, "expected items to be a list, got #{items.class}" unless items.is_a?(Array)

      items.map do |item|
        raise Model::Error, "expected each store search item to be an object, got #{item.class}" unless item.is_a?(Hash)

        (item[:metascore] == "") ? item.merge(metascore: nil) : item
      end
    end
  end
  StoreSearchResult.const_set(:Price, price)
end
