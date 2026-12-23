# leonidamp_carstorage

## Purpose

A trunk and a glovebox for every vehicle, as large as its class. What is inside goes where the vehicle goes: garage, impound, sale, restart. Vehicles without papers have a trunk that lasts as long as they do.

Parts are adapted from the trunk resource of the XEL framework v1.1.0 (LGPL-3.0-or-later, https://github.com/xel-framework/xel, commit 84750049091bd86f99dfefd19fcbc5c56f82f8b6): the list of which vehicle is of which class, and the boot. How a vehicle is told from another, access, taking a view away, texts and tests are our own.

## Installation

Start it after the core, the library, the bridge and `leonidamp_keys`.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. With `leonidamp_keys`, whoever has a key of the owner's opens it too, and a service vehicle only opens with its shared key. A key to one car given through `leonidamp_residence` opens it as well.

Who opens what:

| Vehicle | With `leonidamp_keys` | While it is stopped, and for 3 seconds after it starts |
| --- | --- | --- |
| with papers | the owner, holders of the owner's key, police on duty, staff | the owner, police on duty, staff |
| service vehicle of `leonidamp_jobs` | the borrower, colleagues on duty, police on duty, staff | police on duty, staff |
| without papers, nobody's | anyone who stands at it | police on duty, staff |

Only `leonidamp_keys` can tell the last two apart. That is why nobody's vehicles stay shut without it.

## Configuration

Edit `config.luau`, then run `restart leonidamp_carstorage`. Every line is explained there too.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"` |
| `commands.rear`, `commands.cabin` | The commands that open the trunk and the glovebox |
| `reach`, `leave` | Metres from the vehicle to open its trunk, and at which an open one shuts |
| `behind` | Metres one has to stand behind the middle of the vehicle |
| `keyHolders` | Whether a key of `leonidamp_keys` opens it too |
| `police` | Job types that may open any vehicle while on duty. `{}`: none |
| `staff` | The staff permission that opens any vehicle. `""`: nobody |
| `temporary` | Storage for vehicles without papers. It lasts as long as the vehicle |
| `boot` | Whether the boot opens in the game while somebody looks in |
| `cabin.slots`, `cabin.maxWeight` | The room of a glovebox, in slots and grams |
| `cabin.passenger` | `true`: passengers with access may use it too, not only the driver |
| `default` | The class of a vehicle that no list of `Config.fleet` names |
| `Config.room` | Slots and weight of each class, with a glovebox of its own or none |
| `Config.fleet` | Which vehicles are of which class |
| `Config.byModel` | A size for one model |
| `Config.text` | Everything players read, by language |

If a vehicle gets a smaller size than what is in it, nothing is lost: it can be taken out, not put in.

## Commands

`/trunk` standing behind a vehicle, `/glovebox` at its wheel. The names are `Config.commands`.

## Key bindings

None. `leonidamp_quickmenu` has lines for both.

## Exports

| Export | Answer |
| --- | --- |
| `openRear(source)` | true when their request was taken on. They are told themselves when it is refused |
| `openCabin(source)` | the same for the glovebox of the vehicle they sit in |

## Events

None for other resources. To a game: `leonidamp_carstorage:boot`, `leonidamp_carstorage:shut`. Nothing is asked by a game but through the commands.

## Persistence

The core's stashes `carstorage:rear:<number>:<plate>` and `carstorage:cabin:<number>:<plate>`. The number alone could be given again after a vehicle is deleted. Vehicles without papers use `carstorage:rear:loose:<random>`, emptied when they go and then used again by the next one. After a crash of the server that is done at the next start.

The core can't take a stash off a screen, so an empty one (`carstorage:shut:<citizen id>`) is opened in its place. If something without weight falls into it, such as casino chips, it is given back once the screen is shut: at once, or when there is a free slot, or when the person returns. The metadata `leonidamp_carstorage_owed` keeps that safe over a crash.

An open one shuts within half a second when the person walks off, gets cuffed, tied, jailed or goes down, loses the key or their duty, or the vehicle drives away, is stored, impounded, sold or removed. The contents stay.

## Troubleshooting

- "Nobody knows this vehicle yet": the server has not seen anyone get in, so it can't tell whether there are papers. Sitting in it for three seconds settles that.
- It opens from any side: the platform doesn't tell which way a vehicle faces. That is only known from its last driver, until it is moved.
- A passenger is refused: the server can't tell the front seat from the back. `cabin.passenger = true` lets everyone inside.

## Testing

```text
node packaging/tests/leonidamp_simulation/resources/carstorage.test.mjs
node packaging/tests/leonidamp_simulation/resources/carstorage_vehicles.test.mjs
node packaging/tests/leonidamp_simulation/resources/carstorage_edges.test.mjs
node packaging/tests/leonidamp_simulation/resources/carstorage_restart.test.mjs
node packaging/tests/leonidamp_simulation/resources/storage_conserve.test.mjs
```

They play against the real server with headless players. The boot has not been seen moving in the game.

## Performance

Twice a second it looks at who sits in a vehicle and at what is open. The core is asked only for vehicles that somebody looks into.
