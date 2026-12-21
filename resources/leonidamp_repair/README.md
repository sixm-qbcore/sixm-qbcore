# leonidamp_repair

- The item `repairkit` repairs the vehicle one drives. It is used up only if it worked.
- The place `repair_shop`: a driver asks, a mechanic on duty names a price, the driver pays, the company gets its share. With no
  mechanic on duty, the workshop does it by itself, for more.

```text
/place add repair_shop east East workshop
```

The setting `company` of a place names the job whose mechanics work there.

Settings and texts are in `config.luau`. `restart leonidamp_repair` after a change. Needs LeonidaMP build 193 or later.

[Documentation](../../../third_party/rp/docs/addons/xel_repair.md)
