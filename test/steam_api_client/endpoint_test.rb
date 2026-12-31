require "test_helper"

class EndpointTest < SteamApiClient::Test
  Endpoint = SteamApiClient::Endpoint
  Param = Endpoint::Param

  def setup
    @endpoint = Endpoint.new(
      :example, "IExample/GetThing/v1/",
      returns: :integer, at: %i[response level],
      params: {
        steamid: Param.integer,
        appids: Param.integer_list,
        flag: Param.boolean(default: false),
        relationship: Param.string(default: "all", allowed: %w[all friend]),
        country_code: Param.string(as: :cc, default: "US"),
        tags: Param.string_list(default: [])
      }
    )
  end

  def assert_argument_error(message, &block)
    error = assert_raises(ArgumentError, &block)
    message.is_a?(Regexp) ? assert_match(message, error.message) : assert_equal(message, error.message)
  end

  def test_query_converts_the_params_applying_defaults_and_renames_in_declaration_order
    assert_equal({steamid: 1, appids: "440,570", flag: false, relationship: "all", cc: "US", tags: ""},
      @endpoint.query(steamid: 1, appids: [440, "570"]))
  end

  def test_query_leaves_out_params_with_a_nil_default_unless_given
    endpoint = SteamApiClient::Endpoint.new(:news, "ISteamNews/GetNewsForApp/v0002/", returns: :integer, params: {enddate: Param.integer(default: nil)})

    assert_equal({}, endpoint.query({}))
    assert_equal({}, endpoint.query(enddate: nil))
    assert_equal({enddate: 0}, endpoint.query(enddate: 0))
  end

  def test_query_coerces_numeric_strings_to_integers
    assert_equal({steamid: 76561197960435530, appids: "1"}, @endpoint.query(steamid: "76561197960435530", appids: ["1"]).slice(:steamid, :appids))
  end

  def test_query_joins_string_lists
    assert_equal "basic,price_overview", @endpoint.query(steamid: 1, appids: [1], tags: %w[basic price_overview])[:tags]
  end

  def test_query_raises_like_ruby_when_required_keywords_are_missing
    assert_argument_error("missing keyword: :steamid") { @endpoint.query(appids: [1]) }
    assert_argument_error("missing keywords: :steamid, :appids") { @endpoint.query({}) }
  end

  def test_query_raises_like_ruby_on_unknown_keywords
    assert_argument_error("unknown keyword: :steam_id") { @endpoint.query(steamid: 1, appids: [1], steam_id: 2) }
  end

  def test_query_raises_on_values_that_do_not_convert
    assert_argument_error(/steamid must be an Integer, got "abc"/) { @endpoint.query(steamid: "abc", appids: [1]) }
    assert_argument_error(/steamid must be an Integer, got nil/) { @endpoint.query(steamid: nil, appids: [1]) }
    assert_argument_error(/steamid must be an Integer, got 1.5/) { @endpoint.query(steamid: 1.5, appids: [1]) }
    assert_argument_error(/flag must be true or false, got "yes"/) { @endpoint.query(steamid: 1, appids: [1], flag: "yes") }
    assert_argument_error(/relationship must be a String, got 3/) { @endpoint.query(steamid: 1, appids: [1], relationship: 3) }
    assert_argument_error(/appids must be an Array, got 440/) { @endpoint.query(steamid: 1, appids: 440) }
  end

  def test_query_only_allows_the_listed_values
    assert_argument_error('relationship must be one of "all", "friend", got "enemy"') do
      @endpoint.query(steamid: 1, appids: [1], relationship: "enemy")
    end
  end

  def test_param_rejects_unknown_types
    assert_argument_error(/type must be one of/) { Param.new(:float) }
  end

  def test_param_is_required_without_a_default
    assert_predicate Param.integer, :required?
    refute_predicate Param.integer(default: nil), :required?
  end

  def test_param_compares_by_value_and_is_frozen
    param = Param.string(default: "US", allowed: %w[US GB])

    assert_equal Param.string(default: "US", allowed: %w[US GB]), param
    refute_equal Param.string(default: "US", allowed: %w[US FR]), param
    assert_predicate param, :frozen?
  end

  def test_param_with_runs_the_same_checks_and_frozen_copies_as_new
    assert_raises(ArgumentError) { Param.integer(max: 5).with(min: 10) }
    allowed = %w[US GB]
    assert_equal Param.string(allowed: allowed), Param.string.with(allowed: allowed)
    assert_predicate Param.string.with(allowed: allowed).allowed, :frozen?
  end

  def test_param_limits_the_size_of_lists_with_max
    ids = Param.integer_list(max: 3)

    assert_equal "1,2,3", ids.convert(:steamids, [1, 2, 3])
    assert_argument_error("steamids must have at most 3 items, got 4") { ids.convert(:steamids, [1, 2, 3, 4]) }
    assert_equal "", Param.string_list(max: 1).convert(:tags, [])
  end

  def test_param_rejects_commas_inside_list_items
    assert_argument_error('tags items must not contain commas (Steam separates items with them), got "basic,price_overview"') do
      @endpoint.query(steamid: 1, appids: [1], tags: ["platforms", "basic,price_overview"])
    end
    assert_argument_error(/tags items must not contain commas/) { @endpoint.query(steamid: 1, appids: [1], tags: [:"a,b"]) }
  end

  def test_param_is_public_but_key_path_and_model_internals_are_private
    assert SteamApiClient::Endpoint.const_defined?(:Param)
    assert_raises(NameError) { SteamApiClient::Endpoint::KeyPath }
    assert_raises(NameError) { SteamApiClient::Model::Field }
    assert_raises(NameError) { SteamApiClient::Model::Scalars }
    assert_raises(NameError) { SteamApiClient::Model::ClassMethods }
    assert_raises(NameError) { SteamApiClient::Model::InstanceMethods }
  end

  def test_param_keeps_frozen_copies_of_its_allowed_values_and_default
    allowed = [+"all", +"friend"]
    default = [+"basic"]
    param = Param.string_list(default: default, allowed: allowed)
    allowed << "enemy"
    default.first << ",platforms"

    assert_equal [%w[all friend], ["basic"]], [param.allowed, param.default]
    [param.allowed, param.allowed.first, param.default, param.default.first].each { |value| assert_predicate value, :frozen? }
  end

  def test_query_sends_an_indexed_list_as_one_param_per_item
    endpoint = Endpoint.new(:x, "I/M/v1/", returns: :integer, params: {
      ids: Param.indexed_integer_list(as: :appids_filter, default: nil), flag: Param.boolean(default: false)
    })

    assert_equal({"appids_filter[0]": 440, "appids_filter[1]": 570, flag: false}, endpoint.query(ids: [440, "570"]))
    assert_equal({flag: false}, endpoint.query({}))
    assert_equal({flag: false}, endpoint.query(ids: nil))
  end

  # Without items nothing would be sent, and Steam would answer as if there were no filter
  def test_indexed_lists_reject_an_empty_list
    param = Param.indexed_integer_list(default: nil)

    assert_argument_error("ids must have at least 1 item, got 0") { param.convert(:ids, []) }
  end

  def test_indexed_lists_check_their_items_and_size
    param = Param.indexed_integer_list(max: 2)

    assert_argument_error("ids must be an Array, got 440") { param.convert(:ids, 440) }
    assert_argument_error('ids must be an Integer, got "x"') { param.convert(:ids, ["x"]) }
    assert_argument_error("ids must have at most 2 items, got 3") { param.convert(:ids, [1, 2, 3]) }
  end

  def test_param_only_takes_min_and_max_for_lists
    assert_argument_error("max is only for lists, not :integer") { Param.integer(max: 1) }
    assert_argument_error("min is only for lists, not :integer") { Param.integer(min: 1) }
  end

  def test_param_rejects_bounds_that_are_not_positive_integers
    [0, -1, 1.5, "1"].each do |bad|
      assert_argument_error("min must be a positive Integer, got #{bad.inspect}") { Param.integer_list(min: bad) }
      assert_argument_error("max must be a positive Integer, got #{bad.inspect}") { Param.integer_list(max: bad) }
    end
  end

  def test_param_rejects_min_greater_than_max
    assert_argument_error("min must not be greater than max, got min 5 and max 2") { Param.integer_list(min: 5, max: 2) }
  end

  def test_param_requires_at_least_min_items
    ids = Param.integer_list(min: 2)

    assert_equal "1,2", ids.convert(:steamids, [1, 2])
    assert_argument_error("steamids must have at least 2 items, got 1") { ids.convert(:steamids, [1]) }
  end

  def test_query_checks_allowed_ranges
    endpoint = Endpoint.new(:x, "I/M/v1/", returns: :integer, params: {n: Param.integer(allowed: 1..10)})

    assert_equal({n: 10}, endpoint.query(n: 10))
    assert_argument_error("n must be between 1 and 10, got 11") { endpoint.query(n: 11) }
  end

  def test_key_is_needed_unless_told_otherwise
    assert_equal true, @endpoint.key?
    assert_equal false, Endpoint.new(:x, "I/M/v1/", returns: :integer, key: false).key?
  end

  def test_api_is_the_web_api_by_default_or_the_storefront
    assert_equal :web, @endpoint.api
    assert_equal :store, Endpoint.new(:x, "appdetails/", api: :store, returns: :integer).api
  end

  def test_api_rejects_other_apis
    assert_argument_error(/api must be :web or :store/) { Endpoint.new(:x, "x/", api: :community, returns: :integer) }
  end

  def test_result_reads_the_result_at_its_path
    assert_equal 7, @endpoint.result({response: {level: "7"}})
  end

  def test_result_is_nil_when_steam_leaves_it_out_or_sends_an_empty_object
    assert_nil @endpoint.result({})
    assert_nil @endpoint.result({response: {}})
  end

  def test_result_is_empty_for_lists_steam_leaves_out
    list = Endpoint.new(:x, "I/M/v1/", returns: [:integer], at: %i[response ids])

    assert_equal [], list.result({response: {}})
    assert_equal [1, 2], list.result({response: {ids: ["1", 2]}})
  end

  def test_result_returns_a_frozen_empty_list_for_lists_steam_leaves_out
    list = Endpoint.new(:x, "I/M/v1/", returns: [:integer], at: %i[response ids])

    assert_predicate list.result({response: {}}), :frozen?
  end

  def test_result_leaves_null_items_out_of_lists
    list = Endpoint.new(:x, "I/M/v1/", returns: [:integer], at: %i[response ids])

    assert_equal [1, 2], list.result({response: {ids: [1, nil, 2]}})
  end

  def test_result_accepts_a_callable_instead_of_a_path
    first = Endpoint.new(:x, "x/", returns: :string, at: ->(json) { json.values.first })

    assert_equal "a", first.result({anything: "a"})
  end

  def test_result_raises_when_the_path_goes_through_something_that_is_not_an_object
    error = assert_raises(SteamApiClient::Model::Error) { @endpoint.result({response: [1]}) }
    assert_equal "expected an object at :level, got Array", error.message
  end

  def test_is_frozen
    assert_predicate @endpoint, :frozen?
    assert_predicate @endpoint.params, :frozen?
    assert_predicate @endpoint.at, :frozen?
  end

  def test_leaves_the_arguments_it_was_given_unfrozen
    path, params, returns = +"I/M/v1/", {appid: Param.integer}, [:integer]
    endpoint = Endpoint.new(:x, path, returns: returns, params: params)
    path << "?x"
    params[:extra] = Param.integer
    returns << :string

    assert_equal ["I/M/v1/", [:appid], [:integer]], [endpoint.path, endpoint.params.keys, endpoint.returns]
    assert_predicate endpoint.returns, :frozen?
  end
