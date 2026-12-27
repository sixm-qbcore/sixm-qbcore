# Performance

Most servers have nothing to do here. The defaults are made for one Discord server and a connected bot. The numbers on this page are **design limits**, not measurements.

## What costs something

| Work | How often |
|---|---|
| Asking sixm.run who the players are | Every `identity_refresh` seconds, up to 64 players in one call. 512 players are 8 calls a round |
| Asking Discord for a player's roles | Once at the join, then once every `refresh_interval` seconds for each player and each Discord server. Without the gateway: about every 30 seconds |
| Hearing of changes from Discord | Only when something changes |

None of this waits on the game: other players don't notice a slow website or a slow Discord. Only the person who is joining waits, and not for long: the join waits at most 3 seconds for the website. The whole answer must be there within 8 seconds.

## Advice

1. **Turn on Server Members Intent.** This is the most important one. Without the gateway the resource asks for each player about every 30 seconds, whatever `refresh_interval` says. See [Gateway intents](gateway-intents.md).
2. **Leave `refresh_interval` at 300.** Changes come by the gateway anyway. The full check is only a safety net. A smaller number makes more calls, not faster changes.

   ```toml
   [discord]
   refresh_interval = 300   # 30 to 3600
   identity_refresh = 60    # 30 to 120, needs a restart
   ```

3. **List only the Discord servers you need.** Each one adds one question per player.
4. **Don't call `RefreshDiscordRoles` in a loop.** Use the events: [Developer API](developer-api.md#events). The other questions, such as `HasDiscordRole`, are answered from memory and don't go to Discord.
5. **Don't ask every frame.** Ask when a player does something, or remember the answer and update it on `leonidamp:discord:permissionsChanged`.
6. **One bot for one game server.** Two game servers with the same bot share Discord's limits.

## Discord's limits

Discord allows a bot 50 requests per second in all, and lower numbers for single kinds of requests, which it doesn't publish. It blocks an address for a time after 10,000 refused requests in 10 minutes ([rate limits](https://docs.discord.com/developers/topics/rate-limits)). The game server starts at most 40 requests a second to Discord, waits when Discord says so, and asks for joining players first. You then see **degraded** with **rate_limited** for a while. See [Troubleshooting](troubleshooting.md).

## Large Discord servers and [network]

If `server.toml` has a `[network]` part, its limits hold for the bot as well. `message_bytes` is 64 KiB by default. The first message about a large Discord server can be bigger, and the connection is then closed again and again. These values give the bot the same room as without a `[network]` part:

```toml
[network]
open = 40
message_bytes = 1048576
queued_bytes = 100663296
server_queued_bytes = 1073741824
```

Without a `[network]` part there is nothing to do. More: [Its limits](server-accounts.md#its-limits).

## Many players at once

After a restart everybody comes back together. At most 64 can wait at the door at the same moment. The others are told to try again, and the game does that by itself. With a whitelist on a large server, the queue at the door also depends on how fast Discord lets your bot ask. If that is too slow for you, restart at a quiet hour.
