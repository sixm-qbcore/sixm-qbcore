# Gateway intents

The **gateway** is the open connection on which Discord tells a bot what happens. An **intent** is a group of news the bot asks for. Some intents are *privileged*: you must also allow them in the Developer Portal.

LeonidaMP asks for two:

| Intent | What for | Privileged |
|---|---|---|
| `GUILDS` | Your Discord server is reachable, a role was deleted, the bot was removed | no |
| `GUILD_MEMBERS` | A member joined, left or got other roles | **yes**: *Server Members Intent* |

It doesn't ask for messages, message content, presence (who is online or playing) or voice.

## Turn it on

1. Open your application in the [Developer Portal](https://discord.com/developers/applications).
2. Go to **Bot**, then **Privileged Gateway Intents**.
3. Turn on **Server Members Intent** and save.
4. Restart the game server.

Do this **before** the game server connects. The resource doesn't keep trying after Discord has refused the intent.

## When it is missing

Discord closes the connection with code `4014`, "Disallowed intent(s)" ([status codes](https://docs.discord.com/developers/topics/opcodes-and-status-codes)). The bot's state becomes **degraded** with the reason **missing_intent**.

Roles still work, but the resource must ask for each player again and again instead of being told: about every 30 seconds, whatever `refresh_interval` says. On a full server one round takes longer, because Discord limits how fast a bot may ask. Turn the intent on.

## Does Discord have to approve it?

Not for a small bot. Discord's [gateway documentation](https://docs.discord.com/developers/events/gateway) says that apps with fewer than 10,000 users can switch privileged intents on in the portal, and that larger ones are reviewed. "Users" are the people who can see your app across all the Discord servers it is in, not the players of your game server. The rules are Discord's and can change: read that page if your community is large.

Use one bot for your own community only. Don't share one bot between owners: they would share its token too.
