# leonidamp_jobs

Police and ambulance commands use the job `type` in `leonidamp_core/config/jobs.luau`.
Except for `/duty` and `/call911`, callers must be on duty and meet the configured grade.
`<player>` is a player number, citizen ID or the start of a name.

## Commands

| Command | Who | What it does |
|---|---|---|
| `/duty` | Jobs with shifts, unless excluded by `duty.never` | Go on or off duty |
| `/cuff <player>`, `/uncuff <player>` | `law` | Sets or clears the `cuffed` mark. `/cuff` needs handcuffs, which are not used up. Staff with the permission `command.uncuff` free anyone, from anywhere, and the server logs it |
| `/lead [player]` | `law` | Walks with the nearest person in handcuffs, or the one named; again to let go. It ends when they are freed or go down, with a vehicle, off duty, and `lead.lost` metres apart |
| `/search <player>` | `law` | Opens the pockets of someone next to you. Someone who is neither in handcuffs, tied up nor down is asked first (`search.consent`) |
| `/fine <player> <amount> [reason]` | `law` | They are asked. If they accept, the money goes to the officer's job account, whole or not at all |
| `/licence give\|remove <player> <type>` | `law`, from the licence's grade | `weapon`, `driver`, `bike` or `truck`. Any distance |
| `/rescue [player]` | `medical` | Brings back someone who is down (the closest one if you name nobody). Needs a defibrillator, or uses up a first aid kit |
| `/treat <player>` | `medical` | Full health for someone who isn't down. Uses up a bandage or a first aid kit. `me` works |
| `/putin <player>` | `law` or `medical` from `seat.grade` | Seat someone in a nearby stationary vehicle |
| `/takeout <player>` | Same as `/putin` | Help someone out of any seat |
| `/call911 <text>` | Everyone, also when down | Reaches the police and ambulance on duty, with the distance and direction |

When someone goes down, the ambulance on duty is told by itself. Using a defibrillator from the
inventory does the same as `/rescue`.

Police can move a handcuffed or downed person. Medical staff can also move someone who consents.
Keep both players and the vehicle within `seat.reach` (6 metres). Sit in a newly spawned vehicle
first so the server can locate it. `Config.seatOrder` tries the back seats first. The target's
client needs `seat.put` and `seat.leave`.

## Places

In `/place` choose the job's checklist or use `/place add armoury police` followed by
`/place set <number> job police`. Static points go in `leonidamp_core/config/places.luau`.

| Type | Settings | What it does |
|---|---|---|
| `duty` | `job` | On or off duty |
| `armoury` | `job` and a `stock` list from `Config.armouries` | Free equipment by grade, up to the carry limit, and up to `limit` for each character: 3 times that in 12 hours for the police. The server logs each issue |
| `fleet` | `job` | Take or return a service vehicle while on duty |

Set `duty.command = false` to require a duty point. Set `duty = false` in a core job definition
to keep members on duty permanently. That job needs no duty point.

## Service vehicles

`Config.fleet.jobs` lists models by job name and minimum grade. The default lists cover police
and ambulance. Place a `vehiclespawn` with the fleet counter's short name for a dedicated bay.
Otherwise the vehicle appears in front of the borrower.

Service vehicles have no personal garage or ownership record. With `leonidamp_keys` the borrower
and on-duty colleagues share access. Choose **Put it back** to return a vehicle. It also goes
back when the borrower changes job, goes off duty, disconnects or leaves it empty for `fleet.alone`
seconds (600 by default). `fleet.most` defaults to one vehicle per character.

## Leading someone

Build 196 has no way to make a person walk along, nor to hang one player on another. The game of the person led
moves them in small steps to the officer's side, so they slide rather than walk. After `/takeout` the same move
puts them beside the officer. A step goes at most 5 metres and 2.5 metres
up or down, and the server ends it when the officer moves faster than anybody can. In steps that small somebody
can still be drawn through a wall or a closed door: build 196 gives a script no way to see what is in between.
A server and game with `attach_player` use that by themselves; it is tested in the simulation, not yet in the game.
The officer makes no gesture when cuffing: no clip for it is known.

## With other resources

All of them are optional, and may start or stop at any time.

- `leonidamp_incidents`: `/call911`, someone going down and the phone's Dispatch app become its incidents. Without it, or when it refuses one, people on duty read a line as before. Never both.
- `leonidamp_backpacks`: after a search, the officer is asked whether to open the bag the person wears.
- `leonidamp_arsenal`: an armoury line with `rounds` also hands out what goes in that weapon.
- `leonidamp_phone`: any phone takes and sends calls.
- `leonidamp_bodycare`: whoever treats or revives somebody reads which parts are hurt. Both end all wounds.

## What handcuffs do, and don't

The `cuffed` mark survives reconnects. It blocks inventory use, place interactions, cash handovers
and police and ambulance actions. The server does not pass on their hits on people. A cuffed player can
still walk. The client asks the game to block vehicle exit and, with `cuffs.controls`, fists, cover,
sprint and the game's own actions on people and things, but the game can still let them through. The
officer who used `/putin` gets a warning if they leave while cuffed. Other scripts can check the mark too.

`cuffs.walk = false` also asks the game to keep them from walking. `cuffs.pose` then holds a gesture.
Neither has been seen in the game with this resource, so both are off.

Handcuffs come off by themselves after `cuffs.alone.minutes` (10) without police on duty within
`cuffs.alone.metres` (60). A rope stays: it can be cut. `cuffs.alone = false` keeps them on for ever.

```lua
if player:getMeta("cuffed") then return player:notify("Your hands are tied.", "error") end
```

## Settings

Edit `config.luau` and run `restart leonidamp_jobs`. This returns active service vehicles.
`locale = nil` follows the language of the core. See the
[configuration guide](../../../third_party/rp/docs/addons/xel_jobs.md#configuration) for all settings.

To add a licence, add a line to `Config.licences` and its name to `licences` in `Config.text`. Shops
(`leonidamp_shops`) ask for it with `licence = "<name>"` on an item.

## Changes since 0.4.2

Your `config.luau` stays as it is. What it lacks has the value of the file that comes with this version.

- `/search` asks someone who is neither in handcuffs, tied up nor down for their consent. `search.consent = false` brings back the old way.
- Armouries of a job of type `law` hand out at most 3 times the `max` of each thing in 12 hours to each character. `limit = false` on an armoury: no such limit. They refuse someone who is down.
- An armoury also hands out rounds for its weapons while `leonidamp_arsenal` runs. `rounds = false` on a line: none.
- Handcuffs come off after 10 minutes without police on duty nearby (`cuffs.alone`), staff with `command.uncuff` take them off from anywhere, more controls are kept from someone cuffed, and their hits on people don't count.
- `/lead` is new. After `/takeout` the person stands beside the officer. `/putin` finds vehicles nobody has sat in and only tries seats there are.
- Calls go to `leonidamp_incidents` while it runs. Any phone of `leonidamp_phone` takes them.
- One table is new in the database of this resource: `jobs_armoury`.
