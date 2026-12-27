# Troubleshooting

Start with three questions:

1. What did the console say at the start? Look for lines with `discord:`, `identity:` and `[leonidamp_discord]`.
2. What is the **bot's** state? Type `discordstatus` in the console (it exists only while Discord is on), or look at the panel's Discord page.
3. What is the **player's** status? The player types `/discordstatus`, or look at the list in the panel.

Never paste your token when you ask for help.

## Bot state

| State | Meaning | What to do |
|---|---|---|
| `off` | `[discord] enabled` isn't `true` | Set it to `true` and restart the game server |
| `no_token` | The token's variable is missing or doesn't look like a bot token | [The bot token](bot-token.md). Then restart. Check that you copied the *bot token*, not the client secret or the application ID |
| `connecting` | The bot is on its way to Discord | Press **Test connection** in the panel, or wait a minute. If it stays: check that the server may reach `discord.com` and `gateway.discord.gg` on port 443 |
| `ready` | The bot is connected | Nothing. If players still show no roles, look for `Invalid discord.guilds` in the console: a Discord server with a wrong ID is left out, and the state stays `ready` |
| `degraded` | It works in part. There is a reason with it. The panel calls it **Limited** and names the Discord server that has the problem | See the next table. The console prints no reason. Without the panel check, in this order: is the bot in your Discord server, is the server's ID right, is **Server Members Intent** on |
| `failed` | Discord refused the token. The resource has stopped trying | Reset the token, store the new one, restart |

## Bot reasons

You see these in the panel and in the event `leonidamp:discord:syncFailed`.

| Reason | Meaning | What to do |
|---|---|---|
| `bad_token` | The token is wrong or was reset | Store the current token and restart |
| `missing_intent` | **Server Members Intent** is off | Turn it on in the Developer Portal, then restart the game server: [Gateway intents](gateway-intents.md) |
| `no_access` | The bot may not see that Discord server, or was removed from it | Check the Discord server's ID. Invite the bot again: [Creating the bot](create-bot.md#4-invite-the-bot) |
| `rate_limited` | Discord asks the bot to slow down | Wait: it goes on by itself. In the panel this can also mean too many refused requests, then it waits up to 10 minutes. If it comes back often, read [Performance](performance.md) |
| `outage` | Discord can't be reached, or answered with an error | Look at [discordstatus.com](https://discordstatus.com) and at your internet connection. It tries again by itself |

## Player status

| Status | Meaning | What to do |
|---|---|---|
| `linked` | The Discord account is known | Nothing |
| `not_linked` | No signed-in launcher speaks for this game | The player signs in to the launcher with Discord, starts the game once and reconnects |
| `no_discord` | Signed in, but the website account has no Discord | The player signs in to sixm.run with Discord |
| `banned` | The website account is banned | Only the website's team can change that |
| `invalid_proof` | The proof of this connection isn't right | Reconnect. If it stays, update the game |
| `proof_expired` | Connected for more than 24 hours. Or the account joined more than 500 times in 24 hours | Reconnect |
| `pending` | The answer isn't here yet | Wait a few seconds |
| `unavailable` | sixm.run can't be reached and the last answer has run out | See [Every player is unavailable](#every-player-is-unavailable) |
| `guest` | The player joined without a proven key | Update the launcher and the game, then join through the launcher |
| `off` | `[discord] enabled` isn't `true` | Turn it on and restart |
| `offline` | Only in scripts: nobody with that number is in | Use the number of a player who is in |

## What the launcher says

In the launcher: **Settings > General**, part **Account**. **Servers can recognise you** has one of these answers. **Check again** asks at once.

| Answer | Text under it | What to do |
|---|---|---|
| Yes | none | Nothing. Join, or reconnect if you were already in |
| Checking… | none | Wait a moment |
| Not yet | Start the game once. ... | Start the game once |
| Not yet | Your website account has no Discord. ... | **Connect Discord on the website**, then **Check again** |
| Not confirmed | The clock of this computer is wrong ... | Turn on **Set time automatically** in Windows |
| Not confirmed | This game is linked to a newer sign-in ... | Another launcher signed in for the same game. It tries again by itself. Close the other launcher |
| Not confirmed | The website can't be reached. ... | Check the internet connection |
| Not confirmed | The website answered with an error (...) | Wait: it tries again by itself |
| Not confirmed | This launcher uses another website. ... | Use the official launcher and sixm.run |

"Your sign-in has ended" means: press **Sign in with Discord** again.

Launchers before 1.2.0 work too, but don't show this.

## Joining

| The player reads | Cause | Fix |
|---|---|---|
| Discord verification is unavailable. Please try again in a moment. | The website or Discord didn't answer in time | If **everybody** gets it: look at the bot's state and for a line with `identity:` in the console |
| The server operator needs to check the Discord setup. Please try again later. | A joining setting in `server.toml` is wrong. Or the bot has no token, a wrong token, or can't see your Discord server | Look for `Invalid discord.` in the console, then at the bot's state. Usual cause: a placeholder is left, the bot isn't in that Discord server, or its ID is wrong |
| This server checks Discord before you join, and that check isn't running. Try again later. | `leonidamp_discord` is stopped, starting, or had an error | Look for its errors in the console. Type `start leonidamp_discord`. Players who are in stay |
| too many players are joining at once: try again in a moment | More than 64 wait at the door | Nothing: the game tries again by itself |
| Sign in with Discord in the launcher and reconnect. | The account isn't linked. `/discordstatus` words such as `not_linked` or `no_discord` say why | See the table above |
| Join ... on Discord before connecting. | Not a member, or the rules screen isn't accepted yet | Join and accept the rules. Is it the same Discord account as in the launcher? |
| You need one of the allowed Discord roles in ... | None of `roles` | Give the role. Check with `/refreshroles` or by joining again |
| You need all required Discord roles in ... | `mode = "all"` and one is missing | Give the missing role, or use `mode = "any"` |
| A Discord role in ... prevents you from joining. | One of `denied` | Take the role away |
| Maintenance is in progress. Only Discord staff can join. | `maintenance = true` | Set it to `false` and type `discord reload` |

