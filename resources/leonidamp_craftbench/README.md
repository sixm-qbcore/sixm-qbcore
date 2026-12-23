# leonidamp_craftbench

## Purpose

Benches where players make and mend legal, everyday things from materials: a repair kit, a fishing rod, bandages, rope, a bag, food, a lantern. Tools wear with the work and can be mended. No weapon, no rounds, no explosive and no drug: those are refused, also when another script asks. Contraband stays with `leonidamp_greenhouse`.

A piece takes its time at the bench. Its materials are taken when it is finished and the product comes in the same moment, so stopping, walking away or a crash costs nothing.

Written for LeonidaMP. The shape of a recipe and the check of recipes from other scripts are adapted from Phantom Inventory by BlckPhantom (Zach Insco, MIT, commit 7d209381): see `LICENSE-phantom.txt` and the head of `rules.luau`. Some of the pictures in `ui/items` can be Phantom Inventory's too, unchanged; they come from the core with the others.

## Installation

Start it after the core, the library and the bridge. No bench is on the map at first. In the game, as staff, stand where one should be:

```text
/place add craftbench harbour
/place set <number> bench sewing
```

A few simple things are made by hand anywhere, without a bench (`hands` in `Config.benches`): the Crafting tab of the pockets shows them where the core has that tab.

`bench` is one of the kinds in `Config.benches`: `workshop` (when nothing is set), `sewing`, `kitchen`, `garage` for mechanics on duty, `infirmary` for medics on duty. The core's own settings work too, such as `job`, `radius` and a label.

**An older `leonidamp_shops/config.luau`** is kept by an update, so its hardware store doesn't sell the materials yet. Copy these lines into `Config.stock.hardware.items`:

```lua
local lines = {
	{ name = "scrap", price = 20 },
	{ name = "craft_timber", price = 14 },
	{ name = "craft_cloth", price = 9 },
	{ name = "craft_fixings", price = 4 },
	{ name = "craft_wiring", price = 12 },
	{ name = "craft_toolset", price = 120, max = 1 },
	{ name = "craft_sewingkit", price = 40, max = 1 },
	{ name = "craft_pan", price = 55, max = 1 },
}
```

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. The rest is optional. A recipe with an item that nobody has registered isn't shown.

- `leonidamp_shops`: the hardware stores sell the materials and tools.
- `leonidamp_mechanic`: a repair that was made and paid leaves the mechanic the broken parts as scrap (`Config.scrap` there).
- `leonidamp_farm`: the template "Scrap yard" gives scrap; iron and copper bars become scrap and wiring; its worn pickaxe is mended here.
- `leonidamp_fishing`: fish and seaweed for the kitchen, an old boot for its cloth.
- `leonidamp_backpacks`: the daypack.
- `leonidamp_arsenal`: says what are rounds, so that no bench makes them.
- `leonidamp_spotlight`: a line "Work at the bench" on each bench. The key of the place works without it.

## Configuration

Edit `config.luau`, then run `restart leonidamp_craftbench`. Mistakes are named in the server's log at the start.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `text.luau`: `"en"`, `"fr"` |
| `reach` | Metres from a bench to work there. A `radius` of the place that is larger wins |
| `queue` | Pieces one person may have waiting, the one in hand included |
| `room` | People who can work at one bench at a time. `0`: no limit |
| `shelf` | Finished pieces that wait for one person when their pockets are full |
| `settle` | Seconds between two looks at a piece the core gave no answer about |
| `added.most`, `added.perHour` | Recipes of other resources: how many in all, and pieces an hour for those that name no limit |
| `harmless` | Things in hand that may be made although the core counts them as weapons |
| `Config.benches` | The kinds of bench. `jobs`: `{name = lowest grade}`, `duty`: only on duty |
| `Config.atHome` | Things made here that `leonidamp_residence` may put up in a home and give back |
| `Config.categories` | The groups of the list, in order |
| `Config.items` | Materials, tools and products of this resource, with weight and use |
| `Config.recipes` | What can be made. Each field is explained above the list |

Texts are in `text.luau` (`en`, `fr`).

### Every recipe, its cost and its worth

Prices are those of the shops as shipped, wear of the tool included. Bars, fish and boots count what a buyer gives for them. "Worth" is what the shop asks for the same; `-` is sold nowhere. Nobody of the server buys anything a bench makes, so money only comes from other players. Limits an hour are for each character.

