# leonidamp_incidents

## Purpose

The Incident board: the only call system for police and medics. Another resource raises an incident; those whose job it is for, and who are on duty, get a mark on the map, a zone that flashes for a while, and one question at a time: Y to respond, N to pass. Who responds gets a route, and the colleagues are told. Civilians and people off duty get nothing. The server decides this again each time it sends something, and when someone's job or duty changes.

## Installation

Install `leonidamp_core`, `leonidamp_lib` and `leonidamp_bridge`, then add `leonidamp_incidents` to the resources in `server.toml`, before the resources that raise incidents. No database, no asset.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. Used by `leonidamp_jobs`, `leonidamp_phone`, `leonidamp_quickmenu`, `leonidamp_heists` and `leonidamp_greenhouse`, all through `pcall`: they work without it.

Whoever calls for help or is down in a home of `leonidamp_residence` they live in or have a key of: its name is the `place`, unless
the alert has one. Never for other kinds, such as contraband: that would tell who lives there.

## Configuration

Edit `config.luau`, then run `restart leonidamp_incidents`. Every line is explained there too.

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"` |
| `jobs` | Job types, or job names, that may ever get an incident |
| `kinds` | For each kind: who gets it, icon, colour and, if not the general one, radius |
| `radius` | Metres of the zone on the map |
| `expires` | Seconds an incident lasts |
| `pulse`, `pulseEvery` | Seconds the zone flashes, and seconds between on and off |
| `answerTime` | Seconds to answer the question |
| `waiting` | Questions that wait for one person. Past it the oldest is dropped and stays on their map |
| `keys.yes`, `keys.no` | The keys to respond and to pass |
| `notice` | How long a notice stays, in milliseconds |
| `limits.active`, `limits.each` | Incidents at once, and of one kind at once |
| `limits.burst`, `limits.seconds` | How many of one kind may come in how many seconds |
| `Config.text` | Everything players read, by language |

## Commands

None. `leonidamp_quickmenu` opens the board through `open`.

## Key bindings

Y responds, N passes, only while a question is on the screen. A key pressed in the chat, a menu, the pockets, the phone or the map is not an answer.

## Exports

### alert

```lua
local ok, id, why = pcall(call, "leonidamp_incidents", "alert", {
	title = "Break-in",      -- required, one line; cut at 60 characters
	x = 1, y = 2, z = 3,     -- required: where it is
	kind = "default",        -- "default", "heist", "medical", "call", "down", or another of Config.kinds
	text = "full text",      -- the whole message, cut at 150 characters
	from = { name = "Jo Reed", id = 3 }, -- the caller
	place = "Corner store",  -- the name of the place
	jobs = { "law", "medical" }, -- job types; else those of the kind
	except = 3,              -- player number of someone who never gets it: the person it is about
	radius = 60,             -- metres, 0 to 500. 0: a mark without a zone. Else that of the kind
	expires = 300,           -- seconds, 5 to 3600
})
```

Only `title`, `x`, `y`, `z` are needed. Two kinds are for players: `call`, someone who asks for help (police and medics), and `down`, someone who can't get up (medics). Both are a mark without a zone.

It returns the number of the incident, and only when at least one person who can go was reached: on duty, one of the jobs, not `except`, not down, cuffed or in jail. Otherwise `nil` and a reason, and nothing is kept:

| Reason | Meaning |
| --- | --- |
| `nobody` | nobody who can go is on duty: tell the caller so |
| `invalid_alert` | title, kind, text, from, except, radius or expires is not usable |
| `invalid_place` | x, y or z is not usable |
| `unknown_job` | a job that is not in `Config.jobs`, or an empty list |
| `not_ready` | the core has not started yet |
| `too_many`, `rate_limited` | a limit of `Config.limits` |

When the title already begins the text ("Jo Reed: my car bu"), the question shows it once, complete. `ok == false` means that the resource does not run.

### clear, active, open

- `clear(id)`: ends an incident. `true`, or `false` when there is none.
- `active()`: every incident, oldest first: `{id, title, text?, from?, place?, kind, x, y, z, radius, jobs = {name}, going = {player number}, left = seconds}`. For servers' scripts: filter by `jobs` before a player sees it.
- `open(source)`: opens the board as a menu for this player: their calls, who is going, respond, route only, stop responding. It checks job and duty itself and tells the player. `true`, or `false` and `no_player`, `off_duty`, `unable` or `busy`.

## Events

Between its own two sides only: `leonidamp_incidents:map`, `ask`, `route` (also to take one off) and `closed` to the game, `leonidamp_incidents:answer` from it, with the number of the question and yes or no. Any other answer is ignored.

Someone who responds and is then cuffed, jailed, goes down, off duty or away no longer does: the route goes, and the call is open to others again. A call someone passed is not asked of them again.

## Persistence

None. Incidents live in memory: they end with the resource or the server.

## Troubleshooting

- Nobody is asked: they must be on duty, in a job type of the incident, and not down, cuffed or in jail.
- No mark on the map: a resource has 100 marks and the map 500. When it is full, the newest incidents come first, and it tries again every five seconds.
- No route: that build of the game has none; the notice says so, and the mark stays.
- `rate_limited`: more than `limits.burst` of one kind came in `limits.seconds`. Give a resource with many incidents a kind of its own in `Config.kinds`.

## Testing

`node packaging/tests/leonidamp_simulation/resources/incidents.test.mjs`. Simulated clients and a test server, not the game: how the map, the route and the panel look needs a look in the game.

## Performance

Nothing runs on a player's game until its first question; then one key check per frame, which returns at once without a question. A timer runs only while a zone flashes or a question is open. The server has no loop: one timer per incident and per question.

## Provenance

The question answered with a key and the flashing zone are adapted from the upstream RP framework v1.1.0 at commit 84750049091bd86f99dfefd19fcbc5c56f82f8b6, LGPL-3.0-or-later; see NOTICE.md. Rules, queue, board and tests are LeonidaMP's own.
