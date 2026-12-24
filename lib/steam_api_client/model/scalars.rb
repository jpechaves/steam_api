# frozen_string_literal: true

module SteamApiClient
  module Model
    # Conversions of the scalar types. Each raises Model::Error on a value that doesn't convert.
    module Scalars
      # The types a field can have, besides models and lists
      TYPES = %i[integer float number string boolean].freeze
      INTEGER = /\A-?\d+\z/
      FLOAT = /\A[+-]?(?:\d+(?:\.\d+)?|\.\d+)(?:[eE][+-]?\d+)?\z/

      # @param [Symbol] type one of TYPES
      # @return [Symbol] the method that converts to it, e.g. :to_integer
      # @raise [ArgumentError] on an unknown type
      def self.method_for(type)
        raise ArgumentError, "unknown type #{type.inspect}" unless TYPES.include?(type)

        :"to_#{type}"
      end

      # An Integer, or a String of digits
      # @return [Integer]
      def self.to_integer(value)
        return value if value.is_a?(::Integer)
        return Integer(value, 10) if value.is_a?(::String) && value.match?(INTEGER)

        invalid("an Integer", value)
      end

      # A number, or a String with one
      # @return [Float]
      def self.to_float(value)
        return value.to_f if value.is_a?(::Integer) || value.is_a?(::Float)
        return Float(value) if value.is_a?(::String) && value.match?(FLOAT)

        invalid("a Float", value)
      end

      # Integer or Float, as Steam sends it (converting would truncate or change stats)
      # @return [Integer, Float]
      def self.to_number(value)
        return value if value.is_a?(::Integer) || value.is_a?(::Float)
        return to_integer(value) if value.is_a?(::String) && value.match?(INTEGER)

        to_float(value)
      rescue Error
        invalid("a number", value)
      end

      # A frozen String, or a number as text
      # @return [String]
      def self.to_string(value)
        return value if value.is_a?(::String) && value.frozen?
        return value.dup.freeze if value.is_a?(::String)
        return value.to_s.freeze if value.is_a?(::Numeric)

        invalid("a String", value)
      end

      # Steam's flags are true/false or 1/0
      # @return [Boolean]
      def self.to_boolean(value)
        return value if value == true || value == false
        return value == 1 if value == 0 || value == 1

        invalid("true or false", value)
      end

      # @raise [Model::Error] always. The message has the value's class, never the value.
      def self.invalid(expected, value)
        raise Error, "expected #{expected}, got #{value.class}"
      end
    end

    private_constant :Scalars
  end
end
