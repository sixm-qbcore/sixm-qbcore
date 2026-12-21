# leonidamp_template

The smallest complete script: one item, one place, one command, one question from the player's game to
the server. Copy the folder, give it your own name, and change it piece by piece.

1. Copy `leonidamp_template` to `resources/my_script`. Letters, digits, `-` and `_` only.
2. In its `resource.toml`, take out `autostart = false`.
3. In the server's console: `refresh`, then `start my_script`. After each change: `restart my_script`.

| File | |
|---|---|
| `resource.toml` | Which files run, and where. `leonidamp.luau` comes first in both lists |
| `leonidamp.luau` | The SDK. Don't edit it |
| `config.luau` | Settings and every text players read |
| `server.luau` | What decides |
| `client.luau` | What runs in each player's game. Without one, take `client_scripts` out too |

What the example does:

| | |
|---|---|
| Item `flyer` | Using it shows what it says |
| Place `flyerstand` | `/place add flyerstand first`, then press the key there to buy a flyer |
| `/giveflyer <player>` | Hands one over to someone next to you |
| `/flyercount` | How many were taken: the game asks, the server answers |
