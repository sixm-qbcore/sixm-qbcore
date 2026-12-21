# leonidamp_loading

A loading screen while players join. As it comes: the LeonidaMP logo, until the game is ready. With your own clip and song: both in a loop, the waves of the song around the logo, with pause, mute and volume, until the player presses Enter.

Needs `leonidamp_core`, and LeonidaMP build 195 with its browser pages.

For a single clip and a song, put them in `media/`, list them in `resource.toml` and set the paths in `config.luau`.

## Larger clips

From `third_party/rp`, use a local WebM with frequent keyframes. Keep the original outside the server resources. The generator copies the video stream without re-encoding. The loading screen plays music separately.

```sh
node tools/loading-clip.mjs clip.webm path/to/server/resources
```

The directory must contain `leonidamp_loading`. Set `FFMPEG` and `FFPROBE` if those programs are outside your PATH. The generator prints the console commands to load the parts. Set `Config.video = ""` and choose `Config.show = "both"` or `"clip"`. Each numbered resource includes its web player.

Run the same command to replace an earlier clip. The tool checks each part before replacing it, including parts the shorter clip no longer needs. Back up and move any hand-edited parts first. If a single keyframe interval is too large, use a lower bitrate or more frequent keyframes. The player accepts up to 64 parts.
