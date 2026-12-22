# leonidamp_workbench

## Purpose

Tools for the server's developers, in the core's own menu: resources and missing dependencies, a live error log, restarts from a fixed list, measurements, server facts and trials that resources offer. It runs no code and no command that somebody typed. It has no powers over players: those, bans, reports and logs belong to `leonidamp_staff`, `leonidamp_report` and `leonidamp_bug`.

The idea of a developer menu comes from the XEL framework v1.1.0 (LGPL-3.0-or-later). The code is LeonidaMP's own.

## Installation

It is off twice. Set `enabled = true` in `config.luau`, then type `start leonidamp_workbench` in the server's console. Take it off a public server when you are done.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`. `leonidamp_staff` does the restarts, `leonidamp_testlab` has sample trials: both are optional.

## Configuration

Edit `config.luau`, then run `restart leonidamp_workbench`. The file stays on the server.

| Setting | Meaning |
|---|---|
| `enabled` | `false` by default: the resource does nothing, even when it is started |
| `locale` | `nil` follows the core's language. Or a language of `Config.text`, such as `"en"` or `"fr"` |
| `permission` | Who may use it. `admin.workbench` is held by admins and owners, not by moderators |
| `command` | The command that opens it |
| `restart` | The resources that may be restarted from here |
| `restartPause` | Seconds between two restarts, whoever asks |
| `watch` | Names of other resources to show in the list |
| `errors.server`, `errors.game` | How many different errors are kept from the server and from players' games |
| `errors.perMinute` | How many errors are taken from one player's game in a minute |
| `errors.every` | Seconds before somebody who watches is alerted again to the same error, or to another one of any game |
| `perf.seconds` | How long the stopwatch measures |
| `perf.every` | Milliseconds between two ticks of the timer it measures |
| `perf.calls` | How many calls it times |
| `testSeconds` | A trial without an answer after this many seconds has failed |
| `Config.text` | Everything the menu says, by language |

## Commands

`/workbench`. The permission is checked when it is typed and again before each step.

## Key bindings

None.

## What each part can really do

| Part | Source | Limit on build 196 |
|---|---|---|
| Resource board | asks each known resource whether it runs | Known are those in `catalog.luau`, those with a command, those started since, and `watch`. A stopped resource and one that isn't installed look the same |
| Version and dependencies | `catalog.luau`, made from the manifests | Scripts can't read a native manifest |
| Error log | `leonidamp:bug:error`, which the SDK sends | Errors of resources without the SDK are only in the console. Texts from a game are claims |
| Restart | the export `run` of `leonidamp_staff`, for names in `restart` | Needs that panel, and its permission `server.resources` as well. Success is the platform's own start notice |
| Stopwatch | lateness of a timer, a direct call, a core request | Memory and script time go only to the console: "Send the full status to the console" |

There is no second resource for the list, on purpose. Only a resource of the FiveM kind can read the platform's full list, and such a resource can't be off by default. The workbench finds resources itself from the four sources above and asks each whether it runs. What it can miss is a resource that has no command, isn't in the catalogue and started before it: put that name in `watch`. The platform's full list goes to the console from "Server facts".

Core, library, bridge, staff panel, character, chat, id, workbench and test lab can never be restarted from here. Each restart leaves an `audit` line in the server's console, besides the panel's own log.

Passwords, keys, tokens, addresses, account ids and citizen ids are taken out of an error before it is kept. The log never says whose game sent one. All games together cause at most one alert in `errors.every` seconds; the log keeps the others.

## Exports

`call("leonidamp_workbench", "addTrials", resource, { { id = "x", label = "X", about = "..." } })` returns `true` and how many were taken, or `false` and a reason. The resource must run and provide `runTrial(id, source, run)`, which returns `true` at once. See `leonidamp_testlab`.

## Events

Local to the server: `leonidamp:workbench:ready` (add your trials again) and `leonidamp:workbench:result` with `resource, run, passed, text`.

## Persistence

None. The log is empty after a restart.

## Troubleshooting

- `/workbench` is unknown: it isn't started, or `enabled` is `false`.
- "did not come back": the new files have a mistake and the old version goes on. The console says where.
- "The staff panel does the restarts": start `leonidamp_staff`.
- No version: run `node packaging/tests/leonidamp_simulation/resources/workbench_catalog.mjs --write`.

## Testing

`node packaging/tests/leonidamp_simulation/resources/workbench.test.mjs`

## Performance

Off, it does nothing. On, it keeps at most 90 errors and looks once a second for trials that are late. Measuring happens only when asked for.
