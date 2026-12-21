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

A transfer shows the other person's name before it is confirmed, so a player who knows a citizen ID
can learn the name behind it.

No commands.
