# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Every error the gem defines inherits `SteamApiClient::Errors::Error`, so one `rescue` catches them all. Invalid arguments still raise `ArgumentError`. `ApiError` and its subclasses have public `status_code` and `response` readers, and can be raised with just a message, e.g. `raise SteamApiClient::Errors::HttpNotFound, "no such app"` in your specs (#155).
- List params take a `min:` bound and reject non-positive or non-Integer `min:`/`max:` declarations, or a `min:` greater than `max:`, at load time (#237).
- `featured_categories` returns `spotlights` and `daily_deal`, found by the category ids Steam sends (`cat_spotlight` and `cat_dailydeal`) rather than by their position. `featured` items read `headline` when Steam sends it, and `AppDetails::HighlightedAchievement` has `hidden` and `archived`. Each is `nil` when Steam leaves it out (#174).

### Changed

- `Model::Field` and `Endpoint::Param` are `Data` value objects, so they compare by value and are always frozen. `Field#path` and `Field#optional` are now public readers (#161).
- `player_summaries` and `player_bans` raise `ArgumentError` for an empty `steamids:` list before any request (it used to send `?steamids=` to Steam). `app_list` checks that `max_results:` is between 1 and 50,000; values outside that range used to be accepted (`max_results: 0` returned 10,000 apps and values over 50,000 were capped) (#237).
- `app_details` no longer sends an empty `filters=` param when `filters:` isn't given (#237).
- Results are now frozen all the way down: strings and lists returned by models and endpoints are frozen too, so `persona_name << "..."` and `tags.clear` raise `FrozenError` as the docs promise. `to_h` still returns a new mutable Hash, but the strings in it are frozen (#156).
- `PlayerAchievements::Achievement` now calls the API name `name` and the localized name `display_name`, matching `AppSchema::Achievement` and the other achievement models. If your code reads `api_name` or the localized `name`, use `name` and `display_name` (#174).
- `timeout` and `connect_timeout` must now be positive numbers of seconds. `Client.configure` rejects `"10"`, `0`, `-1` and `nil` with `ArgumentError`; `Client.new` and the client's `timeout=`/`connect_timeout=` writers reject those values too, with `nil` falling back to the global value. Invalid timeouts used to be accepted and fail with a raw `TypeError` or `ArgumentError` from Net::HTTP on the first request; a global `nil` used to mean Net::HTTP's 60s read timeout (#153).
- Internal cleanup: `Endpoint::KeyPath` and `Model::Field` share one path helper, `Endpoint::Param` takes `allowed:` instead of `in:`, and internal endpoint/model constants are private (#163).

### Fixed

- `pp` and `pretty_inspect` on a model now shorten long strings and lists the same way `#inspect` does, instead of printing full HTML descriptions and long arrays (#236).
- The gem now requires `uri` itself instead of relying on Faraday to load it, so building a request URL does not depend on Faraday's requires. A new test loads `steam_api_client` without Bundler or the test helper, with `faraday` stubbed so it cannot load `uri`, and builds a request URL (#177).

## [1.13.0] - 2026-12-22

### Added

- `player_summaries` tells what each player is playing now (`game_id`, `game_extra_info`, `game_server_ip`, `lobby_steam_id`) and their `state_code` and `city_id`. Each is `nil` when Steam leaves it out. If your specs build a `PlayerSummary` with `new`, pass the new fields too (#170).
- `app_details` returns `controller_support`, `capsule_image`, `capsule_image_v5`, `legal_notice` and `reviews` (press quotes). Each is `nil` when Steam leaves it out. If your specs build an `AppDetails` with `new`, pass the new fields too (#169).
- `player_bans` lists each ban in `bans`: the apps it covers, when it started, and its type and provider. It is `[]` when Steam does not send the list, which is still the case for regular API keys as of December 2026. If your specs build a `PlayerBan` with `new`, pass `bans:` too (#171).
- `player_owned_games` takes `appids_filter:`, a list of app IDs, to return only those games (#173, #266).

## [1.12.0] - 2026-12-22

### Fixed

- A subclass of a model inherits its fields, so `from_json` and `fields` work on it (#224).
- A subclass of `Client` shares the global configuration instead of having none, so `configure` and the settings work on it (#225). Two effects to know about: a subclass that set up its own configuration, with `reset_config!` or its own `@config`, now shares the global one (override `self.config` to keep it separate), and `reset_config!` on a subclass resets the settings of every client.
- A list item with a comma, such as `filters: ["basic,price_overview"]`, raises `ArgumentError` instead of being split by Steam into several items; pass them separately, `["basic", "price_overview"]`. The built-in endpoint and model declarations can no longer be changed through their readers (#148).
- Threads that share a client build its connection once, so the connection blocks run once and each middleware is created once. Before, threads making the first calls together could each build their own (#150).
- `Response#to_h` always returns a Hash: a body that is JSON but not an object, such as `[]` or `null`, is now `{}` instead of an Array, `nil` or another value (#157).
- `retry_after` on `HttpTooManyRequests` and `HttpServiceUnavailable` returns `nil` instead of raising `NoMethodError` when the error was built without a response, e.g. in your own specs (#234).
- `#to_json` works on a model whose file was required on its own, without the rest of the gem (#235).
- `inspect` on a client or configuration shows an empty API token as `api_token=nil`, like `Configuration#to_h`, instead of `[REDACTED]`. The gem description on RubyGems lists every group of endpoints (#241).
- The gem's documentation link on RubyGems opens its docs on gemdocs.org instead of a page that doesn't exist, and the API docs are corrected: `timeout` limits each read with `:net_http`, not the whole request (#258).

## [1.11.0] - 2026-12-21

### Fixed

- `Model::Scalars.to_float` and `to_number` now accept scientific notation, leading plus signs, and leading decimals in numeric strings (#231).
- `app_details` and `package_details` now raise `Errors::ResponseParseError` on malformed response envelopes instead of returning `nil`, and preserve the outer ID when `data` sends a null ID; `app_dlc` parses string status in base 10 and omits raw values from `Model::Error` (#232).

### Security

- Redact the API token, with or without `key=` before it, in the messages of HTTP errors that echo it and in the whole `#cause` chain of `ConnectionError`/`HttpTimeout`, and bound `Request::API_KEY_PARAM` at whitespace and HTML/quote delimiters (#233).
- `ResponseParseError#cause` no longer quotes the API token when Steam answers with invalid JSON that contains it (#247).

## [1.10.0] - 2026-12-17

### Added

- More of Steam's parameters (#172):
  - `app_news`: `enddate:` and `feeds:`. `count:` is now optional, 20 by default.
  - `player_steamid`: `url_type:`, to resolve groups too.
  - `player_achievements`: `locale:`, which fills the new `name` and `description` of each achievement (`nil` without it).
  - `app_list`: `have_description_language:`.
- `Model.fields` exposes each model's fields for introspection, and models serialize with `to_json`/`as_json`; `inspect` and `to_s` are bounded so long HTML descriptions stay readable (#192).

### Changed

- `docs/USAGE.md` lists every endpoint in the TOC and every model field, checked by a docs test; the README feature list and links are refreshed (#192).

### Fixed

- `504 Gateway Timeout` now raises `Errors::HttpGatewayTimeout` and is retried when retries are enabled; `451 Unavailable For Legal Reasons` now raises `Errors::HttpUnavailableForLegalReasons` instead of a plain `ApiError` (#152).
- Responses whose body was already parsed by Faraday's `:json` middleware are read as JSON instead of being parsed from a Ruby inspect string, so a custom connection with `faraday.response :json` works end to end (#149).
- `store_search` and `app_dlc` now raise `Errors::ResponseParseError` instead of `TypeError`/`NoMethodError` for malformed `items` or status payloads, and `app_dlc` accepts a numeric string status (#145).

## [1.9.0] - 2026-12-16

### Added

- `Client#close` closes the client's open connections (the pool of a persistent adapter such as `:net_http_persistent`); the next call builds a new one. The usage guide explains how to reuse connections between calls, which the default `:net_http` adapter doesn't do (#158).
- Requests are sent with `User-Agent: steam_api_client/<version>` (it was Faraday's) and `Accept: application/json`. A connection block can override both (#158).

### Changed

- Every file under `lib/` enables frozen string literals, so its string literals are no longer shared mutable objects (#160).
- A price in `app_details`, `app_dlc`, `package_details` or `store_search` no longer makes the whole call raise when Steam sends it empty (`{}`, now `nil`) or without one of its extras, such as `discount_percent` (now `nil`). `currency`, `initial` and `final` stay required (#167).
- Every store price is a `SteamApiClient::Price`, so one function can take any of them: `discount_percent`, `initial_formatted`, `final_formatted` and `individual` read as `nil` on the prices that don't have them. Each price class keeps its name, members and `#to_h` (#167).
- `AppDetails::Platforms` and `AppDetails::ReleaseDate` are now other names for `SteamApiClient::Platforms` and `SteamApiClient::ReleaseDate`, the names `#inspect` and `Class#name` show (#167).
- Each file in `steam_api_client/models/` can be required alone (#167).

### Fixed

- Fix the gemspec description and duplicate metadata, and declare the `json` dependency (#191).
- `app_details` and `package_details` no longer raise a raw `TypeError` when Steam answers `"data": []` (filters that leave nothing, such as `price_overview` of a free app, or an unknown filter) or `"data": null`: the result has every field but the ID `nil`. Any other non-object `data` raises `Errors::ResponseParseError` (#144).
- Error messages for failed requests no longer crash on invalid UTF-8 in Steam's response body, and embed at most 512 characters of the body with a truncation marker (#146).

### Security

- `Configuration#to_h` no longer includes the API token: it returns `nil` when no token is set and `[REDACTED]` when one is. `Configuration#token?` reports whether a usable token is configured, so settings logged or serialized from `to_h` no longer leak the key (#143).
- `ConnectionError` messages redact the API token when the adapter's error includes the request URL, and name the endpoint that failed (#154).

## [1.8.0] - 2026-12-08

### Added

- Opt-in retries of `429`, `502` and `503` answers: `Client.new(retries: 2)` or `config.retries`. Each retry waits 1s, 2s, 4s..., or Steam's `Retry-After` when it is longer, never longer than `max_retry_wait` (30s by default). `Client#inspect` and `Configuration#to_h` include the two settings (#86).

### Changed

- New runtime dependency: `faraday-retry` (`~> 2.4`), Faraday's retry middleware, which the retries above use (#86).

## [1.7.0] - 2026-11-30

### Changed

- `player_summaries` and `player_bans` raise `ArgumentError` for more than 100 `steamids`, before any request. Steam silently ignored every ID after the 100th, so those calls returned partial results; split longer lists with `each_slice(100)` (#132).

## [1.6.0] - 2026-11-04

### Added

- `app_list`: the apps in the store, a page at a time (up to 50,000 per call), filtered by type or by last change (#109).

## [1.5.0] - 2026-11-04

### Added

- `player_bans` and `player_badges`: VAC, game, community and trade ban status of up to 100 players, and a player's badges and level progress (#106).

## [1.4.0] - 2026-11-04

### Added

- `app_schema`: the achievements and stats an app defines, with display names, descriptions, icons and the hidden flag (#105).

## [1.3.0] - 2026-11-02

### Added

- `featured` and `featured_categories` from the Storefront API: the apps on the store's front page, and its specials, top sellers, new releases and upcoming apps. No API key needed (#108).

## [1.2.0] - 2026-11-02

### Added

- `package_details`, `app_dlc` and `store_search` from the Storefront API: a package's apps and price, an app's DLC, and a search of the store by name. No API key needed (#107).

## [1.1.0] - 2026-11-02

### Added

- `player_wishlist`, `player_wishlist_count` and `player_followed_games`: a player's wishlist and the apps they follow in the store. No API key needed (#104).

## [1.0.0] - 2026-10-24

### Added

- Gem metadata: a description, and links to the source code, changelog, bug tracker and documentation on the RubyGems page (#84).
- Customize the Faraday connection (middleware, adapter options, test stubs) with a block: `Client.new { |faraday| ... }` per client, or `Client.configure { |c| c.connection { |faraday| ... } }` for every client (#85).
- [docs/USAGE.md](docs/USAGE.md), shipped with the gem: every endpoint and what it returns, configuration, errors and retries, and Steam's limits. The README links to it (#83).
- `retrieve_raw` on every endpoint returns Steam's JSON untouched (keys symbolized), for fields the results don't expose (#81).

### Changed

- **Breaking:** results are plain Ruby `Data` objects with snake_case fields, unwrapped from Steam's envelopes, and the gem no longer depends on dry-struct: its only dependency is Faraday (8 runtime gems instead of 18) (#81). `SteamApiClient::Structs::*` is removed. What each endpoint returns:

  | Endpoint | Before | Now |
  |---|---|---|
  | `player_summaries` | `.response.players` | `[PlayerSummary]` (`steam_id`, `persona_name`, `avatar_full`, `country_code`, …) |
  | `player_friends` | `.friendslist.friends` | `[Friend]` (`steam_id`, `relationship`, `friend_since`) |
  | `player_owned_games` | `.response` (`game_count`, `games`) | `OwnedGames` (`game_count`, `games: [Game]`), `nil` for a private library |
  | `player_recent_games` | `.response` (`total_count`, `games`) | `RecentGames` (`total_count`, `games: [Game]`), `nil` when not public |
  | `player_achievements` | `.playerstats` (`steamID`, `gameName`, `achievements`, `success`) | `PlayerAchievements` (`steam_id`, `game_name`, `achievements` with `api_name`, `achieved` as true/false, `unlock_time`) |
  | `player_game_stats` | `.playerstats` | `PlayerGameStats` (`steam_id`, `game_name`, `stats`, `achievements` with `achieved` as true/false) |
  | `player_level` | `.response.player_level` | Integer, `nil` when not visible |
  | `player_steamid` | `.response` (`steamid`, `success`, `message`) | Integer, `nil` when nothing matches |
  | `game_current_players` | `.response.player_count` | Integer |
  | `app_news` | `.appnews.newsitems` | `[NewsItem]` (`feed_label`, `feed_name`, `app_id`, …) |
  | `app_global_achievements` | `.achievementpercentages.achievements` | `[GlobalAchievement]` (`name`, `percent`) |
  | `app_details` | `Structs::AppDetails::Details` (`.response.success`, `.response.data`) | `AppDetails` (`app_id`, `name`, …; parts such as `AppDetails::Price`, `AppDetails::Package`), `nil` when the app is unavailable |

  Other changes:
  - Field names are snake_case: `steamid` → `steam_id`, `appid` → `app_id`, `personaname` → `persona_name`, `loccountrycode` → `country_code`, `packageid` → `package_id`, and so on. Fields that were already snake_case keep their names.
  - `app_details`: `recommendations` is the review count (Steam's `recommendations.total`), and `movies` drop the legacy `webm` / `mp4` files, which Steam no longer sends. A `[]` sent instead of requirements reads as `nil`.
  - Lists Steam leaves out are `[]`, and data a private profile hides is `nil`.
  - `#to_h` returns nested hashes. Results compare by value and support pattern matching.
  - `ResponseParseError#cause` is a `SteamApiClient::Model::Error` (instead of a `Dry::Struct::Error`). Its message names the field but never the value.
- `Client.configure` / `Client.config` use a plain Ruby `SteamApiClient::Configuration` instead of dry-configurable, which the gem no longer depends on. The settings and their defaults are unchanged. New: `Client.reset_config!` restores the defaults (handy in specs), `config.to_h`, and `config.inspect` hides the token (#82).
- Endpoints are declared as data: each is one `SteamApiClient::Endpoint` in `SteamApiClient::Endpoints::ALL`, and `client.<name>` returns a `SteamApiClient::Requestor` for it (#87). Every `retrieve` keeps its keyword arguments, defaults and results. Differences:
  - Arguments are checked with Ruby's own messages (`missing keyword: :steamid`, `unknown keyword: :steam_id`), and invalid values raise `ArgumentError` naming the argument (e.g. `steamid must be an Integer, got "abc"`), instead of a `Dry::Struct::Error`. `nil` is rejected too (before, an empty value was sent to Steam). Numeric strings are still accepted for IDs.
  - **Breaking (internal classes):** `SteamApiClient::Requestors::*`, `SteamApiClient::Structs::Requests::*` and `SteamApiClient::Errors::EndpointKindNotSupported` are removed, and `Request.new` takes `endpoint:, params:, client:`. Code that only uses `client.<endpoint>.retrieve` is unaffected.

### Security

- `Client`, `Request` and `Response` no longer show the API token in `inspect` (and `pp`), so consoles, logs and error trackers don't leak it. The token shows as `[REDACTED]`, the `key=` value in URLs too (#80).

## [0.11.0] - 2026-10-23 [YANKED]

> Yanked: the published gem was built after the 1.0 changes had merged, so it contained everything listed under 1.0.0, not only the change below. Use 1.0.0 (#100).

### Added

- `Client` `adapter` setting (`Client.configure { |c| c.adapter = ... }` or `Client.new(adapter:)`) to choose the Faraday adapter, `:net_http` by default (#35).

### Changed

- **Breaking:** the HTTP client is now [Faraday](https://github.com/lostisland/faraday) with its `Net::HTTP` adapter, replacing Typhoeus (#35). The gem no longer installs `typhoeus`, `ethon` or `ffi` (a compiled gem that needs libcurl). The public API (`Client`, every `retrieve`, the `Errors::*` classes) is unchanged, except:
  - Connection failures (DNS, refused connection, TLS) raise the new `SteamApiClient::Errors::ConnectionError`. It is **not** an `ApiError`: before, they surfaced as a generic `ApiError` with status code `0`.
  - `HttpTimeout` for a timed-out request has no HTTP response (`#response` is `nil`), and its message gives the timeouts. A real `408` response also raises `HttpTimeout`.
  - Redirects aren't followed anymore. No Steam endpoint redirects (all were checked).

## [0.10.0] - 2026-10-23

### Added

- `player_game_stats` exposes the game's stats: `playerstats.stats`, a list of `name`/`value` pairs. Values keep the Integer or Float Steam sends (#71).
- `PlayerSummary` exposes `realname`, `timecreated`, `loccountrycode`, `avatarhash`, `primaryclanid` (an Integer, like other SteamIDs) and `personastateflags`. They're `nil` when the profile doesn't make them public (#71).
- `SteamApiClient::Errors::HttpTooManyRequests` (429), `HttpBadGateway` (502) and `HttpServiceUnavailable` (503), so rate limits and outages can be retried selectively. 429 and 503 errors expose `#retry_after`, the seconds from the `Retry-After` header (`nil` when absent). All three are `ApiError`s, like before (#27).
- `SteamApiClient::Errors::MissingApiToken`, raised before any request when an endpoint needs an API token and the client has none (nil or empty). Previously the request was sent and Steam's HTML "key is missing" page came back as `HttpBadRequest` (#25).

### Changed

- Every response struct, including the nested element structs (`PlayerSummary`, `AppNew`, friends, games and achievements), inherits from `SteamApiClient::Structs::Base`, so they all accept string keys and respond to `build_from_response` (#28).
- GET requests (every endpoint) no longer send an empty JSON body (`"{}"`) and `Content-Type: application/json` (#26).
- Missing or invalid request parameters raise `ArgumentError` instead of a bare `StandardError` (#25). `ArgumentError` is a `StandardError`, so existing `rescue StandardError` code keeps working.
- **Breaking:** every `retrieve` method takes keyword arguments (#24), so IDs can't be swapped by position. Defaults are unchanged.

  | Before | After |
  |---|---|
  | `player_summaries.retrieve([id])` | `player_summaries.retrieve(steamids: [id])` |
  | `player_steamid.retrieve("name")` | `player_steamid.retrieve(vanityurl: "name")` |
  | `player_friends.retrieve(id, "friend")` | `player_friends.retrieve(steamid: id, relationship: "friend")` |
  | `player_level.retrieve(id)` | `player_level.retrieve(steamid: id)` |
  | `player_owned_games.retrieve(id, include_appinfo: true)` | `player_owned_games.retrieve(steamid: id, include_appinfo: true)` |
  | `player_recent_games.retrieve(id, 10)` | `player_recent_games.retrieve(steamid: id, count: 10)` |
  | `player_achievements.retrieve(appid, id)` | `player_achievements.retrieve(appid: appid, steamid: id)` |
  | `player_game_stats.retrieve(appid, id)` | `player_game_stats.retrieve(appid: appid, steamid: id)` |
  | `app_news.retrieve(appid, 5, 500)` | `app_news.retrieve(appid: appid, count: 5, maxlength: 500)` |
  | `app_global_achievements.retrieve(appid)` | `app_global_achievements.retrieve(appid: appid)` |
  | `game_current_players.retrieve(appid)` | `game_current_players.retrieve(appid: appid)` |

- Allows `dry-configurable` 1.2 and newer (`~> 1.1` instead of `~> 1.1.0`, which only allowed 1.1.x) (#19).
- **Breaking:** requires Ruby 3.3 or newer (#17). Ruby 3.0, 3.1 and 3.2 have reached end of life. CI now tests 3.3, 3.4 and 4.0.
- **Breaking:** response structs now validate their declared types (#15). Integer, Float and String fields convert Steam's values (Steam often sends numbers as strings), and a value that can't be converted raises `SteamApiClient::Errors::ResponseParseError` instead of passing through unchanged. `null` values still come through as `nil`.
  - `PlayerSummary#steamid` is now an Integer, like every other SteamID in the gem (it was a String).
  - `PlayerSummary#profilestate` is now an Integer (it was declared String; Steam sends `1`).
  - Global achievement `percent` is now a Float (it held Steam's raw value, e.g. `"49.6"`).
- The gem homepage and README links point to `github.com/jpechaves/steam_api` instead of the old `sosolidkk` account (#22).

### Fixed

- `player_owned_games` failed on real public libraries: it required `playtime_windows_forever`, `playtime_mac_forever`, `playtime_linux_forever` and `rtime_last_played`, which Steam doesn't send. They're optional now, and `playtime_2weeks`, `has_community_visible_stats`, `has_leaderboards` and `content_descriptorids` are exposed (#70).
- Responses with duplicate JSON keys parse the same on every `json` gem version, with the last value winning. json 3 rejects duplicate keys by default, which would have raised `ResponseParseError` (#19).

## [0.9.1] - 2026-10-23

### Fixed

- The gem no longer packages development files (`CLAUDE.md`, `CODE_OF_CONDUCT.md`, `Gemfile`, `Gemfile.lock` and tooling dotfiles). It ships only `lib/`, `LICENSE`, `README.md` and `CHANGELOG.md` (#37).

## [0.9.0] - 2026-10-23

First release published to RubyGems, as [`steam_api_client`](https://rubygems.org/gems/steam_api_client).

### Changed

- **Breaking:** renamed the gem from `steam_api` to `steam_api_client`, since `steam_api` is taken on RubyGems by an unrelated gem (#21). Update your Gemfile to `gem "steam_api_client"`, use `require "steam_api_client"`, and replace the `SteamApi` namespace with `SteamApiClient` (e.g. `SteamApiClient::Client`, `SteamApiClient::Errors::HttpTimeout`).
- **Breaking:** `Response#result` raises `SteamApiClient::Errors::ResponseParseError` instead of letting `Dry::Struct::Error` escape when a response can't be built into its struct, and for bodies that aren't a JSON object (#11). The original error is available as `#cause`.
- `gem push` requires MFA (`rubygems_mfa_required`).
- Removed the `activesupport`, `vcr` and `webmock` dependencies.

### Added

- Configurable HTTP timeouts: 10s per request and 5s to connect by default. Set them with `Client.configure` (`timeout`, `connect_timeout`) or `Client.new(timeout:, connect_timeout:)`. Timed-out requests raise `HttpTimeout` (#12).
- `AppDetails::Movie` exposes Steam's streaming trailer manifests: `dash_av1`, `dash_h264`, `hls_h264` (#9).
- CI: Standard Ruby lint, a RubyCritic score gate, and bundler-audit on push, PRs and weekly (#31).

### Fixed

- `app_details` raised `Dry::Struct::Error` for every app with trailers, because Steam no longer returns `webm`/`mp4` (#9).
- `app_details` raised `Dry::Struct::Error` for unavailable apps. It now returns `response.success == false` with `response.data == nil` (#10).
- The token set through `Client.configure` was never sent. `Client#api_token` now falls back to it.
- `require "steam_api"` didn't load `json`, so requests failed outside the test suite.
- The default request `body` used ActiveSupport methods (`as_json`, `deep_symbolize_keys`) after ActiveSupport was removed.
- The README examples used a positional `Client.new` argument instead of `api_token:`.

### Security

- Bumped `concurrent-ruby` to 1.3.8 and `json` to 2.21.2 in `Gemfile.lock` to resolve bundler-audit advisories (#31). This affects development and CI only. Apps using the gem resolve their own versions.

## Earlier versions

The versions below were bumped in `version.rb` during development but **never published or tagged**. They are reconstructed from the git history (the gem was named `steam` until 0.1.5 and `steam_api` until 0.9.0).

## [0.8.0] - 2025-04-13

- Fixed YARD comments, added `bin/setup`, completed the struct specs and added the first request spec.
- Updated dependencies.

## [0.7.0] - 2024-07-27

- Removed unused development tooling and ran Standard Ruby on the whole project. There was no 0.6.0.

## [0.5.0] - 2024-06-03

- Raised the required Ruby version (needed by `dry-core`) and updated the CI Ruby versions.
- More specs.

## [0.4.0] - 2024-04-14

- Updated gem metadata. More struct specs.

## [0.3.0] - 2024-01-20

- Added a GitHub Actions workflow and dropped Ruby 2.6.
- Added specs for errors, responses and base structs. Removed unused code.

## [0.2.2] - 2023-06-28

- Added `EndpointKindNotSupported` for unknown endpoint kinds.
- Fixed query params not being sent with requests.
- Clearer parameter names. Updated gems and the Ruby version. First specs for the client and the failure handler.

## [0.2.1] - 2023-02-26

- Added support for the Storefront API and the app details endpoint.

## [0.1.5] - 2023-01-15

- Renamed the gem from `steam` to `steam_api`. There were no 0.1.3 or 0.1.4.

## [0.1.2] - 2022-11-25

- Client, structs, and request/response/error handling, with `HttpForbidden` (403) and `HttpInternalServerError` (500).
- Endpoints: player summaries, app news, global achievement percentages, player achievements, user game stats, recently played games, resolve vanity URL, current player count, player level, owned games and friend list.
- Development tooling configuration.

## [0.1.1] - 2022-09-29

- Basic client configuration.

## [0.1.0] - 2022-09-28

- Initial gem skeleton.

[Unreleased]: https://github.com/jpechaves/steam_api/compare/v1.13.0...HEAD
[1.13.0]: https://github.com/jpechaves/steam_api/compare/v1.12.0...v1.13.0
[1.12.0]: https://github.com/jpechaves/steam_api/compare/v1.11.0...v1.12.0
[1.11.0]: https://github.com/jpechaves/steam_api/compare/v1.10.0...v1.11.0
[1.10.0]: https://github.com/jpechaves/steam_api/compare/v1.9.0...v1.10.0
[1.9.0]: https://github.com/jpechaves/steam_api/compare/v1.8.0...v1.9.0
[1.8.0]: https://github.com/jpechaves/steam_api/compare/v1.7.0...v1.8.0
[1.7.0]: https://github.com/jpechaves/steam_api/compare/v1.6.0...v1.7.0
[1.6.0]: https://github.com/jpechaves/steam_api/compare/v1.5.0...v1.6.0
[1.5.0]: https://github.com/jpechaves/steam_api/compare/v1.4.0...v1.5.0
[1.4.0]: https://github.com/jpechaves/steam_api/compare/v1.3.0...v1.4.0
[1.3.0]: https://github.com/jpechaves/steam_api/compare/v1.2.0...v1.3.0
[1.2.0]: https://github.com/jpechaves/steam_api/compare/v1.1.0...v1.2.0
[1.1.0]: https://github.com/jpechaves/steam_api/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/jpechaves/steam_api/compare/v0.10.0...v1.0.0
[0.11.0]: https://github.com/jpechaves/steam_api/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/jpechaves/steam_api/compare/v0.9.1...v0.10.0
[0.9.1]: https://github.com/jpechaves/steam_api/compare/v0.9.0...v0.9.1
[0.9.0]: https://github.com/jpechaves/steam_api/releases/tag/v0.9.0
