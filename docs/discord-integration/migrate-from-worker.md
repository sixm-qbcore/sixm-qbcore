# Moving from the old worker

This page is for you if you run `tools/discord_staff` (`sync.py` or `bind.py`) and have `Config.discordStaff = true`. Everybody else can skip it.

## What changes

| | Old worker | New |
|---|---|---|
| Extra program | Python, always running | none |
| Settings | `discord-staff.json` | `[discord]` in `server.toml` |
| Token | `LM_DISCORD_BOT_TOKEN`, for the worker | `LEONIDAMP_DISCORD_TOKEN`, for the game server |
| Linking players | a registered worker, or `bind.py` by hand | by itself, when players sign in to the launcher |
| Database | SQLite only | no database needed for ranks |
| Whitelist, permissions, scripts | no | yes |

Links made by hand with `bind.py` are not taken over. Those players sign in to the launcher with Discord once.

## Step by step

Choose a quiet hour.

1. **Stop** the game server, and then the worker. Also stop whatever restarts the worker (a service or a scheduled task).
2. **Back up the whole `server-data` folder.** Copy `discord-staff.json` too if it is somewhere else. Keep this copy private, and keep it until you are sure.
3. Update the server and its resources to the release that has `leonidamp_discord`. The host guide has the steps under "Restarts and updates".
4. Check your bot: **Server Members Intent** must be on ([Gateway intents](gateway-intents.md)). You can keep the same bot. If its token was in a file others could read, reset it now.
5. Give the token to the game server as `LEONIDAMP_DISCORD_TOKEN`: [The bot token](bot-token.md).
6. Write the same roles into `server.toml`. In the old file the role comes first and the rank second. Now it is the other way round:

   ```json
   {"guild": "YOUR_SERVER_ID", "roles": {"YOUR_ROLE_ID": "helper"}, "automatic": true, "links": {}}
   ```

   becomes

   ```toml
   [discord]
   enabled = false

   [[discord.guilds]]
   id = "YOUR_SERVER_ID"
   name = "Main Community"

   [discord.staff]
   helper = ["YOUR_ROLE_ID"]
   ```

7. Change `enabled` to `true` and start the game server. **Leave the worker off.**
8. Join with a staff account and check the rank with `/staff`. Then take the role away in Discord and check that the rank ends.
9. After a few good days, set `Config.discordStaff = false`, delete `discord-staff.json`, and remove `LM_DISCORD_BOT_TOKEN` from the system.

You don't have to touch the database. The table `lm_discord_leases` stays and is not used any more. Its entries run out by themselves.

If both are on by accident, the new way wins: the game server doesn't take ranks from the worker while `[discord] enabled` is on, and says so once in the console.

Ranks you gave by hand and `admins.txt` stay as they are through all of this.

## Going back

1. Stop the game server.
2. Set `enabled = false` under `[discord]`.
3. Make sure `Config.discordStaff = true` is still there, and `discord-staff.json` too. Take them from the backup if not.
4. Start the game server, and then the worker as before.

If you also go back to a server older than build 10004, take everything except `app` out of `[discord]`, with the parts below it. The older server doesn't know these settings and doesn't start with them.

You need the backup of `server-data` only if you also want the older release back. Then restore programs, resources and data **together** from the same day. What players did since then is lost.
