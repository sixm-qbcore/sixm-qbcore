# leonidamp_residence

Homes: the houses and flats of the game itself, to buy or to rent. There is no loading and no copy of an inside:
people walk through the real door, and see whoever else is there. A home has keys for friends, a storage, a
wardrobe, a garage bay and a place to wake up. The server decides who may open a door and who pays what.

Nothing is there to begin with. Staff make each home in the game, at its real door.

## Before you start

- The server has to run with `empty_world = true` in `server.toml`, as the RP recipe does: only then has it rules for doors.
  Without it everything else works, but no door is locked, and the server's log says so.
- `leonidamp_core`, `leonidamp_lib` and `leonidamp_bridge` have to run. Everything else is optional.
- Which doors the game has is read from the game of the staff member who makes the home. **Not checked in the game yet:**
  that every house has a door the game lists, and how a locked one looks from both sides.

## Making a home

Staff with the permission `admin.homes` (admins have it) type `/homes` and follow the page: name, price, rent, the doors, the
outline of the inside, and the points. A new home is a draft that only staff see. Publishing it needs a price or a rent and
the outline; a garage that stands alone needs its bay instead.

| Part | Without it |
|---|---|
| price, rent | it can't be bought, or rented |
| storage, wardrobe, garage, wake | it has none |
| spaces, slots, weight | the numbers of `config.luau` |

Outlines may not cross themselves nor reach into another home on the same storey. Doors have to be within 10 metres of the
outline, and storage, wardrobe and the place to wake up inside it. A door belongs to one home; the second leaf of a double door
is added to the first, and both act together. Staff can try a door: it swings open for two seconds.

A change of price or rent never touches somebody who lives there: a tenant keeps the rent they agreed to. A home in which
somebody lives can't be removed: empty it first, with or without the money back.

## Living there

- **Buying** takes the price from the bank account, once, at the door or by phone (`remote`). The city buys a home back for `sellBack` of what it was
  first paid. Owners may also sell to somebody beside them for any price up to `resale`, who is asked.
- **Renting** takes one rent at the start and then one every `rent.days` days, also from somebody who is away. When the money
  isn't there, the tenant is told and has `rent.grace` days. Up to `rent.ahead` rents can be paid in advance. A server that was
  off for long takes two rents at most.
- **Keys** go to people beside the owner, who are asked. A key opens the doors; storage, garage and furnishing are rights to
  tick. It may end by itself after some hours, and whoever has one can give it back.
- **One's own**: owners and tenants give the home a name of their own and move the storage, the wardrobe and the place to wake up
  to where they stand, inside the outline. They can read who used the storage, and when the doors were forced.
- **Doors** of a home with an owner are locked until somebody with a key opens them, one by one or all at once. They keep their
  state over a restart, swing shut before they lock, and lock by themselves after
  `doors.relock` minutes. Whoever is inside can always unlock it to get out, key or not. `doors.free` says how those of an empty home are.
- **Garage**: at the wheel the key puts the car away, on foot it opens the list: cars here, elsewhere, out, impounded, and those
  others gave a key to. A car can be brought from another garage or the street for `cars.bring`, or from the street to a public
  garage for `cars.back`; the fee comes back when it can't be. The spaces are the garage's, whoever parks. Nothing comes out
  while somebody or something is on the exit spot. The cars are the core's: when the home or the right to its garage is lost,
  they can be fetched at every garage of `leonidamp_garage` at once.
- **A key to one car**: owners give it to somebody beside them. It starts the engine (`leonidamp_keys`) and takes that car out of
  the owner's home garage. It ends when it is taken back or the car is sold.
- **Wardrobe**: outfits of what you wore when you kept them. The face, hair and body stay as they are.
- **Waking up at home**: whoever chose it stands there when they come back after `wake.away` minutes. Not after a crash, nor
  cuffed, down or in jail.
- `/home` shows the home you are in or at, else your own.

## Furniture, light and a clean home

Whoever owns or rents a home, and whoever has a key with the right to decorate, opens the panel from the page of the home or
with `/decorate`, standing in it. The home needs its outline (see above): nothing stands outside it.

- **Shop.** Pieces by rooms. Look at one from all sides, buy into the store, or try it in the room first: it is paid when it is put down.
- **In the hand.** It goes where you look. Wheel: turn. Page up and down: height. Arrows: fine steps, with Shift finer ones. G: snap. F: a panel
  for steps by the mouse. Backspace: back to where it was. A controller works too; the strip names the buttons.
