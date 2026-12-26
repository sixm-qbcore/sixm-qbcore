# Discord staff sync

**Players** — Sign in with Discord in Launcher 1.1.5 or newer, leave the launcher running, then join a participating server. Open the staff panel with /staff or /ssm. The launcher proves possession of the game identity without uploading its private key. A new profile links on the next refresh after its first game launch.

**Operators** — Deploy the matching leonidamp_core and leonidamp_staff together on SQLite. Back up first. This feature defaults off. Add Config.discordStaff = true to the server permissions config. Use Python 3 with requests. Store discord-staff.json inside private server-data, outside resources and Git.

    {"guild":"DISCORD_SERVER_ID","roles":{"ROLE_ID":"helper"},"automatic":true,"links":{}}

Use numeric IDs as strings. Map only trusted staff roles. Ranks from lowest to highest are helper, mod and admin. Never use a general membership role. Restrict configuration and database writes to trusted operators. Set LM_DISCORD_BOT_TOKEN only for the worker, with Discord guild member lookup enabled. Run python sync.py SERVER_DATA --once to initialize the lease table and check access. Supervise python sync.py SERVER_DATA alongside the game server with automatic restart.

Automatic lookup requires a registered server-side identity. The official Windows worker uses cryptography and pywin32 with worker.dpapi provisioned for its Windows account. Its public key must be registered in the identity service. Credentials are never included in downloads. This integration queries hashed identities for the 2,048 most recently seen users. Discord role changes are checked every 10 seconds after each batch. The game checks leases every 2 seconds. Sign-out invalidates the website token when online. Without a launcher heartbeat the link expires in 75 seconds. If the worker stops, its grants expire within 35 seconds plus the next game tick. Manual staff grants and admins.txt remain independent. Discord staff cannot assign permanent ranks or restart resources through the staff panel.

Independent hosts without a registered worker can use manual identity verification by setting automatic to false. Verify both accounts, then run python bind.py SERVER_DATA PERSISTENT_USER_ID DISCORD_USER_ID. Use the ID from leonidamp_users, never the session number. Replace the last argument with unlink to remove a link. Role changes require no relink.

Run python -B test_sync.py. For the Luau suite replace the INSERT_PLUGIN comment line of test.luau with server/discord_staff.luau and run the combined file.
