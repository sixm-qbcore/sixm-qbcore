# Whitelist

The whitelist decides who may join. It is asked once, at the door, before the player is let in.

## Set it up

1. First get the bot to **ready** ([Five-minute installation](quick-start.md)).
2. Find the IDs of the roles that may join: [Roles](roles.md#find-a-roles-id).
3. Add this at the end of `server.toml` and replace the words with your IDs. If there is a `[discord.whitelist]` already (the panel writes one when you save), change that one: it may be there only once.

   ```toml
   [discord.whitelist]
   enabled = false
   roles = ["YOUR_WHITELISTED_ROLE_ID"]
   mode = "any"
   denied = []
   maintenance = false
   message = ""
   ```

4. Change `enabled` to `true` **in this part** and type `discord reload` in the server console. It should answer `[discord] read again`, without a line `Invalid discord.whitelist` after it.
5. Test with an account that has the role **and** with one that doesn't.

## The settings

| Setting | Default | What it does |
|---|---|---|
| `enabled` | `false` | Turns `roles` and `denied` on |
| `roles` | empty | Roles that may join |
| `mode` | `"any"` | `"any"`: one of `roles` is enough. `"all"`: every one of them is needed |
| `denied` | empty | Whoever has one of these is refused, whatever else they have |
| `maintenance` | `false` | `true`: only players whose Discord role gives them a [staff rank](staff.md) may join. Works with `enabled = false` too |
| `message` | empty | Your own words, added after the reason. For example where to apply |

In the panel all of this is under **Discord > Whitelist**.

Three more settings on [Discord servers (guilds)](guilds.md) are asked at the same door: `require_account`, `require_membership` and `required`. They work without the whitelist.

## The rules, in the order they are checked

The first rule that says no decides. The message is what the player reads (English texts, your `message` follows). `%s` stands for the names of the Discord servers.

| # | The player is refused when | Setting | Message |
|---|---|---|---|
| 1 | `leonidamp_discord` isn't running, or failed while it was asked | any | This server checks Discord before you join, and that check isn't running. Try again later. |
| 2 | a joining setting in `server.toml` is wrong | any | The server operator needs to check the Discord setup. Please try again later. |
| 3 | sixm.run could not say who they are | any | Discord verification is unavailable. Please try again in a moment. |
| 4 | they are not signed in with Discord | any | Sign in with Discord in the launcher and reconnect. |
| 5 | your bot has no token, a wrong token, or can't see any of the Discord servers | all except `require_account` alone | The server operator needs to check the Discord setup. Please try again later. |
| 6 | Discord didn't answer in time | all except `require_account` alone | Discord verification is unavailable. Please try again in a moment. |
| 7 | they are not in a Discord server that is needed | `required = true` | Join %s on Discord before connecting. |
| 8 | they are in none of the listed Discord servers | `require_membership` | Join %s on Discord before connecting. |
| 9 | they have no staff role | `maintenance` | Maintenance is in progress. Only Discord staff can join. |
| 10 | they have a denied role | `enabled`, `denied` | A Discord role in %s prevents you from joining. |
| 11 | they have none of the roles | `enabled`, `mode = "any"` | You need one of the allowed Discord roles in %s. |
| 12 | one of the roles is missing | `enabled`, `mode = "all"` | You need all required Discord roles in %s. |

If only **some** of several Discord servers can't be read, rules 7 to 12 still give an answer where they can. Where the answer depends on the missing one, the player reads the message of rule 5 or 6.

With none of these settings on, nobody is asked anything and everybody may join.

Good to know:

- **No answer means no.** If the website or Discord is away, nobody new gets in while one of these settings is on. Players who are already in stay. To open the door in an emergency, turn the settings off and type `discord reload`.
- **Staff are not exempt.** Give your staff role a place in `roles` as well.
- `enabled = true` with both lists empty refuses everybody. With only `denied` filled, everybody else may join.
- `message` may have 200 characters. The player reads at most 200 in all, reason and `message` together, so keep it much shorter.
- At most 64 players can wait at the door at the same moment. Another one reads "too many players are joining at once: try again in a moment", and the game tries again by itself.
- Members who have not accepted the Discord server's rules screen count as not in it.
- The Discord server's name in the message is the `name` you wrote. Without one it says "the server community".

## Examples

Change the parts you already have. Don't paste a second `[discord]`, `[discord.staff]` or `[discord.whitelist]` into the file.

Members of your Discord server only. Add one line to your `[discord]` part, above `[[discord.guilds]]`:

```toml
require_membership = true
```

Everybody except people with a certain role:

```toml
[discord.whitelist]
enabled = false            # true turns it on
denied = ["YOUR_BANNED_ROLE_ID"]
```

Closed for maintenance, staff only:

```toml
[discord.staff]
admin = ["YOUR_ADMIN_ROLE_ID"]

[discord.whitelist]
maintenance = false        # true closes the door
message = "Back at 20:00."
```

**Never leave a placeholder word in `roles` or `denied`** when you turn the whitelist on: a wrong ID there refuses every join. With the whitelist off, the console only reports it.
