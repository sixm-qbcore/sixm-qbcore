# Several Discord servers

One game server can look at several Discord servers. For example a main community and a separate one for the police.

## Set it up

1. Invite the **same bot** to each Discord server, with the same address ([Creating the bot](create-bot.md#4-invite-the-bot)). With **Public Bot** off, you must be the one who invites it, and you need Manage Server there.
2. Write one block for each:

```toml
[discord]
enabled = false
require_membership = false

[[discord.guilds]]
id = "MAIN_SERVER_ID"
name = "Main Community"
required = true

[[discord.guilds]]
id = "POLICE_SERVER_ID"
name = "Police Department"
required = false

[discord.staff]
admin = ["MAIN_SERVER_ID:ADMIN_ROLE_ID"]

[discord.permissions]
"job.police" = ["POLICE_SERVER_ID:OFFICER_ROLE_ID"]
```

Here everybody must be in the main community. The police server is only for those who need it.

## Who must be where

| You want | Write |
|---|---|
| Must be in this one | `required = true` in its block |
| Must be in all of them | `required = true` in every block |
| Must be in at least one | `require_membership = true` under `[discord]`, and `required = false` in the blocks |
| No need to be in any | leave both at `false` |

## Which server a role comes from

- `"ROLE_ID"` is looked for in all listed Discord servers.
- `"SERVER_ID:ROLE_ID"` is looked for in that one only. The server must be in the list above, or the part is refused as a mistake.
- With `mode = "all"` in the whitelist the roles may come from different Discord servers.

In scripts, the last argument chooses one. Without it every listed Discord server counts:

```luau
local MAIN = "MAIN_SERVER_ID"
local ROLE = "ADMIN_ROLE_ID"

local function adminInMain(id)
	return call("leonidamp_discord", "HasDiscordRole", id, ROLE, MAIN) == true
end
```

## Keep in mind

- Staff of **every** listed Discord server who can hand out a mapped role can hand out what it gives. List only servers you trust.
- Each Discord server means one more question to Discord per player. See [Performance](performance.md).
- If one of them can't be read (bot removed, Discord trouble), roles from that one stop counting. The others go on. The panel shows which one it is.
- For **joining**, such a Discord server only matters if the answer depends on it. Being a member of another listed one is enough for `require_membership`. A role found elsewhere is enough for `mode = "any"`. But a `required` one that can't be read refuses the join, and so does a `denied` role written without its server's ID, because it could be in the one that can't be read. Write `SERVER_ID:ROLE_ID` in `denied` to avoid that.
- The list may hold at most 64.