end

class EndpointsTest < SteamApiClient::Test
  ALL = SteamApiClient::Endpoints::ALL

  def test_declares_every_endpoint_the_client_exposes_by_name
    expected = %i[
      app_details app_dlc app_global_achievements app_list app_news app_schema featured
      featured_categories game_current_players package_details player_achievements player_badges
      player_bans player_followed_games player_friends player_game_stats player_level
      player_owned_games player_recent_games player_steamid player_summaries player_wishlist
      player_wishlist_count store_search
    ]

    assert_equal expected.sort, ALL.keys.sort
    ALL.each { |name, endpoint| assert_equal name, endpoint.name }
  end

  def test_cannot_be_changed_through_their_readers
    ALL.each_value do |endpoint|
      assert_predicate endpoint.returns, :frozen? if endpoint.returns.is_a?(Array)
      endpoint.params.each_value do |param|
        [param.allowed, param.default].grep(Array).each { |list| assert_predicate list, :frozen?, endpoint.name }
      end
    end
    assert_raises(FrozenError) { ALL[:player_friends].params[:relationship].allowed << "enemy" }
    assert_nil ALL[:app_details].params[:filters].default
  end

  def test_only_uses_the_api_key_where_steam_needs_it
    keyless = ALL.values.reject(&:key?).map(&:name)
    expected = %i[
      app_details app_dlc app_global_achievements app_news featured featured_categories
      game_current_players package_details player_followed_games player_wishlist player_wishlist_count store_search
    ]

    assert_equal expected.sort, keyless.sort
  end
end

class RequestorTest < SteamApiClient::Test
  def client = @client ||= SteamApiClient::Client.new(api_token: "test-key")

  def test_is_what_the_client_exposes_for_every_endpoint
    SteamApiClient::Endpoints::ALL.each do |name, endpoint|
      requestor = client.public_send(name)

      assert_kind_of SteamApiClient::Requestor, requestor
      assert_same endpoint, requestor.endpoint
    end
  end

  def test_keeps_one_requestor_per_endpoint_and_client
    assert_same client.player_level, client.player_level
  end

  def test_only_takes_keyword_arguments
    assert_raises(ArgumentError) { client.player_level.retrieve(1) }
  end

  def test_shows_its_endpoint_in_inspect_not_the_client
    assert_equal "#<SteamApiClient::Requestor player_level IPlayerService/GetSteamLevel/v0001/>", client.player_level.inspect
    assert_equal client.player_level.inspect, client.player_level.pretty_inspect.chomp
  end

  def test_can_be_stubbed_with_a_singleton_method
    requestor = client.player_level
    requestor.define_singleton_method(:retrieve) { |**| 42 }

    assert_equal 42, requestor.retrieve
  end
end
