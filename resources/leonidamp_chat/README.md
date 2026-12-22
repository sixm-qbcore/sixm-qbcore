# leonidamp_chat

The chat, made for roleplay: what people say is heard by those around them, under their character's name.
`T` to speak, `/` for a command, and type: there is nothing to click.

It takes the place of LeonidaMP's own `chat`: switch that one off (`autostart = false` in its `resource.toml`; LeonidaMP's
installer does it), or both will open.

Commands: `/me`, `/do`, `/ooc`, `/w`, `/r`, `/players`, `/say`, `/help`, `/clear`. People are offered only the commands
they may use.

Story mode waits while a character is down, restrained, in a vehicle or within the fight cooldown.
The server checks a pending request again every three seconds. Leaving story mode cancels the request.
If the check is temporarily unavailable, the request waits until recovery or cancellation.
Only an explicit missing export uses the older restraint and death checks.

Settings are in `config.luau`, with a comment on each: how far speech carries, what a plain line is, how long lines
stay. Other resources write in it with LeonidaMP's own event, `chat:add`.

## Changes since 0.4.2

Nothing to do for you: `config.luau` has no new setting.

- A new look: lines without a panel over the world, and the part of a command that comes next stands out while you type it.
- Someone in handcuffs, tied up or down can't leave the others by going to story mode. They go once it is over.

Everything is in the [documentation](../../../third_party/rp/docs/addons/xel_chat.md).
