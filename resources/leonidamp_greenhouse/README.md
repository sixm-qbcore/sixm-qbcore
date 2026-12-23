# leonidamp_greenhouse

## Purpose

Invented glowing contraband: plants that grow on the server's clock, benches that turn them into something else, peddlers and collectors, and police who seize it. No plant, thing or blend stands for a real one, and there are no real quantities or instructions.

Written for LeonidaMP. Two ideas come from the grow resource of the XEL framework v1.1.0 (LGPL-3.0-or-later, https://github.com/xel-framework/xel): growth follows the server's clock, and a receipt with the character settles a harvest after a crash. The code, items, blends, texts and database are our own.

## Installation

Start it after the core, the library and the bridge. Then, in the game, as staff:

```text
/place add glow_peddler north
/place add glow_collector docks
```

Both are on the map with an icon of the core. `/place set` with `blip none` hides one. `stock` chooses another list of `Config.peddlers` or `Config.collectors`.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Works together with:

- `leonidamp_incidents`: planting, harvests, blends and sales may be reported to the police on duty (`Config.alert`). Without it nothing is missing.
- `leonidamp_jobs` and `leonidamp_rope`: nobody in handcuffs or rope, or down, can do anything here. `leonidamp_jail`: nor can anyone in jail.
- Seized goods become the core's `evidencebag`, with what it was and a number in it.
- `leonidamp_residence`: nothing can be put down inside a home. See `homes`.
- `leonidamp_farm` has the legal crops and the work rounds. Collectors take only what is in `Config.products` here.
- The goods are ordinary items of the core, so stashes, car storage and backpacks hold them.

## Configuration

Edit `config.luau`, then run `restart leonidamp_greenhouse`. Every line is explained there too.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `text.luau`, such as `"en"` or `"fr"` |
| `clock` | How fast time counts for plants and benches. Keep it at `1`; other numbers are for tests |
| `useDistance`, `actionDelay` | Metres to use an object, and seconds between two actions of one player |
| `placeAhead`, `groundBelow` | Metres in front of the player where an object is put, and from their measured position down to the ground |
| `view`, `shown` | Metres within which a player's game hears of objects, and how many at most |
| `settle` | Seconds before an exchange without an answer is looked up by its receipt |
| `quota.plant`, `quota.station` | Plants and benches one character may have |
| `crowd.radius`, `crowd.limit` | At most this many plants within so many metres, whoever owns them |
| `worldLimit`, `gap` | Objects on the whole server, and metres between two of them |
| `blocked` | Places where nothing can be put down |
| `homes` | `false`: nothing can be put down inside a home of `leonidamp_residence`. `true`: whoever may enter it can |
| `openHarvest` | Whether others may harvest a ripe plant or empty a finished bench. The owner is told |
| `clearHours`, `deletedHours`, `abandonedDays` | When a withered plant, the objects of a deleted character and those of an absent one are cleared away. `0`: never |
| `sweep` | Seconds between two looks for these |
| `lawmen.types`, `lawmen.grade` | Job types and the lowest grade that may seize objects while on duty |
| `lawmen.evidence` | The item they get for it. `false`: nothing |
| `alert.plant`, `alert.harvest`, `alert.craft`, `alert.sell` | The chance in percent that the police hear of it |
| `icons.peddler`, `icons.collector` | The icons on the map |
| `payInto` | Where the money of a sale goes: `"dirty"`, `"cash"` or `"bank"` |
| `bars.plant`, `bars.tend`, `bars.harvest`, `bars.clear`, `bars.place`, `bars.start`, `bars.collect`, `bars.seize` | How long each action takes, in milliseconds |
| `props`, `propDistance` | Whether objects are placed in the world, and within how many metres of somebody |
| `marks` | Whether a coloured mark is on the ground |
| `Config.grades` | The grades of a product, from which quality, and their part of the price |
| `Config.products`, `Config.items` | The items that come in grades, and the others, with their weight in grams |
| `Config.species` | What grows, how fast, how often it wants tending, and the crop |
| `Config.benches`, `Config.blends` | The benches and what they make of what |
| `Config.peddlers`, `Config.collectors` | What is sold and bought, by the `stock` of the place |

Texts are in `text.luau` (`en`, `fr`). Mistakes in the settings are named in the server's log at the start.

The models are a clay pot and two workbenches of the game. A plant looks the same at each stage: its prompt and the colour of its mark tell. Give `model` a list for other looks.

Each grade of a product is an item of its own (`glow_fern_1` to `glow_fern_3`), so a grade can't be confused by moving stacks.

## Commands

None. Staff with `command.greenhouse` (admins have it through `command.*`) get "Remove" in the menu of each object.

## Key bindings

The interaction key of the core.

## Exports

Server side, all read only:

```lua
call("leonidamp_greenhouse", "summary")                          -- {ready, plants, stations, open, props}
call("leonidamp_greenhouse", "object", 12)                       -- what it is now; nil, "not_found" without one
call("leonidamp_greenhouse", "objects", {x = 0, y = 0, z = 9}, 30) -- numbers, nearest first; nil, "invalid_place" for nonsense
```

## Events

Net events of its own, not for others: `leonidamp_greenhouse:near` (to a player: what is around them) and `leonidamp_greenhouse:use` (from a player: the number of the object they pressed the key at, 4 in 2 seconds at most).

## Persistence

Its own database: `leonidamp_greenhouse_objects`, `leonidamp_greenhouse_journal` and `leonidamp_greenhouse_owners`. A plant is kept as the second it was put down and when it was tended, so it grows on while the server is off, and can wither then.

A step that moves items is written to the journal first. The core then moves the items and writes a receipt with the character in the same save. Only after that is the object changed and the line removed. After a crash the receipt decides, so nothing is given twice or lost.

Cleared away by itself (`Config`): withered plants after `clearHours`, the objects of deleted characters after `deletedHours`, and those of characters who haven't played for `abandonedDays`, with what is in them. How long an owner has been away is in `leonidamp_greenhouse_owners`. The time the server is off doesn't count.

## Troubleshooting

- "Nothing grows until a restart": the database can't be read. The reason is the line before it.
- "model ... isn't shown": the platform refused it. The marks and prompts still work.
- "No answer yet": the core didn't answer in time. It is settled within about 20 seconds.
- An object of a species that is no longer in the config stays in the database and comes back with it.

## Testing

```text
node packaging/tests/leonidamp_simulation/resources/greenhouse_rules.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_trade.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_crash.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_kill.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_recover.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_rights.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_absent.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_absent_crash.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_visits.test.mjs
node packaging/tests/leonidamp_simulation/resources/greenhouse_load.test.mjs
```

How the objects look, the marks and the prompt in the game need a live check.

## Performance

No timer per plant and nothing per frame. Once a second the server looks who stands where, and tells a player only when something near them changed. A prop exists only while somebody is within `propDistance`. The platform tells every game on the server about each prop, also far ones: set `props = false` if nobody may find plants that way.
