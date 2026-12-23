# leonidamp_phone

## Purpose

LeonidaOS, a phone that folds. Closed it is a small phone; open it shows a list and its detail, or two apps side by side. A first start with language, look and a Leonida ID; lock screen, home screen with widgets, a small island for what is going on, controls, notices, search, open apps, and these apps: Phone, Messages, Contacts, Mail, Chirps, Camera, Photos, Wallet, Bills, Market, Taxi, Work, SOS, Identity, Radio, Homes, Cars, Maps, Health, Trades, Leonida ID, Clock, Calculator, Calendar, Notes, Reminders, Weather, Compass, Tips, four games and Settings. Six items are phones; the number and everything on it belong to the character.

## Installation

It is part of the LeonidaMP package. By hand: copy the folder to the server's resources, then `refresh` and `start leonidamp_phone`. The tables in the database are made at the first start.

Updating from version 1: numbers, contacts, messages, tweets (now Chirps), groups and invitations stay, in the same tables. Photos of the old Gallery were kept on each player's PC; Photos > Albums > "Photos from your old phone" opens them. The old camera could also take a picture from a file; this one takes photos of the game only.

## Dependencies

`leonidamp_core`, `leonidamp_lib`, `leonidamp_bridge`.

Optional, each for its own app, which isn't shown without it: `voice` (calls), `leonidamp_banking`, `leonidamp_bills`, `leonidamp_ads`, `leonidamp_taxi`, `leonidamp_jobs`, `leonidamp_jobcenter`, `leonidamp_incidents`, `leonidamp_id`, `leonidamp_radio`, `leonidamp_garage`, `leonidamp_residence`, `leonidamp_bodycare`, `leonidamp_report`.

## Configuration

`config.luau`. An update leaves it as you made it.

| Setting | Meaning |
|---|---|
| `locale` | `"en"`, `"fr"`, or nil for the server's language |
| `ring` | Seconds a call rings (25) |
| `contacts`, `groups`, `members` | Most contacts (100), own groups (10), people invited to a group (24) |
| `message` | Most characters of a message or a chirp (300) |
| `photos` | Most photos of a character (24), up to about 0.2 MB each in the database |
| `days` | Messages, chirps and chats are deleted after so many days (30) |
| `transfer` | Most in one payment from the phone (250000) |
| `share` | Metres to somebody who gets your number (4) |
| `look.theme`, `look.wall`, `look.side` | What a new phone looks like: `"dark"`, `"light"` or `"auto"`; the wallpaper (`leonida`, `dusk`, `ocean`, `mangrove`, `neon`, `storm`, `sand`, `graphite`, `aurora` and more); the side of the screen: `"left"`, `"middle"` or `"right"`. Players change it in Settings |
| `look.size`, `look.tile` | How big a new phone is, 0.75 to 1.35, and its icons, 0.8 to 1.25 (both 1). A player's own choice in Settings > Size and position comes before it |
| `show` | `"game"`: beside the game, with the mouse. `"hand"`: the screen of the phone in the character's hand. Players may choose |
| `off` | Apps nobody gets, by id: `{ "chirps", "serpent" }` |

`leonidamp_shops` sets the prices of the phones.

## Items

| Item | Name | Weight |
|---|---|---|
| `phone` | The core's own phone | set in the core |
| `leonida_phone_tide` | Tide S | 165 g |
| `leonida_phone_palmetto` | Palmetto 2 | 185 g |
| `leonida_phone_mangrove` | Mangrove Tough | 260 g |
| `leonida_phone_neon` | Neon Strip | 190 g |
| `leonida_phone_marlin` | Marlin Max | 225 g |

## Commands

| Command | What it does |
|---|---|
| `/phone [app]` | Opens the phone, or one app: `tweets`, `groups`, `camera`, `gallery`, `bank`, `garage`, `jobs`, `dispatch`, `ads`, `contacts`, `messages`, or the id of any app |
| `/answer` | Takes a call |
| `/hangup` | Ends, cancels or declines a call |

Everyone may use them. You need a phone in your pockets, and you can't be down or in handcuffs.

