# leonidamp_staff

## Purpose

The staff panel: players, bans, warnings, notes, reports, logs, money and items of characters, world settings, restarts of resources and staff groups. Each action is checked on the server.

It works beside `/admin` of `leonidamp_core`, `/report` of `leonidamp_report` and `/noclip` of the core. It doesn't replace them.

## Installation

It is part of the LeonidaMP package and starts by itself. By hand: copy the folder to the server's resources, then `refresh` and `start leonidamp_staff`.

Nobody becomes staff by installing it. Make yourself an admin of the server first, with `admin add` in the console, or give a character a staff group with `/setgroup`.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Its other half in the core is `leonidamp_core/server/staff_panel.luau`.

Optional: `leonidamp_backpacks`, `leonidamp_heists` and `leonidamp_jobs` each add a button on a player while they run. So do
`leonidamp_bodycare` (**Look at their wounds**, for who may revive) and `leonidamp_residence` (**Their homes**, for who sees characters
here and has `admin.homes` in the core: it opens the page of a home, where staff edit it, go there, read what happened and empty it).

## Configuration

Edit `config.luau`, then run `restart leonidamp_staff`. The file stays on the server.

| Setting | Meaning |
|---|---|
| `serverName` | The name in ban messages, notices and on the overview |
| `commands` | The commands that open the panel |
| `theme` | The look until somebody picks one: `"crimson"`, `"command"` (light) or `"mono"`. `"auto"`: crimson, dark or light as the player's system is |
| `maxPlayers` | Shown on the overview. It doesn't change the server's real limit |
| `warnings.limit`, `warnings.days` | This many warnings in this many days kick the player. `limit = 0`: never |
| `durations` | Ban lengths offered, in hours. A permanent ban needs `bans.perm` |
| `keep.logs`, `keep.seen` | How many log lines and past players are kept |
| `keep.notes`, `keep.warnings` | How many are kept for each player |
| `watchResources` | Resources to list on the Server page although they have no command |
| `protected` | Resources the panel never stops. It can still restart them |
| `ranks.helper`, `ranks.mod`, `ranks.admin` | What each staff group may do. A group also has everything of the groups before it |
| `order` | Those groups, lowest first |
| `serverAdminGroups` | Groups that also make a player an admin of the whole server. Empty by default. Be careful with it |
| `reports.command` | The command players type for a report. `false`: none |
| `reports.categories` | What a report can be about |
| `reports.cooldown` | Seconds between two reports of one player |
| `reports.maxOpen` | Open reports one player may have |
| `reports.minText`, `reports.maxText` | Shortest and longest text, in characters |
| `reports.keep` | How many reports are kept. Solved ones go first |
| `reports.useExternalReports` | `true`: use a resource called `leonidamp_staff_reports` instead, while it runs. It is not part of this package |

`noclip.luau` says how fast noclip flies, in metres a second: `normal`, `fast` (Shift), `slow` (Alt), and `step`, the longest move in one frame in metres. It is for `/noclip` of the core too. Players' games receive this file. It needs LeonidaMP after build 196 in the player's game; an older one flies as it always did.

Admins of the server and the group `owner` may do everything. One permission can also be given alone, in `leonidamp_core/config/permissions.luau`, as `lmstaff.<name>`, for example `lmstaff.bans.perm`. Only an admin of the server can spectate.

Nobody can ban, kick, warn or freeze somebody of their own rank or above.

## Commands

| Command | Who | What it does |
|---|---|---|
| `/staff`, `/ssm` | Staff with `panel` | Opens the panel |
| `/staffreport [text]` | Everyone | Sends a report. Without text it opens a form with your reports |
| `/goto <id>` | `players.teleport` | Takes you to a player |
| `/bring <id>` | `players.teleport` | Brings a player to you |
| `/sendback [id]`, `/return [id]` | `players.teleport` | Sends a player back to where they were before. Without a number: yourself |

`<id>` is the number in the player list, as `12` or `#12`.

## Key bindings

Home opens the panel. For players who aren't staff the key does nothing.

## Exports

Server side, with `call("leonidamp_staff", name, ...)`.

| Export | Arguments | Returns |
|---|---|---|
| `can` | `source, permission` | `true` or `false` |
| `isBanned` | an identifier such as `"license:..."` | `true` or `false` |
| `run` | `source, action, args` | `true` when the action starts, or `false` and why. It has the rights of `source` and no more. The answer goes to that player |
| `addPlayerAction` | `resource, { id, label, icon?, perm? }` | `true`, or `false` and why. Adds a button on a player's page |
| `removePlayerAction` | `resource, id` | `true` |

A pressed button calls the export `lmstaffAction(staff, id, target)` of your resource. It returns `true` or `false`, and a message if you like. Add your buttons again when the panel restarts.

## Events

For the panel and its page only, not for other resources: `leonidamp:staff:call`, `p`, `key` and `noclipped` to the server, and `leonidamp:staff:reply`, `ran`, `open`, `nui`, `fw`, `slap`, `noclip`, `pmenu` and `pmine` to the game. The server limits how often a game may send each one.

## Persistence

Kept in the resource's own store: bans, warnings, notes, logs, reports, past players and the player counts for the graph. They survive a restart. Money, items, jobs and groups are saved by the core.

Make a copy of the server's data before an update.

## Troubleshooting

- "You are not staff.": your character has no staff group and you aren't an admin of the server.
- A tab or button is missing: your group lacks that permission in `ranks`.
- "They are your rank or above.": that is meant. Ask somebody above you.
- A resource is missing on the Server page: scripts can't read the platform's full list. Add its name to `watchResources`.
- "Something went wrong. It's in the server log.": look for `[lmstaff]` in the console.
- "Noclip was stuck, so it is off.": the game stopped moving you. `/noclip` turns it on again.

## Testing

`node packaging/tests/leonidamp_simulation/run.mjs --only staff`

This is a simulation. Opening the panel, noclip and spectating have to be checked in the game.

## Performance considerations

The server works when somebody uses the panel. Besides that it notes who is online once a minute and counts the players every ten minutes. In the game it checks one key each frame, and looks at noclip four times a second while that is on.

## Changes since 0.4.2

Nothing to do for you: `config.luau` has no new setting. The ranks you have decide who sees the new buttons.

- New buttons on a player: look into their bag (`rp.items`), end their heist and take off handcuffs (both `players.freeze`). Each shows while `leonidamp_backpacks`, `leonidamp_heists` or `leonidamp_jobs` runs, and is written in the log. Nobody uses them on somebody of their own rank or above.
- Taking off one's own handcuffs needs the right to `/uncuff` (`command.uncuff`).
- Noclip that hangs in the air turns itself off after six seconds.

## Licence

AGPL-3.0-or-later: see `LICENSE.txt` and `NOTICE.txt`. If players use your changed version over the network, you must offer them its source code.
