require "test_helper"

class ResponseTest < SteamApiClient::Test
  RawResponse = Struct.new(:status, :body, :success) do
    def success? = success
  end

  def endpoint = SteamApiClient::Endpoints::ALL[:player_level]

  def response_for(body = '{"response":{"player_level":"9"}}', success: true, request: Object.new)
    SteamApiClient::Response.new(raw_response: RawResponse.new(status: 200, body: body, success: success), endpoint: endpoint, request: request)
  end

  def test_sets_the_raw_response_endpoint_and_request
    raw = RawResponse.new(status: 200, body: "{}")
    request = Object.new
    response = SteamApiClient::Response.new(raw_response: raw, endpoint: endpoint, request: request)

    assert_same raw, response.instance_variable_get(:@raw_response)
    assert_same endpoint, response.instance_variable_get(:@endpoint)
    assert_same request, response.request
  end

  def test_fail_is_true_if_the_response_is_not_successful
    assert_equal true, response_for(success: false).fail?
  end

  def test_fail_is_false_if_the_response_is_successful
    assert_equal false, response_for(success: true).fail?
  end

  def test_status_code_returns_the_http_status_code
    assert_equal 200, response_for.status_code
  end

  def test_to_h_parses_the_response_body_as_json
    assert_equal({response: {player_level: "9"}}, response_for.to_h)
  end

  def test_to_h_returns_an_empty_hash_if_the_body_is_not_json
    assert_equal({}, response_for("not json").to_h)
  end

  def test_json_returns_steams_json_untouched
    assert_equal({response: {player_level: "9"}}, response_for.json)
  end

  def without_json_calls
    originals = %i[generate parse].to_h { |name| [name, JSON.method(name)] }
    originals.each_key { |name| JSON.define_singleton_method(name) { |*| flunk "JSON.#{name} should not be called" } }
    yield
  ensure
    originals.each { |name, method| JSON.define_singleton_method(name, method) }
  end

  def test_json_accepts_a_body_already_parsed_by_faraday_json_middleware
    body = {"response" => {"player_level" => "9", "items" => [{"name" => "hat", "tags" => ["a"]}]}}

    without_json_calls do
      assert_equal({response: {player_level: "9", items: [{name: "hat", tags: ["a"]}]}}, response_for(body).json)
    end
  end

  def test_to_h_accepts_a_body_already_parsed_by_faraday_json_middleware
    body = {"response" => {"player_level" => "9"}}

    assert_equal({response: {player_level: "9"}}, response_for(body).to_h)
  end

  def test_json_raises_a_response_parse_error_when_the_body_is_not_a_json_object
    assert_raises(SteamApiClient::Errors::ResponseParseError) { response_for("[1]").json }
  end

  def test_result_builds_the_endpoints_result
    assert_equal 9, response_for.result
  end

  def test_result_keeps_the_last_value_of_duplicate_keys
    assert_equal 2, response_for('{"response":{"player_level":1,"player_level":2}}').result
  end

  def test_result_raises_a_response_parse_error_caused_by_the_json_error
    response = response_for("<html>Oops</html>")

    error = assert_raises(SteamApiClient::Errors::ResponseParseError) { response.result }
    assert_kind_of JSON::ParserError, error.cause
    assert_same response, error.response
  end

  def test_result_raises_a_response_parse_error_when_the_json_is_not_an_object
    assert_raises(SteamApiClient::Errors::ResponseParseError) { response_for("[]").result }
  end

  def test_result_raises_a_response_parse_error_caused_by_the_model_error_without_the_payload
    error = assert_raises(SteamApiClient::Errors::ResponseParseError) do
      response_for('{"response":{"player_level":"secret_payload"}}').result
    end

    assert_kind_of SteamApiClient::Model::Error, error.cause
    assert_includes error.message, "player_level"
    assert_includes error.message, "200"
    [error.message, error.cause.message, error.full_message].each { |text| refute_includes text, "secret_payload" }
  end
end
