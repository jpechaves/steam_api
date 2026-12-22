require "test_helper"
require "open3"
require "rbconfig"

class ModelsTest < SteamApiClient::Test
  MODELS = File.expand_path("../../lib/steam_api_client/models", __dir__)

  # Requires the file in a new Ruby without gems or Bundler, where nothing else of the
  # gem is loaded, then builds every model it defines and serializes one. -w also reports circular requires.
  SCRIPT = <<~RUBY
    require ARGV.first

    models = SteamApiClient.constants.map { |name| SteamApiClient.const_get(name) }.grep(Class)
    models.each do |model|
      model.from_json({})
    rescue SteamApiClient::Model::Error
      # A required field: the model itself works
    end
    raise "to_json doesn't work" unless SteamApiClient::Model.define(id: :integer).new(id: 1).to_json == '{"id":1}'
    raise "Scalars isn't loaded" unless SteamApiClient::Model.cast(:integer, "1") == 1
    print SteamApiClient.constants.sort.join(" ")
  RUBY

  def require_alone(file)
    env = {"RUBYOPT" => nil, "RUBYLIB" => nil}
    Open3.capture3(env, RbConfig.ruby, "--disable-gems", "-w", "-e", SCRIPT, file)
  end

  Dir[File.join(MODELS, "*.rb")].sort.each do |file|
    name = File.basename(file, ".rb")

    define_method(:"test_#{name}_can_be_required_alone") do
      output, errors, status = require_alone(file)

      assert_empty errors
      assert_predicate status, :success?
      constant = {"base" => "Model", "shared" => "Price"}.fetch(name) { name.split("_").map(&:capitalize).join }
      assert_includes output.split, constant
    end
  end

  def test_every_model_file_is_loaded_with_the_gem
    missing = Dir[File.join(MODELS, "*.rb")].map { |file| File.realpath(file) } - $LOADED_FEATURES

    assert_empty missing
  end

  # Each endpoint's price keeps the members it had before they shared a type
  PRICES = {
    SteamApiClient::AppDetails::Price => %i[currency initial final discount_percent initial_formatted final_formatted],
    SteamApiClient::AppDlc::Price => %i[currency initial final discount_percent],
    SteamApiClient::PackageDetails::Price => %i[currency initial final discount_percent individual],
    SteamApiClient::StoreSearchResult::Price => %i[currency initial final]
  }.freeze

  PRICES.each do |price, members|
    label = price.name.split("::")[1]

    define_method(:"test_#{label}_price_keeps_its_name_members_and_hash") do
      values = {currency: "USD", initial: 999, final: 499}
      built = price.from_json(values)

      assert_equal "SteamApiClient::#{label}::Price", price.name
      assert_equal members, price.members
      assert_equal members.to_h { |member| [member, values[member]] }, built.to_h
      assert_equal built.to_h, built.deconstruct_keys(nil)
    end

    define_method(:"test_#{label}_price_is_a_price_with_every_reader") do
      built = price.from_json({currency: "USD", initial: 999, final: 499})

      assert_kind_of SteamApiClient::Price, built
      assert_attributes built,
        currency: "USD", initial: 999, final: 499,
        discount_percent: nil, initial_formatted: nil, final_formatted: nil, individual: nil
    end

    define_method(:"test_#{label}_price_reads_an_empty_object_as_nil_and_requires_the_common_fields") do
      assert_nil price.from_json({})
      %i[currency initial final].each do |field|
        json = {currency: "USD", initial: 999, final: 499}.except(field)
        error = assert_raises(SteamApiClient::Model::Error) { price.from_json(json) }
        assert_equal "#{field}: missing key #{field.inspect}", error.message
      end
    end
  end

  def test_a_price_cant_be_defined_with_an_unknown_extra
    assert_raises(KeyError) { SteamApiClient::Price.define(:discount) }
  end

  def test_the_old_names_of_the_shared_models_still_work
    assert_same SteamApiClient::Platforms, SteamApiClient::AppDetails::Platforms
    assert_same SteamApiClient::ReleaseDate, SteamApiClient::AppDetails::ReleaseDate
    assert_equal "SteamApiClient::Platforms", SteamApiClient::Platforms.name
    assert_equal "SteamApiClient::ReleaseDate", SteamApiClient::ReleaseDate.name
  end

  def test_the_game_lists_keep_their_names_and_counts
    assert_equal "SteamApiClient::OwnedGames", SteamApiClient::OwnedGames.name
    assert_equal %i[game_count games], SteamApiClient::OwnedGames.members
    assert_equal "SteamApiClient::RecentGames", SteamApiClient::RecentGames.name
    assert_equal %i[total_count games], SteamApiClient::RecentGames.members
  end
end
