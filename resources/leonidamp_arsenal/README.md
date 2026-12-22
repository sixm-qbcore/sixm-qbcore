# leonidamp_arsenal

## Purpose

Every firearm of the game as an item (55), 12 kinds of rounds as items, and the rounds in each character's firearms: loaded from the pockets, saved, put back.

`leonidamp_core` stays the owner of weapons: taking one in the hand, putting it away, ownership, refused hits and the thrown items (`molotov`, `stickybomb`, `grenade`, `flashbang`). This resource never replaces an item that exists already, so the core's `pistol` and `rifle` keep their name, label and weight.

What works is found out while the server runs. An item is `supported` when the core knows its weapon and the platform's `weapons` resource lists it. On build 196 those are `pistol` and `rifle`. The other 53 can be carried, stored and given; using one tells the player that it isn't available. When a later platform lists more, add the weapon under the item's name to the core's `config/weapons.luau`; nothing changes here. If the platform uses another name, set `platform = "name"` on that line of `catalogue.luau`.

## Installation

Put the folder in `resources` and start it after `leonidamp_core`. The platform's `weapons` resource must run, or nothing is supported.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`.

## Configuration

`catalogue.luau`: items, labels, weights, kinds of rounds and the most of each. `config.luau`:

| Key | |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"` |
| `firstRounds` | Most rounds believed in a firearm whose kind was never counted for this character |
| `perUse` | Most rounds loaded at one use |
| `answerMs` | How long a game has to answer |
| `onDeath` | `"keep"` or `"clear"`: whether going down costs the loaded rounds |
| `countThrows` | One thrown item used is one throw; hits of another one are refused |
| `noGameActions` | Actions of the game switched off for everybody: as shipped, picking things up from the ground and handing over a weapon, as no item stands for those. `{}`: none. An older game keeps them. The game's own functions behind it were not tried live: if a prompt is still there, say so in a bug report |
| `wheel` | `true`: every gun in the pockets is in the game's weapon wheel. Off as shipped. See [The weapon wheel](#the-weapon-wheel) |
| `emptyHands` | Takes off what the character before left on the body |
| `Config.text` | Everything players read, by language |

Labels and the language may change with a restart of this resource. Descriptions of our items end with two invisible spaces that don't break: that is how a restarted script knows them from another resource's.

### The weapon wheel

`wheel = true` needs LeonidaMP after build 196 on the server and in the player's game. The console says once when the server is older, or still runs the `weapons` resource of an older one (an update leaves it alone in an empty world: replace the folder); an older game asks for nothing. In all these cases weapons come to the hand from the pockets only, as before.

- Guns that work on this server go in, one after the other, without coming to the hand. What leaves the pockets leaves the wheel. Using the item takes it in the hand, using it again only empties the hand.
- A bat, a tool or the fishing rod stays an item to use: the game drops it when another weapon comes to the hand. While one is in the hand the wheel is kept shut and nothing is added. Things to throw stay items too: one item is one throw.
- It is filled again after a new body, a new character, a restart, and on release from `leonidamp_jail`. In jail it is left alone.
- `leonidamp_core` hands each one over and tracks it; this resource only says which. A game that says it lacks a gun gets nothing that isn't in the pockets.
- Rounds are set while the gun is in the wheel, to what the server saved, never to more.
- The platform tells the player on screen of each gun it adds, and refuses another request meanwhile (3 seconds at most): use the item again then.
- `server.toml`: in an empty world, `block_weapon_wheel` under `[empty_world_parts]` must be `false`.
- A pistol can be put away but not taken off a body yet. One that left the pockets stays in the wheel until the game makes a new body. It hurts nobody: the core refuses its hits.

Keep it off until this was seen in the game with this version:

- Two pistols and two rifles of one kind come into the wheel at joining, after getting up and on release from jail, without a gun flashing in the hand. The platform says something for each, about 4 seconds apart.
- With a bat in the hand the wheel can't be opened, not by the mouse wheel or the number keys either. If it can, the bat falls to the ground.
- A gun given away is gone from the wheel, but for a pistol, as said above.
- The rounds are the saved ones after joining again and after a second gun of the same kind came, down as well as up.

### What the server can't know of a throw

`leonidamp_core` takes one item for one throw, at the first sign of it. There are three: the player's game sees its count go down, somebody is hit, or the blast itself is heard. The last one needs LeonidaMP after build 196 and `explosions = true` at the top of `server.toml`; it is off unless the owner turns it on, and then other players see the blast too. Without it the first two do the work, as on build 196. With it:

- a grenade thrown at nobody costs its item even when the player's game says nothing of it
- two blasts of one kind close together are told apart, each costs its own item
- a blast nobody paid for isn't shown to the others

A later game also leaves just one to throw for each item (`ammo.set`); the game itself hands out several. Not the sticky bomb.

What still can't be known:

- Every one of the three is the word of a player's game. A changed game that says nothing and hits nobody throws for free. It can't hurt anyone that way: a hit is always checked.
- `explosions` passes on only blasts that come within 30 seconds of the throw and within 80 metres of the player, of the kinds in `explosion_kinds`, four a second at most. A sticky bomb set off later is known by its hits only.
- A blast of something else of the same kind near a throw that hasn't gone off, such as a burning car, may be taken for it. What a script takes out of the hand (`ammo.set`, `weapon.remove`) counts as no throw in LeonidaMP's own client.
- Which weapon made a blast is known by the kind of the explosion only. A launcher that is no item here is left alone.
- The thrower sees their own blast whatever the server says, and what it did to the world is not undone.

