# leonidamp_quickmenu

## Purpose

Two menus on two keys. F5 has what everybody can do, F6 what somebody at work can do in their own job. Other resources add lines to both. The F1 radial menu of the core stays as it is. Written for LeonidaMP.

## Installation

Copy the folder to the server's resources, then `refresh` and `start leonidamp_quickmenu`.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Every other resource is optional: its lines show only while it runs.

## Configuration

Edit `config.luau`, then run `restart leonidamp_quickmenu`. The file is sent to players: keep secrets out of it.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"` |
| `keys.actions`, `keys.job` | The key of each menu. `""`: no key |
| `commands.actions`, `commands.job` | The command of each menu. `""`: no command |
| `look` | Off as shipped. The same menus on what the player looks at. See [On a person or a vehicle](#on-a-person-or-a-vehicle) |
| `hide` | Built-in lines to leave out, by their id in `builtin.luau`: `{ fine = true }` |
| `jail.minutes`, `jail.reasons` | What an officer picks from. `leonidamp_jail` has the last word on the minutes |
| `pause` | Seconds between two actions of one player |
| `mostPerResource` | Lines one resource may add |
| `most` | Lines all resources together may add |
| `Config.text` | Everything players read, by language |

### On a person or a vehicle

`look = { player = "job", vehicle = "actions", distance = 2.5 }` puts a menu on the game's own list for other people and for shared vehicles: hold the target key (Left Alt, or LB + Y), look at one, pick the menu. It opens the menu and nothing more; a line still finds the person nearest to you by itself. `player`, `vehicle`: `"actions"`, `"job"` or `false`. The menu of a job is offered to those who have one.

While `leonidamp_spotlight` runs, both are lines in its list and the game's own list has none of ours: one key, one list. When it stops, they are back on the game's list by themselves.

It needs LeonidaMP after build 196 on the server and in the player's game. Elsewhere the keys and commands stay the only way; they always work.

## Commands

`/quickmenu` and `/workmenu` open the same menus. No permission is needed.

## Key bindings

F5 and F6. Nothing in LeonidaMP or the platform uses them by default: F1 is the radial menu, F3 the spawn menu, F8 the server browser, F9 the console. Neither menu opens on top of the radial menu, another menu of the core, the pockets, a page, the phone, the console, a text field or the game's own map. The commands wait up to two seconds for the chat to close.

## Built-in lines

| Menu | Line | From |
|---|---|---|
| F5 | Rear and cabin storage | `leonidamp_carstorage` `openRear`, `openCabin` |
| F5 | Backpack | `leonidamp_backpacks` `openMenu` |
| F5 | My home | `/home` of `leonidamp_residence` |
| F5 | Give cash, bills, taxi | the commands of the core, `leonidamp_bills`, `leonidamp_taxi` |
| F5 | Emotes, my round, untie, time in jail | the commands of `leonidamp_emotes`, `leonidamp_farm`, `leonidamp_rope`, `leonidamp_jail` |
| F5 | Struggle free: the only line for somebody tied up | `leonidamp_rope` |
| F6 | Incident board | `leonidamp_incidents` `open`, police and medics |
| F6 | Check a rear or cabin storage | `leonidamp_carstorage`, jobs of type `law` |
| F6 | Send to jail, from grade 1 | `/jail` of `leonidamp_jail`, for the person in handcuffs next to the officer |
| F6 | Workshops | the core's own list, jobs of type `mechanic`, while `leonidamp_mechanic` runs |
| F6 | My company, for the boss | `/company` of `leonidamp_society` |
| F6 | Cuff, uncuff, search, fine, lead, put in, take out, licences | `leonidamp_jobs`, jobs of type `law` |
| F6 | Warrant for this home, from grade 2 | `/home` of `leonidamp_residence`, at its door: the page has the warrant |
| F6 | Rescue in this home | the same for medics: the page opens the door while somebody is down inside |
| F6 | Revive, treat | `leonidamp_jobs`, jobs of type `medical` |
| F6 | Fares, write a bill, start or end a shift | `leonidamp_taxi`, `leonidamp_bills`, `leonidamp_jobs` |

A command runs from the player's own game, as if they had typed it, so its owner checks it once more. A line whose command was renamed in its owner's config is left out. The server sends an id and the game looks the command up in `builtin.luau`.

## Exports

Server side only.

`call("leonidamp_quickmenu", "register", line)` returns `true`, or `false` and a reason such as `bad_label`, `not_running`, `taken` or `full`.

```luau
local function add()
	call("leonidamp_quickmenu", "register", {
		id = "herbs", label = "Pick herbs", icon = "leaf",
		menu = "actions", -- or "job"
		jobs = { "farmer" }, jobTypes = nil, minGrade = 0, duty = false, order = 50,
		target = { resource = resource, export = "pick" },
	})
end
on("resource_started", add) -- not earlier: the resource has to run
on("leonidamp:quickmenu:ready", add)
provide("pick", function(source) return true end)
```

The platform doesn't tell an export who calls it. A line can therefore only lead to an export of the resource that owns it, `target.resource`, and that one must run. Its lines go when it stops. The export gets the player's number and nothing else, may not wait, and checks what is its own to check. `false, reason` means it refused and told the player.

`call("leonidamp_quickmenu", "remove", id, owner)` takes a line out. `owner` is the resource that added it.

A line in the job menu needs the player to be on duty unless it says `duty = false`.

## Events

| Event | Way | Meaning |
|---|---|---|
| `leonidamp:quickmenu:ready` | server, local | add your lines again |
| `leonidamp_quickmenu:open` | game to server | `"actions"` or `"job"`. At most 8 in 4 seconds |
| `leonidamp_quickmenu:ask` | server to game | a command was typed: ask for that menu once nothing is open |
| `leonidamp_quickmenu:answered` | server to game | the id of a menu, dialog or bar of the core that is over |
| `leonidamp_quickmenu:closed` | server to game | the pockets were closed |
| `leonidamp_quickmenu:run` | server to game | the id of a built-in command line, and for jail two places in the config's lists |

## Persistence

None.

## Troubleshooting

- A line is missing: its resource doesn't run, or the job, grade or duty doesn't fit.
- `not_running`: `register` was called while the script was still loading. Use `resource_started`.
- Nothing opens: something else is open, also a core menu that lets you walk. Close it first.
- "That is no longer available to you": job, duty or the owner changed while the menu was open.

## Testing

`node packaging/tests/leonidamp_simulation/resources/quickmenu.test.mjs` (menus, rules, hostile games) and `quickmenu_partners.test.mjs` in the same folder (with the real partners), `quickmenu_look.test.mjs` (on a person or a vehicle); `spotlight.test.mjs` has the move to `leonidamp_spotlight`

## Performance

Two key checks per frame in the game. The server does nothing until a menu is asked for.
