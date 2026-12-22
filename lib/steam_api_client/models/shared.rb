# frozen_string_literal: true

require_relative "base"

module SteamApiClient
  # The platforms an app or a package runs on, in every store model
  Platforms = Model.define(windows: :boolean, mac: :boolean, linux: :boolean)

  # When an app or a package came out. The date is text in the requested language, or "".
  ReleaseDate = Model.define(coming_soon: :boolean, date: :string)

  # A price in the store, whichever endpoint it comes from:
  #
  #   def label(price) = "#{price.final} #{price.currency} (-#{price.discount_percent || 0}%)"
  #   label(app.price_overview) # an AppDetails::Price
  #   label(result.price)       # a StoreSearchResult::Price
  #
  # Every price is a SteamApiClient::Price, and answers to all the readers below. Each
  # endpoint sends different extras, so each has its own class (e.g. AppDlc::Price), whose
  # members, and #to_h, are only what that endpoint sends. The other extras read as nil.
  module Price
    COMMON = {
      currency: :string,
      # In cents
      initial: :integer,
      final: :integer
    }.freeze
    EXTRAS = {
      discount_percent: [:integer, optional: true],
      # "" when not discounted
      initial_formatted: [:string, optional: true],
      final_formatted: [:string, optional: true],
      # The sum of the apps' own prices, in cents (0 when they aren't sold separately)
      individual: [:integer, optional: true]
    }.freeze
    private_constant :COMMON, :EXTRAS

    # Reads an empty object as no price, as in Endpoint#result
    module EmptyAsNil
      # @param [Hash] json
      # @return [Data, nil]
      def from_json(json) = (json == {}) ? nil : super
    end
    private_constant :EmptyAsNil

    # Builds an endpoint's price model
    # @param [Array<Symbol>] extras the readers below the endpoint sends, e.g. :discount_percent
    # @return [Class] a model that is also a Price
    # @raise [KeyError] on an unknown extra
    def self.define(*extras)
      fields = COMMON.merge(extras.to_h { |name| [name, EXTRAS.fetch(name)] })

      Model.define(**fields) { include Price }.extend(EmptyAsNil)
    end

    # The models' own readers take precedence over these
    EXTRAS.each_key { |name| define_method(name) { nil } }
  end
end
