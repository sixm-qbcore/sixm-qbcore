# Staff

A Discord role can give a player a staff rank on your game server, for as long as they have the role.

## Set it up

1. Find the IDs of your staff roles: [Roles](roles.md#find-a-roles-id).
2. Add this at the end of `server.toml` and replace the words with your IDs. Leave out the lines you don't need. If there is a `[discord.staff]` already (the panel writes one when you save), change that one: it may be there only once.

   ```toml
   [discord.staff]
   helper = ["YOUR_HELPER_ROLE_ID"]
   mod = ["YOUR_MODERATOR_ROLE_ID"]
   admin = ["YOUR_ADMIN_ROLE_ID"]
   ```

3. Type `discord reload` in the server console. It should answer `[discord] read again`, without a line `Invalid discord.staff` after it. Saving in the panel does the same.
4. Give yourself the role in Discord, join, and open the staff panel with `/staff`.

The three names on the left are the staff groups of `leonidamp_core`, from lowest to highest. What each may do is in `leonidamp_core/config/permissions.luau`. Only these three can be used.

In the panel: **Discord > Roles**. **Preview** there shows what a set of roles would give, before anybody joins. Save first.

Somebody with several of the roles gets the highest rank.

**Choose the roles with care.** Everybody who may hand out these roles in Discord hands out ranks on your game server. Never use a role that members can pick themselves, or that a public bot gives out. Ask staff to turn on two-factor sign-in in Discord.

## How the rank behaves

- It is **temporary**. It is never written into the player's record.
- `leonidamp_discord` renews the rank every 1.5 seconds, and the core lets it run out after 5. So it can't stay behind if the resource hangs.
- It ends when the role is taken away, when the player signs out of the launcher or leaves, and when `leonidamp_discord` stops. If the role or the account can't be confirmed any more, it ends too. [How fast](security-privacy.md#how-fast-a-lost-role-takes-effect).
- It never lowers a rank. Somebody you made `admin` by hand with `/setgroup` stays `admin`, whatever Discord says.
- Ranks given by hand and the names in `admins.txt` work as before, also while Discord is away. **Keep at least one owner in `admins.txt`**, so that you can always get in. To add yourself: join, type `players` in the server console to see your number, then `admin add #1` with that number.

## What Discord staff can never do

| Never | Why |
|---|---|
| Become `owner`, or an admin of `admins.txt` | Discord gives `admin` at most. `owner` in `[discord.staff]` is refused as a mistake and turns the part off |
| Give or take permanent ranks (`/setgroup`, the staff panel) | Otherwise a rank that should end with the role could make one that doesn't |
| Manage permissions | The same reason |
| Start, stop or restart resources | That is for people you trust by hand |
| Keep the rank after losing the role | The rank is only lent |

A line `discord:<id>` in `admins.txt` does nothing.

## With permissions.txt

`permissions.txt` can name one Discord **account** (not a role):

```text
add_principal identifier.discord:THE_PERSONS_USER_ID group.moderator
```

It counts only while that person is linked. For a whole team use `[discord.staff]`.

## The old worker

While `[discord] enabled` is on, the ranks of the old Python worker (`Config.discordStaff`) stand back. The console says so once. See [Moving from the old worker](migrate-from-worker.md).
