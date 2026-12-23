# leonidamp_bodycare

## Purpose

Wounds by body part. A hit leaves a light or heavy wound where it landed; some wounds bleed and take a little health. Bandages and first aid kits help, used by oneself or by anybody close, and medics do it better. As shipped it is gentle: light wounds close by themselves, and bleeding alone never takes anybody down.

`leonidamp_core` stays the only owner of health, of being down and of getting up. This resource asks it to take or give health, and listens.

## Installation

Install `leonidamp_core`, `leonidamp_lib` and `leonidamp_bridge`, then add `leonidamp_bodycare` to the resources in `server.toml`. It needs the `leonidamp_core` that comes with it: an older one takes no health for bleeding, and says so once in the console.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Optional, each through `pcall`: `leonidamp_incidents` (medics are called), `leonidamp_quickmenu` (two lines), `leonidamp_spotlight` (look at somebody), `leonidamp_jobs` (medics and their `/treat`).

## Configuration

Edit `config.luau`, then run `restart leonidamp_bodycare`. Players' games never receive the file. "Percent" is of somebody's full health.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"`. Any other can be added there: letters that aren't Latin stand upright, and Arabic, Hebrew, Persian and Urdu turn the page round |
| `enabled` | `false`: nobody gets wounds, and first aid kits work as they do without this resource |
| `wounds.light`, `wounds.heavy` | Percent a hit must take to leave a wound, and from which all hits on a part together make a heavy one |
| `bleeding.chance.bullet`, `bleeding.chance.explosion`, `bleeding.chance.melee` | How likely a hit of that kind starts bleeding, 0 to 1. `vehicle` and `other` can be added; a kind that is not there never does |
| `bleeding.heavy` | A heavy wound always bleeds |
| `bleeding.every` | Seconds between two losses |
| `bleeding.light`, `bleeding.deep`, `bleeding.most` | Percent each time: a light wound, a heavy one, all of one person together |
| `bleeding.stops` | Minutes until a light wound stops bleeding by itself |
| `bleeding.deadly`, `bleeding.floor` | Whether bleeding may take somebody down, and the percent it stops at while it may not |
| `mending.light`, `mending.heavy` | Minutes of play until a light wound is gone and a heavy one is light |
| `effects.jump`, `effects.sprint` | What a heavy leg wound takes. Sprint is off: that the game obeys it was not checked in the game |
| `care.reach`, `care.step` | Metres to somebody you help, and metres anyone may move before the work stops |
| `care.bandage.item`, `care.bandage.seconds` | The bandage: its item, and how long it takes |
| `care.kit.item`, `care.kit.seconds` | The first aid kit: the same |
| `care.medic.type`, `care.medic.time` | The job type of medics, and how much of the time they need |
| `care.pause` | Seconds between two tries |
| `alert.enabled`, `alert.below`, `alert.pause` | Medics are called for somebody who bleeds below this percent, once in that many seconds |
| `command` | The command that opens the page |

## Commands

`/body` shows your wounds; `/body <player>` those of somebody next to you. No permission is needed.

## Key bindings

None of its own. In the page: arrows pick a part, 1 or Enter bandages it, 2 uses the kit, Tab goes to somebody else, Escape closes. On a controller: the pad or left stick, A, X, Y for somebody else, B.

## Exports

Server side only.

- `wounds(source)`: `{head = {level = "light", bleeding = true}}`, only the wounded parts. `nil` without a character.
- `hurt(source, part, amount, bleeding?)`: a wound without a hit, such as a trap's. `amount` in percent. It takes no health by itself. `true`, `false` for a scratch, or `nil` and `off`, `offline`, `bad_part`, `invalid_amount` or `is_down`.
- `treat(source, part?, by?)`: takes care of one part, or of all. It asks for no item and gives no health. `true`, or `nil` and `offline`, `bad_part` or `nothing`.
- `open(source, other?)`, `openNearest(source)`: the page. `true`, or `false`: the player was told why.
- `healthOpen(source)`, `healthAct(source, "treat", "bandage" or "kit", part?)`, `healthClose(source)`: for the Health tab of the inventory, their own body only. `true`, or `nil` and why.
- `useKit(source, item)`: for the core.

Parts: `head`, `chest`, `left_arm`, `right_arm`, `left_leg`, `right_leg`.

## Events

| Event | Way | Meaning |
|---|---|---|
| `leonidamp:bodycare:changed` | server, local | source, and what `wounds` returns |
| `leonidamp:bodycare:health` | server, local | source, and all a Health tab shows; `{closed = true}` when it ends from this side |
| `leonidamp:bodycare:ready` | server, local | the resource runs: a Health tab can be shown |
| `leonidamp:playerHealed` | server, local, from the core | full health was given: all wounds end |
| `leonidamp_bodycare:ready`, `leonidamp_bodycare:do` | game to server | the script runs; what was pressed in the page. Both limited |
| `leonidamp_bodycare:state`, `leonidamp_bodycare:page` | server to game | what a wound takes; the page |

### How a hit becomes a wound

- The only source is the platform's `impact`: one player's hit on another. A fall, and a hit by the game's own people, are not told to the server and leave no wound.
- The game of who shot names the bone, if it knows. A bone nobody here knows, and none at all, count as the chest, which has no effect of its own.
- The wound waits about a second and is only as big as the health that was really lost, shared among the parts that were hit. What a vest stopped, what another script refused and what a cheating game made up leave none.

## Persistence

Kept with the character, in its metadata `wounds` (`{chest = {points, bleeding, clot, mend}}`, or `false`); `leonidamp_hud` reads `bleeding` there for its mark. Switching `enabled` off clears it. It is written at every change, and once a minute while something heals by itself. No table of its own. `bodycare` beside it is the mark of the last item taken: with it an item is never lost when the core answers late. Treating oneself, the item and the wounds are written in one step, so a server that is killed keeps both or neither. Helping somebody else touches two characters: a server killed in the few milliseconds between them costs the helper the item, and nobody is ever treated for free. Health itself is not kept here. Being down stops the clock.

## Troubleshooting

- A menu in place of the page: that game cannot show pages. Everything in it works the same.
- No wounds: `enabled`, and whether the hit really took health.
- "Bleeding takes no health" in the console: update `leonidamp_core`.
- A first aid kit works at once: without wounds it always does.
- Wounds end by themselves: a medic's `/treat`, `/heal`, `/revive`, a hospital and a kit all give full health, and full health ends every wound.

## Testing

`node packaging/tests/leonidamp_simulation/resources/bodycare.test.mjs`, `bodycare_restart.test.mjs` and `bodycare_load.test.mjs` beside it, and `ui/bodycare.test.mjs` for the page. Simulated players: that the game names the right bone, and that a held control is felt, was not checked in the game.

## Performance

A hit writes one note; the platform's 25 ms are never waited for. One timer for everybody, every `bleeding.every` seconds. The page asks for nothing while it is shut.

## Provenance

The six parts, finding one from a bone, hits as the source of wounds and bleeding by chance are adapted from Phantom Inventory by BlckPhantom (Zach Insco), commit 7d209381, MIT: see `LICENSE-phantom.txt`. The figure in `ui/body` is the one of `leonidamp_core`'s inventory, made with MakeHuman's body (CC0 1.0; see `packaging/item-art/figure`): `python packaging/ui-kit/bodycare_figure.py` makes the masks and `places.js` from its layers, and the page's own colours shine through. Run it again whenever that figure changes. The page, the rules of treatment and the tests are LeonidaMP's own.
