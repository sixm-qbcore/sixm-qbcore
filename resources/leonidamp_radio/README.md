# leonidamp_radio

The radio for LeonidaMP servers, in writing. Needs `leonidamp_core`, and a chat (`leonidamp_chat`).

With a `radio` item: `/radio 98.5` turns it on, `/rt On my way` speaks, `/radio off` ends it. Everyone with a radio on the same
frequency reads the line; those next to the speaker hear it as speech.

Settings, and the frequencies kept for some jobs, are in `config.luau`.
[Documentation](../../../third_party/rp/docs/addons/xel_radio.md)
