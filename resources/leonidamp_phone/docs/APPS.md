# LeonidaOS: how an app is made

`ui/os/core.js` (state, server, apps, motion), `ui/os/kit.js` (parts, sheets), `ui/os/input.js` (highlight, keyboard) and `server/core.luau` are the system. Read them once: they are short, and their comments say what each thing takes.

## Page
```js
OS.app({
  id: 'bills', icon: 'bill', tint: '#d9480f', group: 'city',       // group: talk | city | money | tools | play | system
  words: { en: { app: 'Bills', 'why.gone': '...' }, fr: { ... } }, // both languages, always; `app` is the name under the tile
  when: (state) => state.has.bills,                                // shown at all
  open(ctx, params, fresh) { if (fresh) ctx.push({ title: ctx.lang('app'), body(el, api) {...} }); },
  show(ctx) {}, hide(ctx) {}, close(ctx) {},                       // in front again, left, ended
  background: false,                                               // true: is never ended to save memory
  widget: { sizes: ['s', 'm'], draw(el, size) {}, on: ['state'] }, // s = 1 of 2 columns, m = the whole width. Redrawn on these events
});
```
- Screen: `{title, large, right: [{icon, label, run}], body(el, api), foot(el, api), search(text, api), bare, onShow, onHide, onClose, onBack, onNav(dir)}` (`onBack` and `onNav` answer true to keep the press for themselves); `api.update()` draws the body again and keeps the place. `ctx.push/pop/replace`, `ctx.tabs([{id, icon, label, screen}])`.
- `await ctx.ask(op, data)` -> `{ok, data}` or `{ok: false, why, text}`; `await ctx.get(op, data)` shows the reason by itself and gives data or null. `K.load(el, () => ctx.ask('list'), (data, el) => ...)` shows bones, then the data or the reason with "Try again".
- `ctx.on(event, fn)` hears `Phone.push(p, app, event, data)`. `OS.on('push:bills:new', fn)` also while the app is shut.
- `ctx.keep(key, value)`, `ctx.kept(key, other)`: with the character, 4 KB per app, saved by itself.
- `OS.state` {me, money, job, world, has, phone, badges, notices, call}; events of `OS.on`: `state look kept front home apps badge open shut unlocked`.
- `OS.kit` as K: h text icon tile button iconButton once row list card switchRow slider segment field search avatar empty skeleton pill load chart keypad. `OS.sheet confirm prompt menu amount toast`, `OS.money time ago`, `OS.picture(id, 'thumb'|'full')`, `OS.game('waypoint', {x, y, z})`, `OS.sound(name)`, `OS.island.show({id, kind, icon, tint, left, right, progress, until, open})` / `.hide(id)`, `OS.notify({app, title, text, params})`.
- `OS.go('messages', {number})`, `OS.go('phone', {call: number})`, `OS.go('wallet', {to: number})`, `OS.go('maps', {x, y, z, name})`, `OS.go('photos', {pick: fn})`.

## Server
`server/apps/*.luau`. `Phone.app(id, {needs, ask = {op = fn(p, data)}, limit = {op = seconds}, state = fn(p) -> value, badge})`. An `ask` may wait; it returns a value (at most 30 KB as JSON), or `nil, reason, words`. Reason is a word key `why.<reason>`; `words` are shown as they are. Also `Phone.table(sql)` at load, `Phone.hourly(fn)`, `Phone.all/one/run`, `Phone.clean(text, max, long)`, `Phone.number(citizenid)`, `Phone.owner(digits)`, `Phone.preload`, `Phone.notify(citizenid, spec)`, `Phone.push(to, app, event, data)`, `Phone.badge(to, app, n)`, `Phone.island`, `Phone.big`, `Phone.can(p)`, `Phone.open(p, app, params)`, `Phone.lost(p, source)` (calls set it), `Phone.id()`, `Phone.expiry()`.

## Rules
1. The server decides. Everything from a page is checked: type, length, whole numbers, right, distance. Prices go along as `expected` and another one is refused. Money and things only through the core and the resource that owns them. After every wait, `Phone.can(p)` again before something is given or taken.
2. Nothing is invented: no made-up people, prices, news. What the server can't say isn't shown, and an app without its partner isn't there.
3. Text only as text (`K.h`, `textContent`), never `innerHTML` with data. No inline script or outside address.
4. Only `transform` and `opacity` move, through `OS.move` or a CSS transition of at most 480 ms. No loop that runs on, except while something really goes on and is seen. No `backdrop-filter` in apps.
5. Colours from the variables. Dark and light, 4.5:1 for text. Big targets (44 px), text from 15 px. Rounded, calm, roomy: a phone people like to hold. Titles are Barlow Condensed italic, everything else Barlow.
6. Everything works with mouse, highlight keys and controller: use the kit's parts or `<button data-k="...">`. `data-k` is the same after a redraw. `data-first` gets the highlight first.
7. Messages to the page and back are at most 30 KB. Long lists come in pages.

## Island, next thing, ink
- `OS.island.show({id, kind, icon, tint, left, right, title, text, name, photo, progress 0..1, until, since, ring, actions, app, open})`. `until`/`since` = server seconds (OS.now()), counted by the island itself. `title`/`text` = the two lines of the opened card (else left/right). `name`/`photo` = a face instead of the icon. `ring: true` (incoming call) opens the card by itself, is shown beside the game when the phone is away, and ignores do not disturb. `actions: [{icon, label, kind: 'ok'|'danger'|'', run} or {.., ask: [app, op, data]}]`, three at most. `open`: function, app id or {app, params}; else `app`. While the app of an activity is in front it isn't shown twice.
- `OS.next(fn)`: fn() -> {at, title, text, icon, tint, app, params} or null; the soonest is on the home and lock screen ("next thing"). For calendar, alarms, jobs.
- A screen that is dark in the light theme (camera, call): `ink: 'light'` in the screen, or in the app's spec: the clock is white over it.
- A notice of the app in front makes a sound and goes to the list, but no banner.

## Icons
Names in `ui/shell/icons.js`: app back next close check plus minus search edit trash more refresh alert info lock unlock key eye star heart flag pin route compass map home building car bike boat plane garage taxi fuel wrench phone call-in call-out call-missed hangup mute speaker keypad voicemail message chat send people person person-add mail bell bell-off camera photo flip video mic music play pause stop next-track previous-track bird reply share link attach download upload wallet bank cash card receipt bill transfer deposit chart coins store tag cart box gift briefcase badge shield siren medic fire heartbeat pill temperature drop food moon sun cloud rain storm fog wind snow clock alarm timer stopwatch calendar note list checklist calculator divide multiply equals percent erase shift enter globe palette wallpaper text-size motion brightness volume vibrate wifi signal bolt battery settings grid widgets game dice trophy puzzle radio id gavel swords leaf hand-off folder repost hash fold unfold dot.

## For other resources
`call("leonidamp_phone", "notify", citizenid, {app, title, text})`, `addApp`, `removeApp`, `hasApp`, `island`, `open`, `number`, `owner`, `hasPhone`: see the end of `server/core.luau`.

## Time
The owner's rule: the phone always shows the time of the game. `OS.time(t)` gives the city's clock at the moment `t` (unix seconds), also for what is past; with day parts the day is the real one. `OS.ago(t)` for lists ("5 min", "3 h", "Mon"). For what is ahead say how long: `OS.until(t)` ("in 45 min"); an hour of the city's clock only within the next half day of the city. Only what people arrange outside the game (Calendar, Reminders, family dates, an alarm in one's own time) is real time: `OS.time(t, {..., real: true})` with the words `OS.say('realTime')` beside it.
