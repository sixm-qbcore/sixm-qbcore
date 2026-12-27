# Roles

You decide what a Discord role means on your game server. There are three uses:

| Use | Where | Page |
|---|---|---|
| A staff rank | `[discord.staff]` | [Staff](staff.md) |
| Being let in | `[discord.whitelist]` | [Whitelist](whitelist.md) |
| A named permission for scripts | `[discord.permissions]` | below |

Roles are always written as **IDs**, not names. A name can be changed or used twice, an ID can't.

## Find a role's ID

1. Turn on **User Settings > Advanced > Developer Mode** in Discord.
2. Open **Server Settings > Roles**.
3. Right-click the role, or open its **...** menu, and choose **Copy Role ID**.

With the panel you don't need this: open **Discord > Roles**, choose your Discord server, and pick roles by name from the lists. The bot must be connected.

Don't use the **@everyone** role. Its ID is the same number as the Discord server's ID, and members don't carry it in their role list. To mean "every member", use `require_membership` ([Discord servers](guilds.md)).

## Two ways to write a role

```text
"YOUR_ROLE_ID"                    the role, in any of your listed Discord servers
"YOUR_SERVER_ID:YOUR_ROLE_ID"     the role, only in that Discord server
```

Role IDs are unique in all of Discord, so the short form is enough for almost everybody.

## Named permissions

A permission is a name you make up, such as `job.police`. You give it to roles here, and a script asks for the name. So the script never has to know your role IDs.

```toml
[discord.permissions]
"job.police" = ["YOUR_POLICE_ROLE_ID"]
"job.*"      = ["YOUR_ALL_JOBS_ROLE_ID"]
"vip.garage" = ["YOUR_VIP_ROLE_ID", "YOUR_BOOSTER_ROLE_ID"]
```

- One of the roles in the list is enough.
- `job.*` covers `job.police`, `job.medic` and everything else that starts with `job.`.
- Put the name in quotes, because of the dot.
- Names use letters, digits, `_`, `-` and `.`, with one `*` allowed at the end. At most 64 characters.
- A permission does nothing by itself. A script has to ask for it: see [Developer API](developer-api.md).

A place on the map can ask for a permission too, without a script:

```text
/place set 12 requires vip.garage
```

`12` is the place's number from `/place list`. Whoever lacks the permission reads that they need a role in your Discord.

This works for places you added yourself with `/place`. The ready-made ones have a number below zero, such as `-6`, and the command refuses them. For those open `leonidamp_core/config/places.luau` and write the setting in the braces at the end of the place's line. If the line has no braces, add them, then restart the server:

```luau
add("garage", "central", "Public garage", -6566.39,2057.20,18.68, "blip_garage","white",{requires="vip.garage"})
```

### The setting `requires`

Many LeonidaMP resources have a setting `requires`. Without it nothing changes.

| Resource | Where to write it | What then needs the permission |
|---|---|---|
| any place | `/place set <number> requires <permission>` | Using the place. A shop or heist place can't be robbed without it either |
| `leonidamp_jobcenter` | a line of `Config.jobs` | Applying and starting |
| `leonidamp_society` | `Config.requires`, by job | Being hired by a boss |
| `leonidamp_jobs` | `Config.requires`, by job; also an armoury, an item in it, a vehicle of the fleet | Going on duty and doing the work |
| `leonidamp_shops` | a shop, an item, a vehicle category or a vehicle | Buying |
| `leonidamp_clothing` | `Config.requires`, by slot or type | Buying |
| `leonidamp_craftbench` | a kind of bench or a recipe | Working there, making it |
| `leonidamp_garage` | a garage or impound place | Using it. Don't set it on the only impound |
| `leonidamp_residence` | `Config.requires`: `buy`, `rent`, `homes` | Buying or renting |
| `leonidamp_core` | `Config.characters.requires` | Extra character slots |

Example, in `leonidamp_jobs/config.luau`:

```luau
Config = {
	requires = { police = "job.police" },
}
```

The real file has more in it. Only change its line `requires = {},`.

- Losing the permission stops **new** use. Jobs, vehicles, homes, items and characters stay.
- A job can be reached in several ways. For a job that is only for a role, set it in the job center, the society **and** `leonidamp_jobs`. Staff may still give any job to anyone.
- A permission that isn't in `[discord.permissions]` is refused to everybody, and the console says so once.
- Players read the name of the permission. Give it a nicer one in `rights` of `leonidamp_lib/config.luau`: `["vip.vehicles"] = "VIP vehicles"`.

All details: [leonidamp_lib](../../resources/leonidamp_lib/README.md).

These permissions are not the ones in `permissions.txt` and not those of the core's staff groups. `job.police` here doesn't make anybody a police officer.

## When something is wrong

| Part | With a wrong ID or name in it |
|---|---|
| `[discord.permissions]` | That one permission is off. The others work |
| `[discord.staff]` | A wrong ID: that one rank is off. A name other than `helper`, `mod` or `admin`: the **whole** part is off, and nobody gets a rank from Discord |
| `[discord.whitelist]` | While the whitelist is on, every join is refused |

The console names the part, for example `Invalid discord.permissions`.

## Changes

While the bot is connected, a role you give or take in Discord reaches the game server by itself. The player doesn't have to reconnect. How fast: [Security and privacy](security-privacy.md#how-fast-a-lost-role-takes-effect).

After changing `server.toml`, type `discord reload` in the server console.
