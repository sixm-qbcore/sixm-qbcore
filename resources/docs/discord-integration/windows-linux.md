# Windows and Linux

The feature is the same on both: the same settings, the same resource, the same behaviour. Only the places around it differ.

| | Windows | Linux |
|---|---|---|
| Easiest place for the token | The Admin panel | The Admin panel, or systemd's `EnvironmentFile` |
| How the panel stores it | Encrypted for the Windows account the panel runs as | Not encrypted, in a file only the panel's user can open |
| Token without the panel | User variable of the account that starts the server | `EnvironmentFile` with rights `0600`, owned by root |
| Moving the panel to another account or PC | Enter the token again | Enter the token again: panel backups leave it out |
| After changing the variable | Open a new terminal, then start | `sudo systemctl restart <service>` |
| Changing the variable of a container | the same as Linux | `docker compose up -d --force-recreate` |
| Name of the variable | Capitals don't matter | Capitals matter: `LEONIDAMP_DISCORD_TOKEN` exactly |

The steps are in [The bot token](bot-token.md).

## Network

The game server must be able to open connections **out** to:

| Host | Port | For |
|---|---|---|
| `sixm.run` | TCP 443 | Who the players are |
| `discord.com` | TCP 443 | Roles |
| `gateway.discord.gg` and other hosts under `discord.gg` | TCP 443 | Changes as they happen |

No port has to be opened **in** for Discord. You don't need these hosts in `[network]`: `leonidamp_discord`, and only it, may reach Discord while `enabled = true`.

## The clock

The website's answers carry a time. The game server's clock may be wrong by 30 seconds, no more. Otherwise every player is `unavailable`, and nobody has rights from Discord.

- **Windows:** Settings > Time & language > Date & time, turn on **Set time automatically**, then **Sync now**.
- **Linux:** `timedatectl` must say `System clock synchronized: yes`. If not: `sudo timedatectl set-ntp true`.

In Docker the clock is the host's. Fix it there.

## File names

Write `server.toml` as plain UTF-8 text. On Linux, folder names such as `leonidamp_discord` are case-sensitive.
