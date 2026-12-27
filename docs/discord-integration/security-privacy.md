# Security and privacy

## What your game server learns about a player

This is what the Discord integration adds, and only for a player who is signed in to the launcher with Discord:

| Known to your server | Where it comes from |
|---|---|
| Discord ID (a number) | sixm.run, signed |
| Discord username | sixm.run, signed |
| An account ID of the LeonidaMP website that stays the same | sixm.run, signed |
| Whether they are a member of your listed Discord servers, and their roles there | Discord, through your bot |

It does **not** learn their email, their password, their messages, their friends, or which other Discord servers they are in.

## What never leaves the player's PC

- **The game's private key.** The game signs with it. The signature travels, the key doesn't.

## What never reaches a game server

- The launcher's sign-in token. The launcher sends it to sixm.run only.
- Discord's sign-in tokens and the Discord password.
- Private keys of any kind.

## What the website learns

To answer "who is this?", sixm.run gets the proof the game made for this join, from your server's address. It gets no roles, no chat and nothing your bot knows. Players see and unlink their games on the website under **Dashboard > Devices**. Signing the device out there is the lasting way. The website keeps a record of joins of linked games (a fingerprint of the proof and the account) for 30 days. It is part of a player's data export and is deleted with the account.

## What is kept on your server

- The staff rank is not saved.
- `leonidamp_discord` keeps a short history for the panel: the last 128 changes of rank, and the last 128 others (linked, unlinked, roles, membership, permissions). Each entry has the time, Discord ID, name, kind of change and group.
- Your own scripts may save more. If yours do, tell your players. You are responsible for the data on your server.

Suggested text for your rules page:

> When you join, our server sees your Discord ID, your Discord username and your roles in our Discord server. We use them for access, staff ranks and roleplay permissions. We never see your email or password.

## The bot token

- It lives in the environment of the game server's process, or in the panel's protected place. Never in `server.toml`: the server refuses to start when it finds one in the `[discord]` part.
- No script can read it, not even `leonidamp_discord`. The script writes a placeholder, and the server puts the token in while sending, only for that resource, only encrypted, and only to Discord.
- Somebody who can run programs as the same system user can still read it. Protect that account and the machine.
- [What to do when it leaked](bot-token.md#the-token-leaked).

Scripts on your server share its trust. Install only resources you trust: a server script can kick, ban and give money without any Discord role.

## How somebody could cheat, and why it fails

| Try | What happens |
|---|---|
| Sending somebody else's Discord ID from a changed game | Never read |
| Reusing an answer from another server or connection | Refused: the answer names one player key and one connection |
| Using an old answer | Refused: it runs out after 180 seconds |
| Making the website, Discord or the resource unreachable | Nobody gains anything: no answer counts as no |

## How fast a lost role takes effect

These are **design limits**: what the system is built to keep to. They are not measurements yet, and nothing here has been measured with the real Discord.

| What happened | When the rank or permission ends |
|---|---|
| Role taken away in Discord, bot connected | At once, when Discord's message arrives |
| Role taken away, bot not connected to the gateway | At the next check of that player, about every 30 seconds. Longer on a full server, because Discord limits how fast a bot may ask |
| Nothing could be confirmed with Discord any more | After 5 minutes the known roles stop counting |
| Player signs out, the website account is banned, or another account takes over the game | At the next identity check: 60 seconds by default (`identity_refresh`, 30 to 120) |
| Website away | The last answer counts for at most 180 seconds, plus 30 seconds for clocks that differ |
| `leonidamp_discord` stops | The staff rank ends with it |
| `leonidamp_discord` hangs | The staff rank runs out after 5 seconds |
| Player leaves | At once |

To act faster than any of this, kick the player.

The [whitelist](whitelist.md) is only asked when somebody joins. Losing the role doesn't throw a player out.

## Good habits

- Two-factor sign-in for everybody who can give roles in your Discord server.
- Map only roles that a few people can hand out.
- Keep the panel's port private.
- One bot per community, with no permissions.
- Look at the history in the panel now and then.
