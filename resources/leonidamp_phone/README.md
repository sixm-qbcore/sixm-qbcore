# leonidamp_phone

## Purpose

The phone: messages, contacts, voice calls, public tweets, group chats, balances, and shortcuts to other resources such as banking, garages, taxi, jobs and bills. Six items are phones. They all do the same.

## Installation

It is part of the LeonidaMP package. By hand: copy the folder to the server's resources, then `refresh` and `start leonidamp_phone`. The tables in the database are made at the first start.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`.

Optional: the platform's `voice` for calls, and `leonidamp_banking`, `leonidamp_garage`, `leonidamp_taxi`, `leonidamp_jobs`, `leonidamp_jobcenter`, `leonidamp_bills`, `leonidamp_ads`, `leonidamp_id` and `leonidamp_incidents`, each for its own app.

## Configuration

None. There is no `config.luau`. `leonidamp_shops` sets the prices of the phones.

## Items

| Item | Name | Weight |
|---|---|---|
| `phone` | The core's own phone | set in the core |
| `leonida_phone_tide` | Tide S | 165 g |
| `leonida_phone_palmetto` | Palmetto 2 | 185 g |
| `leonida_phone_mangrove` | Mangrove Tough | 260 g |
| `leonida_phone_neon` | Neon Strip | 190 g |
| `leonida_phone_marlin` | Marlin Max | 225 g |

The number, contacts and messages belong to the character, not to the item. Build 196 can't change the phone in the hand, so they all look alike there.

## Commands

| Command | What it does |
|---|---|
| `/phone [app]` | Opens the phone, or one app: `tweets`, `groups`, `camera`, `gallery`, `bank`, `garage`, `jobs`, `dispatch`, `ads`, `contacts` or `messages` |
| `/answer` | Takes a call |
| `/hangup` | Ends, cancels or declines a call |

Everyone may use them. You need a phone in your pockets, and you can't be down or in handcuffs.

## Key bindings

None of its own. The core's F1 menu has the phone and several of its apps.

## Exports

Server side: `call("leonidamp_phone", "hasPhone", source)` returns `true` when that player carries any phone.

## Events

| Event | Way | Meaning |
|---|---|---|
| `leonidamp:phone:bank` | server, local | Asks banking for a transfer or the history |
| `leonidamp:phone:post`, `leonidamp:phone:bills`, `leonidamp:phone:dispatch` | server, local | Asks ads, bills or jobs to go on |
| `leonidamp:phone:status` | server to game | The state of a call, for the core's page |
| `leonidamp:phone:launch` | server to game | Opens a command or a place of another resource |

## Persistence

In the server's database, in tables that start with `phone_`: numbers, contacts, messages, tweets, groups and their chats. Messages, tweets and group chats go after 30 days. Numbers, contacts and groups stay.

Limits for each character: 100 contacts and 10 groups of their own. A group takes 24 invited members.

## Troubleshooting

- "You need a phone and must be free to use it.": no phone item, or the character is down or in handcuffs.
- "Phone storage unavailable.": the database didn't answer. The console says why after `phone database:`.
- "Voice unavailable or in a different zone.": the platform's `voice` resource doesn't run, or the two players are in different zones.
- "This service is not running." or an app that is unavailable: start that app's resource.
- Camera and Gallery only show a page called "Local photos": the server stores no pictures.

## Testing

`node packaging/tests/leonidamp_simulation/run.mjs --only golden` compares its menus and queries with a recorded run. This is a simulation. Calls have to be tried in the game by two players.

## Performance considerations

The server works when a phone is used. Once a second it looks at the calls that are going on, and once an hour it deletes old messages. Lists are short: at most 30 lines of a chat at a time.

## Changes since 0.4.2

- Five more phones. Each opens the same phone: number, contacts and messages belong to the character, and nothing saved has changed.
- `hasPhone(source)` tells other resources whether a player carries any of them.
- The Dispatch app shows people on duty the open calls of `leonidamp_incidents`.
