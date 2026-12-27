# The bot token

The token is your bot's password. Your game server reads it from an **environment variable**: a named value the system hands to a program when it starts. The normal name is:

```text
LEONIDAMP_DISCORD_TOKEN
```

Three rules:

1. **Never in `server.toml`.** The server refuses to start when it finds a token in the `[discord]` part.
2. **Restart the game server after every change.** The token is read once, at the start. `discord reload` doesn't read it again.
3. **Never on a command line, in a ticket, a chat, a screenshot or Git.**

Another name is possible. Write the *name*, not the token, in `server.toml`:

```toml
[discord]
enabled = false
bot_token_env = "MY_BOT_TOKEN"
```

Choose **one** place below. Then go on with [Five-minute installation, step 4](quick-start.md#4-write-the-settings). The restart in step 5 there is enough for both.

## Windows: the Admin panel (easiest)

1. In the LeonidaMP Admin panel open **Discord > Settings**. You need a panel account with the admin role.
2. Paste the token under **Bot token** and press **Save · Bot token**. The field stays empty afterwards. The panel can replace or remove the token, not show it. It only says on which date it was set.
3. Restart the game server from the panel.

On Windows the panel encrypts the token for the Windows account the panel runs as. If you later run the panel under another account or on another PC, enter the token again. Panel backups leave it out, so enter it again after moving to a new machine too.

A token saved in the panel is used in place of the environment variable of the same name.

## Windows: your user environment

For a server you start yourself with `run.cmd +exec`.

1. Press Start, type **environment variables** and open **Edit environment variables for your account**.
2. Under **User variables** press **New**.
3. Name: `LEONIDAMP_DISCORD_TOKEN`. Value: the token. Press OK.
4. **Close the terminal** and open a new one. An open terminal keeps the old values.
5. Start the server.

Or in PowerShell, without the token staying in the command history:

```powershell
$secret = Read-Host "Bot token" -AsSecureString
$plain = [System.Net.NetworkCredential]::new("", $secret).Password
[Environment]::SetEnvironmentVariable("LEONIDAMP_DISCORD_TOKEN", $plain, "User")
Remove-Variable plain, secret
```

Windows keeps this value unencrypted in your account's registry. Every program you run can read it. The panel is safer.

## Windows: a service

LeonidaMP doesn't install a Windows service. If you made one yourself with a service program:

1. Run the **panel** as the service, under its own Windows account, and enter the token in the panel. This is the best way.
2. If you run the game server alone, sign in as the service's account, set the **user** variable as above, and restart the service.

Don't use a *system* variable. Every account on the machine can read those. Values kept in a service's own registry key can often be read by other accounts too.

## Linux: systemd

*systemd* is what starts services on most Linux systems. It reads the token from a file that only root can open.

1. Make the file. These commands don't leave the token in your shell history:

   ```sh
   sudo install -d -m 700 /etc/leonidamp
   sudo install -m 600 -o root -g root /dev/null /etc/leonidamp/discord.env
   sudoedit /etc/leonidamp/discord.env
   ```

2. Write one line, without quotes or spaces, and save:

   ```text
   LEONIDAMP_DISCORD_TOKEN=PASTE_THE_TOKEN_HERE
   ```

3. Tell your service about it. Use your own service's name. Here it is `sixm-server@one`:

   ```sh
   sudo systemctl edit sixm-server@one
   ```

   Write this in the editor and save:

   ```ini
   [Service]
   EnvironmentFile=/etc/leonidamp/discord.env
   ```

4. Restart and check the file's rights:

   ```sh
   sudo systemctl restart sixm-server@one
   sudo stat -c '%a %U %n' /etc/leonidamp/discord.env
   ```

   The answer must be `600 root /etc/leonidamp/discord.env`.

systemd reads the file as root before it switches to the service's user, so `0600` for root works. Don't write `Environment=LEONIDAMP_DISCORD_TOKEN=...` in the unit: unit files can be read by everyone.

If the panel runs as the service, you can give the variable to the panel's service. It passes it on to the game server.

## Linux: the Admin panel

The panel stores the token in a file only its own Linux user can open (folder `.admin-secrets` in `server-data`). There it is **not** encrypted, so protect that user and that folder. Copy tools other than the panel's own backup may include it.

## Docker

1. Next to `compose.yml`, outside the `data` folder, make `discord.env`:

   ```sh
   install -m 600 /dev/null discord.env
   nano discord.env
   ```

   with the one line `LEONIDAMP_DISCORD_TOKEN=PASTE_THE_TOKEN_HERE`.

2. Add this to your service in `compose.yml`:

   ```yaml
   services:
     sixm:
       env_file:
         - ./discord.env
   ```

3. Create the container again. A plain `restart` doesn't read the file again:

   ```sh
   docker compose up -d --force-recreate
   ```

Keep `discord.env` out of Git and out of the image. Everyone who may use Docker on that machine can read a container's variables.

## Pterodactyl

The panel's administrator adds the variable to the LeonidaMP egg (the recipe Pterodactyl starts the server from):

1. **Admin > Nests**, open the LeonidaMP egg, then **Variables**, then **Create New Variable**.
2. Name: `Discord bot token`. Environment variable: `LEONIDAMP_DISCORD_TOKEN`. Default value: empty. Rules: `nullable|string|max:200`.
3. Leave **Users Can View** and **Users Can Edit** off, so subusers can't read it.
4. Open the server under **Admin > Servers**, then **Startup**, enter the token there and save.
5. Restart the server.

Pterodactyl's administrators can always read the value.

## Check it

A bot token has three parts with dots between them and is 50 to 200 characters long. Anything else counts as no token.

While `[discord] enabled` is `true`, the console says one of these at the start, and never the token itself. With `enabled = false` it says neither.

```text
discord: the bot's token is in LEONIDAMP_DISCORD_TOKEN
discord: no bot token in the environment variable LEONIDAMP_DISCORD_TOKEN: accounts work, roles don't
```

## The token leaked

It was in a screenshot, a chat, a public repository or a stolen backup. Do this now, in this order:

1. Developer Portal, your application, **Bot**, **Reset Token**. The old token stops working at once.
2. Put the new token where your server reads it, with the steps above.
3. Restart the game server.
4. Look at your Discord server's **Audit Log** for anything the bot did. LeonidaMP itself only reads, so every entry by the bot deserves a question. An invited bot without permissions can do very little.
5. Delete the leaked copy. Deleting alone is **not** enough: only the reset helps.

If it was in `server.toml`, reset it as well. That file gets copied and shared.
