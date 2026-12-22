# leonidamp_banking

Banks and cash machines. Deposit, withdraw, transfer to another character by citizen ID (also while
they are offline), and the list of recent movements.

## Places

Stand there and type `/place add bank central`, or list them in `leonidamp_core/config/places.luau`.

| Type | What it does |
|---|---|
| `bank` | Everything |
| `atm` | Deposit and withdraw only, up to `atmLimit` each time |

The limit is for one operation, not for a day: a patient player can repeat it.

## Settings (`config.luau`)

| Setting | Meaning |
|---|---|
| `locale` | `"en"` or `"fr"`, or a table you add to `Config.text` |
| `reach` | Metres someone may be from the counter |
| `atmLimit`, `transferMax` | Most per operation; 0 for no limit |
| `history`, `dateFormat` | How many movements are listed, and how their date is written |
| `pause` | Seconds between two operations of one player |
| `gameAtms` | The cash machines of the game's own world open the `atm` menu. `"auto"` (as shipped): only on a server that can switch the game's own cash machine off from here. `true`: also elsewhere. `false`: never |
| `gameAtmReach` | Metres between the player and the point their game names, at most 10 |

### The game's own cash machines

A player's game says where the nearest one is (`atm.near`, LeonidaMP after build 196). An older game shows nothing.
The server checks that the player stands within `gameAtmReach` of that point, in the shared world, on their feet (not in a
car, nor down) and with free hands. It can't check that a machine is there: a changed game can open its own account anywhere, with its
own money and up to `atmLimit` at a time.

The game's own cash machine pays out the game's own money, which counts for nothing here. While this resource runs it
is switched off, with `block_atms` in an empty world and the world system `ATMs` elsewhere. Two settings of
`server.toml` do the same for good: `block_atms = true`, and `hide_cash = true` to hide the game's own balance. In an
empty world they are also parts under `[empty_world_parts]`.

A transfer shows the other person's name before it is confirmed, so a player who knows a citizen ID
can learn the name behind it.

No commands.

## Changes since 0.4.2

- `gameAtms` and `gameAtmReach` are new. With `"auto"` nothing changes on build 196, which has no `atm.near`.
- The bank in the phone takes any phone of `leonidamp_phone`.
