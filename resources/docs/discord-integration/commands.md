# Commands

## In the game (chat)

These exist only while `[discord] enabled` is on. When it is off, the console says `[leonidamp_discord] Disabled in server.toml` at the start.

| Command | Who | What it does |
|---|---|---|
| `/discordhelp` | everybody | Says which Discord commands there are |
| `/discordstatus` | everybody | Shows your own link status, how many roles were found and your staff rank from Discord. For example `Discord linked - 4 roles - mod` |
| `/refreshroles` | everybody, for themselves | Asks the website and Discord again now. Once every 15 seconds (`refreshCooldownSeconds` in `leonidamp_discord/config.luau`) |
| `/refreshroles 7` | server admins, and staff groups with `command.refreshroles` | The same for player number 7 |

The `admin` group already has `command.refreshroles`, because it has `command.*`. To give it to `mod`, add it to that group in `leonidamp_core/config/permissions.luau`.

Normally nobody needs `/refreshroles`: changes arrive by themselves.

## In the server console

Type these in the server's window or in the panel's console, without a slash.

| Command | What it does |
|---|---|
| `discord reload` | Reads `[discord]` in `server.toml` again, without a restart |
| `discordstatus` | While Discord is on: prints the bot's state in one word: `connecting`, `ready`, `degraded`, `failed` or `no_token`. It doesn't say why: [what each one means](troubleshooting.md#bot-state) |
| `refreshroles 7` | Checks player number 7 now. `Use /refreshroles [player number].` means that nobody with that number is in |
| `players` | Lists who is in, with their numbers |

### What `discord reload` answers

| Answer | Meaning |
|---|---|
| `[discord] read again` | Done |
| `[discord] read again (leonidamp_discord isn't running)` | Read, but the resource is stopped. Start it with `start leonidamp_discord` |
| `...; restart the server for enabled: it still runs with the old value` | The rest is taken over. The named settings need a restart. These are `enabled`, `app`, `bot_token_env`, `issuer` and `identity_refresh` |
| `[discord] stays as it was: ...` | The file has a mistake. Nothing was changed. The text says what is wrong. `invalid configuration near line 69` means a missing quote or bracket near that line, or a part such as `[discord.staff]` that is there twice |

Lines such as `Invalid discord.staff` after a reload name a part with a mistake in it: [Troubleshooting](troubleshooting.md#mistakes-in-the-settings).

A new **token** always needs a restart.

`discord reload` works only in the console. A player who types `/discord reload` changes nothing.

## Only for the panel

`discord_panel` is how the Admin panel talks to the running server. Don't type it yourself. It works in the console only.

## The panel

The page **Discord** of the LeonidaMP Admin panel works on the same `[discord]` part. Saving also reloads it. Changing something needs a panel account with the admin role.

| Tab | What is there |
|---|---|
| **Status** | Bot status, gateway, last success, waiting requests, and the players with their status and role. **Test connection** asks Discord. **Refresh all** checks every player now |
| **Settings** | On and off, refresh interval, the token, your Discord servers |
| **Roles** | Staff ranks and permissions, with a preview |
| **Whitelist** | Who may join |
| **Action Log** | The latest changes of links, roles and ranks |

**Refresh** at the top throws away changes you have not saved, after asking.

The panel's older page **Whitelist** in the menu is another thing: a list of players, without Discord.
