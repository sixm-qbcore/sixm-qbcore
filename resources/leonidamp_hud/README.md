# leonidamp_hud

## Purpose

Adds a compass to the HUD and switches the HUD to its detailed road view. It only reads the way the player faces and tells `leonidamp_core`, which draws everything. Health, money and the other meters belong to the core.

## Installation

It is part of the LeonidaMP package and starts by itself. By hand: copy the folder to the server's resources, then `refresh` and `start leonidamp_hud`.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Optional: `leonidamp_bodycare`. While it runs, the core is told whether the player bleeds (`vitals({bleeding = true})`).

## Configuration

None. There is no `config.luau`.

## Commands

| Command | What it does |
|---|---|
| `/frhud` | Hides the compass and the detailed meters, or shows them again. Everyone may use it |

The choice lasts until the player leaves or the resource restarts. Then the road view is on again.

## Key bindings

None of its own. **Road HUD** on the City page of the core's F1 menu runs `/frhud`.

## Exports

None. It uses the core's client export `roadHud(active, heading)`.

## Events

None of its own. It listens to `resource_started` and `resource_stopping` of the platform, and to what the core tells the player's game about their character.

## Persistence

None. Nothing is saved.

## Troubleshooting

- No compass: type `/frhud` once, then check that `leonidamp_core` runs.
- Meters but no compass: the game gives no heading at that moment, for example while the character loads.
- The rest of the HUD is wrong: that is the core. `/ui` changes it and `/hudzone` moves it in from the edges.

## Testing

`node packaging/tests/leonidamp_simulation/run.mjs --only golden` compares what it sends with a recorded run. This is a simulation. How the compass looks has to be checked in the game.

## Performance considerations

It looks at the heading about seven times a second. It sends something only when the heading changed by a degree, and at least once every three seconds. The server does nothing.
