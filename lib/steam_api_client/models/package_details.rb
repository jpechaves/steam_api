# frozen_string_literal: true

require_relative "base"
require_relative "shared"
require_relative "app_details"

module SteamApiClient
  # The parts of PackageDetails, built first, then named under it below
  # (e.g. PackageDetails::App)
  parts = {
    App: Model.define(id: :integer, name: :string),
    Price: Price.define(:discount_percent, :individual),
    Controller: Model.define(full_gamepad: :boolean)
  }

  # A package (what Steam calls a sub) in the store, from `package_details`. Steam can
  # leave out every field but the ID: apps is then [], and the others nil.
  # @see https://wiki.teamfortress.com/wiki/User:RJackson/StorefrontAPI#packagedetails
  PackageDetails = Model.define(
    package_id: [:integer, from: :packageid],
    name: [:string, optional: true],
    # HTML
    page_content: [:string, optional: true],
    purchase_text: [:string, optional: true],
    page_image: [:string, optional: true],
    header_image: [:string, optional: true],
    small_logo: [:string, optional: true],
    apps: [[parts[:App]], default: []],
    # Not sent for free packages
    price: [parts[:Price], optional: true],
    platforms: [Platforms, optional: true],
    controller: [parts[:Controller], optional: true],
    release_date: [ReleaseDate, optional: true]
  ) do
    # The package's data, or nil when it's unavailable (see AppDetails.unwrap)
    # @param [Hash] json
    # @return [Hash, nil]
    def self.unwrap(json)
      AppDetails.unwrap(json, id_key: :packageid)
    end
  end
  parts.each { |name, model| PackageDetails.const_set(name, model) }
end