Keep `explosions` off until this was seen in the game with two players, for a grenade, a sticky bomb, a molotov and a flash grenade each:

- Whoever stands beside a blast of the other loses the health of one hit, not of two. In the log of their game (`pvplog`), a line `ev=local_hp_loss` with `network_impact_since_sample=0` right after `blast: #... shown` is damage that came without a hit. When a hit did come, the whole loss must be that hit.
- For 2 seconds after a blast of another within 30 metres, their game is told that explosions don't hurt their character. Hits of other players must count all the same, and their own grenade must hurt them.
- The fire of a molotov: that protection is not known to cover it.
- One throw takes one item, also at nobody, and a grenade in the hand stays when a molotov is thrown.

## Commands

None.

## Key bindings

None. Rounds are used from the inventory, with the firearm in the hand.

## Exports

Server side, answered at once: `local ok, value = pcall(call, "leonidamp_arsenal", name, ...)`.

| Export | Argument | Returns |
|---|---|---|
| `supported` | `item: string` | `boolean?`: `true` it can be used on this server now; `false` it can't, don't offer it; `nil` neither a weapon nor rounds. Also answers for the core's weapons (`bat`, `grenade`). Rounds are supported when a firearm that takes them is |
| `ammoFor` | `item: string`, a firearm | `{ kind: string, item: string, label: string, weight: number, max: number }?`: the rounds it takes, `item` being the one to sell; `nil` when it takes none or is no firearm |
| `throwWindow` | numeric weapon hash | Read-only duration in seconds. A grenade returns 4 by default. An unknown hash or disabled counting returns `false`. Only core spends inventory. |
| `inWheel` | player number, weapon name of the core | For the core: `true` when putting this gun away only empties the hand |
| `catalogue` | none | `{ weapons, ammunition, thrown }`, three lists sorted by name |

- `weapons`: `{ name: string, label: string, category: string, weight: number, hash: string, ammo: string?, supported: boolean }`; `ammo` is a kind
- `ammunition`: `{ name: string, label: string, kind: string, weight: number, max: number, supported: boolean }`
- `thrown`: `{ name: string, label: string, weight: number, supported: boolean }`

Ask when a menu opens, not once at the start: the answer can change. For a shop:

```luau
local called, can = pcall(call, "leonidamp_arsenal", "supported", line.name)
if called and can == false then continue end
local _, rounds = pcall(call, "leonidamp_arsenal", "ammoFor", "pistol") -- rounds.item == "rounds_sidearm"
```

Failure: `ammoFor("water")` is `nil`; with the resource stopped `call` gives `nil` and a reason, so nothing is hidden.

## Events

Between this server script and players' games, not for other resources: `leonidamp:arsenal:track`, `fill`, `query`, `reset`, `strip`, `keep`, `throw`, `nogame`, `wheel`, `stowed` to the game; `remaining`, `report`, `joined`, `lacking` from it. A game can only say that there are fewer rounds than the server believes. Each load has a number, sent with `track` and `fill`; a count comes back in `remaining` with the number it was made under, and one with any other number is ignored.

## Persistence

`metadata.leonidamp_arsenal` of the character: `{ [kind] = rounds }`. The items taken and the new number are saved in one core `exchange`.

The game counts rounds on the body, by kind: all handguns share theirs. So loaded rounds belong to the character and not to one firearm. A firearm that goes through a stash, car storage, a backpack, the ground or another player's hands keeps its serial number; the loaded rounds stay saved with the character who loaded them, and are there when they hold a firearm of that kind again. They never travel along, so they can't be doubled.

## Troubleshooting

- "can't be taken in hand on this version": the platform or the core doesn't know the weapon.
- "This version of the game can't load rounds": the game has no `ammo.count` and `ammo.fill`.
- Build 196 can add rounds but not take any out (`ammo.set` is missing). When the game gives a new body more rounds than were saved, the surplus stays in the game; the saved number doesn't grow by it.
- The number of rounds comes from the player's game. One that never reports a shot keeps its saved number.
- A throw that hits nobody: see [What the server can't know of a throw](#what-the-server-cant-know-of-a-throw).

## Testing

```
node packaging/tests/leonidamp_simulation/resources/arsenal.test.mjs
node packaging/tests/leonidamp_simulation/resources/arsenal_life.test.mjs
node packaging/tests/leonidamp_simulation/resources/arsenal_races.test.mjs
node packaging/tests/leonidamp_simulation/resources/arsenal_saves.test.mjs
node packaging/tests/leonidamp_simulation/resources/arsenal_build.test.mjs
node packaging/tests/leonidamp_simulation/resources/arsenal_wheel.test.mjs
```

The game is a stand-in there: nothing of it was tried in the live game.

## Performance

Server: work only on use, on a report and every 5 seconds for what is supported. Game: a check four times a second, which ends at once when no firearm is counted.

## Licence

LGPL-3.0-or-later. The list of weapon numbers and the ideas of counting rounds and of filling the weapon wheel from the pockets are adapted from the upstream RP framework v1.1.0; see `third_party/rp/NOTICE.md`.
