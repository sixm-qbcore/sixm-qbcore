# Creating the bot

The bot is an account that belongs to your Discord server's owner, not to a person. Your game server uses it to read members and their roles. It never writes messages and never changes roles.

## 1. Make the application

An *application* is Discord's name for the thing your bot belongs to.

1. Open the [Discord Developer Portal](https://discord.com/developers/applications) and sign in.
2. Press the button to create an app, give it a name such as your server's name, and press **Create**.
3. On **General Information** you find the **Application ID**. Copy it: you need it in step 4. It is not a secret.

Already have an application for Rich Presence? You can use the same one.

## 2. Set up the bot

Open the **Bot** page of your application.

1. Under **Privileged Gateway Intents** turn on **Server Members Intent**. Without it Discord doesn't tell the bot when roles change.
2. Leave **Presence Intent** and **Message Content Intent** off. LeonidaMP doesn't use them.
3. Turn **Public Bot** off, so that only you can add the bot to a Discord server. If the portal refuses, open **Installation**, set **Install Link** to **None**, save, and try again.
4. Save.

## 3. Get the token

1. Still on the **Bot** page, press **Reset Token** and confirm.
2. Copy the token and store it right away, as [The bot token](bot-token.md) says. Discord shows it once. If you lose it, reset it again.

The token is the bot's password. Whoever has it *is* your bot.

## 4. Invite the bot

Put your Application ID in this address and open it in a browser:

```text
https://discord.com/oauth2/authorize?client_id=YOUR_APPLICATION_ID&scope=bot&permissions=0
```

Choose your Discord server and confirm. You need the **Manage Server** permission there. The bot then appears in the member list. It shows as online only while your game server is connected.

### Why no permissions?

- `scope=bot` is what puts a bot into a Discord server. Nothing else is needed: no `applications.commands`, no `identify`.
- `permissions=0` asks for no permission at all. Don't give this bot Administrator.

What reading really needs, by Discord's own documentation:

| What the resource reads | What Discord asks for | Source |
|---|---|---|
| One member and their role IDs (*Get Guild Member*) | The bot is in the Discord server. No permission is listed | [Guild resource](https://docs.discord.com/developers/resources/guild) |
| The names of the roles (*Get Guild Roles*) | The bot is in the Discord server. No permission is listed | [Guild resource](https://docs.discord.com/developers/resources/guild) |
| Member joined, changed or left, as it happens | The `GUILD_MEMBERS` intent. It is the switch **Server Members Intent** | [Gateway events](https://docs.discord.com/developers/events/gateway-events) |

The resource never asks for the whole member list. The invite address is described in Discord's [OAuth2 documentation](https://docs.discord.com/developers/topics/oauth2).

A new bot still has what your **@everyone** role allows, like any member. If that bothers you, limit @everyone, not the bot.

## Checklist

- [ ] Server Members Intent is on
- [ ] Public Bot is off
- [ ] The token is stored, and nowhere in `server.toml`
- [ ] The bot is in the member list of your Discord server

Next: [Five-minute installation, step 2](quick-start.md#2-copy-your-discord-servers-id).
