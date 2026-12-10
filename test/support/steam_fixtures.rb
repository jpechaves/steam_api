# Real Steam API responses, anonymized and trimmed (see test/fixtures/steam/README.md)
module SteamFixtures
  DIR = File.expand_path("../fixtures/steam", __dir__)

  def steam_fixture(name)
    File.read(File.join(DIR, "#{name}.json"))
  end

  # Runs a fixture through the gem's response pipeline: status handling, then the endpoint's result
  def parse_steam_fixture(name, endpoint, status: 200)
    parse_steam_body(steam_fixture(name), endpoint, status: status)
  end

  # Same pipeline, for a body written in the test
  def parse_steam_body(body, endpoint, status: 200)
    raw = Faraday::Response.new(status: status, body: body, response_headers: {})
    response = SteamApiClient::Response.new(raw_response: raw, endpoint: SteamApiClient::Endpoints::ALL.fetch(endpoint), request: nil)
    SteamApiClient::FailureHandler.instance.call(response)
    response.result
  end
end