<!-- prices -->
| Recipe | Bench | One piece takes | One piece gives | Cost | Worth | Seconds | An hour |
|---|---|---|---|---|---|---|---|
| `repairkit` | workshop | 5 scrap, 4 craft_fixings, 2 craft_cloth, 2 craft_wiring, 5% of craft_toolset | 1 repairkit | $164 | $250 | 60 | 4 |
| `fishingrod` | workshop | 2 craft_timber, 1 craft_fixings, 1 rope, 3% of craft_toolset | 1 fishingrod | $70.6 | $95 | 45 | 4 |
| `pickaxe` | workshop | 2 craft_timber, 1 scrap, 3% of craft_toolset | 1 pickaxe | $51.6 | $60 | 45 | 4 |
| `lantern` | workshop | 2 craft_wiring, 1 craft_cloth, 1 scrap, 3% of craft_toolset | 1 craft_lantern | $56.6 | - | 40 | 6 |
| `birdhouse` | workshop | 3 craft_timber, 2 craft_fixings, 2% of craft_toolset | 1 craft_birdhouse | $52.4 | - | 35 | 6 |
| `bandage_hand` | hands | 2 craft_cloth | 1 bandage | $18 | $25 | 25 | 6 |
| `bandage` | sewing/infirmary | 3 craft_cloth, 2% of craft_sewingkit | 2 bandage | $27.8 | $50 | 20 | 10 |
| `rope` | sewing | 3 craft_cloth, 2% of craft_sewingkit | 1 rope | $27.8 | $35 | 25 | 6 |
| `daypack` | sewing | 9 craft_cloth, 2 craft_fixings, 1 rope, 6% of craft_sewingkit | 1 lm_daypack | $126.4 | $140 | 60 | 2 |
| `fishroll` | kitchen | 2 bread, 1 fish, 1% of craft_pan | 2 craft_fishroll | $22.6 | - | 20 | - |
| `seasalad` | kitchen/hands | 3 seaweed, 1 orange | 2 craft_seasalad | $3 | - | 12 | - |
| `orangeade` | kitchen | 4 orange, 1 water | 2 craft_orangeade | $16 | - | 12 | - |
| `repairkit_garage` | garage | 4 craft_fixings, 4 scrap, 2 craft_wiring, 1 craft_cloth, 4% of craft_toolset | 1 repairkit | $133.8 | $250 | 40 | 6 |
| `mend_toolset` | workshop/garage | 2 craft_fixings, 1 scrap | 50% of craft_toolset | $28 | $60 | 30 | - |
| `mend_sewingkit` | workshop/sewing/hands | 2 craft_fixings | 50% of craft_sewingkit | $8 | $20 | 20 | - |
| `mend_pan` | workshop | 1 scrap, 1% of craft_toolset | 50% of craft_pan | $21.2 | $27.5 | 20 | - |
| `mend_pickaxe` | workshop | 1 scrap, 1% of craft_toolset | 50% of pickaxe | $21.2 | $30 | 25 | - |
| `cut_boot` | sewing/hands | 1 oldboot | 1 craft_cloth | $0 | $9 | 10 | - |
| `cut_ironbar` | workshop/garage | 1 ironbar, 1% of craft_toolset | 2 scrap | $61.2 | $40 | 15 | - |
| `draw_copper` | workshop/garage | 1 copperbar, 1% of craft_toolset | 4 craft_wiring | $81.2 | $48 | 20 | - |
<!-- /prices -->

The economy test works out the cheapest way to every item over shops, farm, furnace and benches, and fails when anything that can be had for money sells for more. Run it after a change of prices, with `WRITE=1` to renew this table.

## Commands

None. `/place` of the core sets benches.

## Key bindings

The interaction key of the core. On the page: arrows choose and count, Enter makes, Page Up and Down change the group, `/` searches, Escape leaves. While something is being made Escape folds the page to a small bar and one can walk about near the bench. A controller works too: A make, B leave, LB and RB groups, X take what waits, Y stop the piece in hand.

## Exports

Server side.

