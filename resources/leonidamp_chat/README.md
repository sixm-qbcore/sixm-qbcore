# leonidamp_chat

The chat, made for roleplay: what people say is heard by those around them, under their character's name.
`T` to speak, `/` for a command, and type: there is nothing to click.

It takes the place of LeonidaMP's own `chat`: switch that one off (`autostart = false` in its `resource.toml`; LeonidaMP's
installer does it), or both will open.

Commands: `/me`, `/do`, `/ooc`, `/w`, `/r`, `/players`, `/say`, `/help`, `/clear`. People are offered only the commands
they may use.

Settings are in `config.luau`, with a comment on each: how far speech carries, what a plain line is, how long lines
stay. Other resources write in it with LeonidaMP's own event, `chat:add`.

Everything is in the [documentation](../../../third_party/rp/docs/addons/xel_chat.md).
