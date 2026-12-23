# leonidamp_jail

Sentences for LeonidaMP servers. The police send someone in handcuffs to jail with `/jail [player] <minutes> <reason>`; only the time
they play counts. `/unjail` lets them out, `/jailtime` says what is left. Needs `leonidamp_core`, and `leonidamp_jobs` for the handcuffs.

```text
/place add jail main
/place add jail_exit main
```

While `leonidamp_spotlight` runs, officers also find **Send to jail** on somebody in handcuffs they look at: it asks for the minutes
and the reason. `wounds` in `config.luau`: the wounds of `leonidamp_bodycare` are taken care of on the way in (also without that line).
Homes and Focus don't answer someone in jail.

Settings and every text are in `config.luau`. `restart leonidamp_jail` after a change.
[Documentation](../../../third_party/rp/docs/addons/xel_jail.md)
