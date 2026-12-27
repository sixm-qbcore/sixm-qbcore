# Players' Discord accounts

Settings · Staff roles · Script reference

The server can know which Discord account each player is signed in with. Players
type nothing, and you need no key or worker from us.

## Turn it on

1. In `server.toml`:

   ```toml
   [discord]
   enabled = true
   ```

2. Restart. The server says `discord: on: https://sixm.run says who players are`.

That is all for accounts. Roles need a bot of your own, below.

A player is known when they are signed in to the LeonidaMP launcher and their
website account has Discord. A launcher tells the website about a game within
30 seconds of its first start, so a new player may be known a little after
they join.

## What you can do with it

Give a Discord account permissions in `permissions.txt`:

```
add_principal identifier.discord:123456789012345678 group.moderator
```

It counts only while that player is signed in with that account, and stops
within about a minute when they sign out. A Discord account never makes an
admin.

Scripts read it with `identity.get` and hear
of changes with `identity_changed`. FiveM scripts find `discord:<id>` in
`GetPlayerIdentifiers`.

## The bot's token

The `leonidamp_discord` resource uses a bot of yours to read roles. Its token is
a password: whoever has it is your bot.

1. Make a bot in Discord's developer portal and copy its token.
2. Put the token in an environment variable of the server, by default
   `LEONIDAMP_DISCORD_TOKEN`. For another name, set `bot_token_env`.
3. Restart. The server says whether it found the token, never what it is.

Never write the token in `server.toml`. The server refuses to start when it
finds one in `[discord]`. If the file was ever shared, reset the token.

No script sees the token, not even the one that uses it. `leonidamp_discord`
writes `{{discord_bot_token}}` in its place, and the server puts the token in
as the request leaves:

- only for that resource, and only over TLS to `discord.com` or `*.discord.gg`;
- only in a request's `Authorization` header, and in the gateway's Identify and
  Resume messages. Anywhere else, such as an audit log reason or a status, people
  could read it, so there the text stays as written;
- never on a redirected request: a request that carried it isn't redirected
  at all, and the script gets the redirect instead.

If Discord sent the token back, the script would get the placeholder.

### Its limits

With `enabled = true` that resource reaches Discord without a `[network]`
section. Other resources still need one.

| Limit | Without `[network]` | With your `[network]` |
| --- | --- | --- |
| Requests started in a second, to Discord | 40 | 40, whatever `per_second` says |
| Requests open at once | 40 | your `open` (16 by default) |
| Largest gateway message | 1 MiB | your `message_bytes` (64 KiB by default) |
| Everything else | the defaults | yours |

With a `[network]` section and many players, this gives it the same room as
without one:

```toml
[network]
open = 40
message_bytes = 1048576
queued_bytes = 100663296
server_queued_bytes = 1073741824
```

If the connection to Discord closes with 1009, a message was larger than
`message_bytes`. Requests of this resource to other hosts you allow keep to
`per_second`.

## When Discord decides who may join

With one of these set, nobody joins while the `leonidamp_discord` resource
isn't running: `require_account`, `require_membership`, a guild's `required`,
`whitelist.enabled` or `whitelist.maintenance`. That covers the server's start,
a resource that is stopped, didn't start or is just restarting, and one that
fails while it is asked. Players read "This server checks Discord before you
join, and that check isn't running. Try again later." The server says
`NOBODY CAN JOIN` once, at its start or when it happens, and whether the
resource isn't running or runs without its join handler.
Players who are in stay.

A setting that is there but written wrong closes the door too. Only `false`, or
leaving it out, means off.

That resource keeps only its history in `store.json`. If the file can't be
read, after a power cut for example, the server renames it to
`store.json.broken-<time>`, says so in capitals and starts the resource with an
empty one.

## When the website is away

- **A player joins:** the join waits at most 3 seconds, then goes on without an
  account. The server keeps trying, and scripts hear when it is known.
- **A player is in:** the last answer counts until it runs out, at most three
  and a half minutes. Then the player counts as not linked, and what Discord
  gave them ends.
- **A player reconnects:** they start again with nothing. The old answer was for
  the old connection only.

The server never guesses in a player's favour. It says once that the website is
away, and once when it is back.

### The clock

This computer's clock may be off by 30 seconds, no more. Past that nobody is
known, and the server says once `THIS COMPUTER'S CLOCK IS WRONG`, how far and
in which direction. Switch on automatic time: in Windows under **Settings > Time
& language > Date & time**, on Linux with `timedatectl set-ntp true`. Players are
known again at the next check.

## How it works

A game proves its key when it joins by signing a number of the server's,
together with a value only that one connection has. The server sends that proof
to the website, which knows which launcher vouched for the key, and gets a
signed answer back. The server checks the signature with the website's public
keys, and that the answer is for this player and this connection. So an answer
is of no use on another server.

- A Discord ID a game or a script sends is never used for this.
- Your server never gets a player's launcher login, email or password, and
  sends the website nothing but the proof.
- Players are asked about together, up to 64 in a call: a server with 512
  players makes about 8 calls a minute.
- The website takes a proof for 24 hours. After that the player must reconnect
  to stay linked.
- One Discord account may play on two computers at once. A resource that doesn't
  want that can refuse the second in `player_connecting`.
- A player who joins as a guest has no proven key, so nothing is known of them.

## Testing without Discord

For people who work on `leonidamp_discord`. Two environment variables put
programs on this machine in Discord's place:

```
SIXM_DISCORD_TEST_API=http://127.0.0.1:4000
SIXM_DISCORD_TEST_GATEWAY=ws://127.0.0.1:4001
```

Scripts still write the real addresses. The token goes to those programs
unencrypted, so only this machine's own addresses are taken, as numbers, and
the server warns at the start. With one of the two set, the other half fails
instead of reaching the real Discord. Never set them on a real server.
