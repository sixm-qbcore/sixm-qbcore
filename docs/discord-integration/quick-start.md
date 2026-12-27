# Five-minute installation

Five minutes once you have a bot. The first time, plan more for making the bot (step 1).

At the end your game server knows its players' Discord accounts and roles. Nobody gets a rank and nobody is kept out yet: those are separate steps.

You need:

- a LeonidaMP server with the LeonidaMP RP resources, including the folder `leonidamp_discord` in `resources`;
- a Discord server where you may add bots (the **Manage Server** permission);
- access to `server.toml` in your `server-data` folder.

**Back up `server-data` first** if the server already has players.

## 1. Make the bot

Follow [Creating the bot](create-bot.md). You come back with two things:

- a bot that has joined your Discord server, with **Server Members Intent** turned on;
- its **token**, the bot's password. Never put it in `server.toml`, in a chat or in a screenshot.

## 2. Copy your Discord server's ID

1. In Discord open **User Settings > Advanced** and turn on **Developer Mode**.
2. Right-click your Discord server's icon and choose **Copy Server ID**.

## 3. Give the game server the token

With the LeonidaMP Admin panel: open **Discord**, then **Settings**. Paste the token under **Bot token** and press **Save · Bot token**. The panel never shows it again.

Without the panel, put it in an environment variable (a named value the system gives to a program) called `LEONIDAMP_DISCORD_TOKEN`. [The bot token](bot-token.md) has the steps for Windows, Linux, Docker and Pterodactyl.

## 4. Write the settings

In the panel you can fill in the same things under **Discord > Settings** instead. By hand:

Open `server.toml` and add these lines at the end. If it already has a `[discord]` part, change that part instead. A file may have only one `[discord]`.

A new server's file ends with the same lines with a `#` in front, as an example. Lines that start with `#` do nothing. Leave them and write yours below.

```toml
[discord]
enabled = false          # change to true in step 5

[[discord.guilds]]
id = "YOUR_SERVER_ID"    # the number from step 2, in quotes
name = "Main Community"
```

Replace `YOUR_SERVER_ID` with your number. Keep the quotes.

## 5. Turn it on

1. Check that no placeholder word is left. Once you use Discord to decide who may join, a wrong ID there **keeps everybody out**. This is on purpose: a mistake must not open your server.
2. Change `enabled = false` to `enabled = true`.
3. **Restart the whole game server**, not only the resource. `enabled` and the token are read only at a start. In the panel press **Restart**. Without it press Ctrl+C in the server's window and start the server again.

The console prints many lines at a start. Near the top, each with the time in front, it should say:

```text
discord: on: https://sixm.run says who players are, checked every 60 s
discord: the bot's token is in LEONIDAMP_DISCORD_TOKEN
```

| You see instead | Do this |
|---|---|
| `no bot token in the environment variable` | Go back to step 3 |
| No line with `discord:`, and later `Disabled in server.toml` | `enabled` is still `false`, or the lines still have a `#` in front |
| `Invalid discord.guilds` | The ID from step 2 is wrong or still a placeholder. Correct it and type `discord reload` in the console |
| `server.toml: invalid configuration near line ...` and the server stops | A quote or bracket is missing near that line, or `[discord]` is there twice |

## 6. Check it

1. Sign in to the launcher with Discord, start the game and join your server.
2. In the panel open **Discord > Status**. **Bot status** should be **Ready** and **Gateway** should be **Online**. Press **Test connection** if you are not sure.
3. The list of players below should show you as **Linked · Current**.

Without the panel:

- Type `discordstatus` in the server console. It should print `ready`. That means the bot is connected. It says so even when the console reported `Invalid discord.guilds`, so check for that line too.
- `degraded` usually means that the bot isn't in your Discord server, that the ID belongs to another one, or that **Server Members Intent** is off. `failed` means that Discord refused the token.
- Type `/discordstatus` in the game. It should show something like `Discord linked - 4 roles - No staff rank`. With `0 roles`, check that you have a role in that Discord server.

Something else? [Troubleshooting](troubleshooting.md) has every state and what to do.

## Next

- [Give staff their rank](staff.md)
- [Decide who may join](whitelist.md)
- [Use roles in your scripts](developer-api.md)

To turn everything off again: `enabled = false`, then restart the server.
