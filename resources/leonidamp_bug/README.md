# leonidamp_bug

Players can open a form with `/bug` or submit a report directly with `/bug <description>`.
Staff can review reports and automatically collected script errors with `/bugs`. Requires `leonidamp_core`.

By default, each player gets a private chat hint when their first character loads after joining.
The hint opens no form and sends no report. In `config.luau`, set `announce = false` to hide it
or edit `hello` under each language to customize it. Run `restart leonidamp_bug` after a change.

Tell players what the server keeps. Reports include the character name, the first eight characters
of the player identifier, in-game location, nearby player count, job, balances, vehicle,
recent command names and related script errors.
Hiding the hint does not disable reports or automatic error collection.

[Documentation](../../../third_party/rp/docs/addons/xel_bug.md)
