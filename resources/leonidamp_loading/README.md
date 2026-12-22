# leonidamp_loading

A loading screen while players join. As it comes: your server's name, the LeonidaMP logo, the three steps on the way in and tips, until the game is ready. With your own clip and song: both in a loop, the waves of the song around the logo, with pause, mute and volume, until the player presses Enter.

If the game isn't ready after `giveUp` seconds (150, and always at least 15 after `most`), the screen goes, the mouse is free again, the player reads why, and the server's console names the player.

Needs `leonidamp_core`, and LeonidaMP build 195 with its browser pages.

For a single clip and a song, put them in `media/`, list them in `resource.toml` and set the paths in `config.luau`.

## Changes since 0.4.2

- A new look. `name` is your server's name and `tips` in `Config.text` are yours to write. An older `config.luau` shows "LeonidaMP" and the standard tips until you add them.
- Three steps, each ticked off when it has happened in the player's game. No percentage.
- `background` and `circleColour` as they came before now follow the new look. Any other colours stay.
- Not ready after `most`: the screen says so and offers Enter. With only a logo it no longer goes by itself then, only once the characters are there, at `giveUp` or with Enter.
- After `giveUp` the step that never came stands on the screen for 15 seconds, without taking the mouse.
- `giveUp` is new: the screen no longer stays for good when the server never gets ready for somebody. Without it in your `config.luau` it is 30 seconds after `most`.
- With neither a clip nor a song there is no "Ready" and no Enter button: the screen goes by itself.
- A `server.luau` writes to the console which player waited in vain.

## Larger clips

From `third_party/rp`, use a local WebM with frequent keyframes. Keep the original outside the server resources. The generator copies the video stream without re-encoding. The loading screen plays music separately.

```sh
node tools/loading-clip.mjs clip.webm path/to/server/resources
```

The directory must contain `leonidamp_loading`. Set `FFMPEG` and `FFPROBE` if those programs are outside your PATH. The generator prints the console commands to load the parts. Set `Config.video = ""` and choose `Config.show = "both"` or `"clip"`. Each numbered resource includes its web player.

Run the same command to replace an earlier clip. The tool checks each part before replacing it, including parts the shorter clip no longer needs. Back up and move any hand-edited parts first. If a single keyframe interval is too large, use a lower bitrate or more frequent keyframes. The player accepts up to 64 parts.
