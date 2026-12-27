# Discord on your LeonidaMP server

Your server can know which Discord account a player uses, and which roles that account has in your Discord server.
You use this to let people in, to give staff their rank, and to open things in your own scripts.

It is off until you turn it on. You need a Discord bot of your own. You don't need a key, a worker program or Python from us.

Two words used on every page:

- **Discord server** (Discord's own name for it in its documentation is *guild*): the place in Discord with your channels and roles.
- **Game server**: your LeonidaMP server.

## How it works

```mermaid
flowchart LR
    P["Player's PC<br/>launcher and game"] -- "1. signed in with Discord" --> W["sixm.run"]
    P -- "2. joins, proves its game key" --> G["Your game server"]
    G -- "3. who is this?" --> W
    W -- "4. signed answer: Discord ID" --> G
    G -- "5. which roles? (your bot)" --> D["Discord"]
    D -- "6. roles, and every change" --> G
```

The same in words:

1. The player signs in to the LeonidaMP launcher with Discord. The website then knows which game belongs to that account.
2. The player joins. The game proves who it is with a key that never leaves the player's PC.
3. Your game server shows that proof to the website and asks who it is.
4. The website answers with the Discord ID, signed. The answer is good for this player and this connection only.
5. The resource `leonidamp_discord` on your game server asks Discord, through your bot, which roles that ID has.
6. While the bot is connected, Discord tells it about role changes by itself.

A Discord ID that a game or a script sends is never believed.

## What players must do

Once, on the PC they play on:

1. Open the LeonidaMP launcher and **sign in with Discord**.
2. Start the game, so that its key exists. The launcher tells the website about it within 30 seconds.
3. Join your server.

The launcher shows whether it worked: **Settings > General**, part **Account**. **Servers can recognise you** should say **Yes**. [The other answers](troubleshooting.md#what-the-launcher-says).

There is nothing to type in the game. The launcher doesn't have to stay open afterwards. If somebody joined too early, the server notices by itself a little later, or they can reconnect.
They do it again only after signing out, after the sign-in has ended, or on another PC.

A player who has been connected for more than 24 hours must reconnect to stay linked.

## Pages

| I want to | Page |
|---|---|
| Get it running | [Five-minute installation](quick-start.md) |
| Make the bot | [Creating the bot](create-bot.md), [Gateway intents](gateway-intents.md) |
| Store the bot's password safely | [The bot token](bot-token.md) |
| Name my Discord server | [Discord servers (guilds)](guilds.md), [Several Discord servers](multiple-guilds.md) |
| Find role IDs and use them | [Roles](roles.md) |
| Give staff their rank | [Staff](staff.md) |
| Decide who may join | [Whitelist](whitelist.md) |
| Look up a command | [Commands](commands.md) |
| Write a script | [Developer API](developer-api.md) |
| Solve a problem | [Troubleshooting](troubleshooting.md) |
| Leave the old Python worker | [Moving from the old worker](migrate-from-worker.md) |
| Know what is stored and shown | [Security and privacy](security-privacy.md) |
| Run a large server | [Performance](performance.md) |
| Compare systems | [Windows and Linux](windows-linux.md) |

How the game server itself treats accounts, tokens and limits is in the runtime's page [Players' Discord accounts](server-accounts.md).

**Tested so far:** with the real server program, made-up players and stand-ins for Discord and the website. Not yet with the real Discord and not yet in the real game.

This is not the same as Discord Rich Presence, the line on a player's profile that says what they are playing.
