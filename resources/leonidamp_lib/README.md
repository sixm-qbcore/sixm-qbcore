# leonidamp_lib

Shared helpers of the LeonidaMP resources. A script reaches them through `LM.lib` and `LM.discord` of `lm_compat.luau`.

## Settings

Edit `config.luau` and run `restart leonidamp_lib`.

| Setting | Meaning |
|---|---|
| `rights` | A name for people for a right of `[discord.permissions]`: `["vip.vehicles"] = "VIP vehicles"`. Without one they read the right itself |
| `Config.text` | What players read when a right is missing, by language |

## Rights from Discord

`LM.discord` asks `leonidamp_discord`, on the server only and anew each time. `who` is a player or their number.

| Function | Gives |
|---|---|
| `LM.discord.can(who, right)` | Whether they have a right of `[discord.permissions]` |
| `LM.discord.missing(who, right, name?)` | `nil` when they have it, or when `right` is `nil`. Else the words that say what is missing. With `name` the words are about that person, for somebody else |
| `LM.discord.at(player, place, quiet?)` | `true` when they may use this place now, by its `requires`. Else `false`, and they are told why. Ask it after the last wait, right before anything changes hands |
| `LM.discord.identifier(who)` | Their Discord ID as text, or `nil` |
| `LM.discord.isLinked(who)`, `isMember(who, guild?)` | `true` or `false` |
| `LM.discord.hasRole(who, role, guild?)`, `hasAnyRole(who, roles, guild?)`, `hasAllRoles(who, roles, guild?)` | `true` or `false` |
| `LM.discord.roles(who, guild?)`, `permissions(who)` | A list, or `nil` |
| `LM.discord.status(who)` | `{linked, status, member, fresh, checked, group}`, or `nil` |
| `LM.discord.refresh(who)` | `true` when a check is on its way, or `false` and why |

While `leonidamp_discord` is absent, stopped or switched off the answers are `false` or `nil`, and nothing raises an error.
Scripts from FiveM find the same in `leonidamp_bridge`, with `getPlayerIdentifierByType(source, "discord")` as
`"discord:<id>"`, `hasDiscordRole` and the others.

## The setting `requires`

`requires = "job.police"` names a right. It is looked at on the server at the moment of the action. Without `requires`
nothing changes. It is looked at again after every menu, bar and answer of the core, right before money, things or a job
change hands. A refusal leaves all of them as they were. Losing the right stops new use only: jobs, vehicles, homes, items and characters stay.

| Where | What needs the right |
|---|---|
| Any place: `/place set <number> requires <right>`, or `data` in `config/places.luau` of the core | To use it. A shop or `heist` place with one is not robbed without it either |
| `leonidamp_jobcenter`: a line of `Config.jobs` | To apply and to start |
| `leonidamp_society`: `Config.requires`, by job | To be hired by a boss, or to buy the company of the casino |
| `leonidamp_jobs`: `Config.requires`, by job; an armoury, an item in it, a vehicle of the fleet | To go on duty and do the work, also the police and medical work of `leonidamp_jail`, `leonidamp_backpacks`, `leonidamp_carstorage`, `leonidamp_greenhouse`, `leonidamp_bodycare` and `leonidamp_residence` |
| `leonidamp_shops`: a list of `Config.stock`, an item; in `vehicles.luau` a category, a vehicle | To buy |
| `leonidamp_clothing`: `Config.requires`, by slot or type | To buy |
| `leonidamp_craftbench`: a kind of bench, a recipe | To work there, to make it |
| `leonidamp_residence`: `Config.requires` | To buy or rent |
| `leonidamp_core`: `Config.characters.requires` | Characters more than `slots` |

A player gets a job in more than one way. Set the right in the job center, in the society and in `leonidamp_jobs` for a job
that is only for people with a role. Staff may give any job to anyone.

A right that `[discord.permissions]` doesn't know is refused to everybody, with one line in the server's log.
