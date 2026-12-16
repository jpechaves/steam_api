require "test_helper"

class ModelDeclarationTest < SteamApiClient::Test
  Model = SteamApiClient::Model

  def setup
    @item = Model.define(name: :string, tags: [[:string], default: []])
  end

  def assert_invalid(message, spec)
    error = assert_raises(ArgumentError, spec.inspect) { Model.define(ok: :string, x: spec) }
    assert_equal "x: #{message}", error.message
  end

  def default_of(spec)
    Model.define(x: spec).from_json({}).x
  end

  def test_define_rejects_unknown_types_at_any_depth
    assert_invalid "unknown type :integrs", :integrs
    assert_invalid "unknown type :integrs", [:integrs, {optional: true}]
    assert_invalid "unknown type :integrs", [[:integrs], {default: []}]
    assert_invalid "unknown type :integrs", [[[:integrs]]]
    assert_invalid 'unknown type "integer"', "integer"
    assert_invalid "unknown type nil", nil
  end

  def test_define_rejects_classes_that_are_not_models
    assert_invalid "Integer isn't a model", Integer
    assert_invalid "String isn't a model", [[String], {optional: true}]
    plain_data = Data.define(:name)
    assert_invalid "#{plain_data.inspect} isn't a model", plain_data
  end

  def test_define_rejects_list_types_without_exactly_one_element
    assert_invalid "a list type needs exactly one element, got []", [[], {optional: true}]
    assert_invalid "a list type needs exactly one element, got []", [[]]
    assert_invalid "a list type needs exactly one element, got [:integer, :string]", [[:integer, :string], {default: []}]
  end

  def test_define_rejects_malformed_specs
    [[], [:integer, :string], [:integer, nil], [:integer, {optional: true}, :extra]].each do |spec|
      assert_invalid "expected a type or [type, options], got #{spec.inspect}", spec
    end
    assert_invalid "unknown type #{{optional: true}.inspect}", [{optional: true}]
  end

  def test_define_rejects_unknown_options
    assert_invalid "unknown options [:form, :defualt]", [:integer, {form: :steamid, defualt: 1}]
    assert_invalid 'unknown options ["optional"]', [:integer, {"optional" => true}]
  end

  def test_define_rejects_from_paths_that_are_not_symbols
    ["steamid", nil, [], [:stats, "level"], [%i[stats level]], 1].each do |from|
      assert_invalid "from must be a Symbol or a list of Symbols, got #{from.inspect}", [:integer, {from: from}]
    end
  end

  def test_define_rejects_defaults_of_another_type
    assert_invalid "invalid default: expected an Integer, got String", [:integer, {default: "abc"}]
    assert_invalid "invalid default: expected a list, got Integer", [[:integer], {default: 1}]
    assert_invalid "invalid default: expected an Integer, got String", [[:integer], {default: [1, "abc"]}]
    assert_invalid "invalid default: expected an object, got Integer", [@item, {default: 1}]
    assert_invalid "invalid default: name: missing key :name", [@item, {default: {}}]
  end

  def test_define_rejects_an_empty_list_as_the_default_of_a_model
    assert_invalid "invalid default: expected an object, got Array", [@item, {default: []}]
  end

  def test_an_invalid_declarations_backtrace_starts_at_the_model
    line = __LINE__ + 1
    error = assert_raises(ArgumentError) { Model.define(x: :integrs) }

    assert_match(/\A#{Regexp.escape(__FILE__)}:#{line}:/, error.backtrace.first)
  end

  def test_errors_in_the_class_body_are_left_alone
    error = assert_raises(ArgumentError) { Model.define(x: :integer) { raise ArgumentError, "mine" } }

    assert_equal "mine", error.message
  end

  def test_bare_and_wrapped_list_types_are_the_same_list
    [[:integer], [[:integer]], [[:integer], {}]].each do |spec|
      assert_equal [1, 2], Model.define(nums: spec).from_json({nums: [1, "2"]}).nums
    end
    assert_equal ["hat"], Model.define(items: [[@item]]).from_json({items: [{name: "hat"}]}).items.map(&:name)
  end

  def test_lists_of_lists
    [[[[:integer]]], [[[:integer]], {optional: true}]].each do |spec|
      assert_equal [[1], [2]], Model.define(nums: spec).from_json({nums: [[1], ["2"]]}).nums
    end
  end

  def test_changing_the_declarations_arrays_later_does_not_change_the_model
    type = [:integer]
    path = %i[stats levels]
    model = Model.define(levels: [type, {from: path}])
    type[0] = :bogus
    path.clear

    assert_equal [9], model.from_json({stats: {levels: ["9"]}}).levels
  end

  def test_defaults_are_converted_to_the_type
    assert_equal 5, default_of([:integer, {default: "5"}])
    assert_equal false, default_of([:boolean, {default: 0}])
    assert_equal [1, 2], default_of([[:integer], {default: ["1", 2]}])
    assert_equal @item.new(name: "hat", tags: []), default_of([@item, {default: {name: "hat"}}])
    assert_nil default_of([:integer, {optional: true, default: nil}])
  end

  def test_defaults_can_be_instances_of_the_model
    hat = @item.new(name: "hat", tags: [])

    assert_equal hat, default_of([@item, {default: hat}])
    assert_equal [hat, hat], default_of([[@item], {default: [hat, {name: "hat"}]}])
  end

  def test_defaults_are_frozen_all_the_way_down_without_touching_the_callers_objects
    name = +"hat"
    tags = [+"a"]
    list = [{name: name, tags: tags}, @item.new(name: name, tags: tags)]
    built = default_of([[@item], {default: list}])
    name << "!"
    tags << "b"
    list.clear

    assert_equal [@item.new(name: "hat", tags: ["a"])] * 2, built
    assert_predicate built, :frozen?
    built.each { |item| assert [item.name, item.tags, item.tags.first].all?(&:frozen?) }
    refute_predicate name, :frozen?
  end

  def test_the_default_is_converted_once_and_shared_between_instances
    model = Model.define(x: [[:integer], default: ["5"]])

    assert_equal [5], model.from_json({}).x
    assert_same model.from_json({}).x, model.from_json({x: nil}).x
  end
end