## Key bindings

The core's M key takes the phone out and puts it away; its F1 menu has the phone and several apps. While it is out: arrows and Enter, Backspace for back, Escape for back and away, or the mouse. The key at the side of the phone folds it. While the phone is used the character and the camera hold still. During a call they do too, and push-to-talk works. A driver keeps the steering, gas, brake, handbrake, horn and the way out of the car, but not the camera; passengers hold still. While you type, every key is the phone's: no push-to-talk, and a car you drive rolls on without gas, brake or steering. Controller: D-pad, A, B for back, X home, Y notices, LB and RB for the tab beside, or to scroll where there are no tabs. At the wheel X, Y, LB and RB are the car's. The right stick scrolls during a call, at the wheel and with the phone in the hand; otherwise lists move with the D-pad.

## Size and position

Settings > Size and position has the size of the phone, the size of its icons and where it lies on the screen. They are kept for each character. Closed and open it always stays inside the window.

## Exports

Server side, `call("leonidamp_phone", name, ...)`:

| Export | Answer |
|---|---|
| `hasPhone(source)` | Whether that player carries any phone |
| `number(citizenid)`, `owner(digits)` | What is known at once, or nil |
| `notify(citizenid, {app, title, text, params})` | A notice, kept while they are away |
| `mail(citizenid, {from, subject, body})` | A letter in Mail |
| `account(citizenid)`, `byHandle(handle)` | The Leonida ID of a character, or nil |
| `open(source, app, params)` | The phone comes out at that app |
| `island(source, id, spec)` | Something that is going on, on the island; without `spec` it goes |
| `cityEvent({id, title, start, finish, note})`, `removeCityEvent(id)` | A date in everybody's calendar |
| `addApp(def)`, `removeApp(id)`, `hasApp(id)` | An app of another resource |

How apps are made is in `docs/APPS.md`.

## Events

| Event | Way | Meaning |
|---|---|---|
| `leonidamp:phone:ready` | server, local | The phone answers |
| `leonidamp:phone:answer` | server, local | A partner's answer to the phone (`phoneAsk`) |
| `leonidamp:phone:homes` | server, local | Asks homes for a page, a waypoint or the locks |
| `leonidamp:phone:bank`, `leonidamp:phone:post`, `leonidamp:phone:bills`, `leonidamp:phone:dispatch` | server, local | Of version 1. The partners still hear them; this phone doesn't need them |
| `leonidamp:phone:status` | server to game | The state of a call, for the core's page |

## Persistence

In the server's database, in tables that start with `phone_`. Numbers, contacts, groups, photos, notes and settings stay; messages, chirps, chats and mail go after `days`.

## Leonida ID and Cloud

One account for each character, made at the first start or later: an @handle nobody else has, a name, a photo, and a passcode of 4 or 6 digits if they like. By @handle people find, message, call, pay and write letters to each other, as far as each one allows it. The passcode is kept as a salted hash; players should still not use a real one. Find people shows a live place only when both agree, and says on the island that somebody can see you.

## Troubleshooting

- "You need a phone and must be free to use it.": no phone item, or the character is down or in handcuffs.
- "Phone storage unavailable.": the database didn't answer. The console says why after `phone database:`.
- The phone is too big or too small, or in the way: Settings > Size and position. For everybody who hasn't chosen: `look.size`, `look.tile` and `look.side` in `config.luau`.
- An app is missing: its partner resource doesn't run, `off` names it, or the player switched it off in Settings > Apps.
- The phone in the hand doesn't show the page: that game can't do it; set it back to "Beside the game" in Settings > Display.

## Testing

`node packaging/tests/leonidamp_simulation/run.mjs --only phone` starts the real server engine with players over the network. `node packaging/phone-demo/serve.mjs` shows the phone in a browser with made-up data. Neither is the game: calls with voice, the camera, the phone in the hand and frame rate have to be tried there.

## Performance considerations

The page is loaded once and rests while the phone is away; only a running timer, alarm or call goes on. The server works when a phone asks, looks at running calls once a second and at due reminders once a minute.

Barlow: SIL Open Font License.
