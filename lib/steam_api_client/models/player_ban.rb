# frozen_string_literal: true

require_relative "base"

module SteamApiClient
  # Built first, then named PlayerBan::Ban below. Valve shows these keys in an example
  # without explaining them, so none is required.
  # @see https://partner.steamgames.com/doc/webapi/ISteamUser#GetPlayerBans
  ban = Model.define(
    # The range of apps the ban covers (the same ID twice for a single app)
    app_id_min: [:integer, from: :AppIdMin, optional: true],
    app_id_max: [:integer, from: :AppIdMax, optional: true],
    # In unix time
    ban_start_time: [:integer, from: :BanStartTime, optional: true],
    # Steam's own codes, which Valve doesn't document
    ban_type: [:integer, from: :BanType, optional: true],
    ban_provider_id: [:integer, from: :BanProviderId, optional: true]
  )

  # A player's ban status, from `player_bans`. Steam names these keys in PascalCase.
  # @see https://steamapi.xpaw.me/#ISteamUser/GetPlayerBans
  PlayerBan = Model.define(
    steam_id: [:integer, from: :SteamId],
    # Banned from the Steam Community
    community_banned: [:boolean, from: :CommunityBanned],
    vac_banned: [:boolean, from: :VACBanned],
    number_of_vac_bans: [:integer, from: :NumberOfVACBans],
    # Days since the last VAC or game ban (0 when never banned)
    days_since_last_ban: [:integer, from: :DaysSinceLastBan],
    # Bans set by game developers
    number_of_game_bans: [:integer, from: :NumberOfGameBans],
    # Trade ban status: "none", "probation" or "banned"
    economy_ban: [:string, from: :EconomyBan],
    # Each ban, [] when Steam doesn't list them (which it may not do even for banned players)
    bans: [[ban], default: []]
  )
  PlayerBan.const_set(:Ban, ban)
end
