# leonidamp_shops

Shops that sell items, and dealerships that sell vehicles.

## Places

Open `/place` or type `/place add shop harbour` where you want the shop. Use the returned number
for settings such as `/place set <number> stock hardware`. Static points go in `leonidamp_core/config/places.luau`.

| Type | Settings | What it does |
|---|---|---|
| `shop` | `stock` picks a list from `Config.stock`. Choose `general` (default), `hardware`, `clinic` or `guns` | Sells items for cash or by bank |
| `dealership` | `category` limits sales to a category from `vehicles.luau`. `garage` sets the home garage. Both are optional | Sells vehicles |

Choose an existing garage in the dealership's `/place` form. An explicit short name takes priority
even when the garage has a job restriction. If the setting is empty or the garage disappeared, the
nearest garage without a `job` is used. If none qualifies, the sale stops before payment. Check
these settings after schema 6 converts old `dealerdelivery` points to garages.

Every purchase records the buyer as owner and names the home garage in the confirmation.
For immediate handover, add a `vehiclespawn` with the short name of the **dealership**. More spots are
`<name>-2`, `<name>-3` and so on: the first one without a person or a vehicle within `dealership.spotRoom`
metres is used. Without a spot, or with none free, the vehicle waits in its garage.

## Settings

Edit `config.luau` and run `restart leonidamp_shops`.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core language. Choose `"en"`, `"fr"` or a language added to `Config.text` to override it |
| `stock` | What each kind of shop sells, and for how much |
| `accounts` | `"cash"`, `"bank"` |
| `materials` | What `leonidamp_craftbench` works with is added to `hardware` when no shop sells it. On when the line is missing, as in a `config.luau` from before. `false` in the new file, which lists it |
| `maxCount` | Most of one item per purchase. `max` on an item overrides it |
| `requires`, on a shop, an item, a category or a vehicle | A right of `[discord.permissions]` in `server.toml` needed to buy it. What somebody has bought stays theirs |
| `dealership.share`, `dealership.society` | By default `cardealer` receives 10% of each vehicle sale. Set `share` to 0 to disable payments |
| `dealership.sale` | Someone on duty for that society can offer a vehicle to the person beside them, at the list price or with one of `margins` on top. The buyer picks how to pay, or refuses. The margin goes to the society. `false` turns it off |
| `dealership.handOver` | `true` by default. Set to `false` to keep purchases in storage for collection at the garage |

`vehicles.luau` lists vehicles and prices by category. The models come from
[Kerosene](https://github.com/ACDevkit/Kerosene)'s list (MIT licence).

## Licences

An item with `licence = "weapon"` is sold only to a character whose metadata has
`licences = { weapon = true }`. The police give and take licences with `/licence` (`leonidamp_jobs`). Another
script can do it with `player:setMeta("licences", {...})`.

No commands.

## Changes since 0.4.2

Your `config.luau` stays as it is. New goods are in the one that comes with this version: copy the lines you want.

- **A dealership without a free `vehiclespawn` of its name no longer hands the vehicle over in front of the buyer**, which was indoors at many of them. It waits in the garage. Put down a `vehiclespawn` with the dealership's name outside (`/place add vehiclespawn <name>`) to have it handed over.
- More bays: `<name>-2`, `<name>-3`. The first free one is used.
- A car dealer on duty can offer a vehicle to the person beside them. The buyer opens the offer at the counter or with `/offer`, and confirms the price. `dealership.sale = false`: not at all.
- Someone who is cuffed or down buys nothing, also from a menu that was open before.
- A line with `arsenal = true`, and any weapon, is on the shelf only when `leonidamp_arsenal` says the game has it. Lines whose item doesn't exist are hidden.
