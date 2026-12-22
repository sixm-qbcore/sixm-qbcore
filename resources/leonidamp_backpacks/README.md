# leonidamp_backpacks

## Purpose

Bags with room of their own. An item (`lm_daypack`, `lm_haulbag`) is always an empty bag: using it puts it on. A bag that is worn has 40 slots and 50 kg by default. It can be put on the ground with everything in it, picked up by someone with a free back, handed to somebody who agrees, or taken from somebody who is defenceless or not looking.

Parts are adapted from the bag resource of the XEL framework v1.1.0 (LGPL-3.0-or-later, https://github.com/xel-framework/xel, commit 84750049091bd86f99dfefd19fcbc5c56f82f8b6): the rules for taking somebody's bag, the clips and the model of the haul bag. How a bag is kept and settled, the bags on the ground, handing over, searching, texts and items are our own.

## Installation

Start it after the core, the library and the bridge. The empty bags are items: sell them in a shop (`leonidamp_shops` lists them) or give them with the core's commands.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Works together with, when they run:

- `leonidamp_emotes`: hands up counts as defenceless (`currentGesture`). Without it only cuffs, a rope and being down do.
- `leonidamp_jobs`: `/search` goes on to the bag the person wears.
- `leonidamp_staff`: staff with the permission in `Config.search.staff` may look into any worn bag.
- `leonidamp_jail`, `leonidamp_rope`: prisoners and people who are tied, cuffed or down can do nothing with a bag, and an open one shuts. Nobody takes the bag of a prisoner.
- `leonidamp_ground` keeps ordinary items on the ground. Only bags somebody wore are put down here.

## Configuration

Edit `config.luau`, then run `restart leonidamp_backpacks`. Every line is explained there too.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"` |
| `command` | What one types for the menu |
| `kinds` | The bags: slots, weight, model on the ground and on the back. A kind of your own needs its item id as key and two texts, `<id>` and `<id>Help` |
| `world.reach` | Metres from a bag on the ground to pick it up |
| `world.perPlayer`, `world.most` | How many bags one character, and the whole server, can have on the ground |
| `world.keepDays` | Days after which a bag nobody picked up is destroyed with everything in it. `0`: it stays for good |
| `world.down` | How far below the measured position of a player the ground is, in metres |
| `world.distance` | Metres from which a bag on the ground is seen |
| `handReach`, `handPause` | Metres between two people who hand a bag over, and seconds between two offers |
| `search.police`, `search.reach`, `search.staff` | Job types that may look into a worn bag, from how near, and the staff permission that may do it from anywhere |
| `grab.helpless` | Whether a bag can be taken from someone with hands up, in handcuffs, tied up or down |
| `grab.gestures` | The gestures of `leonidamp_emotes` that count as hands up |
| `grab.snatch` | Whether a bag can be snatched from behind. The wearer is warned and can turn round or get away |
| `grab.reach` | Metres between the two |
| `grab.helplessMs`, `grab.snatchMs` | How long each way takes, in milliseconds |
| `grab.pause` | Seconds between two tries of the same person |
| `grab.spared` | Seconds nobody can snatch from someone who has just fought it off |
| `clips.grab`, `clips.search`, `clips.yield` | The game's clips for taking a bag from someone standing, from someone lying down, and for giving it up |
| `Config.text` | Everything players read, by language |

## Commands

`/bag` opens the menu: look inside, put down, pass on, fold away; or pick up and take, for who wears none. The name is `Config.command`.

## Key bindings

None of its own. Next to a bag on the ground, or behind somebody whose bag can be taken, the core's prompt and its key are used.

## Exports

| Export | Answer |
| --- | --- |
| `openMenu(source)` | true when the menu was opened |
| `openWorn(source)` | opens their own bag. true when taken on, else false and why |
| `openWorn(officer, target)` | lets `officer` look into the bag `target` wears. true when taken on, else false and why |
| `wearing(source)` | the kind of bag on their back (`"lm_haulbag"`), or nil |

`openWorn(officer, target)` checks for itself that the officer is on duty in a job type of `Config.search.police`, on their feet and within `Config.search.reach`, or is staff with `Config.search.staff`. It goes on checking while the bag is open: it shuts when they walk apart, the officer goes off duty, or the bag is taken off, put down or changes hands. The caller asks for consent, if any. The reasons are keys of `Config.text`: `unable`, `away`, `notAllowed`, `nothing`, `soon`, `failed`.

```lua
local ok, opened, why = pcall(call, "leonidamp_backpacks", "openWorn", officer.source, target.source)
```

## Events

None for other resources. Between server and game: `leonidamp_backpacks:around`, `:offer`, `:act`, `:shut` to a game, `:press` and `:hello` from it. A game never gets the id of a bag on the ground or of somebody else's. A press names a number that means nothing after a restart, and every condition is checked on the server.

## Persistence

- What is in a bag: the core's stash `backpacks:<id>`, with 128 random bits as id.
- Who wears it: character metadata `leonidamp_backpack`, `{id, kind}` or false.
- What fell into a bag at the moment it was shut, such as casino chips, which weigh nothing: the stashes `backpacks:shut:<citizen id>` (and `:2`) and the metadata `leonidamp_backpacks_owed`. It is given back at once, or when there is a free slot, or when the person returns.
- Ids of bags that were folded away, to be used again: the table `leonidamp_backpacks_spare`.
- Bags on the ground, and changes that are under way: the table `leonidamp_backpacks` of this resource's own database.

Item and back change in one call of the core. Every other change is written down first and settled after, by reading who has the bag. That also happens at a start after a crash, so it is always in exactly one place. If a database doesn't answer, the bag is left alone and tried again every five seconds; until then it is "in motion".

Take bags off the server only when none has something in it: without this resource nobody can reach the stashes. Nothing in them is deleted.

## Troubleshooting

- "That bag is in motion": somebody is changing it, or a database didn't answer. See the server's log.
- "This is no place to leave a bag": within 5 metres of a place of the core, whose key would be the bag's.
- No bag to be seen on the ground or on a back: the platform refused the model, the log says so. The prompt works all the same.
- `lm_daypack` lies on the ground as a box and is not seen on a back: no model of a backpack is known. Put yours in `kinds`.

## Testing

From the root of the repository, with `packaging/tests/leonidamp_simulation/README.md` set up:

```text
node packaging/tests/leonidamp_simulation/resources/backpacks.test.mjs
node packaging/tests/leonidamp_simulation/resources/backpacks_grab.test.mjs
node packaging/tests/leonidamp_simulation/resources/backpacks_keep.test.mjs
node packaging/tests/leonidamp_simulation/resources/backpacks_deleted.test.mjs
node packaging/tests/leonidamp_simulation/resources/backpacks_restart.test.mjs
node packaging/tests/leonidamp_simulation/resources/backpacks_crash_<down|lift|give|grab|back>.test.mjs
node packaging/tests/leonidamp_simulation/resources/backpacks_leave_<ground|give|take|thief|robbed>.test.mjs
node packaging/tests/leonidamp_simulation/resources/storage_conserve.test.mjs
```

They play against the real server with headless players. How bags and clips look, where on the back they hang and how the prompt feels has not been seen in the game.

## Performance

Twice a second the server looks at who is near a bag on the ground and who could take whose. Nothing is sent unless that changes. A game with no bag near by does nothing.