| Call | Answer |
|---|---|
| `open(source, bench?)` | `true`, or nil and `inactive_character`, `bad_bench`, `too_far`, `unable`, `not_allowed`. `bench`: a number of `/place`; a kind such as `"kitchen"` for a bench where the player stands now; or `{kind, x, y, z, id, title?}` for one that your resource has put up, such as furniture. Without it the nearest one |
| `shut(id, source?)` | How many were sent away from the bench your resource opened with that `id`, or only that person. Say it when a right ends or the piece goes |
| `homeThings()` | `{{item, label}}`: what of a bench can be put up in a home (`Config.atHome`) |
| `recipes(source?)` | What the benches open to this player make; without a player, everything |
| `handsOpen(source)`, `handsAct(source, what, a, b)`, `handsClose(source)` | For the Crafting tab of the pockets, which the core draws: explained above them in `server.luau`. Anyone else can use them for a screen of their own |
| `addRecipe(spec)` | `true` and the id it has here, or nil and why: `bad_id`, `bad_bench`, `bad_category`, `bad_item`, `bad_count`, `bad_seconds`, `bad_needs`, `bad_tool`, `bad_limit`, `bad_label`, `full` |

A recipe of another resource:

```lua
local function add()
	local ok, why = call("leonidamp_craftbench", "addRecipe", {
		id = "kite", bench = "sewing", category = "home",
		makes = "kite", count = 1, seconds = 30, perHour = 4,
		needs = { craft_cloth = 2, rope = 1 },
		tool = { item = "craft_sewingkit", wear = 3 },
	})
	if not ok then print("no kite: " .. tostring(why)) end
end
on("resource_started", add)
on("leonidamp:craftbench:ready", add) -- the benches were restarted
```

It is called `yourresource:kite` here, replaces only your own recipe of that id, and goes when your resource stops. Players see it when they open the bench next.

A failure: `needs = { kite = 1 }` in the same spec gives `nil, "bad_needs"`, as nothing may be made of itself. `makes = "pistol"` is taken, but no bench ever shows it, and the log says why.

## Events

| Event | Way | Meaning |
|---|---|---|
| `leonidamp:craftbench:made` | server, local | `(source, {citizenid, recipe, item, count, bench, place, mended, kept})`, after the core has made the exchange. `kept`: it waits at the bench |
| `leonidamp:craftbench:hands` | server, local | `(source, all)`: what the Crafting tab shows, or `{closed = true}` |
| `leonidamp:craftbench:ready` | server, local | add your recipes again |
| `leonidamp_craftbench:do`, `:ready` | game to server | what was pressed, 12 in 2 seconds at most; the page is there |
| `leonidamp_craftbench:page` | server to game | what the page shows |

## Persistence

No database of its own. The character's metadata `leonidamp_craftbench` has the pieces of this hour, the finished pieces that wait, and a step number. The core moves the materials, the product and this in one exchange and saves them together: after a crash there are either the materials or the product. When the core gives no answer, the step number says later which of the two it was.

Pieces that wait are the character's, not the bench's: they can be taken at any bench this resource has, also when staff have removed the first.

## Troubleshooting

- A menu of the core instead of the page: the player's game can't show pages, or its browser is gone. Everything works there too.
- "Nothing can be made here": the `bench` of the place isn't a kind of `Config.benches` (the log says so), or no item of its recipes is registered.
- A recipe is missing: one of its items isn't registered, because its resource doesn't run.
- "No answer yet": the core didn't answer in 10 seconds. The piece is settled by itself, nothing is lost.
- "Too much waits for you": take the pieces that wait before making more.

## Testing

```text
node packaging/tests/leonidamp_simulation/resources/craftbench.test.mjs
node packaging/tests/leonidamp_simulation/resources/craftbench_crash.test.mjs
node packaging/tests/leonidamp_simulation/resources/craftbench_rules.test.mjs
node packaging/tests/leonidamp_simulation/resources/craftbench_economy.test.mjs
node packaging/tests/leonidamp_simulation/resources/craftbench_sources.test.mjs
node packaging/tests/leonidamp_simulation/ui/craftbench.test.mjs
```

`ui/icons.js` is a copy of the core's: copy it again after a change there. The coloured pictures in `ui/items` are the core's: `node packaging/ui-kit/craftbench_pictures.mjs` brings them again after a change there or of the recipes. If the core lacks one of them, all things have stamps. Not checked in the game: the page over the game, the prompt, the controller and the line of `leonidamp_spotlight`.

## Performance

Nothing per frame on the server. Once a second it looks at the people who have a bench open or work at one, and tells a game only what has changed.