**You locked yourself out?** Set `enabled = false` under `[discord.whitelist]`, `maintenance`, `require_account` and `require_membership` to `false`, and every `required` to `false`. Then type `discord reload` in the console. If you can't find the wrong line, set `enabled = false` directly under `[discord]` and restart.

## The game server doesn't start

| The console says | Fix |
|---|---|
| `a bot token doesn't belong in server.toml` | Take it out, store it as [The bot token](bot-token.md) says, and **reset it** if anybody else ever had the file |
| `[discord] bot_token_env: the NAME of an environment variable` | Write the name, such as `LEONIDAMP_DISCORD_TOKEN`, not the token |
| `[discord] identity_refresh: 30 to 120 seconds` | Use a number in that range |
| `[discord] issuer: ...` | Delete the line. The default is right |
| `[discord] enabled: true or false` | Without quotes: `enabled = true` |
| `server.toml: invalid configuration near line ...` | A quote or bracket is missing, or `[discord]` is there twice |

## Mistakes in the settings

The console says `[leonidamp_discord] Invalid discord.<part>`. Correct the part and type `discord reload`.

| Part | What happens until it is right |
|---|---|
| `required`, `require_account`, `require_membership`, `whitelist`, `enabled`, `maintenance` | Nobody can join. These are `true` or `false`, without quotes |
| `guilds` | That Discord server is left out. Nobody can join if joining depends on it |
| `whitelist.roles`, `whitelist.denied`, `whitelist.mode` | Nobody can join while the whitelist is on |
| `whitelist.message` | Nobody can join while the whitelist or maintenance is on. At most 200 characters |
| `staff.helper`, `staff.mod`, `staff.admin` | That one rank is off, the others work |
| `staff` | There is a name other than `helper`, `mod` and `admin`. No rank from Discord for anybody |
| `permissions` | The wrong line is off, the others work |
| `refresh_interval` | The default of 300 seconds is used |
| `guilds.name` | The ID is shown in place of the name |

Usual causes: a placeholder word is still there, an ID without quotes or with a missing digit, a role written as a name, a group other than `helper`, `mod` or `admin`, or `SERVER:ROLE` with a Discord server that isn't in the list.

The server doesn't notice a **misspelled setting name**, such as `requird = true`. If a setting seems to do nothing, compare the spelling.

## Other symptoms

### Every player is unavailable

The console says `identity: https://sixm.run doesn't say who players are (...)`.

| In the brackets | Fix |
|---|---|
| `no connection`, `no answer in time`, `its address was not found` | The game server's internet, DNS or firewall. It needs `sixm.run` on port 443 |
| `too many questions from this address (429)` | Wait. Many servers may share your address |
| `it has no identities to give right now (503)` | A problem on the website's side. Nothing to do on yours |

If it says instead `an answer of https://sixm.run is not taken`, your **clock** is probably wrong. It may be off by 30 seconds, no more: [The clock](windows-linux.md#the-clock).

### The panel says "No reply. Install leonidamp_discord ..."

The game server runs, but the resource doesn't answer. Is the folder `leonidamp_discord` in `resources`? Type `start leonidamp_discord` and read what it says. If `enabled` was `false` when the server started, the panel says **Disabled**: restart the server after turning it on.

### A player reads "This needs a role in our Discord"

Something has a [`requires`](roles.md#the-setting-requires). Give the player a role that has this permission. If the text is "This isn't set up correctly. Tell the staff.", the permission's name isn't in `[discord.permissions]`: look for `is no right of [discord.permissions]` in the console.

### store.json.broken-... appeared

The history file of `leonidamp_discord` couldn't be read, for example after a power cut. The server set it aside and started an empty one. Only the history in the panel is lost, no settings and no ranks.

### A staff member has the role but no rank

1. `/discordstatus`: is the status `linked`?
2. Is it the same Discord account as in the launcher?
3. Is the role's ID under `[discord.staff]`, and does the console show no `Invalid discord.staff`?
4. Has the player chosen a character? The rank belongs to a character that is in the game.
5. Is a rank given by hand equal or higher? Then that one is used.

### A role was taken away, but the rank is still there

- The rank may have been given by hand with `/setgroup`, or the player is in `admins.txt`. Discord never touches those.
- Look at the bot's state. If it isn't `ready`, changes come later: [How fast](security-privacy.md#how-fast-a-lost-role-takes-effect).

### /refreshroles says "Please wait"

Once every 15 seconds. Changes come by themselves anyway.

### The bot is offline in Discord's member list

It is online only while the game server's gateway connection is open. Offline means: server stopped, `connecting`, `missing_intent` or `failed`.

### I changed server.toml and nothing happened

Type `discord reload`. For `enabled`, `app`, `bot_token_env`, `issuer`, `identity_refresh` and a new token, restart the whole game server.

### The connection to Discord closes again and again

You have a `[network]` part and a large Discord server (close code 1009). Raise `message_bytes`: [Performance](performance.md#large-discord-servers-and-network).

### Players who join quickly after installing the launcher are not linked

The launcher tells the website about a new game within 30 seconds. Wait a moment. The server asks again by itself. If they were refused at the door, they join again.
