# Discord servers (guilds)

In the settings a Discord server is called a **guild**, as in Discord's own documentation. Here you say which ones your game server looks at. Roles from any other Discord server count for nothing.

## Find the ID

1. In Discord: **User Settings > Advanced > Developer Mode** on.
2. Right-click the Discord server's icon, then **Copy Server ID**.

An ID is a number of 17 to 20 digits. Always write it in quotes.

## Write it down

```toml
[discord]
enabled = false
require_account = false
require_membership = false

[[discord.guilds]]
id = "YOUR_SERVER_ID"
name = "Main Community"
required = false
```

| Setting | Default | What it does |
|---|---|---|
| `id` | none | The Discord server's ID. Needed |
| `name` | the ID | Your own name for it. Players read it when they are refused, so write the name they know |
| `required` | `false` | `true`: a player must be a member of **this** Discord server to join |
| `require_account` (under `[discord]`) | `false` | `true`: a player must be signed in with Discord |
| `require_membership` (under `[discord]`) | `false` | `true`: a player must be a member of **at least one** of the listed Discord servers |

The last two belong directly under `[discord]`, above the first `[[discord.guilds]]`. In this file format a line belongs to the heading above it, so further down they would be read as part of a guild.

Double brackets mean "one of a list". Write one `[[discord.guilds]]` block for each Discord server. See [Several Discord servers](multiple-guilds.md).

The bot must have joined every Discord server in the list. It can't see the others.

## Who counts as a member

- Somebody who has joined but has not yet accepted the Discord server's rules screen counts as **not** a member.
- Bots are never members.

## When the resource isn't running

With `require_account`, `require_membership`, a `required` or the [whitelist](whitelist.md) on, nobody can join while `leonidamp_discord` is stopped or restarting. Otherwise a crash would open your door. Players who are in stay.

## After a change

Type `discord reload` in the server console, or use the panel. Only `enabled`, `app`, `bot_token_env`, `issuer` and `identity_refresh` need a restart of the game server.

With a wrong ID the console says `Invalid discord.guilds`, and that Discord server is left out. If joining depends on it (`required`, `require_membership`, the whitelist or maintenance), **every join is refused** until it is corrected. That is on purpose.
