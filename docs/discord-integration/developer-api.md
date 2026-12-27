# Developer API

For people who write server scripts. Everything here runs on the **server**. A player's game can't ask, and can't send these events.

First rule: **ask for permissions, not for roles.** The owner decides in `server.toml` which role gives `job.police` ([Roles](roles.md#named-permissions)). Your script then works on every server without a change.

Second rule: check **at the moment** something happens, on the server. Don't keep the answer.

## Three ways to call

| Your resource | Write |
|---|---|
| LeonidaMP resource with `lm_compat.luau` | `LM.discord.can(id, "job.police")` |
| Any other LeonidaMP (Luau) resource | `call("leonidamp_discord", "HasDiscordPermission", id, "job.police")` |
| FiveM-style resource | `exports.leonidamp_discord:HasDiscordPermission(id, "job.police")` |

`id` is the player's number on the server (`source`).

When `leonidamp_discord` is missing or stopped:

- `LM.discord`: every yes-or-no question is `false`. Nothing raises an error. **Use this if you can.**
- `call`: gives `nil` and the reason. Compare with `== true`.
- `exports`: raises an error, as in FiveM. Check `GetResourceState("leonidamp_discord") == "started"` first.

To get `LM`, start from [leonidamp_template](../../resources/leonidamp_template/README.md). It needs these lines in `resource.toml`:

```toml
dependencies = ["leonidamp_core", "leonidamp_lib", "leonidamp_bridge"]
server_scripts = ["leonidamp.luau", "lm_compat.luau", "server.luau"]
```

The `call` form needs no dependency at all. A `resource.toml` with `server_scripts = ["server.luau"]` is enough.

To try a new folder in `resources`, type `refresh` and `start my_script` in the server console. After a change: `restart my_script`.

## All functions

| `LM.discord` | Export | Gives |
|---|---|---|
| `identifier(id)` | `GetDiscordIdentifier(id)` | the Discord ID as text, or nil |
| `roles(id, guild?)` | `GetDiscordRoles(id, guild?)` | a list of role IDs |
| `hasRole(id, role, guild?)` | `HasDiscordRole(id, role, guild?)` | true or false |
| `hasAnyRole(id, roles, guild?)` | `HasAnyDiscordRole(id, roles, guild?)` | true or false |
| `hasAllRoles(id, roles, guild?)` | `HasAllDiscordRoles(id, roles, guild?)` | true or false. An empty list is false |
| `isLinked(id)` | `IsDiscordLinked(id)` | true or false |
| `isMember(id, guild?)` | `IsDiscordMember(id, guild?)` | true or false |
| `refresh(id)` | `RefreshDiscordRoles(id)` | true when a check was queued, else false and why: a [status word](troubleshooting.md#player-status), `busy` or `no_access` |
| `permissions(id)` | `GetDiscordPermissions(id)` | a list of names, as written in `server.toml` |
| `can(id, name)` | `HasDiscordPermission(id, name)` | true or false. The export adds a second value, `"unknown_permission"`, when no line in `server.toml` covers that name. Names have at most 64 characters |
| `status(id)` | `GetDiscordSyncStatus(id)` | a table, see below |

`guild` is a Discord server's ID. Without it, every configured Discord server counts. IDs are always **text** (in quotes). A number would lose digits.

`LM.discord` functions also take a player object in place of the number.

One more, only in `LM.discord`: `missing(id, name)` gives nil when the player has the permission, else a sentence for the player that says what is missing. It is what the setting [`requires`](roles.md#the-setting-requires) uses.

Five small finished resources to copy: [examples](../../resources/leonidamp_discord/examples/README.md).

## Examples: LM.discord

Replace the placeholder words. Each example is complete for its purpose and does nothing until you call it.

### identifier

```luau
local function logArrival(id)
	local discordId = LM.discord.identifier(id)
	if discordId then
		print(`player {id} is Discord account {discordId}`)
	else
		print(`player {id} is not linked`)
	end
end
```

### roles

```luau
local function countRoles(id)
	local roles = LM.discord.roles(id) or {}
	print(`player {id} has {#roles} roles`)
	for _, role in roles do
		print(role)
	end
end
```

### hasRole

```luau
local BOOSTER = "YOUR_BOOSTER_ROLE_ID"

local function isBooster(id)
	return LM.discord.hasRole(id, BOOSTER)
end
```

### hasAnyRole

```luau
local EMERGENCY = { "YOUR_POLICE_ROLE_ID", "YOUR_MEDIC_ROLE_ID" }

local function isEmergency(id)
	return LM.discord.hasAnyRole(id, EMERGENCY)
end
```

### hasAllRoles

```luau
local PILOT = { "YOUR_POLICE_ROLE_ID", "YOUR_PILOT_LICENCE_ROLE_ID" }

local function mayFlyPoliceHelicopter(id)
	return LM.discord.hasAllRoles(id, PILOT)
end
```

### isLinked

```luau
local function askToLink(id)
	if LM.discord.isLinked(id) then return end
	LM.ui.notify(id, "Sign in with Discord in the launcher to use this.", "error")
end
```

### isMember

```luau
local MAIN = "YOUR_SERVER_ID"

local function dailyBonusAllowed(id)
	return LM.discord.isMember(id, MAIN)
end
```

### refresh

```luau
local function checkAgain(id)
	local queued, why = LM.discord.refresh(id)
	if not queued then
		print(`no new check for player {id}: {why or "unknown"}`)
	end
end
```

You rarely need this. Role changes arrive by themselves, and you hear of them through the [events](#events).

### permissions

```luau
local function listPermissions(id)
	local names = LM.discord.permissions(id) or {}
	print(`player {id}: {table.concat(names, ", ")}`)
end
```

The list holds the names as the owner wrote them, so `job.*` appears as `job.*`. To test one name use `can`.

### can

```luau
local function openArmoury(id)
	if not LM.discord.can(id, "job.police") then
		LM.ui.notify(id, "You are not allowed to open this.", "error")
		return
	end
	print(`player {id} opened the armoury`)
end
```

### missing

```luau
local function openGarage(id)
	local why = LM.discord.missing(id, "vip.garage")
	if why then
		LM.ui.notify(id, why, "error")
		return
	end
	print(`player {id} opened the VIP garage`)
end
```

### status

```luau
local function explain(id)
	local s = LM.discord.status(id)
	if not s then
		print("leonidamp_discord is not running")
		return
	end
	print(`linked: {s.linked}, status: {s.status}, member: {s.member}`)
	print(`fresh: {s.fresh}, checked: {s.checked}, group: {s.group or "none"}`)
end
```

| Field | Meaning |
|---|---|
| `linked` | the player's Discord account is known right now |
| `status` | why or why not: [every status word](troubleshooting.md#player-status) |
| `member` | in at least one configured Discord server |
| `fresh` | the roles were confirmed within the last 5 minutes. `false`: they count as none |
| `checked` | when that was, in seconds since 1970. `0`: never |
| `group` | the staff group the roles stand for, or nil. A rank given by hand is not shown here |

## Examples: every export

The same questions with `call`, for resources without `LM`. This is one file.

```luau
local DISCORD = "leonidamp_discord"
local GUILD = "YOUR_SERVER_ID"
local ROLE = "YOUR_ROLE_ID"
local OTHER_ROLE = "YOUR_OTHER_ROLE_ID"

local function show(id)
	-- nil when not linked, and also when the resource isn't running
	local discordId = call(DISCORD, "GetDiscordIdentifier", id)
	print("identifier", discordId or "none")

	local roles = call(DISCORD, "GetDiscordRoles", id, GUILD) or {}
	print("roles", table.concat(roles, ", "))

	-- "== true" turns "resource not running" into a clean no
	print("has role", call(DISCORD, "HasDiscordRole", id, ROLE) == true)
	print("has any", call(DISCORD, "HasAnyDiscordRole", id, { ROLE, OTHER_ROLE }) == true)
	print("has all", call(DISCORD, "HasAllDiscordRoles", id, { ROLE, OTHER_ROLE }) == true)
	print("linked", call(DISCORD, "IsDiscordLinked", id) == true)
	print("member", call(DISCORD, "IsDiscordMember", id, GUILD) == true)

	local names = call(DISCORD, "GetDiscordPermissions", id) or {}
	print("permissions", table.concat(names, ", "))
	print("may", call(DISCORD, "HasDiscordPermission", id, "job.police") == true)

	local status = call(DISCORD, "GetDiscordSyncStatus", id)
	print("status", if status then status.status else "resource not running")

	local queued, why = call(DISCORD, "RefreshDiscordRoles", id)
	print("refresh", queued == true, why or "")
end

-- Try it from the server console only: showdiscord 7
register_command("showdiscord", function(source, args)
	if source ~= 0 then return end
	local id = tonumber(args[1])
	if id then show(id) end
end)
```

From a FiveM-style server script (Lua):

```lua
RegisterCommand("armoury", function(source)
	if GetResourceState("leonidamp_discord") ~= "started" then return end
	if exports.leonidamp_discord:HasDiscordPermission(source, "job.police") then
		print(GetPlayerName(source) .. " may open the armoury")
	end
end, false)
```

`GetPlayers()` gives the numbers as **text**, as in FiveM. The exports and `LM.discord` accept these IDs directly. A text ID must have one to ten decimal digits, without spaces, signs or a decimal point.

```lua
for _, id in ipairs(GetPlayers()) do
	if exports.leonidamp_discord:IsDiscordLinked(id) then print(GetPlayerName(id)) end
end
```

`leonidamp_bridge` offers the same under names FiveM scripts may expect: `getPlayerIdentifierByType(source, "discord")`, `getDiscordRoles`, `hasDiscordRole`, `hasAnyDiscordRole`, `hasAllDiscordRoles`, `isDiscordLinked`, `isDiscordMember`, `refreshDiscordRoles`, `getDiscordPermissions`, `hasDiscordPermission` and `getDiscordSyncStatus`. These answer no while `leonidamp_discord` is away.

FiveM scripts that look for `discord:` in `GetPlayerIdentifiers(source)` find `discord:<id>` there while the player is linked.

## Events

Local server events. Any server resource can listen with `on` (FiveM style: `AddEventHandler`). **Never** register them with `net.on` or `RegisterNetEvent`: then a player's game could send them.

| Event | Arguments | When |
|---|---|---|
| `leonidamp:discord:ready` | none | the resource has started. The bot may still be connecting |
| `leonidamp:discord:linked` | `id, discordId` | a player's account is known |
| `leonidamp:discord:unlinked` | `id, why` | it isn't any more. `why`: a [status word](troubleshooting.md#player-status), `changed` (another account), `left` (player disconnected) or `stopped` (the resource stopped while the player was still online) |
| `leonidamp:discord:rolesUpdated` | `id, guild, roles` | roles or membership in one Discord server changed. Also after the first check |
| `leonidamp:discord:roleAdded` | `id, guild, role` | once for each role that is new |
| `leonidamp:discord:roleRemoved` | `id, guild, role` | once for each role that is gone |
| `leonidamp:discord:permissionsChanged` | `id, added, removed` | two lists of names |
| `leonidamp:discord:syncFailed` | `why` | Discord gave trouble: [reasons](troubleshooting.md#bot-reasons) |

An example for every event:

```luau
on("leonidamp:discord:ready", function()
	print("Discord resource started")
end)

on("leonidamp:discord:linked", function(id, discordId)
	print(`player {id} linked as {discordId}`)
end)

on("leonidamp:discord:unlinked", function(id, why)
	print(`player {id} no longer linked: {why}`)
end)

on("leonidamp:discord:rolesUpdated", function(id, guild, roles)
	print(`player {id} has {#roles} roles in {guild}`)
end)

on("leonidamp:discord:roleAdded", function(id, guild, role)
	print(`player {id} got {role} in {guild}`)
end)

on("leonidamp:discord:roleRemoved", function(id, guild, role)
	print(`player {id} lost {role} in {guild}`)
end)

on("leonidamp:discord:permissionsChanged", function(id, added, removed)
	print(`player {id}: +{table.concat(added, ", ")} -{table.concat(removed, ", ")}`)
end)

on("leonidamp:discord:syncFailed", function(why)
	print(`Discord: {why}`)
end)
```

Things to know:

- When roles can't be confirmed any more, they are reported as removed. When they are confirmed again, they are reported as added. So **don't give a one-time reward in `roleAdded`** without remembering that you gave it.
- After `unlinked`, don't wait for a `roleRemoved` for each role. End what depends on Discord right there, or in `permissionsChanged`.
- When the player has left, `player(id)` may already be nil.

## A complete example

A door that only opens with a permission, and closes again for somebody who loses it. It is switched off until you change the first line.

```luau
local ENABLED = false
local PERMISSION = "job.police"

local inside = {}

local function enter(id)
	if not LM.discord.can(id, PERMISSION) then return false end
	inside[id] = true
	return true
end

local function leave(id)
	if not inside[id] then return end
	inside[id] = nil
	print(`player {id} has to leave the armoury`)
end

if ENABLED then
	register_command("armoury", function(id)
		if id ~= 0 then print(`player {id} may enter: {enter(id)}`) end
	end)

	on("leonidamp:discord:permissionsChanged", function(id)
		if not LM.discord.can(id, PERMISSION) then leave(id) end
	end)

	on("player_left", function(p)
		inside[p.id] = nil
	end)
end
```

And the owner's part in `server.toml`:

```toml
[discord.permissions]
"job.police" = ["YOUR_POLICE_ROLE_ID"]
```

## Without leonidamp_discord: identity

The server itself knows the account, without roles. This works in every server resource, needs `[discord] enabled = true`, and needs no bot.

```luau
local function who(id)
	local account = identity.get(id)
	if account and account.status == "linked" then
		print(`{account.name} is {account.discord}`)
	end
end

on("identity_changed", function(id, now, before)
	print(`player {id}: {before.status} -> {now.status}`)
	if now.status == "linked" then who(id) end
end)

local function checkIdentity(id)
	-- true when queued. At most once in 5 seconds for each player
	return identity.refresh(id)
end
```

`discord.enabled()` says in every server resource whether `[discord] enabled` was on when the server started. On an older server `discord` doesn't exist, so write `discord and discord.enabled and discord.enabled()`.

`discord`, `sub` (the website account's ID), `name` and `expires` are there only while `status` is `linked`. End privileges as soon as it isn't.

## Don't

- Don't use `sub`, a Discord ID or a role that a player's game sent you.
- Don't try to read the bot's token. No script can.
- Don't ask only once around a menu. A role can be taken away while the menu is open: ask again after it.
- Don't use a Discord permission as the only lock on something that can't be undone.
