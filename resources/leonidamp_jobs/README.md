# leonidamp_jobs

Police and ambulance commands use the job `type` in `leonidamp_core/config/jobs.luau`.
Except for `/duty` and `/call911`, callers must be on duty and meet the configured grade.
`<player>` is a player number, citizen ID or the start of a name.

## Commands

| Command | Who | What it does |
|---|---|---|
| `/duty` | Jobs with shifts, unless excluded by `duty.never` | Go on or off duty |
| `/cuff <player>`, `/uncuff <player>` | `law` | Sets or clears the `cuffed` mark. `/cuff` needs handcuffs, which are not used up |
| `/search <player>` | `law` | Opens the pockets of someone next to you |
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
| `armoury` | `job` and a `stock` list from `Config.armouries` | Free equipment by grade, up to the carry limit. The server logs each issue |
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

## What handcuffs do, and don't

The `cuffed` mark survives reconnects. It blocks inventory use, place interactions, cash handovers
and police and ambulance actions. A cuffed player can still walk, drive and fight. The client asks
the game to block vehicle exit, but the game can still let them leave. The officer who used `/putin`
gets a warning if they leave while cuffed. Other scripts can check the mark too.

```lua
if player:getMeta("cuffed") then return player:notify("Your hands are tied.", "error") end
```

## Settings

Edit `config.luau` and run `restart leonidamp_jobs`. This returns active service vehicles.
`locale = nil` follows the language of the core. See the
[configuration guide](../../../third_party/rp/docs/addons/xel_jobs.md#configuration) for all settings.

To add a licence, add a line to `Config.licences` and its name to `licences` in `Config.text`. Shops
(`leonidamp_shops`) ask for it with `licence = "<name>"` on an item.
