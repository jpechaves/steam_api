# frozen_string_literal: true

module SteamApiClient
  module Model
    # Checks one field of a Model.define call and builds its Field, so a mistake in a
    # model raises when the model is defined instead of when Steam answers
    class Declaration
      OPTIONS = %i[from optional default].freeze
      private_constant :OPTIONS

      # @param [Symbol] name
      # @param spec the type, or [type, options]
      # @return [Field]
      # @raise [ArgumentError] naming the field, if the spec is invalid
      def self.field(name, spec)
        new(name, spec).field
      rescue ArgumentError => error
        raise ArgumentError, "#{name}: #{error.message}"
      end

      def initialize(name, spec)
        @name = name
        @type, @options = parts(spec)
      end

      def field
        check_type(@type)
        check_options
        Field.new(@name, frozen_copy(@type), **@options, default: default)
      end

      private

      # `[type, {options}]`, or the bare type. A list type can be wrapped like it is when
      # it has options: `[[:integer]]` is the same as `[:integer]`.
      def parts(spec)
        case spec
        in [type, Hash => options] then [type, options]
        in [[*] => type] then [type, {}]
        in [] | [_, _, *] then raise ArgumentError, "expected a type or [type, options], got #{spec.inspect}"
        else [spec, {}]
        end
      end

      def check_type(type)
        case type
        when Array
          raise ArgumentError, "a list type needs exactly one element, got #{type.inspect}" unless type.size == 1
          check_type(type.first)
        when Class
          raise ArgumentError, "#{type.inspect} isn't a model" unless type.is_a?(ClassMethods)
        else Scalars.method_for(type)
        end
      end

      def check_options
        unknown = @options.keys - OPTIONS
        raise ArgumentError, "unknown options #{unknown.inspect}" if unknown.any?

        from = @options.fetch(:from, @name)
        path = from.is_a?(Array) ? from : [from]
        return if path.any? && path.all?(Symbol)

        raise ArgumentError, "from must be a Symbol or a list of Symbols, got #{from.inspect}"
      end

      # The default converted to the field's type, and frozen all the way down because
      # every instance shares it
      def default
        value = @options[:default]
        return if value.nil?

        converted = convert(@type, value)
        raise Error, "expected an object, got #{value.class}" if converted.nil?

        frozen_copy(converted)
      rescue Error => error
        raise ArgumentError, "invalid default: #{error.message}"
      end

      # Like Model.cast, but a default can also be (or contain) an instance of the model
      def convert(type, value)
        return value if type.is_a?(Class) && value.is_a?(type)
        return value.map { |item| convert(type.first, item) } if type.is_a?(Array) && value.is_a?(Array)

        Model.cast(type, value)
      end

      def frozen_copy(value)
        case value
        when Array then value.map { |item| frozen_copy(item) }.freeze
        when String then value.dup.freeze
        # Data's own to_h: the models' turns nested models into hashes
        when Data then value.with(**Data.instance_method(:to_h).bind_call(value).transform_values { |item| frozen_copy(item) })
        else value
        end
      end
    end
  end
end
