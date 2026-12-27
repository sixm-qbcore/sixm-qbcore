# Release pictures, LeonidaMP 1.2.0

PNG, 1920x1080, English, dark theme. Every name, ID, date and count is made up. No real server, account or Discord was used.

| File | Caption | Alt text |
|---|---|---|
| `1-panel-status.png` | The new Discord page in the admin panel: bot, gateway and API state, and the linked account of each player online. | Admin panel, Discord page, Status tab with seven players and their link state and staff role. |
| `2-role-mapping.png` | Give Discord roles a staff rank or a game permission. Pick roles from your Discord server or enter their IDs. | Admin panel, Discord page, Roles tab with fields for helper, mod and admin and for the permission job.police. |
| `3-whitelist.png` | Decide who may join: a linked account, membership of your Discord server, or a role. The message is yours. | Admin panel, Discord page, Whitelist tab with the entry rules and the message field. |
| `4-player-preview.png` | Preview the rank and permissions a player gets from their Discord roles. | Admin panel, Discord page, Status tab with the preview for the player Caleb Chen. |
| `5-launcher-account.png` | The launcher shows whether servers that use Discord can recognise you, and what to do when they can't. | Launcher settings, Account page: Discord account connected, servers can recognise you: yes. |
| `6-website-devices.png` | See every launcher and browser that is signed in, unlink a game or sign a device out. | Website, Devices page with three launchers, two of them linked to a game. |

How they were made: the pages of branches `discord/fix-14` and `discord/fix-14-web`, in headless Chrome. The panel got sample
answers in place of a server. The launcher ran in its browser preview; its "Browser preview" note and preview version number
are hidden in picture 5. The website ran locally with a throwaway database.
