# frozen_string_literal: true

require_relative "../path"

module SteamApiClient
  module Model
    # One field of a model: where to read it in Steam's JSON and how to convert it
    class Field < Data.define(:name, :type, :path, :optional, :default)
      MISSING = Object.new.freeze
      private_constant :MISSING

      # @param [Symbol] name the model's reader
      # @param [Class, Symbol, Array] type see {Model}
      # @param [Symbol, Array<Symbol>] from Steam's key, or a path of keys
      # @param [Boolean] optional whether Steam may leave the key out
      # @param [Object] default the value used when Steam leaves the key out or sends null
      def self.new(name, type, from: name, optional: false, default: nil)
        super(name: name, type: type, path: Array(from), optional: optional, default: default)
      end

      # Data#with calls #initialize directly with the members as keywords, so the frozen copies
      # and the optional rule live here to cover both .new and .with.
      def initialize(name:, type:, path:, optional: false, default: nil)
        super(
          name: name,
          type: Model.frozen_copy(type),
          path: Model.frozen_copy(path),
          optional: optional || !default.nil?,
          default: Model.frozen_copy(default)
        )
      end

      # @param [Hash] json the model's JSON object
      # @return [Object, nil] the converted value
      # @raise [Model::Error] naming the field
      def read(json)
        value = dig(json)
        raise Error, "missing key #{path.last.inspect}" if value.equal?(MISSING) && !optional
        return default if value.equal?(MISSING) || value.nil?

        Model.cast(type, value)
      rescue Error => error
        raise Error, "#{name}: #{error.message}"
      end

      private

      def dig(json)
        Path.dig(json, path, missing: MISSING)
      end
    end

    private_constant :Field
  end
end
