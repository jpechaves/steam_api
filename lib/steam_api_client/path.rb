# frozen_string_literal: true

module SteamApiClient
  # Walks a path of symbol keys through nested JSON objects.
  module Path
    # @param [Hash, nil] object the parsed response body, with symbol keys
    # @param [Array<Symbol>] keys the keys to follow
    # @param [Object] missing the value returned when a key is missing or the path goes through a non-Hash
    # @yield [object, key] computes the value to return instead of `missing`
    # @return [Object, nil] the value at the path
    def self.dig(object, keys, missing: nil)
      keys.reduce(object) do |current, key|
        unless current.is_a?(Hash) && current.key?(key)
          return yield(current, key) if block_given?

          return missing
        end

        current[key]
      end
    end
  end
end