- **Standing pieces.** Look at one: pick it up, store it, sell it, buy the same again. Selling brings a share of what was paid, to the owner or to
  whoever bought it. The last steps can be taken back until you leave the home; a purchase taken back brings all of its price.
- **Lamps** shine: on or off for everybody who may come in, warm, neutral or cool in three levels for who decorates. A *light point* is a lamp
  without a model, for the lamps that are part of the house.
- **Benches** (kitchen, workshop, sewing) are pieces like any other. With `leonidamp_craftbench` running, whoever may come in works at them, by
  the prompt or in Focus. The bench shuts when it is moved, put away or sold, or when the key is taken back.
- **Things made at a bench**, for now the camp lantern, can stand in a home: putting one up takes it out of the pockets, taking it down for good
  gives it back. They are never sold for money, and `sell_all` leaves them.
- **Clearing.** The game's own small things go: the one you look at, all of its kind, or those around you, and come back one by one or all at once.
  Walls, floors, doors and other big parts stay, and clearing around you leaves the lamps of the house.
- **Clean.** A home gets dusty by the day. In a very dusty one furniture sells for less. A cleaner comes once, every day at an hour or once a week
  (by the clock of the server's machine), works inside while the doors stay as they are, and is paid when the work is done.
- **Empty.** The game's own residents stay out of homes somebody has, and its street cars off the garage exit, while somebody is near.

`/furniture` (staff, `admin.homes`) puts every model of the catalogue in front of you, one after the other: rate it, set how high it stands, take it
out of the shop or out of the game. **Do this before you open.** How each model looks, how big it is, where its zero point is and where its lamp
shines has not been checked in the game: only its name says what it is.

Settings are at the top of two files that are not `config.luau`: `Config.interior` in `catalogue.luau` (limits of a home and of a street, distances,
the share when selling, what a player's game draws) and `Config.household` in `household_server.luau` (dust, prices, hours, the person). The
catalogue itself, with its prices, is in `catalogue.luau` too. An id of a piece stays the same for ever: homes are saved with it.

## When it ends

Whoever loses a home (sold, left, put out, or emptied by staff) keeps what is in the storage: it waits `holdDays` days at the
main door of that home, and at a place of the type `homeoffice` (`/place add homeoffice city`). Then it is thrown away. The next
one never finds it. Furniture ends with the home.

People who are away are told what happened when they come back.

When a character is deleted, their own home goes to the first person with every right on a key (`deleted = "heir"`), with all
that is in it, else it is free again. The core tells nobody of a deletion, so it is noticed within about an hour.

## Police and medics

Officers on duty from `police.grade` open the doors of a home for `police.minutes` minutes, from its door. It is written
down before the door opens, and the owner is told. While it lasts they may search the storage. Nothing else is open to them.

Medics on duty (`medics`) open the doors in the same way when somebody lies down inside. The storage stays shut for them, and for
the police while it is the medics who opened.

## Money and crashes

A payment is written down before it is made and settled by a mark that the core saves with the money. Killed at any moment, the
server neither charges twice nor gives a home for nothing, and what somebody is owed is paid at the next start.

Everything that happens to a home is in `leonidamp_residence_log` for `history` days: who bought, paid, forced, searched,
changed, gave or emptied it. What staff do is in the server's log as well.

## Settings

Edit `config.luau`, then run `restart leonidamp_residence`.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the language of the core. Or `"en"`, `"fr"` |
| `staff` | The permission to make, change, give and empty homes |
| `command` | The command that shows a home. `""`: none |
| `account` | `"bank"` or `"cash"`: what is paid from and into |
| `limits.own`, `limits.rent` | Homes one character may own and rent |
| `keys` | People with a key of one home |
| `sellBack` | The share of the first price that the city pays back. 0: it buys none |
| `resale` | The most one player may ask another for a home. 0: they can't sell to each other |
| `rent.days` | Days that one rent pays for |
| `rent.ahead` | Rents that may be paid in advance, the running one included |
| `rent.grace` | Days from the first rent that couldn't be paid until the tenant is out |
| `holdDays` | Days that the storage waits for somebody who lost the home |
| `deleted` | `"heir"` or `"free"`: what becomes of the home of a deleted character |
| `storage.slots`, `storage.maxWeight` | The room of a storage, in slots and grams |
| `outfits` | Outfits of one character in the wardrobe. 0: no wardrobes |
| `doors.free` | Doors of homes nobody has: `"open"`, `"locked"`, or `"game"` for as the game has them |
| `doors.relock` | Minutes until an unlocked door locks by itself. 0: never |
| `doors.most` | Rules for doors this resource may use. The runtime keeps 256 for all resources together |
| `police.types`, `police.grade` | Job types and the lowest grade that may open a door on duty |
| `police.minutes`, `police.pause` | How long the doors stay open, and seconds between two tries of one officer |
| `police.storage` | Whether they may search the storage while it lasts |
| `medics.types`, `medics.grade`, `medics.minutes` | Job types and lowest grade that may open a door to rescue, and for how long |
| `wake.away` | Minutes somebody has to be away to wake up at home. `wake = false`: nobody does |
| `remote` | Whether homes can be bought and rented from anywhere. `false`: only at their door |
| `cars.spaces`, `cars.keys` | Cars in a garage without a number of its own, and people with a key to one car |
| `cars.bring`, `cars.back` | Fees to have a car brought home, and to a public garage |
| `abandoned` | Days without its owner after which a home is given back for them, with the money. 0: never |
| `near` | Metres from a door at which a game is told about a home |
| `reach`, `leave` | Metres from a door or the storage to use it, and at which an open storage shuts |
| `garage` | Metres from the garage bay |
| `people` | Metres to somebody who gets a key or is offered a home |
| `history` | Days that the log of homes is kept. 0: for ever |
| `settle` | Seconds before a payment without an answer is looked up |
| `sweep` | Seconds between two looks at rents, deleted characters and what is thrown away |

Only homes with a player near, or on the way there, have rules, because the server sends the whole table to everybody with each change. With
more doors than `doors.most` near players, the nearest have one. A lock is remembered all the same, also over a restart.

## With other resources

All of them are optional and may start again at any time.

| Resource | What it does with homes |
|---|---|
| `leonidamp_quickmenu` | "My home", and the way to the home for police |
| `leonidamp_staff` | The homes of a player, from their card |
| `leonidamp_greenhouse`, `leonidamp_heists` | Nobody plants or robs inside a home |
| `leonidamp_garage`, `leonidamp_keys` | A car at home is fetched there; a key to one car starts its engine |
| `leonidamp_clothing`, `leonidamp_character` | Wear what the wardrobe kept |
| `leonidamp_phone` | Homes and cars, through `phoneAsk` |

A home's outline can't be laid over a place of the server (`/place`): a shop, a heist, a garage. Only a home of the kind business may.

## For other scripts

```lua
call("leonidamp_residence", "homesOf", source)         -- or a citizen id: {{id, name, state, mine = "own"|"key", rights}, ...}
call("leonidamp_residence", "homeAt", source)          -- id of the home they are in, or nil
call("leonidamp_residence", "mayEnter", source, id)    -- whether they have the right, not whether the door is open
call("leonidamp_residence", "carKey", citizenid, vehicle, owner) -- whether the owner of that car gave them a key to it
call("leonidamp_residence", "garageOf", garage, citizenid) -- the label of a home's garage they may use, by the name on the car
call("leonidamp_residence", "homeInfo", id)            -- {id, name, area, kind, state, price, rent, x, y, z, locked}, or nil
call("leonidamp_residence", "homeOn", { x = 0, y = 0, z = 10 }) -- id and name of the home a place is in, or nil
call("leonidamp_residence", "openStorage", source, id) -- for them, where they stand; true when it was taken on

on("leonidamp:residence:bought", function(source, id) end) -- or rented, or given by staff; source 0: they are away
on("leonidamp:residence:sold", function(source, id) end)   -- they lost it, however
on("leonidamp:residence:entered", function(source, id) end)
on("leonidamp:residence:left", function(source, id) end)
-- Everything that is written into the log of homes, once it is certain: for Discord or a log of the server.
-- actor: a citizen id or "server"; action: "bought", "forced", "emptied by staff", ...; detail: text.
on("leonidamp:residence:log", function(id, actor, action, detail) end)
```

Its tables are its own (`leonidamp_residence_*`), made at the first start. Without the resource the doors are as the game has
them, and storages and homes wait untouched for its return.

## Credit

Feature ideas: HEADKNOCKA-HOUSING by HEADKNOCKA Scripts (Gutta), with permission; the code is our own.

## Credits

Feature ideas: HEADKNOCKA-HOUSING / HEADKNOCKA-TARGET by HEADKNOCKA Scripts (Gutta), with permission; the code is our own.
The names of the furniture models are from the list of objects of [Kerosene](https://github.com/ACDevkit/Kerosene) (MIT licence, `LICENSE-objects.txt`).
