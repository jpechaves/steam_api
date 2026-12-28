# frozen_string_literal: true

require "json"
require_relative "errors/error"

module SteamApiClient
  # Builds the immutable Data classes the endpoints return, from Steam's JSON:
  #
  #   PlayerLevel = Model.define(
  #     steam_id: [:integer, from: :steamid],
  #     level: [:integer, from: %i[stats level], optional: true],
  #     tags: [[:string], default: []]
  #   )
  #   PlayerLevel.from_json({steamid: "76561197960435530", stats: {level: 9}})
  #
  # Each field is `name: type` or `name: [type, options]`. The type is :integer, :float,
  # :string, :boolean, :number (an Integer or a Float, as Steam sends it), another model,
  # or [type] for a list. Options:
  #
  # - `from:` Steam's key, when it isn't the field's name (e.g. :steamid), or a path of keys
  # - `optional:` true when Steam may leave the key out. The field is then nil.
  # - `default:` the value used when Steam leaves the key out or sends null (implies optional)
  #
  # Values are converted (Steam often sends numbers as strings), nil passes through for a field
  # (Steam sends null for values it doesn't have), null entries inside a list are left out as a
  # precaution, and anything else raises Model::Error.
  module Model
    # The longest inspect output, so a model with long HTML descriptions stays readable
    INSPECT_LIMIT = 1000
    # The longest string shown inside inspect
    INSPECT_VALUE_LIMIT = 80

    # Raised when Steam's JSON doesn't match a model. The message names the field
    # but never the value, which could be personal data.
    class Error < Errors::Error; end

    # @param [Hash{Symbol => Object}] fields `name => type`, or `name => [type, options]`
    # @yield the class body, like Data.define's block
    # @return [Class] a Data class that also responds to .from_json
    def self.define(**fields, &block)
      fields = fields.to_h do |name, spec|
        type, options = spec_parts(spec)
        [name, Field.new(name, type, **options)]
      end

      Data.define(*fields.keys, &block).tap do |klass|
        klass.instance_variable_set(:@fields, fields.freeze)
        klass.extend(ClassMethods)
        klass.include(InstanceMethods)
      end
    end

    # `[type, {options}]`, or the bare type
    def self.spec_parts(spec)
      type, options = spec
      (spec.is_a?(Array) && options.is_a?(Hash)) ? [type, options] : [spec, {}]
    end
    private_class_method :spec_parts

    # Converts one JSON value to the given type
    # @param [Class, Symbol, Array] type a field's type, as in {define}
    # @param [Object] value
    # @return [Object, nil] the converted value, nil when it's nil
    # @raise [Model::Error] if the value doesn't convert
    def self.cast(type, value)
      return if value.nil?

      case type
      when Array then cast_list(type.first, value)
      when Class then cast_model(type, value)
      else Scalars.public_send(Scalars.method_for(type), value)
      end
    end

    # Null items are left out of the list as a precaution; other values, including false, are kept
    def self.cast_list(type, value)
      raise Error, "expected a list, got #{value.class}" unless value.is_a?(Array)

      value.map { |item| cast(type, item) }.compact.freeze
    end
    private_class_method :cast_list

    # Steam sends an empty array instead of an object when there's nothing
    # (e.g. an app's mac_requirements)
    def self.cast_model(model, value)
      (value == []) ? nil : model.from_json(value)
    end
    private_class_method :cast_model

    # Turns models (and lists of them) into plain hashes. Anything else is returned as it is.
    # @param [Object] value
    # @return [Object]
    def self.to_plain(value)
      case value
      when Data then value.to_h
      when Array then value.map { |item| to_plain(item) }
      else value
      end
    end

    # Whether a value is a String of decimal digits, as Scalars reads integers
    # @api private
    # @param [Object] value
    # @return [Boolean]
    def self.integer_string?(value)
      value.is_a?(String) && value.match?(Scalars::INTEGER)
    end

    # A frozen copy of a declaration's list or string, so changing the original, or what
    # a reader returns, can't change the declaration. Anything else is returned as it is.
    # @api private
    # @param [Object] value
    # @return [Object]
    def self.frozen_copy(value)
      case value
      when Array then value.map { |item| frozen_copy(item) }.freeze
      when String then value.dup.freeze
      else value
      end
    end

    # Added to every model class
    module ClassMethods
      # The model's fields, frozen, for introspection and documentation checks; subclasses inherit them
      # @return [Hash{Symbol => Field}]
      def fields = @fields || superclass.fields

      # Builds the model from Steam's JSON
      # @param [Hash] json an object with symbol keys
      # @return [Data] an instance of the model
      # @raise [Model::Error] if the JSON doesn't match the model
      def from_json(json)
        raise Error, "expected an object, got #{json.class}" unless json.is_a?(Hash)

        new(**fields.transform_values { |field| field.read(json) })
      end
    end

    # Added to every model
    module InstanceMethods
      # @return [Hash] the fields, with nested models as hashes too
      def to_h
        super.transform_values { |value| Model.to_plain(value) }
      end

      # @return [Hash] the same shape as #to_h, for JSON serializers
      def as_json(*) = to_h

      # @return [String] JSON for the model, the same shape as #to_h
      def to_json(*args) = to_h.to_json(*args)

      # A bounded representation: long strings and lists are shortened so an
      # AppDetails with full HTML descriptions does not flood a console or log.
      # @return [String]
      def inspect
        values = self.class.fields.keys.map { |name| "#{name}=#{inspect_value(public_send(name))}" }
        text = "#<data #{self.class.name} #{values.join(", ")}>"
        (text.length > INSPECT_LIMIT) ? "#{text[0, INSPECT_LIMIT - 3]}..." : text
      end
      alias_method :to_s, :inspect

      # Makes `pp` (and `pretty_inspect`) use the same bounded output as #inspect,
      # instead of Data's own pretty_print, which prints every value in full.
      # @param [PP] q the pretty-printer
      # @return [void]
      def pretty_print(q)
        q.text(inspect)
      end

      private

      def inspect_value(value)
        case value
        when String
          (value.length > INSPECT_VALUE_LIMIT) ? "#{value[0, INSPECT_VALUE_LIMIT - 3].inspect}..." : value.inspect
        when Array
          shown = value.first(5).map { |item| inspect_value(item) }
          shown << "..." if value.length > 5
          "[#{shown.join(", ")}]"
        else
          value.inspect
        end
      end
    end

    private_constant :ClassMethods, :InstanceMethods
  end
end
