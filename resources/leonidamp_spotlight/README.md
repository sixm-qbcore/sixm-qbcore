# leonidamp_spotlight

## Purpose

Focus: hold a key, look at a door, a vehicle, a person, an object or a spot, and pick what to do with it. A small square in the middle of the screen turns red when something answers; the list stands beside it. Other resources add their own things. Written for LeonidaMP.

Feature ideas: HEADKNOCKA-HOUSING / HEADKNOCKA-TARGET by HEADKNOCKA Scripts (Gutta), with permission; the code is our own.

## Installation

Copy the folder to the server's resources, then `refresh` and `start leonidamp_spotlight`.

It needs a game with `target.add` (after build 196). An older game says so once and stays without it; prompts, F5 and F6 work there as before.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Every other resource is optional: its lines show only while it runs.

## Keys

| Key | |
|---|---|
| Left Alt, held (LB + Y on a pad, once) | look. It is the platform's own key: players change it in LeonidaMP's settings |
| Click, Enter, E, or A on a pad | take the chosen line. 1 to 9 take a line at once |
| Wheel, arrows, Tab, D-pad | choose |
| Right click | the pointer: camera and feet rest, a click takes the line under it, W and S choose, a click beside the list closes it. Again: away |
| Let go, Escape, or walk away | close |

It works on foot, and not while a menu, a form, the phone or the console is open. Somebody down, cuffed or in jail has no Focus (`allow` in `config.luau`).

**The E prompt of a place stays.** It is what a new player finds, and what works on an older game. While a list is open, E belongs to the list and the prompt reads "Choose this", so one press never does both. The same goes for the numbers: the core's quick slots rest while a list is open.

## Configuration

Edit `config.luau`, then `restart leonidamp_spotlight`. The file is sent to players: keep secrets out of it.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text` |
| `pointer` | `true`: the pointer comes by itself after a quarter of a second |
| `reduceMotion` | `true`: nothing slides, for everybody |
| `allow.down`, `allow.cuffed`, `allow.jailed` | `true`: Focus also works while on the ground, in cuffs or tied, in jail |
| `slack` | metres added when the server measures a pick |
| `pause` | seconds between two picks of one player |
| `mostPerResource`, `most`, `mostModels` | limits |
| `hide` | built-in lines to leave out: `{ fine = true, clothing = true }` |
| `machines` | models of the game's own cash machines |
| `Config.text` | everything players read, by language |

## Built-in lines

| On | Line | From |
|---|---|---|
| Every place with a key | one line, in the words of its prompt; leave out by the type: `{ clothing = true }` | whoever registered the type, also a resource of your own. Does what the key does there. Not there when its owner has a spot of its own in the same place |
| The game's cash machines | `machine` | `leonidamp_banking`, when it has them (`gameAtms`) |
| Vehicles | `rear`, `keys` | `leonidamp_carstorage`, `leonidamp_keys` (for the owner) |
| People | `givecash`, `untie` | the core, `leonidamp_rope` |
| People, police on duty | `cuff`, `uncuff`, `lead`, `putin`, `takeout`, `search`, `fine`, `licence` | `leonidamp_jobs` |
| People, medics on duty | `rescue`, `treat` | `leonidamp_jobs` |
| A home, medics on duty | `homerescue`: at its first door, while that is locked and somebody is down inside. The other lines of a home are its own | `leonidamp_residence` |
| People and vehicles | the menus of `look` | `leonidamp_quickmenu`, when its config asks for them |

A line for a person enters its owner's command from the player's own game, with the person they looked at; the owner checks it as if it was typed.

## Your first thing

In a server script of your resource:

```luau
local function add()
	local ok, why = call("leonidamp_spotlight", "add", {
		id = "bench",                          -- your own name for it
		kind = "zone",                         -- a spot of the world
		at = { x = 120.5, y = -300.2, z = 12.0 }, radius = 1,
		title = "Bench",
		options = {
			{ id = "sit", label = "Sit down", icon = "person", description = "Take a rest." },
		},
		handler = function(source, event)
			print(source .. " picked " .. event.option) -- "sit"
		end,
	})
	if not ok then print("no bench: " .. tostring(why)) end
