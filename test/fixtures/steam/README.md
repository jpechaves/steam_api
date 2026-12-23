# Steam API fixtures

Real responses from the Steam Web API and Storefront API, used by the tests in
`test/steam_api_client/fixtures/` (through `SteamFixtures#parse_steam_fixture`).

They are **anonymized and trimmed** before being committed:

- Every SteamID is replaced by a fake one (`7656119800000000N`), except `76561197960435530`
  (Robin Walker, the example profile in Steam's own documentation).
- Names, real names, avatars, profile URLs, country and clan IDs are replaced by placeholders,
  and so are the names of people who wrote a news item.
- `player_bans_detailed.json` is the example in Valve's `GetPlayerBans` documentation, with fake SteamIDs, not a recorded response.
- Long lists (friends, games, achievements, stats) are cut down to a few entries, keeping at
  least one entry for every field variant Steam sent.
- `*_private.json` files are the responses for a private profile, kept as received.
- `player_summaries_in_game.json` is written by hand, not recorded: it follows Steam's field names, with made-up values.

The API key is never part of a response, and fixtures must not contain it.

`test/fixtures_test.rb` checks that every fixture is valid JSON and used by a test, that every
endpoint has one, and that none contains an API key, a real SteamID or a player's avatar. It
can't recognize names, so check those by eye before committing a fixture.
