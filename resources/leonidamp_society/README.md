# leonidamp_society

The boss's side of a company: its money, its staff, hiring. For anyone whose grade has
`isBoss = true` in `leonidamp_core/config/jobs.luau`.

- See the company account, pay in, take out (jobs with `society = true`).
- List the staff, connected or not; change a grade; dismiss someone.
- Offer a job to someone standing next to you. They are asked, and can say no.

A boss acts only on people **below** their own grade, and can only give grades below their own. Nobody
can act on themselves. To name another boss, use the staff command that sets a job.

## Commands

| Command | Who | What it does |
|---|---|---|
| `/company` | Bosses | Opens the menu from anywhere |

## Places

Stand there and type `/place add office police`, or list them in `leonidamp_core/config/places.luau`.
Settings are given with the number it answers: `/place set <number> job police`.

| Type | Settings | What it does |
|---|---|---|
| `office` | `job`: whose office it is. Without it, any boss can use it for their own company | Opens the menu |

## Settings (`config.luau`)

| Setting | Meaning |
|---|---|
| `locale` | `"en"` or `"fr"`, or a table you add to `Config.text` |
| `command` | The command's name; `nil` leaves only the offices |
| `reach`, `hireDistance` | Metres |
| `accounts` | The boss's own accounts money goes to and comes from |
| `jobless` | The job of someone dismissed |
| `hireGrade` | The grade a new member starts at |
| `pause`, `offerPause` | Seconds between two operations, and between two job offers |
| `requires` | A right of `[discord.permissions]` in `server.toml` that somebody needs to be hired, by job |
