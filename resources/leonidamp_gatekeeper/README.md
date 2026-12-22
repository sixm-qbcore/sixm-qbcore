# leonidamp_gatekeeper

## Purpose

Tells staff, in the server's log, when something runs that works against LeonidaMP. By itself it stops nothing. The idea of looking for the platform's own resources comes from XEL v1.1.0 (LGPL-3.0-or-later); the code is LeonidaMP's own.

It finds:

- resources of the platform that LeonidaMP's package has switched off, but a server put together by hand may start: `save`, `car`, `peds`, `race`, `playerblips`, `anime`, the optional `online` and `belongings`, and `chat`, `bug`, `radio` while LeonidaMP's own resource of that name runs;
- resources of the other roleplay framework, `sixm_*` and `qb-*`, with characters, money and items of their own;
- commands that two resources have.

## Installation

Copy the folder to the server's resources, then `refresh` and `start leonidamp_gatekeeper`.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`.

## Configuration

`config.luau`:

| Setting | Meaning |
|---|---|
| `stop` | Names of resources to stop as well, `{ "save" }`. Empty by default. Only what it would warn about can be stopped, and never a resource of LeonidaMP |
| `ignore` | Names of resources or commands to say nothing about, `{ "race" }` |
| `Config.settled` | Commands two resources share on purpose, with both names. `/goto` and `/bring`: `leonidamp_staff` gets them, not the platform's `moderation` |
| `every` | Seconds between two looks, at least 10 |
| `Config.stock` | The platform's resources it knows, and what goes wrong with each |

A resource that was stopped starts again with the server. To keep it off, put `autostart = false` in its `resource.toml`.

## Commands

None.

## Key bindings

None.

## Exports

Server side: `call("leonidamp_gatekeeper", "clashes")` returns what is wrong now, `{ { kind = "resource" or "command", name, why, partner? } }`. It reads only.

## Events

None of its own. It listens to `other_resource_started` and `other_resource_stopping` of the platform.

## Persistence

None.

## Troubleshooting

- A warning about a resource you want: put its name in `ignore`.
- A warning about a command: the log names the resources. The first by name gets it. Rename the command in one of them, or stop one.
- Nothing about the original XEL resources: it does not look for them by name. LeonidaMP's installer refuses their folders. Put in by hand, they show when they have a command that one of ours has too, which is so for most of them. One without such a command is not seen.
- Nothing about another foreign resource: a script can't list what runs on build 196. It asks for the names it knows, reads the owners of commands, and hears of what starts after it. A foreign resource with an unknown name and no command, started before it, stays unseen until it is restarted.
- Two resources that register the same type of place are not seen here: the platform has no list of them, and `leonidamp_core` keeps the last one and tells nobody. `python packaging/tests/ecosystem_check.py` finds that in the files.

## Testing

`node packaging/tests/leonidamp_simulation/resources/gatekeeper.test.mjs`

## Performance

At most 39 short calls once, three seconds after its start. After that, a second after something starts or stops and once a minute: the list of commands and at most one call for each of the eight stock resources and for each clash already found. Nothing happens each tick, and nothing in players' games.
