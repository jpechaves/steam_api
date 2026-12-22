# frozen_string_literal: true

module SteamApiClient
  class Endpoint
    # A query param: checks and converts the value given to #retrieve. Each of TYPES has a
    # shortcut, e.g. `Param.integer(default: 20)` for `Param.new(:integer, default: 20)`.
    class Param
      # What #retrieve accepts for the param. Lists take an Array, sent comma-separated, or as
      # one param per item (`name[0]=1&name[1]=2`) when indexed.
      TYPES = %i[integer integer_list indexed_integer_list string string_list boolean].freeze
      NO_DEFAULT = Object.new.freeze
      private_constant :NO_DEFAULT

      attr_reader :type, :as, :default, :allowed, :max

      TYPES.each do |type|
        define_singleton_method(type) { |**options| new(type, **options) }
      end

      # @param [Symbol] type one of TYPES
      # @param [Symbol, nil] as the name Steam uses for the param, when it differs
      # @param [Object] default the value used when the keyword isn't given. Without one, the keyword is required.
      #   With nil, the param is only sent when it's given.
      # @param [Array, nil] in the only values allowed
      # @param [Integer, nil] max the most items a list may have (Steam silently ignores the rest)
      # @raise [ArgumentError] on an unknown type, or a max for a param that isn't a list
      def initialize(type, as: nil, default: NO_DEFAULT, in: nil, max: nil)
        raise ArgumentError, "type must be one of #{TYPES.inspect}, got #{type.inspect}" unless TYPES.include?(type)
        raise ArgumentError, "max is only for lists, not #{type.inspect}" if max && !type.end_with?("_list")

        @type = type
        @as = as
        @default = Model.frozen_copy(default)
        @allowed = Model.frozen_copy(binding.local_variable_get(:in))
        @max = max
        freeze
      end

      # @return [Boolean] whether #retrieve needs the keyword
      def required?
        default.equal?(NO_DEFAULT)
      end

      # The query params for a value: one, or one per item for an indexed list
      # @param [Symbol] name the keyword
      # @param [Object] value the value given to #retrieve
      # @return [Hash{Symbol => Object}] values by the name Steam uses
      # @raise [ArgumentError] if the value has the wrong type or isn't allowed
      def query(name, value)
        key = as || name
        converted = convert(name, value)
        return {key => converted} unless converted.is_a?(::Array)

        converted.each_with_index.to_h { |item, index| [:"#{key}[#{index}]", item] }
      end

      # @param [Symbol] name the keyword, for the error messages
      # @param [Object] value the value given to #retrieve
      # @return [Integer, String, Boolean, Array<Integer>] the value as sent to Steam (each item, for an indexed list)
      # @raise [ArgumentError] if the value has the wrong type or isn't allowed
      def convert(name, value)
        converted = send(:"convert_#{type}", name, value)
        return converted if allowed.nil? || allowed.include?(converted)

        raise ArgumentError, "#{name} must be one of #{allowed.map(&:inspect).join(", ")}, got #{value.inspect}"
      end

      private

      def convert_integer(name, value)
        return value if value.is_a?(::Integer)
        return Integer(value, 10) if value.is_a?(::String) && value.match?(/\A-?\d+\z/)

        invalid(name, "an Integer", value)
      end

      def convert_string(name, value)
        return value.to_s if value.is_a?(::String) || value.is_a?(::Symbol)

        invalid(name, "a String", value)
      end

      def convert_boolean(name, value)
        return value if value == true || value == false

        invalid(name, "true or false", value)
      end

      # Without items nothing would be sent, which Steam reads as no filter at all
      def convert_indexed_integer_list(name, value)
        items = list(name, value) { |item| convert_integer(name, item) }
        raise ArgumentError, "#{name} must have at least 1 item" if items.empty?

        items
      end

      # The other lists are sent comma-separated, and Steam has no way to escape a comma
      def convert_integer_list(name, value)
        list(name, value) { |item| convert_integer(name, item) }.join(",")
      end

      def convert_string_list(name, value)
        items = list(name, value) { |item| convert_string(name, item) }
        invalid_item = items.find { |item| item.include?(",") }
        return items.join(",") unless invalid_item

        raise ArgumentError, "#{name} items must not contain commas (Steam separates items with them), got #{invalid_item.inspect}"
      end

      def list(name, value, &)
        invalid(name, "an Array", value) unless value.is_a?(::Array)
        raise ArgumentError, "#{name} must have at most #{max} items, got #{value.size}" if max && value.size > max

        value.map(&)
      end

      def invalid(name, expected, value)
        raise ArgumentError, "#{name} must be #{expected}, got #{value.inspect}"
      end
    end
  end
end
