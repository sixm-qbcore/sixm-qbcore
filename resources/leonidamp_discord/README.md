# Discord access

See the [Discord integration guide](../../docs/discord-integration/README.md) for setup and troubleshooting.

Set `[discord]` in server.toml and start this resource after leonidamp_core.
With `enabled = false` (the default), the resource logs one line, registers no
commands or join checks and grants nothing. Supply the bot token through Admin or the server environment.
Never put it in server.toml. Players sign in with Discord in the launcher.

## Access rules

Use guild names recognizable to players. Role lists accept decimal strings or
`guild:role` strings. Fresh membership in a configured guild contributes its roles.
The highest eligible helper, mod or admin mapping applies temporarily. Owner,
permission management, permanent ranks and resource control remain outside the
Discord grant. The manual rank remains the saved rank. Native integration
supersedes the legacy SQLite worker.

The core checks the linked identity and role on staff access. The resource renews
active grants every 1.5 seconds. A five-second lease limits a missed renewal.
Downgrades close staff tools and invalidate pending work. Named permissions are
separate from staff ranks. Use names of up to 64 characters, such as
`vip.slots`, or a namespace wildcard like `vip.*`. For optional extra character
slots set `Config.characters.requires = { ["vip.slots"] = 2 }` in core.

Account, membership, required guilds, whitelist and maintenance checks default
to off. Membership requires at least one configured community. Each required
guild must also match. An enabled whitelist checks denied roles first and then
the allowed roles in any or all mode. An enabled whitelist needs at least
one allowed or denied role, even during maintenance. For staff-only access,
leave the whitelist disabled and enable maintenance on its own. Maintenance
requires a mapped Discord staff role. An unreadable guild blocks admission
only when a rule needs its result.
A single fresh match satisfies membership or any-role checks. An unqualified
denied role requires reading every configured guild. The admission watchdog
allows 4.7 seconds within the connection deadline. Refusals
including any custom message are limited to 200 characters.

## Reloading

Saving settings reuses verified roles and the current gateway connection.
Only new guilds need a lookup. Removing a guild or mapping takes effect
immediately. Reloading cannot extend the lifetime of a role or rotate the
bot token. Restart the server to change credentials.

Malformed admission rules block joins until corrected. A false whitelist
disables that check. Use the server console or a staff account to run
`discordstatus` for configuration errors and the names of inaccessible
guilds. Other players see only their own status.

## Operations

Players can use `/discordhelp`, `/discordstatus` and `/refreshroles`.
`Config.refreshCooldownSeconds` in `config.luau` sets the wait between a player's
refresh requests (15 seconds by default).
Refreshing someone else with `/refreshroles <id>` requires operator
access or the core permission `command.refreshroles`. Notices follow core's
English or French locale.

The server ignores `/discord_panel` in player chat. In the server console, use `discord_panel <32 lowercase hex digits> <operation> <JSON object>`.
Operations are status, test, players, refresh, roles, preview, audit and reload.
The reply is one line beginning with `@leonidamp_discord` and the request key.
Replies of 64 KiB or more return a size error. Audit history keeps the latest
128 rank changes and 128 other transitions independently in memory and
resource storage. It contains timestamps, action, player name, Discord
account and mapped rank, without role IDs or credentials.
