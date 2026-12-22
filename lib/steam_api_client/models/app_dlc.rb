# frozen_string_literal: true

require_relative "base"
require_relative "shared"

module SteamApiClient
  # The parts of AppDlc, built first, then named under it below (e.g. AppDlc::Dlc)
  parts = {
    Price: Price.define(:discount_percent),
    # Unix times, per platform. Steam sometimes adds milliseconds, which makes them Floats.
    ReleaseDates: Model.define(
      steam: [:number, optional: true],
      mac: [:number, optional: true],
      linux: [:number, optional: true]
    )
  }
  parts[:Dlc] = Model.define(
    id: :integer,
    name: :string,
    header_image: [:string, optional: true],
    # Not sent for free DLC, or DLC not sold on its own
    price_overview: [parts[:Price], optional: true],
    platforms: [Platforms, optional: true],
    release_date: [parts[:ReleaseDates], optional: true],
    # "full", "partial", or nil
    controller_support: [:string, optional: true]
  )

  # An app's DLC, from `app_dlc`
  AppDlc = Model.define(
    app_id: [:integer, from: :appid],
    name: :string,
    dlc: [[parts[:Dlc]], default: []]
  ) do
    # Steam answers {"status": 2} for an unknown app. A numeric string is
    # normalized because some proxies and fixtures send status as a string.
    # @param [Hash] json
    # @return [Hash, nil] the JSON, or nil when the app is unknown
    # @raise [Model::Error] when the status is missing or not a known value
    def self.unwrap(json)
      raise Model::Error, "expected an object, got #{json.class}" unless json.is_a?(Hash)

      raw_status = json[:status]
      status = (raw_status.is_a?(String) && raw_status.match?(Model::Scalars::INTEGER)) ? Integer(raw_status, 10) : raw_status
      return json if status == 1
      return if status == 2

      raise Model::Error, "status: expected 1 or 2, got #{raw_status.class}"
    end
  end
  parts.each { |name, model| AppDlc.const_set(name, model) }
end
