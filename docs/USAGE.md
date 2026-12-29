# Using steam_api_client

- [Configuration](#configuration)
- [Calling an endpoint](#calling-an-endpoint)
- [Endpoints](#endpoints)
  - [Players](#players): [`player_summaries`](#player_summaries), [`player_steamid`](#player_steamid), [`player_friends`](#player_friends), [`player_level`](#player_level), [`player_owned_games`](#player_owned_games), [`player_recent_games`](#player_recent_games), [`player_achievements`](#player_achievements), [`player_game_stats`](#player_game_stats), [`player_bans`](#player_bans), [`player_badges`](#player_badges), [`player_wishlist`](#player_wishlist), [`player_wishlist_count`](#player_wishlist_count), [`player_followed_games`](#player_followed_games)
  - [Apps](#apps): [`app_details`](#app_details), [`package_details`](#package_details), [`app_dlc`](#app_dlc), [`store_search`](#store_search), [`featured`](#featured), [`featured_categories`](#featured_categories), [`app_list`](#app_list), [`app_news`](#app_news), [`app_global_achievements`](#app_global_achievements), [`app_schema`](#app_schema), [`game_current_players`](#game_current_players)
- [Results](#results)
- [Errors](#errors)
  - [Retrying](#retrying)
- [Limits and caveats](#limits-and-caveats)
- [Model fields](#model-fields)

The values in the examples are real-shaped, but illustrative: Steam's data changes all the time.

## Configuration

Most endpoints need a [Steam Web API key](https://steamcommunity.com/dev/apikey). Set it once for every client, or per client:

```ruby
SteamApiClient::Client.configure do |config|
  config.api_token = ENV.fetch("STEAM_API_KEY")
end

client = SteamApiClient::Client.new                                   # uses the configured key
client = SteamApiClient::Client.new(api_token: "another-key")         # overrides it
```

Calling an endpoint that needs a key without one raises `SteamApiClient::Errors::MissingApiToken` before anything is sent.

| Setting | Default | Meaning |
|---|---|---|
| `api_token` | `nil` | Steam Web API key |
| `timeout` | `10` | Seconds to wait for Steam's answer. With `:net_http` this limits each read, so an answer that arrives slowly can take longer in total |
| `connect_timeout` | `5` | Seconds to open the connection |
| `adapter` | `:net_http` | [Faraday adapter](https://lostisland.github.io/faraday/#/adapters/index); add its gem to your Gemfile |
| `retries` | `0` | How many times to retry a `429`, `502`, `503` or `504` answer (see [Retrying](#retrying)) |
| `max_retry_wait` | `30` | The longest wait before a retry, in seconds |
| `connection { \|faraday\| ... }` | none | Customizes the Faraday connection (middleware, adapter options) |

Every setting can be given globally (`Client.configure`) or per client (`Client.new(timeout: 3)`, or a block for the connection). Per-client values win. `Client.reset_config!` restores the defaults, which is handy in specs. `timeout` and `connect_timeout` must be positive numbers of seconds. `Client.configure` rejects other values (including `nil`) with `ArgumentError`; `Client.new` and the client's writers also accept `nil` to fall back to the global value.

```ruby
SteamApiClient::Client.configure do |config|
  config.timeout = 30
  config.connect_timeout = 2
  config.adapter = :net_http_persistent # needs its gem, see Reusing connections below
  config.connection { |faraday| faraday.request :instrumentation }
end

# The connection block runs after the adapter is set, so it can also replace it, with options
client = SteamApiClient::Client.new do |faraday|
  faraday.adapter :net_http_persistent, pool_size: 5
end
```

Faraday middleware that parses JSON is supported: `faraday.response :json` leaves a Hash body, and the gem accepts it, converting its keys to symbols with a JSON round trip. If middleware raises `Faraday::ParsingError`, it passes through before the gem wraps the response; rescue it or configure the middleware.

> **Logging:** Steam only accepts the key in the query string, so a logger that prints request URLs prints your key. The gem keeps it out of its own `inspect` output (`api_token=[REDACTED]`), but a logging middleware needs a filter:
>
> ```ruby
> client = SteamApiClient::Client.new do |faraday|
>   faraday.response :logger, Rails.logger, headers: false do |logger|
>     logger.filter(/(key=)[^&\s]+/, '\1[REDACTED]')
>   end
> end
> ```

In your own specs, Faraday's test adapter replaces the network:

```ruby
stubs = Faraday::Adapter::Test::Stubs.new do |stub|
  stub.get("/IPlayerService/GetSteamLevel/v0001/") { [200, {}, '{"response":{"player_level":10}}'] }
end
client = SteamApiClient::Client.new(api_token: "test") { |faraday| faraday.adapter :test, stubs }
client.player_level.retrieve(steamid: 76561197960435530) # => 10
```

### Reusing connections

With the default `:net_http` adapter **every call is a fresh handshake**: it opens a new connection (DNS, TCP, TLS) and closes it after the answer. That's fine for a call now and then. If you make many, such as batches of `player_summaries` or every page of `app_list`, use the `:net_http_persistent` adapter, which keeps connections open between calls:

```ruby
# Gemfile
gem "faraday-net_http_persistent" # without Bundler, also: require "faraday/net_http_persistent"
```

```ruby
client = SteamApiClient::Client.new(api_token: ENV["STEAM_API_KEY"]) do |faraday|
  faraday.adapter :net_http_persistent, pool_size: 5 do |http|
    http.idle_timeout = 30
  end
end

players = ids.each_slice(100).flat_map { |batch| client.player_summaries.retrieve(steamids: batch) }
client.close
```

- Connections belong to a client, so keep one client and reuse it: a new client starts with no open connections.
- `pool_size` is the most connections open at once, for the Web API and the Storefront API together. Give it at least as many as the threads sharing the client: a thread that finds none free for half a second gets an `HttpTimeout`. The default is a quarter of the process's open file limit (256 on Windows).
- `idle_timeout` is how many seconds a connection can go unused and still be reused (5 by default). After that, the next call opens a new one. One that the server closed in the meantime is reopened too.
- `config.adapter = :net_http_persistent` or `Client.new(adapter: :net_http_persistent)` is enough if the defaults suit you.

`Client#close` closes the client's open connections. The client stays usable: its next call builds a new connection, with the settings of that moment. Closing twice, before any call, or with an adapter that keeps nothing open (like `:net_http`) does nothing.

Close a client when no other thread is using it. With `:net_http_persistent`, a request already waiting for Steam's answer finishes normally and its connection is closed afterwards, but one that hasn't taken its connection yet, such as a retry waiting its turn, raises `ConnectionPool::PoolShuttingDownError`.

`close` reaches the adapter through your middleware. Classes that inherit from `Faraday::Middleware` pass it on; one that doesn't needs its own `close` that calls `@app.close`, or the connections stay open.

### Request headers

Requests are sent with `User-Agent: steam_api_client/<version>` and `Accept: application/json`. Set your own in the connection block:

```ruby
client = SteamApiClient::Client.new { |faraday| faraday.headers["User-Agent"] = "my-app/1.0" }
```

## Calling an endpoint

Every endpoint is a method on the client with a `retrieve` method that takes keyword arguments:

```ruby
client.player_level.retrieve(steamid: 76561197960435530) # => 32
```

- Missing or unknown arguments raise `ArgumentError` with Ruby's own messages (`missing keyword: :steamid`, `unknown keyword: :steam_id`).
- Values are checked: IDs must be Integers (numeric strings like `"76561197960435530"` are accepted), lists must be Arrays. Anything else raises `ArgumentError`, e.g. `steamid must be an Integer, got "robin"`. So does a list item with a comma in it: pass `["basic", "price_overview"]`, not `["basic,price_overview"]`.
- `retrieve_raw` takes the same arguments and returns Steam's JSON untouched (with symbol keys), for fields the gem doesn't expose:

  ```ruby
  client.player_level.retrieve_raw(steamid: 76561197960435530) # => {response: {player_level: 32}}
  ```

## Endpoints

A 🔑 means the endpoint needs an API key.

### Players

#### `player_summaries`

🔑 Profiles of 1 to 100 players. Steam leaves out IDs it doesn't know. An empty list or more than 100 IDs raise `ArgumentError` (Steam would silently ignore any past 100); split longer lists into batches:

```ruby
players = ids.each_slice(100).flat_map { |batch| client.player_summaries.retrieve(steamids: batch) }
```

```ruby
players = client.player_summaries.retrieve(steamids: [76561197960435530, 76561197960287930])
# => [#<data SteamApiClient::PlayerSummary steam_id=76561197960435530, persona_name="Robin", ...>, ...]

player = players.first
player.persona_name               # => "Robin"
player.profile_url                # => "https://steamcommunity.com/id/robinwalker/"
player.avatar_full                # => "https://avatars.steamstatic.com/..._full.jpg"
player.persona_state              # => 0 (0 offline, 1 online, 2 busy, 3 away, 4 snooze, 5 looking to trade, 6 looking to play)
player.community_visibility_state # => 3 (3 public, 1 not visible to you)
player.country_code               # => "US", or nil when not public
player.game_extra_info            # => "Team Fortress 2", or nil when not in a game
```

`SteamApiClient::PlayerSummary` fields: `steam_id`, `persona_name`, `profile_url`, `avatar`, `avatar_medium`, `avatar_full`, `avatar_hash`, `persona_state`, `persona_state_flags`, `community_visibility_state`, `profile_state`, `last_logoff`, `comment_permission`, `real_name`, `time_created`, `country_code`, `primary_clan_id`, `game_id`, `game_extra_info`, `game_server_ip`, `lobby_steam_id`, `state_code`, `city_id`. Everything after `community_visibility_state` is `nil` when the profile (or that part of it) isn't public. Times are unix timestamps.

`game_id` and `game_extra_info` are the ID and name of the game being played now, `nil` when the player isn't in one. A non-Steam game has a 64 bit `game_id` that isn't an app ID. `state_code` is a String such as `"CA"`.

#### `player_steamid`

🔑 The 64 bit SteamID a vanity URL (`steamcommunity.com/id/<vanityurl>`) resolves to, or `nil`.

```ruby
client.player_steamid.retrieve(vanityurl: "robinwalker")     # => 76561197960435530
client.player_steamid.retrieve(vanityurl: "no-such-profile") # => nil
```

`url_type:` picks what the vanity URL belongs to: `1` a player (Steam's default), `2` a group or `3` an official game group.

#### `player_friends`

🔑 A player's friend list. `relationship:` is `"all"` (default) or `"friend"`.

```ruby
client.player_friends.retrieve(steamid: 76561197960435530)
# => [#<data SteamApiClient::Friend steam_id=76561198000000002, relationship="friend", friend_since=1262304000>, ...]
```

A private friend list raises `Errors::HttpUnauthorized`.

#### `player_level`

🔑 A player's Steam level, or `nil` when the profile isn't visible.

```ruby
client.player_level.retrieve(steamid: 76561197960435530) # => 32
```

#### `player_owned_games`

🔑 The games a player owns, or `nil` when the library isn't public. `include_appinfo: true` adds each game's name and icon, `include_played_free_games: true` adds free games the player has played (both default to `false`).

```ruby
library = client.player_owned_games.retrieve(steamid: 76561198000000001, include_appinfo: true)
# => #<data SteamApiClient::OwnedGames game_count=375, games=[...]>

library.games.first
# => #<data SteamApiClient::Game app_id=440, name="Team Fortress 2", img_icon_url="f568912870a4684f9ec76277a1a404dda6bab213",
#     playtime_forever=2090, playtime_2weeks=nil, has_community_visible_stats=true, has_leaderboards=true, ...>

library.games.sum(&:playtime_forever) / 60 # hours played
```

`appids_filter:` limits the answer to the apps you list, e.g. to check whether a player owns a game:

```ruby
client.player_owned_games.retrieve(steamid: 76561198000000001, appids_filter: [440, 570])
```

An empty list raises `ArgumentError`, because Steam would read it as no filter. Keep it to about 250 apps per call: each one adds to the URL, and Steam rejects URLs over about 8 KB.

`SteamApiClient::Game` fields: `app_id`, `name`, `img_icon_url`, `playtime_forever`, `playtime_2weeks`, `has_community_visible_stats`, `has_leaderboards`, `content_descriptor_ids`, `playtime_windows_forever`, `playtime_mac_forever`, `playtime_linux_forever`, `rtime_last_played`. Playtimes are in minutes. `playtime_2weeks` is only sent for games played recently, and Steam no longer sends the per-platform playtimes or `rtime_last_played` for most libraries.

#### `player_recent_games`

🔑 The games played in the last two weeks, or `nil` when not public. `count:` defaults to 5.

```ruby
recent = client.player_recent_games.retrieve(steamid: 76561198000000001, count: 3)
# => #<data SteamApiClient::RecentGames total_count=1, games=[#<data SteamApiClient::Game app_id=2868840, name="Slay the Spire 2", playtime_2weeks=922, ...>]>
```

#### `player_achievements`

🔑 A player's achievements in a game.

```ruby
stats = client.player_achievements.retrieve(appid: 440, steamid: 76561198000000001)
stats.game_name # => "Team Fortress 2"
stats.achievements.first
# => #<data SteamApiClient::PlayerAchievements::Achievement name="TF_PLAY_GAME_EVERYCLASS", achieved=true, unlock_time=1262304000,
#     display_name=nil, description=nil>
stats.achievements.count(&:achieved) # => 95
```

`unlock_time` is a unix timestamp, `0` when locked. Give `locale:` (Steam's language names, e.g. `"english"`) to get each achievement's `name` and `description` in that language; they're `nil` without it. A private profile raises `Errors::HttpForbidden` (`Profile is not public`), and a game without stats `Errors::HttpBadRequest` (`Requested app has no stats`).

#### `player_game_stats`

🔑 A player's stats and unlocked achievements in a game.

```ruby
stats = client.player_game_stats.retrieve(appid: 440, steamid: 76561198000000001)
stats.stats.first        # => #<data SteamApiClient::PlayerGameStats::Stat name="Scout.accum.iDamageDealt", value=26580>
stats.achievements.first # => #<data SteamApiClient::PlayerGameStats::Achievement name="TF_PLAY_GAME_EVERYCLASS", achieved=true>
```

Stat values are Integers or Floats, as the game defines them. A private profile, or a game without stats, raises `Errors::HttpBadRequest`.

#### `player_bans`

🔑 The ban status of 1 to 100 players. Steam leaves out IDs it doesn't know. An empty list or more than 100 IDs raise `ArgumentError` (Steam would silently ignore any past 100); batch them as for `player_summaries`.

```ruby
client.player_bans.retrieve(steamids: [76561197960435530, 76561198000000001])
# => [#<data SteamApiClient::PlayerBan steam_id=76561197960435530, community_banned=false, vac_banned=false, number_of_vac_bans=0,
#      days_since_last_ban=0, number_of_game_bans=0, economy_ban="none", bans=[]>, ...]
```

`days_since_last_ban` counts from the last VAC or game ban (`0` when never banned). `number_of_game_bans` are bans set by game developers. `economy_ban` is the trade ban status: `"none"`, `"probation"` or `"banned"`.

`bans` lists each ban as a `PlayerBan::Ban`, or is `[]` when Steam doesn't send the list. Valve documents it, but in December 2026 Steam didn't send it to a regular API key for any of the 62 banned players checked, so use `number_of_vac_bans` and `number_of_game_bans` to tell whether a player is banned. `app_id_min` and `app_id_max` are the range of apps the ban covers, and `ban_start_time` a unix timestamp. Valve doesn't document the values of `ban_type` and `ban_provider_id`.

#### `player_badges`

🔑 A player's badges and Steam level progress, or `nil` when the profile isn't public.

```ruby
progress = client.player_badges.retrieve(steamid: 76561198000000001)
progress.player_level                 # => 157
progress.player_xp_needed_to_level_up # => 1530
progress.badges.first
# => #<data SteamApiClient::PlayerBadges::Badge badge_id=13, level=1280, completion_time=1787785402, xp=1530, scarcity=251922,
#     app_id=nil, community_item_id=nil, border_color=nil>
```

`scarcity` is how many players have the badge. Game (trading card) badges also have `app_id`, `community_item_id` and `border_color` (`1` for foil). Times are unix timestamps. An ID that isn't a valid SteamID raises `Errors::HttpBadRequest`.

#### `player_wishlist`

The apps on a player's wishlist. No key needed.

```ruby
client.player_wishlist.retrieve(steamid: 76561198000000001).first
# => #<data SteamApiClient::WishlistItem app_id=202350, priority=3, date_added=1403384867>
```

`priority` is the player's ranking of the app, and `date_added` a unix timestamp. A private or empty wishlist is `[]`. An ID that isn't a valid SteamID (e.g. `1`) raises `Errors::HttpBadRequest`, here and in the two endpoints below.

#### `player_wishlist_count`

The number of apps on a player's wishlist, or `nil` when it's private or empty. No key needed.

```ruby
client.player_wishlist_count.retrieve(steamid: 76561198000000001) # => 19
```

#### `player_followed_games`

The app IDs a player follows in the store, or `[]` when the profile is private. No key needed.

```ruby
client.player_followed_games.retrieve(steamid: 76561198000000001) # => [400, 440, 620, ...]
```

### Apps

#### `app_details`

The store page of an app, from Steam's unofficial [Storefront API](https://wiki.teamfortress.com/wiki/User:RJackson/StorefrontAPI), or `nil` when the app is unavailable (unknown, removed, or not sold in that country). No key needed.

- `filters:` limits the fields, e.g. `["basic", "price_overview", "platforms"]`. Every field when left out (the default), and the param is then not sent. Fields left out are `nil`, and when the filters leave nothing (`price_overview` of a free app, or an unknown filter) every field but `app_id` is `nil`.
- `country_code:` (default `"US"`) sets the currency and the availability. `locale:` (default `"en"`) the language of the texts, e.g. `"portuguese"`.

```ruby
app = client.app_details.retrieve(appid: 1091500, filters: ["basic", "price_overview"], country_code: "BR", locale: "portuguese")
app.name            # => "Cyberpunk 2077"
app.price_overview  # => #<data SteamApiClient::AppDetails::Price currency="BRL", initial=19990, final=5997, discount_percent=70,
                    #     initial_formatted="R$ 199,90", final_formatted="R$ 59,97">
client.app_details.retrieve(appid: 440).platforms
# => #<data SteamApiClient::Platforms windows=true, mac=false, linux=true>
```

`SteamApiClient::AppDetails` fields: `app_id`, `type`, `name`, `required_age`, `is_free`, `dlc`, `detailed_description`, `about_the_game`, `short_description`, `supported_languages`, `header_image`, `website`, `pc_requirements` / `mac_requirements` / `linux_requirements` (`AppDetails::Requirements`: `minimum`, `recommended`, as HTML), `developers`, `publishers`, `price_overview` (`AppDetails::Price`, in cents; `nil` for free apps), `packages`, `package_groups` (`AppDetails::PackageGroup` with `subs`: `AppDetails::Package`), `platforms`, `metacritic` (`score`, `url`), `categories` and `genres` (`id`, `description`), `screenshots`, `movies` (`AppDetails::Movie` with DASH and HLS streams), `recommendations` (the number of user reviews), `achievements` (`total`, `highlighted`), `release_date` (`coming_soon`, `date`), `support_info` (`url`, `email`), `background`, `background_raw`, `content_descriptors` (`ids`, `notes`), `controller_support` (e.g. `"full"`), `capsule_image` (231x87) and `capsule_image_v5` (184x69), `legal_notice`, `reviews` (press quotes chosen by the publisher, as HTML).

The age ratings (ESRB, PEGI, USK...) aren't a field, because the boards and their keys vary by app. Read them with `retrieve_raw`:

```ruby
client.app_details.retrieve_raw(appid: 620, filters: ["ratings"]).dig(:"620", :data, :ratings, :usk) # => {rating: "12"}
```

#### `package_details`

A package (what Steam calls a "sub", such as an edition, a license or several games sold together) in the store, or `nil` when it's unavailable. Storefront API, no key needed. Takes one `packageid:` (Steam rejects several at once), and `country_code:` / `locale:` like `app_details`. Package IDs are in `app_details`' `packages` and `package_groups`.

```ruby
package = client.package_details.retrieve(packageid: 469)
package.name   # => "The Orange Box"
package.apps   # => [#<data SteamApiClient::PackageDetails::App id=220, name="Half-Life 2">, ...]
package.price  # => #<data SteamApiClient::PackageDetails::Price currency="USD", initial=1999, final=1999, discount_percent=0, individual=1998>
```

`SteamApiClient::PackageDetails` fields: `package_id`, `name`, `page_content` (HTML), `purchase_text`, `page_image`, `header_image`, `small_logo`, `apps` (`id`, `name`), `price` (in cents; `individual` is what the apps cost on their own; `nil` for free packages), `platforms` and `release_date` (as in `AppDetails`), `controller` (`full_gamepad`). An invalid ID such as `0` raises `Errors::HttpBadRequest`.

#### `app_dlc`

An app's DLC, or `nil` when the app is unknown. Storefront API, no key needed. Takes `appid:`, `country_code:` and `locale:`.

```ruby
result = client.app_dlc.retrieve(appid: 292030)
result.name # => "The Witcher 3: Wild Hunt — Remastered"
result.dlc.last
# => #<data SteamApiClient::AppDlc::Dlc id=1229320, name="The Witcher 3: Wild Hunt — Remastered Soundtrack", header_image="https://...",
#     price_overview=#<data SteamApiClient::AppDlc::Price currency="USD", initial=1099, final=1099, discount_percent=0>,
#     platforms=#<data SteamApiClient::Platforms windows=true, mac=true, linux=true>,
#     release_date=#<data SteamApiClient::AppDlc::ReleaseDates steam=1581374766, mac=1581374752, linux=1581374752>, controller_support="full">
```

`price_overview` is `nil` for free DLC and DLC not sold on its own. `release_date` has a unix time per platform (`steam`, `mac`, `linux`), each `nil` when Steam doesn't know it. Steam sometimes adds milliseconds, and the time is then a Float.

#### `store_search`

Apps in the store matching a search term, at most 10 (Steam's limit, with no paging). Storefront API, no key needed. Takes `term:`, `country_code:` and `locale:`.

```ruby
client.store_search.retrieve(term: "portal").first
# => #<data SteamApiClient::StoreSearchResult id=620, type="app", name="Portal 2",
#     price=#<data SteamApiClient::StoreSearchResult::Price currency="USD", initial=999, final=999>, tiny_image="https://...",
#     metascore=95, platforms=#<data SteamApiClient::Platforms windows=true, mac=false, linux=true>,
#     streaming_video=false, controller_support="full">
```

`price` is `nil` for free apps, `metascore` when the app has no Metacritic score. No match is `[]`.

Every price in `app_details`, `package_details`, `app_dlc` and `store_search` is a `SteamApiClient::Price`, so the same code can read any of them: `currency`, `initial` and `final` are always there, and `discount_percent`, `initial_formatted`, `final_formatted` and `individual` are `nil` where Steam doesn't send them.

#### `featured`

The apps featured on the store's front page, per platform. Storefront API, no key needed. Takes `country_code:` and `locale:`.

```ruby
featured = client.featured.retrieve(country_code: "DE", locale: "german")
featured.featured_win.first
# => #<data SteamApiClient::FeaturedItem id=3447280, type=0, name="Fantasy World Manager", discounted=true, discount_percent=10,
#     original_price=1499, final_price=1349, currency="EUR", discount_expiration=1794416432, ...>
```

`SteamApiClient::Featured` fields: `large_capsules`, `featured_win`, `featured_mac`, `featured_linux` (each a list of `FeaturedItem`, `[]` when empty), `layout`.

`SteamApiClient::FeaturedItem` fields: `id`, `type` (`0` for apps), `name`, `discounted`, `discount_percent`, `original_price` and `final_price` (in cents; `original_price` is `nil` for free apps), `currency`, `discount_expiration` (unix time, `nil` when not discounted), `large_capsule_image`, `small_capsule_image`, `header_image`, `headline`, `windows_available`, `mac_available`, `linux_available`, `streaming_video_available`, `controller_support`.

#### `featured_categories`

The store front page's lists: specials, upcoming apps, top sellers, new releases, spotlights and the daily deal. Storefront API, no key needed. Takes `country_code:` and `locale:`.

```ruby
lists = client.featured_categories.retrieve
lists.specials
# => #<data SteamApiClient::FeaturedCategories::Category id="cat_specials", name="Specials", items=[#<data SteamApiClient::FeaturedItem ...>, ...]>
lists.top_sellers.items.map(&:name)
lists.spotlights.items.map(&:name)
```

`SteamApiClient::FeaturedCategories` fields: `specials`, `coming_soon`, `top_sellers`, `new_releases` and `daily_deal`, each a `FeaturedCategories::Category` (`id`, `name` in the requested language, `items`: `FeaturedItem`), and `spotlights`, a `FeaturedCategories::SpotlightCategory` (`id`, `name`, `items`: `Spotlight` with `name`, `header_image`, `body`, `url`, one for every spotlight Steam sends). Each is `nil` when Steam leaves the list out. Steam keys the spotlights and the daily deal by their list position (`"0"`, `"6"`, ...), which varies between responses, so the gem finds them by their `id` (`cat_spotlight` and `cat_dailydeal`) instead. Genres and trailers vary in shape: use `retrieve_raw` for those.

#### `app_list`

🔑 One page of the apps in the store, in app ID order. It's the way to find an app's ID by name across the whole catalog (`store_search` returns at most 10 results). `nil` when there's nothing: past the last page, or no app changed since `if_modified_since`.

- `include_games:` (default `true`), `include_dlc:`, `include_software:`, `include_videos:`, `include_hardware:` (default `false`) pick the types.
- `max_results:` is the page size, 10,000 by default, from 1 to 50,000 (other values raise `ArgumentError`).
- `last_appid:` starts after that app: pass the previous page's `last_app_id` to get the next page.
- `if_modified_since:` (unix time) only returns apps changed since then.
- `have_description_language:` (e.g. `"portuguese"`) only returns apps with a description in that language.

```ruby
page = client.app_list.retrieve(max_results: 5)
# => #<data SteamApiClient::AppList apps=[#<data SteamApiClient::AppList::App app_id=10, name="Counter-Strike",
#     last_modified=1745368572, price_change_number=39636801>, ...], have_more_results=true, last_app_id=50>

# Every game, a page at a time (about 200,000 in 4 calls)
apps = []
last_appid = 0
loop do
  page = client.app_list.retrieve(last_appid: last_appid, max_results: 50_000)
  break unless page

  apps.concat(page.apps)
  break unless page.have_more_results

  last_appid = page.last_app_id
end
```

On the last page Steam leaves out `have_more_results` (so `false`) and `last_app_id` (`nil`).

#### `app_news`

The latest news of an app.

- `count:` is the number of items, 20 by default.
- `maxlength:` (default 300) shortens each item's contents.
- `enddate:` (unix time) only returns news up to that time. To go further back, pass the last item's `date`; that item comes back again.
- `feeds:` only returns news from those feeds, by `feed_name`, e.g. `["tf2_blog"]`.

```ruby
client.app_news.retrieve(appid: 440, count: 5).first
# => #<data SteamApiClient::NewsItem gid="...", title="Team Fortress 2 Update Released", url="https://steamstore-a.akamaihd.net/news/externalpost/...",
#     is_external_url=true, author="erics", contents="...", feed_label="Community Announcements", date=1792179520,
#     feed_name="steam_community_announcements", feed_type=1, app_id=440, tags=["patchnotes"]>
```

#### `app_global_achievements`

The share of players who unlocked each achievement of an app, in percent.

```ruby
client.app_global_achievements.retrieve(appid: 440).first
# => #<data SteamApiClient::GlobalAchievement name="TF_SCOUT_LONG_DISTANCE_RUNNER", percent=49.5>
```

#### `app_schema`

🔑 The achievements and stats an app defines, with display names, descriptions and icons in the requested language. `locale:` defaults to `"english"` (Steam's language names, e.g. `"portuguese"`). `nil` when the app has neither.

```ruby
schema = client.app_schema.retrieve(appid: 620)
schema.game_name # => "Portal 2"
schema.achievements.first
# => #<data SteamApiClient::AppSchema::Achievement name="ACH.SURVIVE_CONTAINER_RIDE", display_name="Wake Up Call",
#     description="Survive the manual override", hidden=false, icon="https://...jpg", icon_gray="https://..._BW.jpg", default_value=0>
schema.stats.first # => #<data SteamApiClient::AppSchema::Stat name="PS3.SP.progress", display_name=nil, default_value=0>
```

Achievement `name`s are the API names `player_achievements` and `app_global_achievements` return, so the schema adds display names and icons to them:

```ruby
titles = schema.achievements.to_h { [_1.name, _1.display_name] }
client.player_achievements.retrieve(appid: 620, steamid: id).achievements.select(&:achieved).map { titles[_1.name] }
```

Hidden achievements usually have no `description` (`nil`). `game_name` is often `""` or an internal name. An unknown app raises `Errors::HttpBadRequest`, and an unreleased one `Errors::HttpForbidden`.

#### `game_current_players`

The number of players in a game right now.

```ruby
client.game_current_players.retrieve(appid: 440) # => 88231
```

An unknown app raises `Errors::HttpNotFound`.

## Results

Results are immutable [`Data`](https://docs.ruby-lang.org/en/3.3/Data.html) objects, Integers, or Arrays of them:

- They compare by value, are deeply frozen (strings and lists included), and work with pattern matching:

  ```ruby
  case client.player_summaries.retrieve(steamids: [id]).first
  in {community_visibility_state: 3, persona_name:} then "#{persona_name} has a public profile"
  in nil then "no such player"
  else "private profile"
  end
  ```

- `#to_h` returns a plain Hash, nested parts included. `#to_json` and `#as_json` use the same shape, so `JSON.generate(model)` works.
- `#inspect` shortens long strings and lists, so a model with full HTML descriptions stays readable in a console or log.
- `Model.fields` exposes each model's fields for introspection; the [Model fields](#model-fields) section lists the same fields and the docs test checks that they stay in sync.
- Lists Steam leaves out are `[]`. Data that isn't visible (private profiles, unavailable apps, unmatched vanity URLs) is `nil`.

## Errors

```
StandardError
└── SteamApiClient::Errors::Error                     # every error below
    ├── SteamApiClient::Errors::ApiError              # Steam answered with an HTTP error
    │   ├── HttpBadRequest            (400)
    │   ├── HttpUnauthorized          (401)
    │   ├── HttpForbidden             (403)
    │   ├── HttpNotFound              (404)
    │   ├── HttpTimeout               (408, or no answer within the timeouts)
    │   ├── HttpTooManyRequests       (429)  #retry_after
    │   ├── HttpUnavailableForLegalReasons (451)
    │   ├── HttpInternalServerError   (500)
    │   ├── HttpBadGateway            (502)
    │   ├── HttpServiceUnavailable    (503)  #retry_after
    │   └── HttpGatewayTimeout        (504)
    ├── SteamApiClient::Errors::ConnectionError       # Steam couldn't be reached: DNS, refused connection, TLS
    ├── SteamApiClient::Errors::ResponseParseError    # the body isn't the JSON the endpoint returns
    ├── SteamApiClient::Errors::MissingApiToken       # the endpoint needs a key and the client has none
    └── SteamApiClient::Model::Error                  # a value doesn't fit a model (a call raises ResponseParseError instead)
ArgumentError                                         # missing, unknown or invalid arguments
```

- Other HTTP error statuses raise a plain `ApiError`. Its message has the status code and Steam's body.
- `ApiError#status_code` and `ApiError#response` are Steam's status and answer, both `nil` when a request timed out.
- `ConnectionError` is **not** an `ApiError`, and has the adapter's error as `#cause` (a redacted copy, without its own cause, when it shows the API key). A timed-out request is an `HttpTimeout` without a response.
- `ResponseParseError#response` is the response, and `#cause` the JSON error (without its details when the body shows the API key) or the `SteamApiClient::Model::Error` naming the field that didn't match.
- None of the messages contain the API key.

To rescue everything that comes from Steam or the network:

```ruby
begin
  client.player_friends.retrieve(steamid: 76561197960435530)
rescue SteamApiClient::Errors::HttpUnauthorized
  [] # a private friend list
rescue SteamApiClient::Errors::Error => error
  warn error.message
end
```

It also catches `MissingApiToken`. Invalid arguments raise Ruby's `ArgumentError`, which it doesn't catch.

In your specs, raise an error with a message as you would any other: `raise SteamApiClient::Errors::HttpNotFound, "no such app"`. Its `status_code` and `response` are `nil`.

### Retrying

Give the client `retries` and it retries the answers that can succeed later: `429 Too Many Requests`, `502 Bad Gateway`, `503 Service Unavailable` and `504 Gateway Timeout`. It's off by default.

```ruby
client = SteamApiClient::Client.new(api_token: ENV["STEAM_API_KEY"], retries: 2)

client.player_level.retrieve(steamid: 76561197960435530)
# 429 with Retry-After: 5 → waits 5s, tries again
# still failing after 2 retries → raises HttpTooManyRequests
```

- Retries go through Faraday's retry middleware ([faraday-retry](https://github.com/lostisland/faraday-retry)), added to the client's connection before your own middleware.
- Before each retry it waits 1s, then 2s, 4s, and so on. When Steam's `Retry-After` header asks for longer, it waits that long instead.
- No wait is longer than `max_retry_wait` (30s by default). When Steam asks for a longer wait than that, the error is raised at once instead of retrying too early.
- `retries: 2` means up to 3 requests. When they all fail, the last error is raised.
- Other errors (other 4xx and 5xx statuses, timeouts, connection failures) are never retried.
- The settings are read when the client sends its first request, which builds its connection. To change them afterwards, create a new client.
- The waits block the calling thread. In a web request, keep `retries` and `max_retry_wait` low, or retry from a background job.

To retry other errors, or decide per call, rescue them yourself. `HttpTooManyRequests` and `HttpServiceUnavailable` expose `#retry_after`, the seconds from Steam's `Retry-After` header (`nil` when it sends none):

```ruby
RETRYABLE = [
  SteamApiClient::Errors::HttpTooManyRequests, SteamApiClient::Errors::HttpBadGateway,
  SteamApiClient::Errors::HttpServiceUnavailable, SteamApiClient::Errors::HttpGatewayTimeout,
  SteamApiClient::Errors::HttpTimeout
].freeze

def with_retries(attempts: 3)
  tries = 0
  begin
    yield
  rescue *RETRYABLE => error
    tries += 1
    raise if tries >= attempts

    sleep((error.respond_to?(:retry_after) && error.retry_after) || 2**tries)
    retry
  end
end

with_retries { client.game_current_players.retrieve(appid: 440) }
```

Don't retry other 4xx errors: they won't succeed on their own.

## Limits and caveats

- **Rate limits.** Steam's [Web API terms](https://steamcommunity.com/dev/apiterms) allow 100,000 calls per day per key. The Storefront API (`app_details`, `package_details`, `app_dlc`, `store_search`, `featured`, `featured_categories`) is rate limited per IP address, commonly reported at about 200 requests per 5 minutes. Both answer `429` when you go over. Cache what you can.
- **The Storefront API is unofficial.** The Storefront endpoints use the API behind Steam's store and Big Picture mode. Valve doesn't document it, and its fields change without notice.
- **Private profiles.** What a player hides depends on their privacy settings. Depending on the endpoint, Steam answers with an error (`player_achievements`: 403, `player_game_stats`: 400, `player_friends`: 401) or with empty data, which the gem returns as `nil` or `[]` (`player_owned_games`, `player_recent_games`, `player_level`, `player_badges`, `player_wishlist`, `player_wishlist_count`, `player_followed_games`). Steam answers the same way for an empty wishlist, so the wishlist endpoints can't tell the two apart. `player_summaries` still returns the public part of the profile.
- **The key is in the URL.** Steam requires `?key=...` in the query string. Treat logs of request URLs as secrets (see [Configuration](#configuration)), and [rotate your key](https://steamcommunity.com/dev/apikey) if it leaks.
- **SteamIDs are 64 bit Integers** (e.g. `76561197960435530`). Use `player_steamid` to get one from a vanity URL.

## Model fields

The lists below match `Model.fields`; the docs test checks that every endpoint and field stays listed.

#### `SteamApiClient::AppDetails`

`app_id`, `type`, `name`, `required_age`, `is_free`, `dlc`, `detailed_description`, `about_the_game`, `short_description`, `supported_languages`, `header_image`, `website`, `pc_requirements`, `mac_requirements`, `linux_requirements`, `developers`, `publishers`, `price_overview`, `packages`, `package_groups`, `platforms`, `metacritic`, `categories`, `genres`, `screenshots`, `movies`, `recommendations`, `achievements`, `release_date`, `support_info`, `background`, `background_raw`, `content_descriptors`, `controller_support`, `capsule_image`, `capsule_image_v5`, `legal_notice`, `reviews`

#### `SteamApiClient::AppDetails::Achievements`

`total`, `highlighted`

#### `SteamApiClient::AppDetails::Category`

`id`, `description`

#### `SteamApiClient::AppDetails::ContentDescriptors`

`ids`, `notes`

#### `SteamApiClient::AppDetails::Genre`

`id`, `description`

#### `SteamApiClient::AppDetails::HighlightedAchievement`

`name`, `path`, `hidden`, `archived`

#### `SteamApiClient::AppDetails::Metacritic`

`score`, `url`

#### `SteamApiClient::AppDetails::Movie`

`id`, `name`, `thumbnail`, `dash_av1`, `dash_h264`, `hls_h264`, `highlight`

#### `SteamApiClient::AppDetails::Package`

`package_id`, `percent_savings_text`, `percent_savings`, `option_text`, `option_description`, `can_get_free_license`, `is_free_license`, `price_in_cents_with_discount`

#### `SteamApiClient::AppDetails::PackageGroup`

`name`, `title`, `description`, `selection_text`, `save_text`, `display_type`, `is_recurring_subscription`, `subs`

#### `SteamApiClient::Platforms`

`windows`, `mac`, `linux`

#### `SteamApiClient::AppDetails::Price`

`currency`, `initial`, `final`, `discount_percent`, `initial_formatted`, `final_formatted`

#### `SteamApiClient::ReleaseDate`

`coming_soon`, `date`

#### `SteamApiClient::AppDetails::Requirements`

`minimum`, `recommended`

#### `SteamApiClient::AppDetails::Screenshot`

`id`, `path_thumbnail`, `path_full`

#### `SteamApiClient::AppDetails::SupportInfo`

`url`, `email`

#### `SteamApiClient::AppDlc`

`app_id`, `name`, `dlc`

#### `SteamApiClient::AppDlc::Dlc`

`id`, `name`, `header_image`, `price_overview`, `platforms`, `release_date`, `controller_support`

#### `SteamApiClient::AppDlc::Price`

`currency`, `initial`, `final`, `discount_percent`

#### `SteamApiClient::AppDlc::ReleaseDates`

`steam`, `mac`, `linux`

#### `SteamApiClient::AppList`

`apps`, `have_more_results`, `last_app_id`

#### `SteamApiClient::AppList::App`

`app_id`, `name`, `last_modified`, `price_change_number`

#### `SteamApiClient::AppSchema`

`game_name`, `game_version`, `achievements`, `stats`

#### `SteamApiClient::AppSchema::Achievement`

`name`, `display_name`, `description`, `hidden`, `icon`, `icon_gray`, `default_value`

#### `SteamApiClient::AppSchema::Stat`

`name`, `display_name`, `default_value`

#### `SteamApiClient::Featured`

`large_capsules`, `featured_win`, `featured_mac`, `featured_linux`, `layout`

#### `SteamApiClient::FeaturedCategories`

`specials`, `coming_soon`, `top_sellers`, `new_releases`, `spotlights`, `daily_deal`

#### `SteamApiClient::FeaturedCategories::Category`

`id`, `name`, `items`

#### `SteamApiClient::FeaturedCategories::Spotlight`

`name`, `header_image`, `body`, `url`

#### `SteamApiClient::FeaturedCategories::SpotlightCategory`

`id`, `name`, `items`

#### `SteamApiClient::FeaturedItem`

`id`, `type`, `name`, `discounted`, `discount_percent`, `original_price`, `final_price`, `currency`, `discount_expiration`, `large_capsule_image`, `small_capsule_image`, `header_image`, `headline`, `windows_available`, `mac_available`, `linux_available`, `streaming_video_available`, `controller_support`

#### `SteamApiClient::Friend`

`steam_id`, `relationship`, `friend_since`

#### `SteamApiClient::Game`

`app_id`, `name`, `img_icon_url`, `playtime_forever`, `playtime_2weeks`, `has_community_visible_stats`, `has_leaderboards`, `content_descriptor_ids`, `playtime_windows_forever`, `playtime_mac_forever`, `playtime_linux_forever`, `rtime_last_played`

#### `SteamApiClient::GlobalAchievement`

`name`, `percent`

#### `SteamApiClient::NewsItem`

`gid`, `title`, `url`, `is_external_url`, `author`, `contents`, `feed_label`, `date`, `feed_name`, `feed_type`, `app_id`, `tags`

#### `SteamApiClient::OwnedGames`

`game_count`, `games`

#### `SteamApiClient::PackageDetails`

`package_id`, `name`, `page_content`, `purchase_text`, `page_image`, `header_image`, `small_logo`, `apps`, `price`, `platforms`, `controller`, `release_date`

#### `SteamApiClient::PackageDetails::App`

`id`, `name`

#### `SteamApiClient::PackageDetails::Controller`

`full_gamepad`

#### `SteamApiClient::PackageDetails::Price`

`currency`, `initial`, `final`, `discount_percent`, `individual`

#### `SteamApiClient::PlayerAchievements`

`steam_id`, `game_name`, `achievements`

#### `SteamApiClient::PlayerAchievements::Achievement`

`name`, `achieved`, `unlock_time`, `display_name`, `description`

#### `SteamApiClient::PlayerBadges`

`player_level`, `player_xp`, `player_xp_needed_current_level`, `player_xp_needed_to_level_up`, `badges`

#### `SteamApiClient::PlayerBadges::Badge`

`badge_id`, `level`, `completion_time`, `xp`, `scarcity`, `app_id`, `community_item_id`, `border_color`

#### `SteamApiClient::PlayerBan`

`steam_id`, `community_banned`, `vac_banned`, `number_of_vac_bans`, `days_since_last_ban`, `number_of_game_bans`, `economy_ban`, `bans`

#### `SteamApiClient::PlayerBan::Ban`

`app_id_min`, `app_id_max`, `ban_start_time`, `ban_type`, `ban_provider_id`

#### `SteamApiClient::PlayerGameStats`

`steam_id`, `game_name`, `stats`, `achievements`

#### `SteamApiClient::PlayerGameStats::Achievement`

`name`, `achieved`

#### `SteamApiClient::PlayerGameStats::Stat`

`name`, `value`

#### `SteamApiClient::PlayerSummary`

`steam_id`, `persona_name`, `profile_url`, `avatar`, `avatar_medium`, `avatar_full`, `avatar_hash`, `persona_state`, `persona_state_flags`, `community_visibility_state`, `profile_state`, `last_logoff`, `comment_permission`, `real_name`, `time_created`, `country_code`, `primary_clan_id`, `game_id`, `game_extra_info`, `game_server_ip`, `lobby_steam_id`, `state_code`, `city_id`

#### `SteamApiClient::RecentGames`

`total_count`, `games`

#### `SteamApiClient::StoreSearchResult`

`id`, `type`, `name`, `price`, `tiny_image`, `metascore`, `platforms`, `streaming_video`, `controller_support`

#### `SteamApiClient::StoreSearchResult::Price`

`currency`, `initial`, `final`

#### `SteamApiClient::WishlistItem`

`app_id`, `priority`, `date_added`
