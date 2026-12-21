# leonidamp_fuel

Each vehicle has a tank, a stolen one too. Driving empties it, by the way the server sees it go. With an empty tank the engine stays off.

- The place `fuel`: fill the tank at the wheel, buy a jerrycan on foot. Its setting `price` is what a litre costs there.
- The item `jerrycan`: 15 litres for an empty tank by the road.
- `/fuel`: what is left.

```text
/place add fuel harbour Harbour petrol
```

Settings and texts are in `config.luau`. `restart leonidamp_fuel` after a change. Needs LeonidaMP build 193 or later.

[Documentation](../../../third_party/rp/docs/addons/xel_fuel.md)
