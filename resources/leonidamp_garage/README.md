# leonidamp_garage

Garages store vehicles, including dealership purchases. The impound handles recovery.

At the wheel of your own vehicle, use the garage to put it away. On foot you can store your nearby
empty vehicle, take one out or see where your other vehicles are.

## Places

Open `/place` where you want the garage or type `/place add garage central`. Use the returned number
for settings such as `/place set <number> job police`. Static points go in `leonidamp_core/config/places.luau`.

| Type | What it does |
|---|---|
| `garage` | Store your vehicle, take your vehicles out |
| `impound` | Pay the fee of an impounded vehicle and get it back. Also fetches one that is out and lost, for `towFee` |
| `vehiclespawn` | Hidden bay and facing for the garage or impound with the same short name. More bays are `<name>-2`, `<name>-3` and so on: the first one without a person or a vehicle on it is used, and with none free it appears in front of the player. Without a bay the server tries in front of the player |

Use the following settings to control access and vehicle direction.

| Setting | Meaning |
|---|---|
| `job` | Only for people with this job |
| `grade` | Minimum grade for the specified job |
| `requires` | Only for people with this right of `[discord.permissions]` in `server.toml`. Vehicles in a garage somebody may not enter any more come out at every other one |
| `heading` | Facing at a `vehiclespawn` in degrees (0 north, 90 west) |

A vehicle is stored under the garage's **short name**. Renaming the map label keeps this link.
Owners whose garage disappeared or whose job or grade no longer grants access can collect their
vehicle at another accessible garage.

Schema 6 converts saved `dealerdelivery` points to garages. Change this type in your static
places file too. Check garage names, matching spawn points and dealership settings after migration.

## Impound bays

For an impound named `city`, stand at each clear bay and add `vehiclespawn` points called
`city`, `city-2`, `city-3` and so on. Keep them within 150 metres of the player at the counter.
With multiple bays, the owner can choose a bay after payment or leave the vehicle in storage.
Closing the menu prefers the nearest free bay. Choosing a flagged bay still tries it first,
unless another vehicle has come onto it since the menu opened.

When the server reports no space, the impound tries another bay. If the vehicle cannot come
out, it remains stored at the nearest garage without a `job`, or at its previous garage if none
qualifies.

## Settings (`config.luau`)

| Setting | Meaning |
|---|---|
| `locale` | `nil` follows the core language. Choose `"en"`, `"fr"` or a language added to `Config.text` to override it |
| `reach` | Metres someone may be from the place |
| `anyGarage` | `true` lets owners collect their stored vehicles at any garage they can access |
| `accounts` | Payment methods, by default `"cash"` and `"bank"` |
| `towFee` | Price for fetching an empty vehicle that is out. `nil` turns towing off |
| `pause` | Seconds between two vehicles for one player |
| `spotRoom` | A player or a vehicle within this distance flags an impound bay as occupied. Defaults to 3.5 metres |

Each person has one vehicle out at a time. Taking another out sends the empty one home.

No commands.

## Changes since 0.4.2

- A garage and an impound use every bay named `<name>`, `<name>-2`, `<name>-3`: the first one without a person or a vehicle on it. A garage used only the first before, whatever stood there.
- With every bay taken, and none picked, the vehicle appears in front of the player as it does without a bay.
- `spotRoom` also counts vehicles.
- A menu that was open before its owner was cuffed or went down brings nothing out.