end
on("resource_started", add)           -- not earlier: your handler can be called once your script has loaded
on("leonidamp:spotlight:ready", add)  -- Focus was started again and has forgotten you
```

### When it goes wrong

`call` gives `false` and a word. With `radius = 80`, the log says `no bench: bad_place`: a radius is 50 metres at most, and nothing was added. `nil` and `leonidamp_spotlight is not running` means just that; the second `on` above adds your thing when it starts.

If your handler fails, the player reads "That isn't available right now." and the log names your resource, the thing and the option. The list goes on for everybody else.

## Exports

The same five on the server and in a player's game (there, for this game alone, and `source` is the player's own number).

| Export | Gives |
|---|---|
| `add(spec)` | `true`, or `false` and why. The same `id` again replaces the one before, without telling any game when players would see no difference |
| `remove(id)` | whether there was one |
| `clear()` | how many of yours went |
| `has(id)` | whether one of yours is there |
| `show(id, players)` | `true`, or `false` and why. A list of player numbers; `nil` is everybody |

They act for the resource that calls. Nobody can touch the things of another, and yours go when you stop.

| Field of `spec` | |
|---|---|
| `id` | letters, digits, `_ - : .`, 64 at most |
| `kind` | `"zone"` with `at` and `radius` (1 unless given, 50 at most); `"model"` with `model`, 1 to 16 hex digits; `"vehicle"`, `"player"` with a number of the same name, or without one for all; `"npc"` with the number of `npc.create` |
| `distance` | how near the player has to be, 0.5 to 10 m (2.5) |
| `title` | 40 letters at most |
| `options` | 1 to 12 of `{ id, label, icon, description, when }`. `icon` is a name of `leonidamp_core/ui/icons.js` |
| `handler` | `handler(source, { id, option, data, what })` |
| `data` | anything of yours, handed back with a pick and never sent to a game |
| `places` | for `"model"` on the server: a list of the points where such objects stand, 512 at most. A pick counts only within 1.5 m of one |
| `players`, `bucket` | shown only to these players, only in this zone of the server |

`when(source, { id, option, data, what })` decides whether a line shows: only `true` shows it. `false, "Not on duty."` shows it struck through with that sentence, and it can't be taken. It is asked while they look, and again at the pick. `what` is `{ kind, x, y, z }` with `npc`, `vehicle`, `player` or `model`.

`handler` and `when` can't wait. For a menu or money, start a thread: `LM.events.thread(function() ... end)`.

Several things in one spot, or on one vehicle or person, are one list of 12 lines at most.

Reasons: `bad_spec`, `bad_id`, `bad_kind`, `bad_place`, `bad_model`, `bad_places`, `bad_target`, `bad_distance`, `bad_title`, `bad_options`, `bad_label`, `bad_icon`, `bad_description`, `bad_when`, `bad_handler`, `bad_players`, `bad_bucket`, `unknown_npc`, `unknown_vehicle`, `unknown_player`, `unknown`, `too_many_models`, `full`, `unknown_caller`, and in a game `unsupported`.

## What the server checks

That the thing and the option exist, that this player may see it, that they are on foot, not down, cuffed or jailed, that the thing is there and close to where the server has them, `when`, and the pause. Only then does the handler hear of it. Otherwise the player is told why, except after a double click.

Two things it can't know. **Where an object of the game's world stands**: for `"model"` the place is the word of the player's game, and only their distance to it is checked. Give `places` when it matters. **Whether they really looked**: a wall in between is not noticed, by the platform either.

## Events

| Event | Way | |
|---|---|---|
| `leonidamp:spotlight:ready` | local, both sides | add your things again |
| `leonidamp_spotlight:hello`, `look`, `pick` | game to server | started; which conditions hold (20 in 4 s); a pick (6 in 2 s) |
| `leonidamp_spotlight:reset`, `things`, `gone`, `fit`, `run` | server to game | what is near; the answer to `look`; what a built-in line does |

## Persistence

None.

## Performance

The platform looks, eight times a second and only while the key is held; its questions to this resource are all that is used. With the key up a game does one comparison a frame and one distance twice a second. A game hears only of what stands within about 64 to 128 metres, and gives the platform the nearest 240.

## Troubleshooting

- No square: an older game, something open, in a vehicle, or nothing was added by anybody.
- `things around the player: only the nearest 240 answer` in the game's log: too many spots in one place.
- The square stays white: too far away, or no line fits (job, duty, `when`).
- The game's own list opens as well: another resource uses `target.add` itself on the same thing. Let it call `add` here instead.

## Testing

In `packaging/tests/leonidamp_simulation`: `resources/spotlight.test.mjs` (the client against a stand-in, the server against a game that lies), `resources/spotlight_lines.test.mjs` (our own lines), `ui/spotlight.test.mjs` (the page). The look itself, the pad and the keys kept from the game have not been checked in the game.
