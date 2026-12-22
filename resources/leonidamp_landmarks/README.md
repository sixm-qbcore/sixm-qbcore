# leonidamp_landmarks

The game's own shops, petrol stations and the like on the map of a LeonidaMP server, without its missions and houses. Needs `leonidamp_core`.

Every player chooses which kinds they see, with `/blips`.

Enable `empty_world` with `hide_map_icons` on the server to prevent duplicate icons. Older clients also need `legacyHidden` in `config.luau` after the original icons are hidden.
[Documentation](../../../third_party/rp/docs/addons/xel_landmarks.md)

## Changes since 0.4.2

- No icon stays at the edge of the small map any more (`always = 0`). A `config.luau` from before keeps `always = 1`, and `"all"` for petrol stations and workshops: change them there if you want the same.
