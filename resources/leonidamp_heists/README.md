# leonidamp_heists

## Purpose

Heists on corner stores, pawnbrokers, jewellers and bank branches. The server decides all of it: who may start, how long a stage takes, what it gives, and that it gives it once. A player's game only says "here".

## Installation

Install the dependencies, add `leonidamp_heists` to the resources in `server.toml`, and restart. Staff then set the places in the game with `/place`:

1. `heist`, with `score` = `cornerstore`, `pawnbroker`, `jeweller` or `bankbranch`.
2. Optional: `heist_point`, with `heist` = the name of that place (or `shop` = the name of a general shop) and `stage` = `till`, `showcase`, `strongbox`, `strongroom` or `trays`. Without points, every stage is at the place itself. `trays` need a `strongroom` point: without it the heist does not start, and staff and the console are told.
3. `valuables_buyer`, where the goods are sold.

General shops (`Config.counters`) can be hit with `/heist` and need no place.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Optional: `leonidamp_incidents` for the police's call (without it, police on duty get a notice and a line in the chat), `leonidamp_emotes` for hands up, `leonidamp_shops` for the general shops. `leonidamp_residence`: no heist begins inside a home, and the server's log names the place.

## Configuration

Edit `config.luau`, then run `restart leonidamp_heists`. Every line is explained there too.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"` |
| `command` | The command that starts or joins a heist. `false`: only at `heist` places |
| `officers` | Job types that count as police |
| `entry` | Metres from the place to start or to join |
| `reach` | Metres from a till, a showcase or a strongbox to work on it |
| `blips.heist`, `blips.buyer` | The icons on the map. `false`: none |
| `pause` | Seconds between two tries of one player |
| `aim` | Seconds a gun must be pointed at the person who stands at the place to start a heist there. `false`: no such start |
| `reaction` | That person raises their hands when it starts, and cowers once the police are called. `false`: they stand still |
| `weapons.pistol`, `weapons.rifle` | The items that count as a gun, each with the hash of its weapon |
| `counters.general` | Which score a shop of `leonidamp_shops` with the stock `general` is. Add a line for another stock |
| `incident.seconds`, `incident.radius` | How long the police see the call, and how large its zone is in metres |
| `Config.scores` | The kinds of heist: police and armed people it takes, times, area and stages |
| `Config.valuables` | The items heists bring in, with their weight in grams |
| `Config.buyer` | What a `valuables_buyer` pays for each, in dirty money. `{}`: no buyer |
| `Config.text` | Everything players read, by language |

`aim` and `reaction` need LeonidaMP after build 196 on the server and in the player's game, and a person at the place (`/place`). With an older one the person stands still, and players start heists with the prompt or the command, as before. Whom somebody aims at is the word of their game: the server asks all that it asks for the prompt, distance and the gun from their own pockets included.

## Commands

`/heist`: starts one at the nearest place, or joins the crew there. `Config.command = false` removes it.

## Key bindings

None of its own. Places and stages use the core's prompt key.

## Exports

- `active()`: the heists going on: `{place, label, score, x, y, z, left}`.
- `stop(source)`: ends the heist that player is in, for the whole crew. `true`, or `false, "no_heist"`. It does not check who asks: the calling script does.

## Events

Between its own two sides only: `leonidamp_heists:state` to the crew, `leonidamp_heists:work` from it with the numbers of the heist and of the spot, `keeper` and `aim` to everybody's game, `aim` and `aimed` from it. The server checks crew, distance, order and time; anything else is ignored.

A robber's part ends when they walk off, go down, are cuffed or tied, go to jail, put their hands up (`leonidamp_emotes`), leave the server or go on duty for the police. Without a crew the heist is over. The place rests all the same.

## Persistence

Two tables in the resource's own database. `leonidamp_heists_rest`: when a place can be hit again, written before anything can be taken. `leonidamp_heists_owed`: what someone is owed, written before it is paid; a row stays 30 days after that, as the core may lose a payment it could not save. The payment and its number (`heistsPaid` on the character) go to the core as one operation, so after a crash the character itself tells whether it was paid. What does not fit in full pockets waits there until there is room.

## Troubleshooting

- "Draw a gun from your own pockets first": the core must have put it in their hand from the pockets.
- "No heist now": too few police on duty for this score.
- "Heists are still loading", for long: the database can't be written; the console says so.
- "No heist can start at this spot" at a place: it is for another job or gang (`/place`), its `score` is unknown, or a point is missing (the console says which).
- The buyer refuses: it takes heist goods only.

## Testing

`node packaging/tests/leonidamp_simulation/resources/heists.test.mjs` and `heists_crew`, `heists_keeper`, `heists_loot`, `heists_saving` and `heists_journal` beside it. Simulated clients and a test server, not the game: prompts, marks and blips need a look in the game.

## Performance

Nothing runs without a heist, on either side, but for one look every quarter of a second whether the player has a gun raised, with `aim` and a game that can tell. During one, the server looks at its crew once a second, and only the crew's games look for the nearest spot.

## Provenance

The kinds of places and the order of stages are adapted from the upstream RP framework v1.1.0 at commit 84750049091bd86f99dfefd19fcbc5c56f82f8b6, LGPL-3.0-or-later; see NOTICE.md. The payment journal, rules, texts, prices and tests are LeonidaMP's own.
