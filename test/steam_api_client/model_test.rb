require "test_helper"
require "pp"

class ModelTest < SteamApiClient::Test
  Model = SteamApiClient::Model

  def setup
    @item = Model.define(name: :string, count: [:integer, optional: true])
    @player = Model.define(
      steam_id: [:integer, from: :steamid],
      persona_name: [:string, from: :personaname],
      level: [:integer, from: %i[stats level], optional: true],
      tags: [[:string], default: []],
      items: [[@item], optional: true],
      best: [@item, optional: true]
    )
  end

  def assert_model_error(message, &block)
    error = assert_raises(Model::Error, &block)
    assert_equal message, error.message
  end

  def test_define_builds_a_data_class_with_the_fields_as_members
    assert_includes @player.ancestors, Data
    assert_equal %i[steam_id persona_name level tags items best], @player.members
  end

  def test_define_keeps_the_blocks_methods
    klass = Model.define(name: :string) do
      define_method(:shout) { name.upcase }
    end

    assert_equal "GABEN", klass.from_json({name: "gaben"}).shout
  end

  def test_from_json_renames_steams_keys_follows_paths_and_builds_nested_models
    player_json = {
      steamid: "76561197960435530", personaname: "Robin", stats: {level: 9}, tags: ["a"],
      items: [{name: "hat"}], best: {name: "cap", count: "2"}, ignored: true
    }
    expected = @player.new(
      steam_id: 76561197960435530, persona_name: "Robin", level: 9, tags: ["a"],
      items: [@item.new(name: "hat", count: nil)], best: @item.new(name: "cap", count: 2)
    )

    assert_equal expected, @player.from_json(player_json)
  end

  def test_from_json_uses_nil_or_the_default_for_optional_fields_left_out_or_null
    assert_attributes @player.from_json({steamid: 1, personaname: "x"}), level: nil, tags: [], items: nil, best: nil
    assert_attributes @player.from_json({steamid: 1, personaname: "x", tags: nil, stats: {}}), level: nil, tags: []
  end

  def test_from_json_lets_nil_through_required_fields
    assert_nil @player.from_json({steamid: nil, personaname: "x"}).steam_id
  end

  def test_from_json_reads_an_empty_array_where_an_object_is_expected_as_none
    assert_nil @player.from_json({steamid: 1, personaname: "x", best: []}).best
  end

  def test_from_json_raises_naming_the_field_when_a_required_key_is_missing
    assert_model_error("persona_name: missing key :personaname") { @player.from_json({steamid: 1}) }
  end

  def test_from_json_raises_with_the_path_to_a_nested_invalid_value
    assert_model_error("items: name: expected a String, got Hash") do
      @player.from_json({steamid: 1, personaname: "x", items: [{name: "a"}, {name: {}}]})
    end
  end

  def test_from_json_raises_when_the_json_is_not_an_object
    assert_model_error("expected an object, got Array") { @player.from_json([1]) }
    assert_model_error("tags: expected a list, got String") { @player.from_json({steamid: 1, personaname: "x", tags: "a"}) }
  end

  def test_from_json_never_shows_the_invalid_value_itself
    assert_model_error("steam_id: expected an Integer, got String") { @player.from_json({steamid: "Robin Walker", personaname: "x"}) }
  end

  # Steam often sends numbers as strings, so scalars convert, but anything that
  # can't be converted raises instead of passing through
  def cast(type, value) = Model.cast(type, value)

  def assert_cast_fails(type, value)
    assert_raises(Model::Error, "#{type.inspect} from #{value.inspect}") { cast(type, value) }
  end

  def test_cast_converts_integers_from_numeric_strings_too
    assert_equal [17, 17, -3], [cast(:integer, 17), cast(:integer, "17"), cast(:integer, "-3")]
    ["seventeen", 1.5, true].each { |value| assert_cast_fails(:integer, value) }
  end

  def test_cast_converts_floats_from_integers_and_numeric_strings_too
    assert_equal [49.6, 5.099999904632568, 3.0, 1.0e-05, 2500.0, 1.5, 0.5],
      [cast(:float, "49.6"), cast(:float, 5.099999904632568), cast(:float, 3),
        cast(:float, "1e-05"), cast(:float, "2.5E+3"), cast(:float, "+1.5"), cast(:float, ".5")]
    assert_kind_of Float, cast(:float, 3)
    ["n/a", "0x1", "1_000", " 1.5 ", "1e", "."].each { |value| assert_cast_fails(:float, value) }
  end

  def test_cast_keeps_numbers_as_steam_sends_them_for_number
    assert_equal [26580, 0.5, 7, 7.5, 1.0e-05],
      [cast(:number, 26580), cast(:number, 0.5), cast(:number, "7"), cast(:number, "7.5"), cast(:number, "1e-05")]
    assert_kind_of Integer, cast(:number, "7")
    assert_kind_of Float, cast(:number, "1e-05")
    ["x", "0x1", "1_000", " 1.5 "].each { |value| assert_cast_fails(:number, value) }
  end

  def test_cast_converts_numbers_to_strings
    assert_equal %w[a 1], [cast(:string, "a"), cast(:string, 1)]
    assert_cast_fails(:string, {name: "x"})
  end

  def test_cast_accepts_true_false_and_steams_0_1_flags_as_booleans
    assert_equal [true, false, true, false], [cast(:boolean, true), cast(:boolean, false), cast(:boolean, 1), cast(:boolean, 0)]
    ["yes", 2].each { |value| assert_cast_fails(:boolean, value) }
  end

  def test_cast_converts_each_element_of_a_list
    assert_equal [1, 2], cast([:integer], ["1", 2])
  end

  def test_cast_leaves_null_items_out_of_lists
    assert_equal [1, 2], cast([:integer], [1, nil, "2"])
    assert_equal [true, false], cast([:boolean], [true, nil, false])
    assert_equal [@item.new(name: "hat", count: nil)], cast([@item], [{name: "hat"}, nil, []])
  end

  def test_cast_lets_nil_through_every_type
    [:integer, :float, :number, :string, :boolean, [:integer], @item].each { |type| assert_nil cast(type, nil) }
  end

  def test_cast_rejects_unknown_types
    error = assert_raises(ArgumentError) { cast(:date, "x") }
    assert_match(/unknown type :date/, error.message)
  end

  def test_to_h_converts_nested_models_and_lists_into_plain_hashes
    built = @player.from_json({steamid: 1, personaname: "x", items: [{name: "hat"}], best: {name: "cap"}})

    assert_equal(
      {steam_id: 1, persona_name: "x", level: nil, tags: [], items: [{name: "hat", count: nil}], best: {name: "cap", count: nil}},
      built.to_h
    )
  end

  def test_fields_are_public_and_frozen
    assert_equal %i[steam_id persona_name level tags items best], @player.fields.keys
    assert_predicate @player.fields, :frozen?
    assert_equal @item, @player.fields[:best].type
  end

  def test_fields_compare_by_value
    assert_equal Model.define(level: [:string, from: %i[stats level]]).fields[:level],
      Model.define(level: [:string, from: %i[stats level]]).fields[:level]
    refute_equal Model.define(level: :string).fields[:level], Model.define(level: :integer).fields[:level]
  end

  def test_field_with_runs_the_same_checks_and_frozen_copies_as_new
    field = Model.define(level: :string).fields[:level]

    assert field.with(default: "x").optional
    path = %i[a]
    assert_predicate field.with(path: path).path, :frozen?
    assert_equal "x", field.with(path: %i[a], default: "x").read({})
  end

  def test_fields_and_their_paths_and_types_are_frozen_copies
    path, type = %i[stats level], [:string]
    field = SteamApiClient::Model.define(level: [type, from: path]).fields[:level]
    path << :extra
    type << :integer

    assert_equal ["a"], field.read({stats: {level: ["a"]}})
    assert_equal [:string], field.type
    [field, field.type, field.path].each { |value| assert_predicate value, :frozen? }
  end

  def test_serializes_as_json_from_to_h
    built = @player.from_json({steamid: 1, personaname: "x", items: [{name: "hat"}], best: {name: "cap"}})

    assert_equal built.to_h, built.as_json
    assert_equal built.to_h.to_json, built.to_json
    assert_equal built.to_h.to_json, JSON.generate(built)
  end

  def test_inspect_is_bounded
    built = @item.from_json({name: "x" * 5000, count: 1})

    assert_operator built.inspect.length, :<=, SteamApiClient::Model::INSPECT_LIMIT
    assert_includes built.inspect, "name="
    assert_includes built.inspect, "..."
  end

  def test_pretty_print_is_bounded_like_inspect
    built = @item.from_json({name: "x" * 5000, count: 1})
    tags = Model.define(tags: [[:string], default: []]).from_json({tags: Array.new(100) { "tag" }})

    assert_operator built.pretty_inspect.length, :<=, SteamApiClient::Model::INSPECT_LIMIT + 1
    assert_includes built.pretty_inspect, "name="
    assert_operator tags.pretty_inspect.length, :<=, SteamApiClient::Model::INSPECT_LIMIT + 1
    assert_includes tags.pretty_inspect, "..."
  end

  def test_to_s_uses_the_bounded_inspect_output
    built = @item.from_json({name: "x" * 5000, count: 1})

    assert_equal built.inspect, built.to_s
    assert_equal "model: #{built.inspect}", "model: #{built}"
    assert_operator built.to_s.length, :<=, SteamApiClient::Model::INSPECT_LIMIT
  end

  def test_inspect_shortens_long_lists_and_caps_the_whole_output
    tags = Model.define(tags: [[:string], default: []])
    assert_includes tags.from_json({tags: %w[a b c d e f]}).inspect, "..."

    many = Model.define(**Array.new(100) { |index| [:"field_#{index}", :string] }.to_h)
    built = many.from_json(Array.new(100) { |index| [:"field_#{index}", "x"] }.to_h)
    assert_operator built.inspect.length, :<=, SteamApiClient::Model::INSPECT_LIMIT
    assert built.inspect.end_with?("...")
  end

  def test_subclasses_inherit_the_fields_and_build_themselves_from_json
    named = Class.new(@item) { def label = "#{name} x#{count}" }
    built = named.from_json({name: "hat", count: "2"})

    assert_equal @item.fields, named.fields
    assert_kind_of named, built
    assert_equal "hat x2", built.label
  end

  def test_returned_strings_and_lists_are_frozen_recursively
    built = @player.from_json({steamid: 1, personaname: +"Robin", tags: [+"a"], items: [{name: +"hat"}]})
    numeric_string = cast(:string, 1)

    assert_predicate built.persona_name, :frozen?
    assert_predicate built.tags, :frozen?
    assert_predicate built.tags.first, :frozen?
    assert_predicate built.items, :frozen?
    assert_predicate built.items.first.name, :frozen?
    assert_predicate numeric_string, :frozen?
    assert_raises(FrozenError) { built.persona_name << " x" }
    assert_raises(FrozenError) { built.tags << "b" }

    hash = built.to_h
    assert_equal({steam_id: 1, persona_name: "Robin", level: nil, tags: ["a"], items: [{name: "hat", count: nil}], best: nil}, hash)
    refute_predicate hash, :frozen?
    hash[:tags] << "b"
  end

  def test_builds_frozen_values_with_value_equality_and_pattern_matching
    built = @item.from_json({name: "hat", count: 1})

    assert_predicate built, :frozen?
    assert_equal @item.from_json({name: "hat", count: "1"}), built
    assert_equal({name: "hat"}, built.deconstruct_keys([:name]))
    matched = case built
    in {name: "hat", count: Integer} then true
    end
    assert_equal true, matched
  end
end
