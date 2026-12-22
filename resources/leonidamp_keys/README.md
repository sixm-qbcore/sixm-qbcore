# leonidamp_keys

Personal keys control the ignition. The owner can lend or revoke a key with `/keys`. A successful
`lockpick` attempt also grants access for that outing. Anyone can still get in.

Service vehicles from `leonidamp_jobs` have a shared key for the borrower and on-duty colleagues
with the same job name. The minimum grade controls checkout. Returning the vehicle clears the key.
By default, on-duty `law` and `mechanic` job types can start both personal and service vehicles.
Change that general access in `Config.jobs`.

Personal loans end on storage, recovery, transfer, revocation or restart. When `leonidamp_keys`
restarts, `leonidamp_jobs` registers its active fleet keys again. The server decides who has a key.
The driver's game enforces the engine hold and a modified client can ignore it.

Other resources ask `call("leonidamp_keys", "hasKey", source, object)`. It answers true or false with
the vehicle's id and owner, or nil and `"unknown"` for a vehicle without a key. It changes nothing.

Edit `config.luau` and run `restart leonidamp_keys`. The client needs `car.engine`.

[Documentation](../../../third_party/rp/docs/addons/xel_keys.md)
