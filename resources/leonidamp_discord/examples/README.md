# Examples

Five small resources that ask `leonidamp_discord`. They don't start from here: a server only looks at the folders directly
in `resources`.

1. Set `autostart = true` only in the copy when ready. Copy a folder to `resources/`, for example `resources/my_police_job`.
2. `police_job`, `staff_menu` and `vip_vehicle` use the framework. Copy `leonidamp.luau` and `lm_compat.luau` from
   `resources/leonidamp_template` into the new folder too.
3. Put the right it names into `server.toml`, with the ID of your role in quotes. `role_command` and `whitelist` need no
   right: write your own ID into their `server.luau` instead.

   ```toml
   [discord.permissions]
   "job.police" = ["123456789012345678"]
   ```

4. Restart the server. Or type in its console: `discord reload` (reads the new right), `refresh` and `start my_police_job`.

All five need `[discord] enabled = true`, read only when the server starts. Without it `whitelist` lets nobody in.

| Example | Shows | Right or role |
|---|---|---|
| `police_job` | A command that hires, only with the role | `job.police` |
| `staff_menu` | A menu, and a second check after it was open | `staff.events` |
| `vip_vehicle` | A place that sells a car, only to VIPs | `vip.vehicles` |
| `whitelist` | Who may join, by a list of Discord accounts | a list in the script |
| `role_command` | A command for one role, without the framework | a role ID in the script |

You often need no script. The jobs, shops, garages, benches and homes of LeonidaMP have a setting `requires = "..."`, every
place takes `/place set <number> requires <right>`, and `[discord.whitelist]` in `server.toml` decides who joins by role.

Two rules:

- Ask on the server, at the moment of the action, and again after every menu: a role can be taken away while it is open.
- Without `leonidamp_discord`, or while it can't check somebody, the answer is no.
