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
For immediate handover, add a `vehiclespawn` with the short name of the **dealership**. Without
one, the server tries in front of the buyer. If handover fails, the vehicle waits in its garage.

## Settings

Edit `config.luau` and run `restart leonidamp_shops`.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core language. Choose `"en"`, `"fr"` or a language added to `Config.text` to override it |
| `stock` | What each kind of shop sells, and for how much |
| `accounts` | `"cash"`, `"bank"` |
| `maxCount` | Most of one item per purchase. `max` on an item overrides it |
| `dealership.share`, `dealership.society` | By default `cardealer` receives 10% of each vehicle sale. Set `share` to 0 to disable payments |
| `dealership.handOver` | `true` by default. Set to `false` to keep purchases in storage for collection at the garage |

`vehicles.luau` lists vehicles and prices by category. The models come from
[Kerosene](https://github.com/ACDevkit/Kerosene)'s list (MIT licence).

## Licences

An item with `licence = "weapon"` is sold only to a character whose metadata has
`licences = { weapon = true }`. The police give and take licences with `/licence` (`leonidamp_jobs`). Another
script can do it with `player:setMeta("licences", {...})`.

No commands.
