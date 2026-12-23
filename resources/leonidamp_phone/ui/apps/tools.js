// Clock, calculator, calendar, notes, reminders, weather, compass and tips. The server keeps what is written down and tells
// what is due (server/apps/tools.luau); the timer and the stopwatch are this page's own and go on while the phone is away.
'use strict';
(() => {
  const K = OS.kit, { h, s, icon } = K, arr = OS.arr;
  // What a person marks things with: red, white, grey, striped. Older things have a number up to 7: the four again.
  const mark_ = (i) => `tl-m${(Number(i) || 0) % 4}`, swatch = (i) => h('i', { class: `tl-sw ${mark_(i)}` });
  if (OS.icons) OS.icons.tack ??= { line: 'M9 3.8h6l-.9 6.2 3.4 3v2h-11v-2l3.4-3zM12 15v5.6' };
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
  const pad2 = (n) => String(n).padStart(2, '0');
  const dayOf = (t) => { const d = new Date(t * 1000); d.setHours(0, 0, 0, 0); return d; };
  const secs = (d) => Math.floor(d.getTime() / 1000);
  const addDays = (d, n) => { const e = new Date(d); e.setDate(e.getDate() + n); return e; };
  const sameDay = (a, b) => a.toDateString() === b.toDateString();
  const say = (d, opts) => new Intl.DateTimeFormat(OS.state.lang, opts).format(d);
  const cap = (t) => t.charAt(0).toLocaleUpperCase(OS.state.lang) + t.slice(1);
  // An hour and a minute as the clock at the top writes them. Whose they are: the city's, unless OS.say('realTime') stands beside.
  const clk = (hour, minute) => `${pad2(hour)}:${pad2(minute)}`;
  const own = (cls = '') => h('span', { class: `tl-own ${cls}`.trim() }, icon('person'), OS.say('realTime'));
  const tz = () => -new Date().getTimezoneOffset();
  // "Today", "Tomorrow", "Tue 23 Dec"
  const dayName = (d) => { const t = dayOf(OS.now()), n = Math.round((dayOf(secs(d)) - t) / 864e5); return n === 0 ? OS.sayIn('calendar', 'today') : n === 1 ? OS.sayIn('calendar', 'tomorrow') : n === -1 ? OS.sayIn('calendar', 'yesterday') : cap(say(d, { weekday: 'short', day: 'numeric', month: 'short', ...(d.getFullYear() !== t.getFullYear() && { year: 'numeric' }) })); };
  // Turns by the short way round, however often.
  const turn = (e, deg) => { const was = e._deg ?? deg; e._deg = was + ((((deg - was) % 360) + 540) % 360) - 180; e.style.transform = `rotate(${e._deg.toFixed(2)}deg)`; };

  // A list that comes in pages, as one.
  async function every(app, op, data = {}) {
    const items = [];
    for (let from = 1; from;) {
      const r = await OS.ask(app, op, { ...data, from });
      if (!r.ok) return r;
      items.push(...arr(r.data?.items));
      from = r.data?.more;
      if (from) await sleep(90);
    }
    return { ok: true, data: items };
  }
  // beat() again and again, but only while this screen is looked at (and `when` says so): not a moment longer.
  // api.look() after something began or ended.
  function seen(id, ms, screen, beat, when) {
    let t = 0, api = null, shown = false, offs = [];
    const ok = () => shown && OS.state.open && !OS.state.locked && (OS.front() === id || OS.pair()?.includes(id)) && api.el.isConnected && (!when || when());
    const look = () => {
      if (api && !api.el.isConnected) return end();
      const go = ok();
      if (go) OS.safe(beat, api);
      if (go && !t) t = setInterval(() => (ok() ? OS.safe(beat, api) : look()), ms); else if (!go && t) { clearInterval(t); t = 0; }
    };
    const end = () => { shown = false; clearInterval(t); t = 0; for (const f of offs.splice(0)) f(); };
    const { onShow, onHide, onClose } = screen;
    return Object.assign(screen, {
      onShow(a) { api = a; (a.looks ??= new Set()).add(look); a.look = () => { for (const f of a.looks) f(); }; shown = true; if (!offs.length) offs = ['front', 'open', 'shut', 'unlocked', 'form', 'pair'].map((e) => OS.on(e, look)); OS.safe(onShow, a); look(); },
      onHide(a) { shown = false; look(); OS.safe(onHide, a); }, onClose(a) { end(); OS.safe(onClose, a); },
    });
  }
  // Two panes and nothing at the right yet: this belongs there until somebody presses something else.
  function fillPane(id, push) { const run = OS.running.get(id); if (!run?.panes || run.stack.length !== 1) return; run.from = null; push(); run.auto = true; }
  // Draws again, and what stayed glides to its new place.
  function flip(el, draw) {
    const was = new Map([...el.querySelectorAll('[data-flip]')].map((e) => [e.dataset.flip, e.getBoundingClientRect().top]));
    draw();
    const k = OS.scale();
    for (const e of el.querySelectorAll('[data-flip]')) { const y = was.get(e.dataset.flip), d = y === undefined ? 0 : (y - e.getBoundingClientRect().top) / k; if (y === undefined) OS.move(e, { opacity: '1' }, { from: { opacity: '0' }, ms: 260 }); else if (Math.abs(d) > 1) OS.move(e, { transform: 'translateY(0)' }, { from: { transform: `translateY(${d}px)` }, ms: 420 }); }
  }

  // ------------------------------------------------------------------ parts of these apps
  // A drum of numbers: drag, mouse wheel, a press above or below; left and right turn it, Enter goes to the next one.
  function drum({ min = 0, max, value, label, unit, show = pad2, change, wide }) {
    const strip = h('span', { class: 'tl-strip' }), n = max - min + 1, H = 50;
    const e = h('div', { class: `tl-drum${wide ? ' wide' : ''}`, tabindex: 0, role: 'spinbutton', 'aria-label': label, 'aria-valuemin': min, 'aria-valuemax': max, 'data-k': `drum-${label}`, 'data-slide': '' }, strip, h('small', { 'aria-hidden': 'true' }, unit ?? label));
    const wrap = (v) => ((((v - min) % n) + n) % n) + min;
    const draw = () => { strip.replaceChildren(...[-2, -1, 0, 1, 2].map((i) => h('b', { class: i ? '' : 'on' }, show(wrap(value + i))))); e.setAttribute('aria-valuenow', value); e.setAttribute('aria-valuetext', show(value)); };
    const set = (v, from = 0) => { const was = value; value = wrap(v); draw(); if (from) OS.move(strip, { transform: 'translateY(0px)' }, { from: { transform: `translateY(${from}px)` }, ms: 200, ease: OS.EASE.out }); if (value !== was) OS.safe(change, value); };
    let at = 0, last = 0;
    OS.drag(e, { start: () => { at = value; return true; }, move: (dx, dy) => { strip._move?.cancel(); const k = Math.round(dy / H); set(at - k); strip.style.transform = `translateY(${dy - k * H}px)`; }, end: (dx, dy, vx, vy, went) => { if (went) { const more = Math.round(-vy * 3.2); if (more) set(value + more, more * -14); OS.move(strip, { transform: 'translateY(0px)' }, { ms: 240 }); } } });
    // Enter goes on to the drum beside: left and right turn this one.
    e.addEventListener('click', (ev) => { if (!ev.detail) { const all = [...e.parentNode.children]; OS.focus.mark(all[(all.indexOf(e) + 1) % all.length]); return; } const r = e.getBoundingClientRect(), y = (ev.clientY - r.top) / r.height; if (y < 0.36) set(value - 1, -H); else if (y > 0.64) set(value + 1, H); });
    e.addEventListener('wheel', (ev) => { ev.preventDefault(); ev.stopPropagation(); if (ev.timeStamp - last < 28) return; last = ev.timeStamp; set(value + Math.sign(ev.deltaY), Math.sign(ev.deltaY) * H); }, { passive: false });
    e.step = (d) => set(value + d, d * H);
    draw();
    return Object.assign(e, { get: () => value });
  }
  const timeDrums = (hour, minute, change) => { const v = [hour, minute], T = (k) => OS.sayIn('clock', k); return h('div', { class: 'tl-drums' }, drum({ max: 23, value: hour, label: T('hours'), unit: 'h', change: (x) => { v[0] = x; change(...v); } }), drum({ max: 59, value: minute, label: T('mins'), change: (x) => { v[1] = x; change(...v); } })); };
  const tints = (at, change) => h('div', { class: 'tl-tints', role: 'radiogroup' }, ...[0, 1, 2, 3].map((i) => h('button', { class: `tl-tint ${mark_(i)}`, role: 'radio', 'aria-checked': String(i === at % 4), 'aria-label': OS.sayIn('calendar', `mark${i}`), 'data-k': `tint-${i}`, onclick: (e) => { for (const b of e.currentTarget.parentNode.children) b.setAttribute('aria-checked', String(b === e.currentTarget)); change(i); } }, icon('check'))));
  const first = () => (OS.state.lang === 'en' ? 0 : 1); // the week begins on Sunday or on Monday
  // The days of a month: buttons that the highlight walks over. mark(date) -> up to three marks
  function month(date, { pick, on, mark }) {
    const y = date.getFullYear(), m = date.getMonth(), start = new Date(y, m, 1), skip = (start.getDay() - first() + 7) % 7, n = new Date(y, m + 1, 0).getDate(), today = new Date(OS.now() * 1000), cells = [];
    for (let i = 0; i < 42; i++) {
      const d = new Date(y, m, i - skip + 1), other = d.getMonth() !== m;
      if (i >= skip + n && i % 7 === 0) break;
      const dots = mark?.(d) ?? [];
      cells.push(h('button', { class: `tl-day${other ? ' other' : ''}${sameDay(d, today) ? ' today' : ''}`, 'aria-pressed': String(!!on && sameDay(d, on)), 'aria-label': say(d, { weekday: 'long', day: 'numeric', month: 'long' }), 'data-k': `d-${d.getMonth()}-${d.getDate()}`, 'data-first': !!on && sameDay(d, on), onclick: () => pick(d) }, h('b', {}, String(d.getDate())), h('i', {}, ...dots.slice(0, 3).map((c) => h('u', { class: mark_(c) })))));
    }
    return h('div', { class: 'tl-month' }, ...cells);
  }
  const weekdays = () => h('div', { class: 'tl-week', 'aria-hidden': 'true' }, ...Array.from({ length: 7 }, (_, i) => h('span', {}, say(new Date(2024, 0, 7 + i + first()), { weekday: 'short' }).replace('.', '').slice(0, 3))));
  // Asks for a day -> Date, or undefined
  const askDay = (at) => { let show = new Date(at); return OS.sheet({ title: OS.sayIn('calendar', 'day'), body: (el, api) => { const go = (n) => { show = new Date(show.getFullYear(), show.getMonth() + n, 1); api.update(); }; el.append(h('div', { class: 'tl-mon-head' }, K.iconButton('back', OS.sayIn('calendar', 'before'), () => go(-1)), h('b', {}, cap(say(show, { month: 'long', year: 'numeric' }))), K.iconButton('next', OS.sayIn('calendar', 'after'), () => go(1))), weekdays(), month(show, { on: at, pick: (d) => api.close(d) })); } }); };
  // Asks for a time -> [hour, minute], or undefined
  const askTime = (hour, minute) => { let v = [hour, minute]; return OS.sheet({ title: OS.sayIn('calendar', 'time'), body: (el) => el.append(timeDrums(hour, minute, (...x) => { v = x; }), own()), actions: (api) => [K.button(OS.say('done'), () => api.close(v), { kind: 'main' })] }); };

  // ------------------------------------------------------------------ the city's clock and sky
  // The clock itself is the core's (OS.time); the sky comes from the server.
  const city = (() => {
    let world = null, told = null, sky = {};
    const known = () => Number.isFinite(OS.state.world?.hour), pace = () => OS.state.world?.minute_ms ?? sky.ms ?? 0;
    const text = () => (known() ? OS.cityTime(Date.now() / 1000 + OS.state.skew) : '--:--');
    const now = () => { if (!known()) return null; const [a, b] = text().split(':'); return Number(a) * 60 + Number(b); };
    const hear = (w) => { if (!w || typeof w !== 'object' || w === told) return; told = sky = w; OS.state.world.weather = w.weather; };
    OS.on('state', () => { hear(OS.state.weather); if (OS.state.world === world) return; world = OS.state.world ??= {}; world.weather ??= sky.weather; });
    OS.on('push:weather:now', (w) => { OS.state.weather = w; hear(w); OS.fire('tools:sky'); });
    const KNOWN = ['sunny', 'clear', 'clouds', 'overcast', 'fog', 'drizzle', 'rain', 'thunder', 'hurricane'];
    return { now, sky: () => sky, weather: (w = OS.state.world?.weather ?? sky.weather) => (KNOWN.includes(w) ? w : null), text,
      // An hour ahead by the city's clock, while it is less than half a round away; null: say how long instead.
      ahead: (at) => { const ms = pace(); return known() && ms > 0 && ((at - OS.now()) * 1000) / ms < 720 ? OS.time(at) : null; } };
  })();

  // ================================================================== clock
  const C = (k, f) => OS.sayIn('clock', k, f);
  // ---- what rings: an alarm of the server or this page's timer. Heard with the phone away too.
  const ringing = (() => {
    let it = null, sheet = null, t = 0, n = 0;
    const noise = () => { if (OS.pref('sounds')) OS.game('sound', { name: 'alarm' }); if (++n >= 14) return stop(); t = setTimeout(noise, 2400); };
    function stop() { if (!it) return; clearTimeout(t); it = null; OS.island?.hide('ring'); const x = sheet; sheet = null; x?.close('stop'); }
    async function show() {
      if (!it || sheet || !OS.state.open) return;
      const me = it;
      const got = await OS.sheet({ title: C(me.timer ? 'timer' : 'alarm'), body: (el, api) => { sheet = api; el.append(h('div', { class: 'tl-ring' }, h('span', { class: 'tl-bell' }, icon(me.timer ? 'timer' : 'alarm')), h('strong', {}, me.big), me.text && h('p', { dir: 'auto' }, me.text), me.own && own()), h('div', { class: 'tl-two' }, K.button(me.timer ? C('minuteMore') : C('snooze'), () => api.close('again'), { k: 'again' }), Object.assign(K.button(C('stop'), () => api.close('stop'), { kind: 'main', k: 'stop' })))); el.querySelector('[data-k=stop]').dataset.first = ''; } });
      if (it !== me) return;
      sheet = null; stop();
      if (got !== 'again') return;
      if (me.timer) return timer.start(60, me.text);
      const r = await OS.ask('clock', 'snooze', { id: me.id });
      OS.toast(r.ok ? C('snoozed') : OS.why('clock', r), r.ok ? 'ok' : 'error');
    }
    OS.on('open', () => setTimeout(show, 650));
    OS.on('reset', stop);
    return { stop, show, is: () => !!it, start(what) { stop(); it = what; n = 0; noise(); OS.island?.show({ id: 'ring', kind: 'timer', app: 'clock', icon: what.timer ? 'timer' : 'alarm', right: what.big, title: what.text || C(what.timer ? 'timerDone' : 'alarm'), open: { app: 'clock', params: { ring: 1 } }, actions: [{ icon: 'close', label: C('stop'), kind: 'danger', run: stop }] }); show(); } };
  })();
  OS.on('push:clock:ring', (d) => { ringing.start({ id: d.id, big: clk(d.h, d.m), text: d.label, own: !d.city }); alarms.stale = true; OS.fire('tools:clock'); });

  // ---- the timer: kept with the character, one wait until its end
  const endsText = (v) => { const at = city.ahead(v.until); return at ? C('endsAt', { t: at }) : cap(OS.until(v.until)); };
  const timer = (() => {
    let wait = 0, armed = null;
    const get = () => OS.state.kept.clock?.timer ?? null;
    const left = () => { const v = get(); return !v ? 0 : v.left ?? Math.max(0, v.until - (Date.now() / 1000 + OS.state.skew)); };
    function arm() {
      const v = get(), key = v ? `${v.until}` : null;
      if (key === armed && v?.until) return;
      clearTimeout(wait); armed = key;
      if (!v?.until) { OS.island?.hide('timer'); return; }
      const ms = left() * 1000;
      if (ms <= 0 && OS.now() - v.until > 600) { set(null); return; } // it ended long ago, while they were away
      OS.island?.show({ id: 'timer', kind: 'timer', app: 'clock', icon: 'timer', until: v.until, title: v.label || C('timer'), text: city.ahead(v.until) ? endsText(v) : undefined, open: { app: 'clock', params: { tab: 'timer' } } });
      wait = setTimeout(end, ms);
    }
    function set(v) { OS.keep('clock', 'timer', v); arm(); OS.fire('tools:clock'); }
    function end() {
      const v = get(); set(null);
      const total = span(v.total);
      if (!OS.state.open) OS.notify?.({ app: 'clock', title: C('timerDone'), text: v.label || total, params: { ring: 1 }, brief: true });
      ringing.start({ timer: true, big: total, text: v.label });
    }
    OS.on('kept', (id, key) => { if (id === 'clock' && key === undefined) arm(); });
    OS.on('state', arm);
    OS.on('reset', () => { clearTimeout(wait); armed = null; });
    return { get, left, start: (total, label) => set({ total, until: Math.ceil(Date.now() / 1000 + OS.state.skew + total), label: label || undefined }), pause: () => { const v = get(); if (v?.until) set({ total: v.total, left: left(), label: v.label }); }, go: () => { const v = get(); if (v?.left) set({ total: v.total, until: Math.ceil(Date.now() / 1000 + OS.state.skew + v.left), label: v.label }); }, more: (n) => { const v = get(); if (v) set(v.until ? { ...v, total: v.total + n, until: v.until + n } : { ...v, total: v.total + n, left: v.left + n }); }, off: () => set(null) };
  })();
  // 90 -> "1:30"
  const span = (t) => { t = Math.max(0, Math.ceil(t - 0.001)); const a = Math.floor(t / 3600), b = Math.floor((t % 3600) / 60), c = t % 60; return a ? `${a}:${pad2(b)}:${pad2(c)}` : `${b}:${pad2(c)}`; };

  // ---- the stopwatch: {at: began (ms), acc: ms before that, laps: [ms at each lap]}
  const watch = { get: () => OS.state.kept.clock?.watch ?? null, set: (v) => OS.keep('clock', 'watch', v), ms: () => { const v = watch.get(); return v ? v.acc + (v.at ? Date.now() - v.at : 0) : 0; } };
  const lapText = (ms) => { const c = Math.floor(ms / 10), m = Math.floor(c / 6000); return `${m >= 60 ? `${Math.floor(m / 60)}:${pad2(m % 60)}` : pad2(m)}:${pad2(Math.floor(c / 100) % 60)}.${pad2(c % 100)}`; };

  // ---- the dial. draw(el, minutes, seconds)
  function dial(size = 'big') {
    const hand = (cls, len, back) => s('g', { class: `tl-hand ${cls}` }, s('line', { x1: 0, y1: back, x2: 0, y2: -len }));
    const hh = hand('hh', 84, 0), mm = hand('mm', 128, 0), ss = hand('ss', 138, 26);
    const ticks = Array.from({ length: 60 }, (_, i) => s('line', { class: i % 5 ? '' : 'five', x1: 0, x2: 0, y1: -158, y2: i % 5 ? -151 : -144, transform: `rotate(${i * 6})` }));
    const nums = Array.from({ length: 12 }, (_, i) => { const a = ((i + 1) * Math.PI) / 6, t = s('text', { x: Math.sin(a) * 122, y: -Math.cos(a) * 122 + 11 }); t.textContent = i + 1; return t; });
    const e = h('div', { class: `tl-dial ${size}` }, s('svg', { viewBox: '-170 -170 340 340', 'aria-hidden': 'true' }, s('circle', { class: 'face', r: 168 }), ...(size === 'big' ? ticks : ticks.filter((_, i) => i % 5 === 0)), ...(size === 'big' ? nums : []), hh, mm, size === 'big' && ss, s('circle', { class: 'nut', r: size === 'big' ? 8 : 12 })));
    e.set = (min, sec) => { turn(hh, min / 2); turn(mm, (min % 60) * 6); ss.style.opacity = sec === undefined ? 0 : 1; if (sec !== undefined) turn(ss, sec * 6); e.classList.toggle('night', min < 360 || min >= 1170); };
    return e;
  }
  const later = () => { const a = OS.state.clock?.next, v = timer.get(); return v ? { icon: 'timer', title: v.label || C('timer'), right: v.until ? city.ahead(v.until) ?? OS.until(v.until) : C('paused'), k: 'next', run: () => OS.go('clock', { tab: 'timer' }) } : a ? { icon: 'alarm', title: a.label || C('alarm'), sub: a.city ? null : OS.say('realTime'), right: clk(a.h, a.m), k: 'next', run: () => OS.go('clock', { tab: 'alarm' }) } : { icon: 'alarm', title: C('noNext'), k: 'next', run: () => OS.go('clock', { tab: 'alarm' }) }; };
  // The dial with both times under it. In the tabs beside the first it is only there when the app is wide.
  let faceAt = 'city'; // each time the app comes up it is the city's clock
  function facePart() {
    const d = dial(), one = h('b'), two = h('b'), oneT = h('span'), twoT = h('span'), k = () => faceAt;
    const seg = K.segment([{ id: 'city', label: C('cityTime') }, { id: 'here', label: C('myTime') }], k(), (v) => { faceAt = v; paint(); });
    const el = h('div', { class: 'tl-face' }, seg, d, h('div', { class: 'tl-times' }, h('div', {}, oneT, one), h('div', {}, twoT, two)));
    function paint() {
      const now = new Date(OS.now() * 1000), c = city.now(), hereText = clk(now.getHours(), now.getMinutes()), inCity = k() === 'city' && c !== null;
      if (inCity) d.set(c); else d.set(now.getHours() * 60 + now.getMinutes() + now.getSeconds() / 60, now.getSeconds());
      const w = city.weather(); one.textContent = inCity ? city.text() : hereText; two.textContent = inCity ? w ? OS.sayIn('weather', w) : cap(say(now, { weekday: 'long' })) : city.text(); two.classList.toggle('word', inCity);
      oneT.textContent = inCity ? C('viceCity') : `${cap(OS.say('realTime'))} · ${say(now, { day: 'numeric', month: 'short' })}`;
      twoT.textContent = inCity ? w ? OS.appName('weather') : cap(say(now, { day: 'numeric', month: 'long' })) : C('cityTime');
    }
    paint();
    return { el, paint };
  }
  // Every tab: the face at the left (wide), its own things at the right.
  function withFace(screen, own) {
    const { body } = screen; let f = null;
    return seen('clock', 500, Object.assign(screen, { body(el, api) { f = facePart(); const main = h('div', { class: 'tl-main' }); el.classList.add('tl-ck'); el.classList.toggle('own', !!own); el.append(f.el, main); OS.safe(body, main, api); } }), () => f.el.offsetWidth && f.paint());
  }
  const face = () => { let off; return withFace({
    title: () => C('app'), onClose: () => off?.(),
    body(el) { const draw = () => el.replaceChildren(K.list([later()], { title: C('coming') }), h('section', { class: 'group' }, h('h2', { class: 'group-t' }, C('quick')), presets(8))); draw(); off?.(); off = OS.on('tools:clock', () => el.isConnected && draw()); },
  }, true); };
  const presets = (n) => h('div', { class: 'tl-presets' }, ...[60, 180, 300, 600, 900, 1200, 1800, 3600].slice(0, n).map((x) => h('button', { 'data-k': `pre-${x}`, onclick: () => { timer.start(x); OS.go('clock', { tab: 'timer' }); } }, h('b', {}, String(x < 3600 ? x / 60 : x / 3600)), h('span', {}, x < 3600 ? 'min' : 'h'))));

  // ---- alarms
  const alarms = { list: null, stale: true };
  const daysText = (a) => { const d = arr(a.days); if (a.city) return d.length ? C('everyCityDay') : C('nextCityDay'); if (!d.length) return a.on && a.at > 0 ? dayName(new Date(a.at * 1000)) : C('onceOnly'); if (d.length === 7) return C('everyDay'); const k = [...d].sort().join(); if (k === '1,2,3,4,5') return C('weekdays'); if (k === '0,6') return C('weekend'); return Array.from({ length: 7 }, (_, i) => (i + first()) % 7).filter((i) => d.includes(i)).map((i) => cap(say(new Date(2024, 0, 7 + i), { weekday: 'short' }).replace('.', ''))).join(' '); };
  const tellClock = () => { const now = OS.now(); let best = null; for (const a of alarms.list ?? []) if ((a.at > now || (a.at < 0 && a.on)) && (!best || (a.at > 0 && (best.at < 0 || a.at < best.at)))) best = a; OS.state.clock = { ...OS.state.clock, next: best }; OS.fire('tools:clock'); };
  async function saveAlarm(a) { const r = await OS.ask('clock', 'save', { ...a, tz: tz() }); if (!r.ok) { OS.toast(OS.why('clock', r), 'error'); return null; } const i = alarms.list.findIndex((x) => x.id === r.data.id); if (i < 0) alarms.list.push(r.data); else alarms.list[i] = r.data; tellClock(); return r.data; }
  function editAlarm(a, done) {
    const old = !!a?.id, now = new Date(OS.now() * 1000), c = city.now(), v = a ? { ...a, days: [...arr(a.days)] } : { h: ((c === null ? now.getHours() : Math.floor(c / 60)) + 1) % 24, m: 0, label: '', days: [], city: true, on: true };
    return OS.sheet({
      title: C(old ? 'editAlarm' : 'newAlarm'),
      body: (el, api) => {
        const label = K.field({ value: v.label, placeholder: C('label'), max: 40, change: (t) => { v.label = t; } });
        const days = v.city ? K.list([K.switchRow({ icon: 'refresh', title: C('everyCityDay'), on: v.days.length > 0, change: (on) => { v.days = on ? [0, 1, 2, 3, 4, 5, 6] : []; } })], { note: C('cityNote') })
          : h('section', { class: 'group' }, h('h2', { class: 'group-t' }, C('repeat')), h('div', { class: 'tl-days' }, ...Array.from({ length: 7 }, (_, i) => (i + first()) % 7).map((i) => h('button', { class: 'tl-dow', 'aria-pressed': String(v.days.includes(i)), 'aria-label': say(new Date(2024, 0, 7 + i), { weekday: 'long' }), 'data-k': `dow-${i}`, onclick: (e) => { const on = !v.days.includes(i); v.days = on ? [...v.days, i] : v.days.filter((x) => x !== i); e.currentTarget.setAttribute('aria-pressed', String(on)); } }, cap(say(new Date(2024, 0, 7 + i), { weekday: 'narrow' }))))));
        el.append(timeDrums(v.h, v.m, (x, y) => { v.h = x; v.m = y; }), K.segment([{ id: 'city', label: C('cityTime') }, { id: 'here', label: C('myTime') }], v.city ? 'city' : 'here', (x) => { v.city = x === 'city'; v.days = []; api.update(); }), days, label);
        if (old) el.append(K.button(C('deleteAlarm'), K.once(async () => { const r = await OS.ask('clock', 'delete', { id: v.id }); if (!r.ok) return OS.toast(OS.why('clock', r), 'error'); alarms.list = alarms.list.filter((x) => x.id !== v.id); tellClock(); api.close(); done(); }), { kind: 'danger', icon: 'trash', wide: true }));
      },
      actions: (api) => [K.button(OS.say('save'), K.once(async () => { const { id, h: hour, m, label, days, city: c } = v; if (await saveAlarm({ id, h: hour, m, label, days, city: c, on: true })) { api.close(); done(); } }), { kind: 'main' })],
    });
  }
  const alarmTab = () => withFace({
    title: () => C('alarm'), right: [{ icon: 'plus', label: () => C('newAlarm'), run: () => alarms.list && editAlarm(null, () => alarms.redraw?.()) }],
    onClose() { alarms.redraw = null; },
    body(el, api) {
      const box = h('div', { class: 'group' });
      el.append(box);
      const draw = (list, into = box) => {
        alarms.redraw = () => { if (box.isConnected) flip(box, () => { box.replaceChildren(); draw(alarms.list); }); };
        if (!list.length) return into.append(K.empty('alarm', C('noAlarms'), C('noAlarmsSub'), K.button(C('newAlarm'), () => editAlarm(null, alarms.redraw), { kind: 'main', icon: 'plus' })));
        for (const a of [...list].sort((x, y) => x.h * 60 + x.m - y.h * 60 - y.m)) {
          const sw = K.toggle(a.on || a.at > 0, async (on, undo) => { const r = await saveAlarm({ ...a, on }); if (!r) undo(); alarms.redraw?.(); }, `${clk(a.h, a.m)} ${a.label}`);
          into.append(h('div', { class: `card tl-alarm${a.on || a.at > 0 ? '' : ' off'}`, 'data-flip': a.id }, h('button', { 'data-k': `al-${a.id}`, onclick: () => editAlarm(a, alarms.redraw) }, h('b', {}, clk(a.h, a.m)), h('span', { dir: 'auto' }, [!a.on && a.at > 0 ? C('snoozing') : daysText(a), a.label].filter(Boolean).join(' · ')), !a.city && own()), sw));
        }
      };
      if (alarms.list && !alarms.stale) draw(alarms.list);
      else K.load(box, () => every('clock', 'list'), (d) => { alarms.list = d; alarms.stale = false; draw(d); tellClock(); }, 3);
    },
  });

  // ---- stopwatch
  const watchTab = () => {
    let big, laps, bar;
    const drawBar = (api) => {
      const v = watch.get(), on = !!v?.at;
      bar.replaceChildren(
        K.button(on || !v ? C('lap') : C('reset'), () => { const w = watch.get(); if (w?.at) { if (arr(w.laps).length < 99) watch.set({ ...w, laps: [...arr(w.laps), Math.floor(watch.ms())] }); } else watch.set(null); drawLaps(); drawBar(api); api.look(); }, { disabled: !v, k: 'lap' }),
        K.button(on ? C('stop') : v ? C('goOn') : C('start'), () => { const w = watch.get(); watch.set(w?.at ? { acc: Math.floor(watch.ms()), laps: arr(w.laps) } : { at: Date.now(), acc: w?.acc ?? 0, laps: arr(w?.laps) }); drawBar(api); api.look(); }, { kind: on ? 'danger' : 'main', k: 'go' }));
      bar.lastChild.dataset.first = '';
      OS.focus.keep();
    };
    const drawLaps = () => {
      const all = arr(watch.get()?.laps), each = all.map((t, i) => t - (all[i - 1] ?? 0)), fast = Math.min(...each), slow = Math.max(...each);
      laps.replaceChildren(...(all.length ? [K.list(each.map((t, i) => K.row({ title: C('lapN', { n: i + 1 }), right: h('span', { class: all.length > 1 && t === fast ? 'tl-fast' : all.length > 1 && t === slow ? 'tl-slow' : '' }, lapText(t)) })).reverse())] : []));
    };
    return seen('clock', 47, withFace({
      title: () => C('stopwatch'), onShow: (api) => setTimeout(() => api.paint()),
      body(el, api) { big = h('div', { class: 'tl-watch' }); laps = h('div', { class: 'tl-laps' }); bar = h('div', { class: 'tl-two' }); el.append(big, bar, laps); api.paint = () => { big.textContent = lapText(watch.ms()); }; api.paint(); drawLaps(); drawBar(api); },
    }), (api) => api.paint(), () => !!watch.get()?.at);
  };

  // ---- timer
  const timerTab = () => {
    let num, end, ticks = [], kind = null;
    const draw = (api) => { const v = timer.get(), k = v ? (v.until ? 'on' : 'held') : 'off'; if (k !== kind || !api.body.contains(num ?? null)) { kind = k; api.update(); } };
    const screen = seen('clock', 250, withFace({
      title: () => C('timer'), onClose: () => screen.off?.(),
      body(el, api) {
        screen.off?.(); screen.off = OS.on('tools:clock', () => { draw(api); api.look?.(); });
        const v = timer.get(); kind = v ? (v.until ? 'on' : 'held') : 'off';
        if (!v) {
          const last = OS.state.kept.clock?.last ?? 300, t = [Math.floor(last / 3600), Math.floor((last % 3600) / 60), last % 60];
          const go = K.button(C('start'), () => { const n = t[0] * 3600 + t[1] * 60 + t[2]; OS.keep('clock', 'last', n); timer.start(n); }, { kind: 'main', wide: true, k: 'go' }), ok = () => { go.disabled = !(t[0] || t[1] || t[2]); };
          el.append(h('div', { class: 'tl-drums' }, drum({ max: 23, value: t[0], label: C('hours'), unit: 'h', show: String, change: (x) => { t[0] = x; ok(); } }), drum({ max: 59, value: t[1], label: C('mins'), change: (x) => { t[1] = x; ok(); } }), drum({ max: 59, value: t[2], label: C('secs'), unit: 's', change: (x) => { t[2] = x; ok(); } })), go,
            h('section', { class: 'group' }, h('h2', { class: 'group-t' }, C('quick')), presets(8)));
          ok(); num = null; return;
        }
        ticks = Array.from({ length: 60 }, (_, i) => s('line', { x1: 0, x2: 0, y1: -160, y2: -138, transform: `rotate(${i * 6})` }));
        num = h('b', {}); end = h('span', {});
        el.append(h('div', { class: `tl-count${v.until ? '' : ' held'}` }, s('svg', { viewBox: '-170 -170 340 340', 'aria-hidden': 'true' }, ...ticks), h('div', {}, v.label && h('small', { dir: 'auto' }, v.label), num, end)),
          h('div', { class: 'tl-two' }, K.button(OS.say('cancel'), () => timer.off(), { k: 'off' }), K.button(v.until ? C('pause') : C('goOn'), () => (v.until ? timer.pause() : timer.go()), { kind: v.until ? 'danger' : 'main', k: 'go' })),
          h('div', { class: 'tl-two three' }, ...[60, 300, 600].map((n) => K.button(`+${n / 60} min`, () => timer.more(n), { k: `more-${n}` }))));
        api.paint = () => { const w = timer.get(); if (!w) return; const l = timer.left(), part = l / w.total; num.textContent = span(l); num.classList.toggle('long', l > 3599); end.textContent = w.until ? endsText(w) : C('paused'); ticks.forEach((e, i) => { e.style.opacity = i / 60 < part ? 1 : 0.14; }); };
        api.paint();
      },
    }), (api) => api.paint?.(), () => !!timer.get()?.until);
    return screen;
  };
  OS.app({
    id: 'clock', icon: 'clock', group: 'tools', background: true, split: false,
    words: {
      en: { app: 'Clock', cityTime: 'City time', myTime: 'My time', other: 'My time', viceCity: 'Leonida', alarm: 'Alarm', stopwatch: 'Stopwatch', timer: 'Timer', hours: 'hours', mins: 'min', secs: 'sec', newAlarm: 'New alarm', editAlarm: 'Edit alarm', deleteAlarm: 'Delete alarm', label: 'What is it for?', repeat: 'Repeat', everyCityDay: 'Every city day', nextCityDay: 'Next time in the city', everyDay: 'Every day', weekdays: 'Weekdays', weekend: 'Weekends', onceOnly: 'Once', cityNote: 'A day in the city is shorter than yours. It rings while you are in the city.',
        noAlarms: 'No alarms', noAlarmsSub: 'Set one by the city’s clock or by your own. It rings with the phone in your pocket too.', snooze: 'In 9 minutes', snoozed: 'It rings again in 9 minutes.', snoozing: 'Snoozing', stop: 'Stop', start: 'Start', goOn: 'Go on', pause: 'Pause', paused: 'Paused', lap: 'Lap', lapN: 'Lap {n}', reset: 'Reset', quick: 'Quick timer', coming: 'Next', endsAt: 'Ends at {t}', timerDone: 'Time is up', minuteMore: 'One more minute', noNext: 'No alarm' },
      fr: { app: 'Horloge', cityTime: 'Heure de la ville', myTime: 'Mon heure', other: 'Mon heure', viceCity: 'Leonida', alarm: 'Réveil', stopwatch: 'Chrono', timer: 'Minuteur', hours: 'heures', mins: 'min', secs: 's', newAlarm: 'Nouveau réveil', editAlarm: 'Modifier le réveil', deleteAlarm: 'Supprimer le réveil', label: 'C’est pour quoi ?', repeat: 'Répéter', everyCityDay: 'Chaque jour de la ville', nextCityDay: 'La prochaine fois en ville', everyDay: 'Tous les jours', weekdays: 'En semaine', weekend: 'Le week-end', onceOnly: 'Une fois', cityNote: 'Un jour en ville est plus court que le vôtre. Il sonne tant que vous êtes en ville.',
        noAlarms: 'Aucun réveil', noAlarmsSub: 'Réglez-en un sur l’heure de la ville ou sur la vôtre. Il sonne aussi quand le téléphone est rangé.', snooze: 'Dans 9 minutes', snoozed: 'Il sonnera de nouveau dans 9 minutes.', snoozing: 'En pause', stop: 'Arrêter', start: 'Démarrer', goOn: 'Continuer', pause: 'Pause', paused: 'En pause', lap: 'Tour', lapN: 'Tour {n}', reset: 'Effacer', quick: 'Minuteur rapide', coming: 'Ensuite', endsAt: 'Fin à {t}', timerDone: 'C’est terminé', minuteMore: 'Une minute de plus', noNext: 'Aucun réveil' },
    },
    show() { faceAt = 'city'; }, open(ctx, p, fresh) {
      faceAt = 'city';
      if (fresh) ctx.bar = ctx.tabs([{ id: 'clock', icon: 'clock', label: C('app'), screen: face }, { id: 'alarm', icon: 'alarm', label: C('alarm'), screen: alarmTab }, { id: 'stopwatch', icon: 'stopwatch', label: C('stopwatch'), screen: watchTab }, { id: 'timer', icon: 'timer', label: C('timer'), screen: timerTab }], p.tab);
      else if (p.tab) ctx.bar.show(p.tab);
      if (p.ring && ringing.is()) setTimeout(ringing.show, 500);
    },
    widget: {
      sizes: ['s', 'm'], on: ['state', 'minute', 'tools:clock', 'open'],
      draw(el, size) {
        const c = city.now(), d = dial('small'), v = timer.get(), a = OS.state.clock?.next;
        if (c !== null) d.set(c);
        const line = v ? [icon('timer'), v.until ? endsText(v) : C('paused')] : a ? [icon('alarm'), a.city ? clk(a.h, a.m) : a.at > OS.now() ? OS.until(a.at) : C('alarm')] : null;
        el.append(h('div', { class: `tl-w tl-w-clock ${size}` }, d, h('div', {}, h('b', { class: 'tl-w-big' }, city.text()), h('span', {}, C('cityTime')), line ? h('span', { class: 'tl-w-line' }, ...line) : size === 'm' && h('span', { class: 'tl-w-line' }, icon('alarm'), C('noNext')))));
      },
    },
  });

  // The home and the lock screen say what comes next.
  OS.next?.(() => { const a = OS.state.clock?.next; return a && a.at > OS.now() && a.at < OS.now() + 43200 ? { at: a.at, title: a.label || C('alarm'), text: a.city ? clk(a.h, a.m) : C('alarm'), icon: 'alarm', app: 'clock', params: { tab: 'alarm' } } : null; });
  OS.next?.(() => { const e = OS.state.calendar?.next; return e && !e.all && e.start < OS.now() + 86400 ? { at: e.start, title: e.title, text: OS.appName('calendar'), icon: 'calendar', app: 'calendar', params: { at: e.start } } : null; });
  OS.next?.(() => { const t = OS.state.reminders?.next; return t?.due && t.due < OS.now() + 86400 ? { at: t.due, title: t.title, text: OS.appName('reminders'), icon: 'checklist', app: 'reminders', params: { id: t.id } } : null; });

  // ================================================================== calculator
  const N = (k, f) => OS.sayIn('calculator', k, f);
  const tidy = (n) => +n.toPrecision(12);
  const numText = (v) => { if (typeof v === 'number') { if (!Number.isFinite(v)) return N('cant'); const a = Math.abs(v); if (a >= 1e13 || (a && a < 1e-9)) return v.toExponential(6).replace(/\.?0+e/, 'e').replace('e+', 'e'); return v.toLocaleString(OS.state.lang, { maximumFractionDigits: 10 }).replace('-', '−'); } const neg = v.startsWith('-'), [a, b] = v.replace('-', '').split('.'); return (neg ? '−' : '') + Number(a || 0).toLocaleString(OS.state.lang) + (b === undefined ? '' : (OS.state.lang === 'fr' ? ',' : '.') + b); };
  const SIGN = { '+': '+', '-': '−', '*': '×', '/': '÷' };
  // [2, '+', 3, '*', 4]: times and divided by first
  function work(t) {
    const a = [...t]; if (typeof a.at(-1) === 'string') a.pop();
    for (const set of ['*/', '+-']) for (let i = 1; i < a.length;) if (set.includes(a[i])) { const [x, o, y] = a.slice(i - 1, i + 2); a.splice(i - 1, 3, tidy(o === '*' ? x * y : o === '/' ? (y ? x / y : NaN) : o === '+' ? x + y : x - y)); } else i += 2;
    return a[0] ?? 0;
  }
  const calc = { t: [], cur: '0', done: null };
  const calcLine = (t) => t.map((x) => (typeof x === 'number' ? numText(x) : ` ${SIGN[x]} `)).join('');
  function calcPress(k) {
    const c = calc, val = () => tidy(Number(c.cur)), endOp = typeof c.t.at(-1) === 'string';
    if (c.done && /[\d.]/.test(k)) { c.done = null; c.t = []; c.cur = '0'; }
    if (/^\d$/.test(k)) { if (c.cur === null) c.cur = '0'; if (c.cur.replace(/\D/g, '').length < 12) c.cur = c.cur === '0' ? k : c.cur === '-0' ? `-${k}` : c.cur + k; }
    else if (k === '.') { c.cur ??= '0'; if (!c.cur.includes('.')) c.cur += '.'; }
    else if (k in SIGN) {
      if (c.done) { if (!Number.isFinite(c.done.r)) return; c.t = [c.done.r]; c.done = null; c.cur = null; }
      if (c.cur !== null) c.t.push(val()); else if (endOp) c.t.pop();
      if (c.t.length > 40) return;
      c.t.push(k); c.cur = null;
    } else if (k === '%') {
      if (c.done) { if (!Number.isFinite(c.done.r)) return; c.cur = String(tidy(c.done.r / 100)); c.t = []; c.done = null; }
      else if (c.cur !== null) { const o = c.t.at(-1); c.cur = plain(tidy(o === '+' || o === '-' ? (work(c.t) * val()) / 100 : val() / 100)); }
    } else if (k === 'sign') { if (c.done) { if (!Number.isFinite(c.done.r)) return; c.cur = plain(-c.done.r); c.t = []; c.done = null; } else if (c.cur !== null) c.cur = c.cur.startsWith('-') ? c.cur.slice(1) : `-${c.cur}`; }
    else if (k === 'back') { if (c.done) calcPress('clear'); else if (c.cur !== null) c.cur = c.cur.length > (c.cur.startsWith('-') ? 2 : 1) ? c.cur.slice(0, -1) : '0'; else if (endOp) { c.t.pop(); c.cur = plain(c.t.pop()); } }
    else if (k === 'clear') { c.t = []; c.cur = '0'; c.done = null; }
    else if (k === '=') {
      if (c.done || !c.t.length) return;
      if (c.cur !== null) c.t.push(val()); else c.t.pop();
      if (c.t.length < 2) { c.cur = plain(c.t.pop() ?? 0); return; }
      const line = calcLine(c.t), r = work(c.t);
      c.done = { line, r }; c.cur = null;
      if (Number.isFinite(r)) { const old = arr(OS.state.kept.calculator?.past); OS.keep('calculator', 'past', [{ l: line.slice(0, 90), r }, ...old].slice(0, 25)); }
    }
  }
  const plain = (n) => (Math.abs(n) >= 1e13 || (n && Math.abs(n) < 1e-9) ? String(n) : n.toFixed(10).replace(/\.?0+$/, ''));
  const calcValue = () => (calc.done ? calc.done.r : calc.cur !== null ? Number(calc.cur) : work(calc.t));
  const splitPart = (el) => {
      const v = { sum: Math.max(0, Math.min(9999999, Math.round(Number.isFinite(calcValue()) ? calcValue() : 0))), tip: 15, n: 2 };
      const each = h('div', { class: 'amount' }), a = h('span'), b = h('span'), people = h('b', { class: 'num' });
      const draw = () => { const tip = Math.round((v.sum * v.tip) / 100); each.textContent = OS.money(Math.ceil((v.sum + tip) / v.n)); a.textContent = OS.money(tip); b.textContent = OS.money(v.sum + tip); people.textContent = String(v.n); };
      const step = (d) => { v.n = Math.min(30, Math.max(1, v.n + d)); draw(); };
      const bill = K.field({ label: N('bill'), type: 'number', max: 7, value: v.sum ? String(v.sum) : '', placeholder: '0', change: (t) => { v.sum = Number(t || 0); draw(); } });
      el.append(h('div', { class: 'tl-bill' }, bill, h('div', { class: 'tl-each' }, h('span', {}, N('each')), each)), K.segment([0, 10, 15, 20, 25].map((n) => ({ id: n, label: `${n} %` })), v.tip, (n) => { v.tip = n; draw(); }),
        K.list([K.row({ icon: 'people', title: N('people'), right: h('span', { class: 'tl-step' }, K.iconButton('minus', N('fewer'), () => step(-1)), people, K.iconButton('plus', N('more'), () => step(1))) }), { icon: 'heart', title: N('tip'), right: a }, { icon: 'receipt', title: N('total'), right: b }], { note: N('up') }));
      draw();
      return (sum) => { v.sum = sum; bill.input.value = sum ? String(sum) : ''; draw(); };
  };
  const splitter = () => OS.sheet({ title: N('split'), body: (el) => { splitPart(el); } });
  OS.app({
    id: 'calculator', icon: 'calculator', group: 'tools', split: false,
    words: { en: { app: 'Calculator', cant: 'Not possible', past: 'History', noPast: 'Nothing yet', noPastSub: 'What you work out is listed here.', forget: 'Clear history', split: 'Split a bill', each: 'Each pays', bill: 'Bill', tip: 'Tip', people: 'People', fewer: 'Fewer', more: 'More', total: 'Total', up: 'Rounded up to whole dollars.', copy: 'Use it', keys: 'Type with the keyboard', typing: 'Keyboard on', plus: 'plus', minus: 'minus', times: 'times', by: 'divided by', equals: 'equals', sign: 'change sign', percent: 'percent', clear: 'clear', point: 'decimal point' },
      fr: { app: 'Calculatrice', cant: 'Impossible', past: 'Historique', noPast: 'Rien encore', noPastSub: 'Vos calculs apparaissent ici.', forget: 'Effacer l’historique', split: 'Partager la note', each: 'Chacun paie', bill: 'Note', tip: 'Pourboire', people: 'Personnes', fewer: 'Moins', more: 'Plus', total: 'Total', up: 'Arrondi au dollar supérieur.', copy: 'Utiliser', keys: 'Taper au clavier', typing: 'Clavier actif', plus: 'plus', minus: 'moins', times: 'fois', by: 'divisé par', equals: 'égale', sign: 'changer le signe', percent: 'pour cent', clear: 'effacer', point: 'virgule' } },
    open(ctx, p, fresh) {
      if (!fresh) return;
      let line, big, wipe, keys, api, history, toBill, typing = false;
      const draw = () => {
        const c = calc, live = !c.done && c.t.length && c.cur !== null ? work([...c.t, Number(c.cur)]) : null, text = c.done ? numText(c.done.r) : c.cur !== null ? numText(c.cur) : numText(work(c.t));
        line.textContent = c.done ? `${c.done.line} =` : calcLine(c.t) || ' ';
        big.textContent = text; big.style.setProperty('--fit', Math.min(1, 8.2 / Math.max(1, [...text].reduce((n, x) => n + (/[\d−e]/.test(x) ? 1 : 0.45), 0))).toFixed(3));
        wipe.replaceChildren(c.t.length || (c.cur && c.cur !== '0') || c.done ? 'C' : 'AC');
        line.classList.toggle('faint', live !== null && !c.done);
        const op = c.cur === null && !c.done ? c.t.at(-1) : null;
        for (const b of keys.children) if (b.dataset.op) b.classList.toggle('on', b.dataset.op === op);
        if (c.done && toBill && Number.isFinite(c.done.r)) toBill(Math.max(0, Math.min(9999999, Math.round(c.done.r))));
      };
      const press = (k) => { calcPress(k); draw(); };
      // Real keys, once the display was pressed: until then they are for walking.
      const grab = (on) => { if (typing === on) return; typing = on; OS.post('typing', { on }); api?.setRight(tops()); };
      const tops = () => [{ icon: 'keypad', label: N(typing ? 'typing' : 'keys'), kind: typing ? 'main' : '', run: () => grab(!typing) }, { icon: 'clock', label: () => N('past'), run: past }, { icon: 'receipt', label: () => N('split'), run: splitter }];
      const heard = (e) => {
        if (!OS.state.open || OS.front() !== 'calculator' || OS.overOpen() || /^(INPUT|TEXTAREA)$/.test(document.activeElement?.tagName)) return;
        const k = { Backspace: 'back', Delete: 'clear', c: 'clear', '=': '=', ',': '.', x: '*', X: '*' }[e.key] ?? (/^[\d.+\-*/%]$/.test(e.key) ? e.key : e.key === 'Enter' && !OS.focus.current()?.classList.contains('focus') ? '=' : null);
        if (k) { e.preventDefault(); e.stopImmediatePropagation(); press(k); }
      };
      addEventListener('keydown', heard, true);
      ctx.watch('front', (id) => id !== 'calculator' && grab(false)); ctx.watch('shut', () => grab(false));
      ctx.end = () => { removeEventListener('keydown', heard, true); grab(false); };
      const pastPart = (el, done) => { const list = arr(ctx.kept('past')); if (!list.length) return el.append(K.empty('clock', N('noPast'), N('noPastSub'))); el.append(K.list(list.map((x, i) => ({ k: `p${i}`, title: numText(x.r), sub: x.l, chevron: false, run: () => { calcPress('clear'); calc.cur = plain(x.r); draw(); done?.(); } }))), K.button(N('forget'), () => { ctx.keep('past', null); done?.(); }, { kind: 'danger', wide: true, icon: 'trash' })); };
      const past = () => OS.sheet({ title: N('past'), body: (el, a) => pastPart(el, a.close) });
      const drawPast = () => { if (history?.isConnected) { history.replaceChildren(h('h2', { class: 'group-t' }, N('past'))); pastPart(history); } };
      ctx.watch('kept', (id) => id === 'calculator' && drawPast());
      ctx.push({
        title: () => N('app'), large: false, right: tops(),
        body(el, a) {
          api = a;
          line = h('div', { class: 'tl-line', dir: 'ltr' }); big = h('div', { class: 'tl-big', dir: 'ltr', 'aria-live': 'polite' });
          const b = (k, show, cls, label) => h('button', { class: cls, 'data-op': k in SIGN ? k : null, 'data-k': `c-${k}`, 'data-first': k === '5', 'aria-label': label ? N(label) : null, onclick: () => press(k) }, show);
          wipe = b('clear', 'AC', 'soft', 'clear');
          keys = h('div', { class: 'tl-calc', dir: 'ltr' }, wipe, b('sign', '±', 'soft', 'sign'), b('%', '%', 'soft', 'percent'), b('/', icon('divide'), 'op', 'by'), b('7', '7'), b('8', '8'), b('9', '9'), b('*', icon('multiply'), 'op', 'times'), b('4', '4'), b('5', '5'), b('6', '6'), b('-', icon('minus'), 'op', 'minus'), b('1', '1'), b('2', '2'), b('3', '3'), b('+', icon('plus'), 'op', 'plus'), b('back', icon('erase'), '', 'clear'), b('0', '0'), b('.', OS.state.lang === 'fr' ? ',' : '.', '', 'point'), b('=', icon('equals'), 'eq', 'equals'));
          const bill = h('section', { class: 'group' }, h('h2', { class: 'group-t' }, N('split'))); history = h('section', { class: 'group' });
          el.append(h('div', { class: 'tl-calc-l' }, h('div', { class: 'tl-screen' }, line, big), keys), h('div', { class: 'tl-calc-r' }, bill, history)); el.classList.add('tl-calc-body');
          toBill = splitPart(bill); setTimeout(drawPast);
          draw();
        },
      });
    },
    close(ctx) { ctx.end?.(); },
  });

  // ================================================================== calendar
  const D = (k, f) => OS.sayIn('calendar', k, f);
  const WARN = [null, 0, 5, 15, 30, 60, 120, 1440], WARN_ALL = [null, -540, 900, 2340];
  const warnText = (n) => (n === null || n === undefined ? D('never') : D(`warn${n < 0 ? `_${-n}` : n}`));
  function editEvent(e, day, done) {
    const old = !!e?.id, base = new Date(OS.now() * 1000), start = e ? new Date(e.start * 1000) : new Date(day.getFullYear(), day.getMonth(), day.getDate(), sameDay(day, base) ? Math.min(23, base.getHours() + 1) : 12);
    const v = e ? { ...e } : { title: '', note: '', all: false, warn: 15, tint: 0 };
    let a = start, b = e?.finish ? new Date(e.finish * 1000) : new Date(start.getTime() + 36e5);
    return OS.sheet({
      title: D(old ? 'edit' : 'new'),
      body: (el, api) => {
        const shift = (d) => { const len = b - a; a = d; b = new Date(a.getTime() + len); api.update(); };
        const day_ = (which) => async () => { const at = which === 'a' ? a : b, d = await askDay(at); if (!d) return; const n = new Date(d.getFullYear(), d.getMonth(), d.getDate(), at.getHours(), at.getMinutes()); if (which === 'a') shift(n); else { b = n < a ? a : n; api.update(); } };
        const time_ = (which) => async () => { const at = which === 'a' ? a : b, t = await askTime(at.getHours(), at.getMinutes()); if (!t) return; const n = new Date(at); n.setHours(t[0], t[1], 0, 0); if (which === 'a') shift(n); else { b = n < a ? new Date(n.getTime() + (sameDay(a, n) ? 864e5 : 0)) : n; api.update(); } };
        const when = (k, at, label) => h('div', { class: 'row tl-when' }, h('span', { class: 'row-t' }, label), h('span', { class: 'tl-chips' }, h('button', { class: 'tl-chip', 'data-k': `${k}-day`, onclick: day_(k) }, dayName(at)), !v.all && h('button', { class: 'tl-chip', 'data-k': `${k}-time`, onclick: time_(k) }, clk(at.getHours(), at.getMinutes()))));
        el.append(K.field({ value: v.title, placeholder: D('title'), max: 80, k: 'title', change: (t) => { v.title = t; } }),
          K.list([K.switchRow({ icon: 'sun', title: D('allDay'), on: v.all, change: (x) => { v.all = x; v.warn = x ? -540 : 15; api.update(); } }), when('a', a, D('starts')), when('b', b, D('ends')),
            { icon: 'bell', title: D('remind'), right: warnText(v.warn), run: () => OS.menu((v.all ? WARN_ALL : WARN).map((n) => ({ icon: n === null ? 'bell-off' : 'bell', title: '', label: warnText(n), run: () => { v.warn = n; api.update(); } })), D('remind')) }]), own(),
          tints(v.tint, (i) => { v.tint = i; }), K.field({ type: 'long', rows: 4, value: v.note, placeholder: D('note'), max: 500, k: 'note', change: (t) => { v.note = t; } }));
        if (old) el.append(K.button(D('delete'), K.once(async () => { const r = await OS.ask('calendar', 'delete', { id: v.id }); if (!r.ok) return OS.toast(OS.why('calendar', r), 'error'); api.close(); done(null); }), { kind: 'danger', icon: 'trash', wide: true }));
      },
      actions: (api) => [K.button(OS.say('save'), K.once(async () => {
        const from = v.all ? dayOf(secs(a)) : a, to = v.all ? addDays(dayOf(secs(b)), 1) : b;
        const r = await OS.ask('calendar', 'save', { id: v.id, title: v.title, note: v.note, all: v.all, tint: v.tint, warn: v.warn ?? undefined, start: secs(from), finish: v.all ? secs(to) - 60 : secs(to) });
        if (!r.ok) return OS.toast(OS.why('calendar', r), 'error');
        api.close(); done(r.data);
      }), { kind: 'main' })],
    });
  }
  const eventTime = (e, d) => { if (e.all) return D('allDay'); const a = new Date(e.start * 1000), b = e.finish && new Date(e.finish * 1000), A = sameDay(a, d) ? clk(a.getHours(), a.getMinutes()) : '…', B = b && b > a ? (sameDay(b, d) ? clk(b.getHours(), b.getMinutes()) : '…') : ''; return B ? `${A} – ${B}` : A; };
  OS.app({
    id: 'calendar', icon: 'calendar', group: 'tools', split: false,
    words: { en: { app: 'Calendar', family: 'Family', mark0: 'Red', mark1: 'White', mark2: 'Grey', mark3: 'Striped', today: 'Today', tomorrow: 'Tomorrow', yesterday: 'Yesterday', day: 'Pick a day', time: 'Pick a time', before: 'Month before', after: 'Next month', new: 'New entry', edit: 'Edit entry', title: 'What is happening?', note: 'Notes', allDay: 'All day', starts: 'Starts', ends: 'Ends', remind: 'Remind me', never: 'Never', warn0: 'When it starts', warn5: '5 minutes before', warn15: '15 minutes before', warn30: '30 minutes before', warn60: '1 hour before', warn120: '2 hours before', warn1440: 'The day before', warn_540: 'That morning at 9', warn900: 'The day before at 9', warn2340: 'Two days before at 9', delete: 'Delete entry', free: 'Nothing planned', city: 'City', nothing: 'Nothing coming up', 'why.title': 'Give it a name first.', 'why.end': 'It has to end after it starts.', 'why.full': 'Your phone is full: 200 things at most. Delete something first.' },
      fr: { app: 'Calendrier', family: 'Famille', mark0: 'Rouge', mark1: 'Blanc', mark2: 'Gris', mark3: 'Rayé', today: 'Aujourd’hui', tomorrow: 'Demain', yesterday: 'Hier', day: 'Choisir un jour', time: 'Choisir une heure', before: 'Mois précédent', after: 'Mois suivant', new: 'Nouvelle entrée', edit: 'Modifier l’entrée', title: 'Que se passe-t-il ?', note: 'Notes', allDay: 'Toute la journée', starts: 'Début', ends: 'Fin', remind: 'Me rappeler', never: 'Jamais', warn0: 'Au début', warn5: '5 minutes avant', warn15: '15 minutes avant', warn30: '30 minutes avant', warn60: '1 heure avant', warn120: '2 heures avant', warn1440: 'La veille', warn_540: 'Le matin même à 9 h', warn900: 'La veille à 9 h', warn2340: 'L’avant-veille à 9 h', delete: 'Supprimer l’entrée', free: 'Rien de prévu', city: 'Ville', nothing: 'Rien à venir', 'why.title': 'Donnez-lui d’abord un nom.', 'why.end': 'La fin doit venir après le début.', 'why.full': 'Le téléphone est plein : 200 éléments au plus. Supprimez-en d’abord.' } },
    open(ctx, p, fresh) {
      if (!fresh) { if (p.at) ctx.go?.(new Date(p.at * 1000)); return; }
      let show = p.at ? new Date(p.at * 1000) : new Date(OS.now() * 1000), at = show, box, list, head, api;
      const months = new Map(), key = (d) => `${d.getFullYear()}-${d.getMonth()}`;
      const span_ = (d) => [new Date(d.getFullYear(), d.getMonth(), -7), new Date(d.getFullYear(), d.getMonth() + 1, 15)];
      const on = (d) => { const a = secs(d), z = secs(addDays(d, 1)); return (months.get(key(show)) ?? []).filter((e) => e.start < z && (e.finish ?? e.start) >= a && !(e.finish === a && e.start < a)); };
      const grid = () => month(show, { on: at, mark: (d) => on(d).map((e) => e.tint), pick: (d) => { at = d; if (d.getMonth() !== show.getMonth()) return go(d); for (const b of box.querySelectorAll('.tl-day')) b.setAttribute('aria-pressed', String(b.dataset.k === `d-${d.getMonth()}-${d.getDate()}`)); drawDay(); } });
      const drawDay = () => {
        const today = on(dayOf(secs(at)));
        list.replaceChildren(h('div', { class: 'tl-day-head' }, h('b', {}, dayName(at)), h('span', { class: 'tl-num' }, String(at.getDate())), today.some((e) => !e.all) && own(), K.iconButton('plus', D('new'), () => editEvent(null, at, saved))), today.length ? h('div', { class: 'card rows' }, ...today.map((e) => { const kids = [h('i', { class: `tl-bar ${mark_(e.tint)}` }), h('span', { class: 'row-mid' }, h('span', { class: 'row-t', dir: 'auto' }, e.title), h('span', { class: 'row-s', dir: 'auto' }, [eventTime(e, at), e.note].filter(Boolean).join(' · '))), e.city || e.family ? K.pill(D(e.family ? 'family' : 'city')) : e.warn !== undefined && e.warn !== null && h('span', { class: 'row-r' }, icon('bell'))]; return e.city ? h('div', { class: 'row' }, kids) : h('button', { class: 'row', 'data-k': `e-${e.id}`, onclick: () => (e.family ? OS.go('account', { tab: 'family' }) : editEvent(e, at, saved)) }, kids); })) : h('button', { class: 'card tl-free', 'data-k': 'free', onclick: () => editEvent(null, at, saved) }, icon('plus'), h('span', {}, D('free'))));
        OS.focus.keep();
      };
      const redraw = () => { box.replaceChildren(grid()); drawDay(); };
      async function load(d) {
        const k = key(d), [a, z] = span_(d), r = await every('calendar', 'list', { since: Math.max(0, secs(a)), to: Math.max(1, secs(z)) });
        if (!r.ok) return OS.toast(ctx.why(r), 'error');
        months.set(k, r.data);
        if (k === key(show) && box?.isConnected) redraw();
      }
      function saved(e) { months.clear(); if (e) { const d = new Date(e.start * 1000); at = d; if (key(d) !== key(show)) { go(d); tell(); return; } } load(show); tell(); }
      async function tell() { const n = OS.now(), r = await every('calendar', 'list', { since: n, to: n + 60 * 86400 }); if (!r.ok) return; const e = r.data.find((x) => x.start >= n || x.all); OS.state.calendar = { next: e }; OS.fire('tools:calendar'); }
      function go(d) {
        const s_ = d < show ? -1 : 1, old = box.firstChild, same = key(d) === key(show);
        show = d; at = d;
        if (same) return redraw();
        const next = grid();
        for (const x of [...box.children]) if (x !== old) x.remove();
        old.style.position = 'absolute'; old.style.inset = '0 0 auto';
        box.append(next);
        OS.move(old, { transform: `translateX(${-100 * s_}%)`, opacity: '0' }, { ms: 380 }).then(() => old.remove());
        OS.move(next, { transform: 'translateX(0)', opacity: '1' }, { from: { transform: `translateX(${100 * s_}%)`, opacity: '0' }, ms: 420 });
        head(); drawDay();
        if (!months.has(key(show))) load(show);
      }
      const jump = (n) => { const today = new Date(OS.now() * 1000), d = new Date(show.getFullYear(), show.getMonth() + n, 1); go(key(d) === key(today) ? today : d); };
      ctx.go = go;
      head = () => { const t = cap(say(show, { month: 'long' })); api.setTitle(t); year.textContent = show.getFullYear(); };
      const year = h('span', { class: 'tl-year' });
      ctx.push({
        title: cap(say(show, { month: 'long' })), right: [{ icon: 'calendar', label: () => D('today'), run: () => go(new Date(OS.now() * 1000)) }, { icon: 'plus', label: () => D('new'), run: () => editEvent(null, at, saved) }],
        onShow: () => load(show),
        body(el, a) {
          api = a; box = h('div', { class: 'tl-months' }); list = h('section', { class: 'group' }); year.textContent = show.getFullYear();
          el.append(h('div', { class: 'tl-mon-head slim' }, year, K.iconButton('back', D('before'), () => jump(-1)), K.iconButton('next', D('after'), () => jump(1))));
          OS.drag(box, { move: (dx) => { const e = box.lastChild; e._move?.cancel(); e.style.transform = `translateX(${dx * 0.8}px)`; }, end: (dx, dy, vx, vy, went) => { if (!went) return; if (Math.abs(dx) > 120 || Math.abs(vx) > 0.45) jump(dx < 0 ? 1 : -1); else OS.move(box.lastChild, { transform: 'translateX(0)' }, { ms: 280 }); } });
          const left = h('div', { class: 'tl-cal-l' }, ...el.querySelectorAll('.tl-mon-head'), weekdays(), box); list.classList.add('tl-cal-r'); el.classList.add('tl-cal'); el.append(left, list); redraw();
        },
      });
    },
    widget: {
      sizes: ['s', 'm'], on: ['state', 'tools:calendar'],
      draw(el, size) {
        const d = new Date(OS.now() * 1000), e = OS.state.calendar?.next, at = e && new Date(e.start * 1000);
        el.append(h('div', { class: `tl-w tl-w-cal ${size}` }, h('div', { class: 'tl-w-date' }, h('span', {}, cap(say(d, { weekday: size === 'm' ? 'long' : 'short' }))), h('b', {}, String(d.getDate()))), h('div', { class: 'tl-w-next' }, e ? [h('b', { dir: 'auto' }, e.title), h('span', {}, e.all || e.start < OS.now() || e.start > OS.now() + 129600 ? dayName(at) : cap(OS.until(e.start)))] : h('span', {}, D('nothing')))));
      },
    },
  });

  // ================================================================== notes
  const O = (k, f) => OS.sayIn('notes', k, f);
  const noteTop = (list) => { OS.state.notes = { top: list?.[0] ?? null }; OS.fire('tools:notes'); };
  function noteEditor(ctx, it, changed) {
    const v = { title: '', body: '', list: [], tint: 1, pin: false, ...it }; v.list = arr(v.list).map((x) => ({ ...x }));
    let dirty = false, wait = 0, busy = Promise.resolve(), gone = false, api, state;
    const has = () => v.title.trim() || v.body.trim() || v.list.some((x) => x.t.trim());
    const mark = (k) => { if (state) state.textContent = k ? O(k) : ''; };
    function save() {
      clearTimeout(wait);
      if (!dirty || gone) return busy;
      dirty = false;
      return (busy = busy.then(async () => {
        if (gone || !has()) return;
        mark('saving');
        const r = await OS.ask('notes', 'save', { id: v.id, title: v.title, body: v.body, list: v.list, tint: v.tint, pin: v.pin });
        if (!r.ok) { mark('unsaved'); OS.toast(ctx.why(r), 'error'); return; }
        v.id = r.data.id; mark('saved'); changed();
      }));
    }
    const touch = (soon = 900) => { dirty = true; const run = OS.running.get('notes'); if (run) run.auto = false; mark(''); clearTimeout(wait); wait = setTimeout(save, soon); };
    const grow = (e) => { e.style.height = 'auto'; e.style.height = `${Math.max(e.scrollHeight, Number(e.dataset.min ?? 0))}px`; };
    async function leave() { await save(); if (!gone && v.id && !has()) { gone = true; await OS.ask('notes', 'delete', { id: v.id }); changed(); } }
    const text = () => [v.title, v.body, ...v.list.filter((x) => x.t.trim()).map((x) => `${x.d ? '[x]' : '[ ]'} ${x.t}`)].filter((x) => x.trim()).join('\n');
    async function more() {
      OS.menu([
        { icon: 'share', label: O('share'), disabled: !has(), run: () => { save(); OS.go('messages', { text: [...text()].slice(0, OS.state.config.message ?? 300).join('') }); } },
        { icon: 'palette', label: O('colour'), run: () => OS.sheet({ title: O('colour'), body: (el, a) => el.append(tints(v.tint, (i) => { v.tint = i; touch(); a.close(); })) }) },
        { icon: 'trash', label: O('delete'), danger: true, run: async () => { if (!(await OS.confirm({ title: O('deleteAsk'), text: v.title || undefined, yes: OS.say('delete'), danger: true }))) return; clearTimeout(wait); await busy; if (v.id) { const r = await OS.ask('notes', 'delete', { id: v.id }); if (!r.ok) return OS.toast(ctx.why(r), 'error'); } gone = true; changed(); ctx.pop(); setTimeout(() => ctx.detail?.(), 320); } },
      ]);
    }
    const right = () => [{ icon: 'tack', label: O(v.pin ? 'unpin' : 'pin'), kind: v.pin ? 'main' : '', run: () => { v.pin = !v.pin; api.setRight(right()); touch(200); OS.toast(O(v.pin ? 'pinned' : 'unpinned')); } }, { icon: 'more', label: O('more'), run: more }];
    ctx.saveNote = save;
    return {
      title: '', large: false, right: right(), onHide: leave,
      body(el, a) {
        api = a; el.classList.add('tl-note-body');
        state = h('span', { class: 'tl-state' }, it?.at ? `${O('saved')} · ${OS.ago(it.at)}` : '');
        const title = h('input', { class: 'tl-note-title', placeholder: O('title'), maxlength: 120, value: v.title, 'data-k': 'n-title', 'data-first': !it, dir: 'auto', autocomplete: 'off', spellcheck: 'false', oninput: () => { v.title = title.value; touch(); } });
        const body = h('textarea', { class: 'tl-note-text', placeholder: O('text'), maxlength: 3000, value: v.body, 'data-k': 'n-body', 'data-min': v.list.length ? 60 : 220, rows: 1, dir: 'auto', spellcheck: 'false', oninput: () => { v.body = body.value; grow(body); touch(); } });
        const list = h('div', { class: 'tl-checks' });
        const line = (x) => {
          const i = h('input', { value: x.t, maxlength: 160, placeholder: O('item'), dir: 'auto', 'data-k': 'n-item', autocomplete: 'off', spellcheck: 'false', oninput: () => { x.t = i.value; touch(); }, onkeydown: (e) => { if (e.key === 'Enter') { e.preventDefault(); if (i.value.trim()) add(x); } else if (e.key === 'Backspace' && !i.value) { e.preventDefault(); e.stopPropagation(); drop(); } } });
          const drop = () => { const n = v.list.indexOf(x); v.list.splice(n, 1); touch(); const p_ = r.previousElementSibling ?? r.nextElementSibling; flip(list, () => r.remove()); if (document.activeElement === document.body) p_?.querySelector('input')?.focus(); };
          const c = h('button', { class: 'tl-check', role: 'checkbox', 'aria-checked': String(!!x.d), 'aria-label': O('tick'), 'data-k': 'n-tick', onclick: () => { x.d = !x.d; c.setAttribute('aria-checked', String(x.d)); r.classList.toggle('done', x.d); touch(300); } }, icon('check'));
          x.key ??= Math.random().toString(36).slice(2);
          const r = h('div', { class: `tl-item${x.d ? ' done' : ''}`, 'data-flip': x.key }, c, i, h('button', { class: 'tl-x', 'aria-label': OS.say('delete'), 'data-k': 'n-x', onclick: drop }, icon('close')));
          return r;
        };
        const add = (behind) => { if (v.list.length >= 60) return OS.toast(OS.say('why.full'), 'error'); const x = { t: '', d: false }, n = behind ? v.list.indexOf(behind) + 1 : v.list.length; v.list.splice(n, 0, x); const r = line(x); flip(list, () => (list.children[n] ? list.children[n].before(r) : list.append(r))); if (!OS.state.inHand) r.querySelector('input').focus(); };
        list.append(...v.list.map(line));
        el.append(state, title, body, list, h('button', { class: 'tl-add', 'data-k': 'n-add', onclick: () => add() }, icon('checklist'), O('addItem')));
        requestAnimationFrame(() => grow(body));
        if (!it && !OS.state.inHand) setTimeout(() => title.focus(), 480);
      },
    };
  }
  OS.app({
    id: 'notes', icon: 'note', group: 'tools',
    words: { en: { app: 'Notes', new: 'New note', title: 'Title', text: 'Write something…', item: 'To do', addItem: 'Add a checklist line', tick: 'Done', pin: 'Pin', unpin: 'Unpin', pinned: 'Pinned at the top', unpinned: 'No longer pinned', pins: 'Pinned', rest: 'Notes', more: 'More', share: 'Send in a message', colour: 'Colour', delete: 'Delete note', deleteAsk: 'Delete this note?', saving: 'Saving…', saved: 'Saved', unsaved: 'Not saved', none: 'No notes yet', noneSub: 'Addresses, shopping, plans you should not write down.', noHit: 'No note has that', untitled: 'Note', ticked: '{a} of {b}', 'why.long': 'This note is too long to be kept.', 'why.full': 'Your phone is full: 200 things at most. Delete something first.' },
      fr: { app: 'Notes', new: 'Nouvelle note', title: 'Titre', text: 'Écrivez quelque chose…', item: 'À faire', addItem: 'Ajouter une ligne à cocher', tick: 'Fait', pin: 'Épingler', unpin: 'Détacher', pinned: 'Épinglée en haut', unpinned: 'Plus épinglée', pins: 'Épinglées', rest: 'Notes', more: 'Plus', share: 'Envoyer dans un message', colour: 'Couleur', delete: 'Supprimer la note', deleteAsk: 'Supprimer cette note ?', saving: 'Enregistrement…', saved: 'Enregistrée', unsaved: 'Non enregistrée', none: 'Aucune note', noneSub: 'Adresses, courses, plans qu’il vaudrait mieux ne pas écrire.', noHit: 'Aucune note ne contient ça', untitled: 'Note', ticked: '{a} sur {b}', 'why.long': 'Cette note est trop longue pour être gardée.', 'why.full': 'Le téléphone est plein : 200 éléments au plus. Supprimez-en d’abord.' } },
    open(ctx, p, fresh) {
      let list = null, find = '', box, turnNo = 0;
      const edit = async (n) => { if (!n) return ctx.push(noteEditor(ctx, null, reload)); const d = await ctx.get('get', { id: n.id }); if (d && OS.front() === 'notes') ctx.push(noteEditor(ctx, d, reload)); };
      const cardOf = (n) => h('button', { class: 'tl-note', 'data-flip': n.id, 'data-k': `n-${n.id}`, onclick: K.once(() => edit(n)) }, swatch(n.tint), h('b', { dir: 'auto' }, n.title || n.first || n.text || O('untitled')), h('p', { dir: 'auto' }, n.title || n.first ? n.text || (n.title ? n.first : '') : ''), h('span', {}, n.n ? h('em', {}, icon('checklist'), O('ticked', { a: n.done, b: n.n })) : null, h('time', {}, OS.ago(n.at))));
      const draw = () => {
        if (!list.length) return box.replaceChildren(find ? K.empty('search', O('noHit')) : K.empty('note', O('none'), O('noneSub'), K.button(O('new'), () => edit(), { kind: 'main', icon: 'plus' })));
        const pins = list.filter((n) => n.pin), rest = list.filter((n) => !n.pin);
        const part = (t, l) => l.length && h('section', { class: 'group' }, t && h('h2', { class: 'group-t' }, t), h('div', { class: 'tl-notes' }, ...l.map(cardOf)));
        box.replaceChildren(...[part(O('pins'), pins), part(pins.length ? O('rest') : '', rest)].filter(Boolean));
      };
      const reload = async () => { const mine = ++turnNo, r = await every('notes', 'list', find ? { find } : {}); if (mine !== turnNo) return; if (!r.ok) return OS.toast(ctx.why(r), 'error'); list = r.data; if (!find) noteTop(list); if (box?.isConnected) { flip(box, draw); const run = OS.running.get('notes'); if (run?.panes && run.mark) for (const b of box.querySelectorAll('.tl-note')) b.classList.toggle('here', b.dataset.k === run.mark); } };
      if (fresh) ctx.detail = () => { const n = list?.[0]; if (!n || p.id) return; ctx.ask('get', { id: n.id }).then((r) => { if (r.ok) fillPane('notes', () => { OS.running.get('notes').mark = `n-${n.id}`; ctx.push(noteEditor(ctx, r.data, reload)); }); }); };
      if (fresh) ctx.push({
        title: () => O('app'), right: [{ icon: 'plus', label: () => O('new'), run: () => edit() }],
        search: (t) => { find = t; reload(); },
        body(el) { box = h('div', { class: 'tl-box' }); el.append(box); if (list) draw(); else K.load(box, () => every('notes', 'list'), (d) => { list = d; noteTop(d); draw(); ctx.detail(); }, 4); },
      });
      if (p.id) edit({ id: p.id });
    },
    detail(ctx) { ctx.detail?.(); }, hide(ctx) { ctx.saveNote?.(); }, close(ctx) { ctx.saveNote?.(); },
    widget: {
      sizes: ['s', 'm'], on: ['state', 'tools:notes'],
      draw(el, size) { const n = OS.state.notes?.top; el.append(h('div', { class: `tl-w tl-w-note ${size}` }, n ? [swatch(n.tint), h('b', { dir: 'auto' }, n.title || n.first || O('untitled')), h('p', { dir: 'auto' }, n.text || (n.title && n.first) || ''), n.n ? h('span', {}, icon('checklist'), O('ticked', { a: n.done, b: n.n })) : null] : [h('b', {}, O('app')), h('p', {}, O('none'))])); },
    },
  });
  OS.on('shut', () => OS.safe(() => OS.running.get('notes')?.ctx.saveNote?.()));

  // ================================================================== reminders
  const R = (k, f) => OS.sayIn('reminders', k, f);
  const todo = {
    all: null, lists: [],
    async load() { const r = await every('reminders', 'list'); if (!r.ok) return r; const l = await every('reminders', 'lists'); if (!l.ok) return l; todo.all = r.data; todo.lists = l.data; todo.tell(); return { ok: true, data: true }; },
    late: (t) => !t.done && t.due && t.due <= OS.now(),
    tell() { const open = todo.all.filter((t) => !t.done), next = [...open].sort((a, b) => (a.due ?? 9e12) - (b.due ?? 9e12))[0]; OS.state.reminders = { next: next && { id: next.id, title: next.title, due: next.due } }; OS.setBadge('reminders', open.filter(todo.late).length); OS.fire('tools:reminders'); },
    put(t) { const i = todo.all.findIndex((x) => x.id === t.id); if (i < 0) todo.all.push(t); else todo.all[i] = t; todo.tell(); },
    drop(id) { todo.all = todo.all.filter((t) => t.id !== id); todo.tell(); },
  };
  const dueText = (t) => { if (!t.due) return ''; const d = new Date(t.due * 1000); return `${dayName(d)}, ${clk(d.getHours(), d.getMinutes())}`; };
  function editTodo(t, done, more = {}) {
    const old = !!t?.id, v = { title: '', note: '', flag: false, ...more, ...t };
    const soon = () => { const d = new Date((OS.now() + 3600) * 1000); d.setMinutes(0, 0, 0); return secs(d); };
    return OS.sheet({
      title: R(old ? 'edit' : 'new'),
      body: (el, api) => {
        const at = v.due && new Date(v.due * 1000), l = todo.lists.find((x) => x.id === v.list);
        el.append(K.field({ value: v.title, placeholder: R('title'), max: 120, k: 'title', change: (x) => { v.title = x; } }), K.field({ type: 'long', rows: 2, value: v.note, placeholder: R('note'), max: 300, k: 'note', change: (x) => { v.note = x; } }),
          K.list([K.switchRow({ icon: 'bell', title: R('remind'), on: !!v.due, change: (x) => { v.due = x ? soon() : undefined; if (!x) v.every = undefined; api.update(); } }),
            at && h('div', { class: 'row tl-when' }, h('span', { class: 'row-t' }, R('when')), h('span', { class: 'tl-chips' }, h('button', { class: 'tl-chip', 'data-k': 'day', onclick: async () => { const d = await askDay(at); if (d) { d.setHours(at.getHours(), at.getMinutes()); v.due = secs(d); api.update(); } } }, dayName(at)), h('button', { class: 'tl-chip', 'data-k': 'time', onclick: async () => { const x = await askTime(at.getHours(), at.getMinutes()); if (x) { const d = new Date(at); d.setHours(x[0], x[1], 0, 0); v.due = secs(d); api.update(); } } }, clk(at.getHours(), at.getMinutes())))),
            K.switchRow({ icon: 'flag', title: R('flag'), on: v.flag, change: (x) => { v.flag = x; } }),
            { icon: 'list', title: R('list'), right: l?.name ?? R('inbox'), run: () => OS.menu([{ icon: 'list', label: R('inbox'), run: () => { v.list = undefined; api.update(); } }, ...todo.lists.map((x) => ({ icon: 'list', label: x.name, run: () => { v.list = x.id; api.update(); } }))], R('list')) }]));
        if (at) el.append(own(), h('section', { class: 'group' }, h('h2', { class: 'group-t' }, R('again')), K.segment([{ id: 'no', label: OS.say('none') }, { id: 'day', label: R('daily') }, { id: 'week', label: R('weekly') }], v.every ?? 'no', (x) => { v.every = x === 'no' ? undefined : x; })));
        if (old) el.append(K.button(R('delete'), K.once(async () => { const r = await OS.ask('reminders', 'delete', { id: v.id }); if (!r.ok) return OS.toast(OS.why('reminders', r), 'error'); todo.drop(v.id); api.close(); done(); }), { kind: 'danger', icon: 'trash', wide: true }));
      },
      actions: (api) => [K.button(OS.say('save'), K.once(async () => { const { id, title, note, list, due, every: again, flag, done: d } = v; const r = await OS.ask('reminders', 'save', { id, title, note, list, due, every: again, flag, done: d }); if (!r.ok) return OS.toast(OS.why('reminders', r), 'error'); todo.put(r.data); api.close(); done(); }), { kind: 'main' })],
    });
  }
  function editList(l, done) {
    const v = { name: '', tint: 0, ...l };
    return OS.sheet({ title: R(l ? 'editList' : 'newList'), body: (el, api) => {
      el.append(K.field({ value: v.name, placeholder: R('listName'), max: 30, k: 'name', change: (x) => { v.name = x; } }), tints(v.tint, (i) => { v.tint = i; }));
      if (l) el.append(K.button(R('deleteList'), async () => { if (!(await OS.confirm({ title: R('deleteListAsk', { name: l.name }), text: R('deleteListText'), yes: OS.say('delete'), danger: true }))) return; const r = await OS.ask('reminders', 'deleteList', { id: l.id }); if (!r.ok) return OS.toast(OS.why('reminders', r), 'error'); todo.lists = todo.lists.filter((x) => x.id !== l.id); todo.all = todo.all.filter((x) => x.list !== l.id); todo.tell(); api.close(); done(null); }, { kind: 'danger', icon: 'trash', wide: true }));
    }, actions: (api) => [K.button(OS.say('save'), K.once(async () => { const r = await OS.ask('reminders', 'saveList', { id: v.id, name: v.name, tint: v.tint }); if (!r.ok) return OS.toast(OS.why('reminders', r), 'error'); const i = todo.lists.findIndex((x) => x.id === r.data.id); if (i < 0) todo.lists.push(r.data); else todo.lists[i] = r.data; api.close(); done(r.data); }), { kind: 'main' })] });
  }
  const VIEWS = {
    today: { icon: 'calendar', has: (t) => !t.done && t.due && t.due < secs(addDays(dayOf(OS.now()), 1)) },
    planned: { icon: 'clock', has: (t) => !t.done && t.due },
    flagged: { icon: 'flag', has: (t) => !t.done && t.flag },
    all: { icon: 'list', has: (t) => !t.done },
    done: { icon: 'check', has: (t) => t.done },
  };
  function todoScreen(ctx, view, list) {
    const has = list ? (t) => t.list === list.id && !t.done : view === 'inbox' ? (t) => !t.list && !t.done : VIEWS[view].has, isDone = view === 'done';
    let box, api;
    const sort = (a, b) => (isDone ? b.done - a.done : (a.due ?? 9e12) - (b.due ?? 9e12) || (a.id < b.id ? -1 : 1));
    const redraw = () => { if (box?.isConnected) flip(box, draw); };
    function line(t) {
      const l = !list && todo.lists.find((x) => x.id === t.list);
      const tick = h('button', { class: 'tl-check round', role: 'checkbox', 'aria-checked': String(!!t.done), 'aria-label': `${R('tick')}: ${t.title}`, 'data-k': `tl-${t.id}`, onclick: K.once(async () => {
        const on = !t.done;
        tick.setAttribute('aria-checked', String(on));
        const r = await OS.ask('reminders', 'done', { id: t.id, done: on });
        if (!r.ok) { tick.setAttribute('aria-checked', String(!on)); return OS.toast(OS.why('reminders', r), 'error'); }
        if (on) { OS.sound('tap'); e.classList.add('done'); await sleep(OS.reduced() ? 0 : 420); await OS.move(e, { opacity: '0', transform: 'translateX(26px)' }, { ms: 220 }); }
        todo.put(r.data);
        if (on && t.every) OS.toast(R('nextAt', { t: OS.until(r.data.due) }), 'ok');
        redraw();
      }) }, icon('check'));
      const e = h('div', { class: `row tl-todo${t.done ? ' done' : ''}`, 'data-flip': t.id }, tick, h('button', { class: 'row-mid', 'data-k': `e-${t.id}`, onclick: () => editTodo(t, redraw) }, h('span', { class: 'tl-todo-t', dir: 'auto' }, t.title), t.note && h('span', { class: 'row-s', dir: 'auto' }, t.note), (t.due || l) && h('span', { class: `row-s${todo.late(t) ? ' late' : ''}`, dir: 'auto' }, [dueText(t), t.every && R(t.every === 'day' ? 'daily' : 'weekly'), l?.name].filter(Boolean).join(' · '))), t.flag && h('span', { class: 'tl-flag' }, icon('flag')));
      return e;
    }
    function draw() {
      const on = todo.all.filter(has).sort(sort);
      box.replaceChildren(on.length ? h('div', { class: 'group' }, on.some((t) => t.due) && own(), h('div', { class: 'card rows' }, ...on.map(line))) : K.empty(isDone ? 'checklist' : 'check', R(isDone ? 'noDone' : 'allDone'), isDone ? null : R('allDoneSub')));
      if (isDone && on.length) box.append(K.button(R('clear'), K.once(async () => { if (!(await OS.confirm({ title: R('clearAsk'), yes: OS.say('delete'), danger: true }))) return; if (await ctx.get('clear')) { todo.all = todo.all.filter((t) => !t.done); redraw(); } }), { kind: 'danger', wide: true, icon: 'trash' }));
      OS.focus.keep();
    }
    const more = view === 'planned' || view === 'today' ? () => ({ due: secs(new Date(new Date((OS.now() + 3600) * 1000).setMinutes(0, 0, 0))) }) : view === 'flagged' ? () => ({ flag: true }) : () => ({ list: list?.id });
    return {
      title: list ? list.name : R(view), onShow: redraw,
      right: [list && { icon: 'edit', label: R('editList'), run: () => editList(list, (l) => { if (!l) return ctx.pop(); list = l; api.setTitle(l.name); }) }, !isDone && { icon: 'plus', label: R('new'), run: () => editTodo(null, redraw, more()) }].filter(Boolean),
      body(el, a) { api = a; box = h('div', { class: 'tl-box' }); el.append(box); draw(); ctx.redraw = redraw; },
      foot: isDone ? undefined : (el) => { const add = K.once(async () => { const t = f.value.trim(); if (!t) return f.focus(); const r = await OS.ask('reminders', 'save', { title: t, note: '', ...more() }); if (!r.ok) return OS.toast(OS.why('reminders', r), 'error'); f.value = ''; todo.put(r.data); redraw(); }); const f = K.field({ placeholder: R('quick'), max: 120, enter: () => add(), k: 'quick' }); el.append(h('div', { class: 'tl-quick' }, f, K.iconButton('plus', OS.say('add'), add, { kind: 'main' }))); },
    };
  }
  OS.app({
    id: 'reminders', icon: 'checklist', group: 'tools',
    words: { en: { app: 'Reminders', today: 'Today', planned: 'Planned', flagged: 'Flagged', all: 'All', done: 'Done', inbox: 'Reminders', mine: 'My lists', new: 'New reminder', edit: 'Edit reminder', title: 'What to remember?', note: 'Notes', remind: 'Remind me', when: 'When', flag: 'Flag', list: 'List', again: 'Repeat', daily: 'Every day', weekly: 'Every week', delete: 'Delete reminder', newList: 'New list', editList: 'Edit list', listName: 'Name of the list', deleteList: 'Delete list', deleteListAsk: 'Delete “{name}”?', deleteListText: 'Everything on it goes too.', tick: 'Done', nextAt: 'Next: {t}', noDone: 'Nothing done yet', allDone: 'All clear', allDoneSub: 'Nothing left to do here.', clear: 'Delete all done', clearAsk: 'Delete everything that is done?', quick: 'Add a reminder', nothing: 'Nothing to do', 'why.title': 'Give it a name first.', 'why.full': 'Your phone is full: 200 things at most. Delete something first.' },
      fr: { app: 'Rappels', today: 'Aujourd’hui', planned: 'Prévus', flagged: 'Marqués', all: 'Tous', done: 'Terminés', inbox: 'Rappels', mine: 'Mes listes', new: 'Nouveau rappel', edit: 'Modifier le rappel', title: 'Que faut-il retenir ?', note: 'Notes', remind: 'Me rappeler', when: 'Quand', flag: 'Marquer', list: 'Liste', again: 'Répéter', daily: 'Chaque jour', weekly: 'Chaque semaine', delete: 'Supprimer le rappel', newList: 'Nouvelle liste', editList: 'Modifier la liste', listName: 'Nom de la liste', deleteList: 'Supprimer la liste', deleteListAsk: 'Supprimer « {name} » ?', deleteListText: 'Tout ce qu’elle contient disparaît aussi.', tick: 'Fait', nextAt: 'Prochain : {t}', noDone: 'Rien de terminé', allDone: 'Tout est fait', allDoneSub: 'Plus rien à faire ici.', clear: 'Supprimer les terminés', clearAsk: 'Supprimer tout ce qui est terminé ?', quick: 'Ajouter un rappel', nothing: 'Rien à faire', 'why.title': 'Donnez-lui d’abord un nom.', 'why.full': 'Le téléphone est plein : 200 éléments au plus. Supprimez-en d’abord.' } },
    open(ctx, p, fresh) {
      let box, home, want = p.id;
      const draw = () => home?.update();
      const paint = () => {
        const n = (v) => todo.all.filter(VIEWS[v].has).length, open = (t) => !t.done;
        box.replaceChildren(h('div', { class: 'tl-views' }, ...['today', 'planned', 'flagged', 'all'].map((v) => h('button', { class: 'tl-view', 'data-k': `v-${v}`, onclick: () => ctx.push(todoScreen(ctx, v)) }, h('span', {}, icon(VIEWS[v].icon)), h('b', {}, String(n(v))), h('em', {}, R(v))))),
          K.list([{ icon: 'checklist', title: R('inbox'), k: 'inbox', right: String(todo.all.filter((t) => open(t) && !t.list).length), run: () => ctx.push(todoScreen(ctx, 'inbox')) }, ...todo.lists.map((l) => ({ lead: h('span', { class: 'row-ic' }, swatch(l.tint)), title: l.name, k: l.id, right: String(todo.all.filter((t) => open(t) && t.list === l.id).length), run: () => ctx.push(todoScreen(ctx, 'list', l)) })), { icon: 'check', title: R('done'), k: 'done', right: String(n('done')), run: () => ctx.push(todoScreen(ctx, 'done')) }], { title: R('mine') }),
          K.button(R('newList'), () => editList(null, draw), { icon: 'plus', wide: true }));
        const t = want && todo.all.find((x) => x.id === want); want = null;
        if (t) editTodo(t, draw);
      };
      if (fresh) {
        ctx.push({
          title: () => R('app'), right: [{ icon: 'plus', label: () => R('new'), run: () => todo.all && editTodo(null, draw) }], onShow: (a) => { home = a; if (todo.all && box?.isConnected) draw(); },
          body(el) { box = h('div', { class: 'tl-box' }); el.append(box); if (todo.all) return paint(); K.load(box, todo.load, paint, 4); },
        });
        // What is there at once: today, or else everything.
        ctx.detail = () => { if (!todo.all) return; const v = todo.all.some(VIEWS.today.has) ? 'today' : 'all'; fillPane('reminders', () => { OS.running.get('reminders').mark = `v-${v}`; ctx.push(todoScreen(ctx, v)); }); };
        ctx.watch('tools:reminders', () => { if (OS.running.get('reminders')?.panes && box?.isConnected) draw(); ctx.detail(); });
        ctx.on('due', () => { todo.tell?.(); ctx.redraw?.(); });
      } else if (p.id && todo.all) { const t = todo.all.find((x) => x.id === p.id); if (t) editTodo(t, () => { ctx.redraw?.(); draw(); }); }
    },
    detail(ctx) { ctx.detail?.(); },
    widget: {
      sizes: ['s', 'm'], on: ['state', 'tools:reminders'],
      draw(el, size) { const t = OS.state.reminders?.next; el.append(h('div', { class: `tl-w tl-w-todo ${size}` }, h('span', { class: 'tl-w-ic' }, icon('checklist')), h('b', { dir: 'auto' }, t ? t.title : R('nothing')), h('span', { class: t && todo.late(t) ? 'late' : '' }, t?.due ? (t.due > OS.now() ? cap(OS.until(t.due)) : OS.ago(t.due)) : R('app')))); },
    },
  });
  OS.on('reset', () => { alarms.list = null; alarms.stale = true; todo.all = null; todo.lists = []; });

  // ================================================================== weather
  const W = (k, f) => OS.sayIn('weather', k, f);
  const WICON = { sunny: 'sun', clear: 'sun', clouds: 'cloud', overcast: 'cloud', fog: 'fog', drizzle: 'rain', rain: 'rain', thunder: 'storm', hurricane: 'wind' };
  const partOf = (m) => (m === null ? 'day' : m < 330 || m >= 1230 ? 'night' : m < 480 ? 'dawn' : m < 1080 ? 'day' : 'dusk');
  const iconOf = (w, m) => (partOf(m) === 'night' && (w === 'sunny' || w === 'clear') ? 'moon' : WICON[w] ?? 'cloud');
  // Leonida under its sky, as a poster: black, white, greys and red, flat. `still`: for a widget.
  const pale = (w, m) => partOf(m) === 'day' && !['thunder', 'hurricane'].includes(w);
  const rain = (n, id) => { const p = s('pattern', { id: `tl-rain-${id}`, width: 128, height: 256, patternUnits: 'userSpaceOnUse' }, ...Array.from({ length: n }, (_, i) => { const x = (i * 47 + 9) % 124, y = (i * 91 + 20) % 210; return s('path', { d: `M${x} ${y}v${id === 'a' ? 34 : 22}` }); })); return s('svg', { class: `tl-drops ${id}` }, s('defs', {}, p), s('rect', { width: '100%', height: '100%', fill: `url(#tl-rain-${id})` })); };
  function scene(w, m, still) {
    const part = partOf(m), wet = { drizzle: 1, rain: 2, thunder: 3, hurricane: 3 }[w] ?? 0, grey = ['overcast', 'drizzle', 'rain', 'thunder', 'hurricane', 'fog'].includes(w), storm = w === 'thunder' || w === 'hurricane';
    const cloud = (x, y, k, tone, d) => s('svg', { class: `tl-cloud ${tone}`, viewBox: '0 0 220 90', style: `left:${x}%;top:${y}%;width:${k}px;animation-duration:${d}s;animation-delay:${-d * 0.4}s` }, s('path', { d: 'M0 62h220v28H0zM24 34h150v30H24zM62 0h74v36H62zM136 16h34v20h-34z' }));
    const n = { clouds: 4, overcast: 7, drizzle: 6, rain: 7, thunder: 7, hurricane: 7, fog: 2 }[w] ?? 0;
    const clouds = [[-6, 9, 300, 'a', 46], [58, 5, 330, 'b', 58], [22, 30, 250, 'b', 52], [74, 33, 260, 'a', 64], [-12, 42, 240, 'b', 60], [36, 2, 280, 'a', 70], [88, 16, 260, 'b', 66]].slice(0, n).map((c) => cloud(...c));
    // The sun and the moon go over from east to west.
    const day = m ?? 780, up = part === 'night' ? ((day + 1440 - 1230) % 1440) / 540 : (day - 330) / 900, x = 44 + up * 44, y = 58 - Math.sin(Math.PI * Math.min(1, Math.max(0, up))) * 22;
    const stars = part === 'night' && !grey ? h('div', { class: 'tl-stars' }, ...Array.from({ length: still ? 18 : 60 }, (_, i) => h('i', { style: `left:${(i * 37.7) % 100}%;top:${(i * 23.3) % 58}%;opacity:${0.35 + ((i * 7) % 6) / 10}` }))) : null;
    const T = Array.from({ length: 30 }, (_, i) => [i * 36, 26 + ((i * 17) % 5) * 7, 58 + ((i * 53) % 9) * 14]), lights = part !== 'day' || storm;
    const town = s('svg', { class: 'tl-town', viewBox: '0 0 1056 190', preserveAspectRatio: 'xMidYMax slice' }, ...T.map(([a, b, c]) => s('rect', { x: a, y: 190 - c, width: b, height: c })), ...T.filter((_, i) => i % 6 === 2).map(([a, b, c]) => s('rect', { x: a + b / 2 - 1.5, y: 164 - c, width: 3, height: 28 })), ...(lights ? T.flatMap(([a, b, c], i) => Array.from({ length: Math.floor(c / 17) }, (_, q) => Array.from({ length: Math.floor((b - 6) / 11) }, (__, k) => ((q * 7 + k * 5 + i * 3) % 4 ? null : s('rect', { class: (q + i) % 7 ? 'lit' : 'lit red', x: a + 6 + k * 11, y: 198 - c + q * 17, width: 4, height: 6 }))))).flat(2).filter(Boolean) : []));
    const palm = (cls) => s('svg', { class: `tl-palm ${cls}`, viewBox: '0 0 160 260' }, s('path', { d: 'M74 260 72 180 66 96h9l8 84 5 80z' }), s('g', { class: 'crown' }, ...['M72 98 34 74 2 100 36 92z', 'M71 95 48 54 8 52 44 66z', 'M73 93 64 44 38 20 58 52z', 'M74 93 98 52 142 48 104 64z', 'M74 96 116 78 152 108 114 92z', 'M75 95 104 112 112 150 98 118z', 'M72 96 48 118 42 150 56 122z'].map((d) => s('path', { d }))));
    return h('div', { class: `tl-scene ${part}${grey ? ' grey' : ''}${storm ? ' storm' : ''} w-${w ?? 'own'}${still ? ' tl-still' : ''}`, 'aria-hidden': 'true' },
      h('div', { class: 'tl-sky' }), stars, !grey && h('div', { class: part === 'night' ? 'tl-moon' : 'tl-sun', style: { '--x': x.toFixed(1), '--y': `${y.toFixed(1)}%` } }), ...clouds,
      w === 'thunder' && s('svg', { class: 'tl-bolt', viewBox: '0 0 120 300' }, s('path', { d: 'M70 0 22 138h34L30 300l72-190H64L92 0z' })), town, h('div', { class: 'tl-sea' }, h('i'), h('i'), h('i')), w === 'fog' && h('div', { class: 'tl-fog' }, h('i'), h('i'), h('i'), h('i'), h('i')), palm('a'), !still && palm('b'),
      wet ? h('div', { class: `tl-rain r${wet}` }, rain(wet === 1 ? 5 : 11, 'a'), wet > 1 && rain(9, 'b')) : null, w === 'hurricane' && h('div', { class: 'tl-gust' }, h('i'), h('i'), h('i'), h('i')), storm && h('div', { class: 'tl-flash' }));
  }
  OS.app({
    id: 'weather', icon: 'sun', group: 'tools', split: false,
    words: { en: { app: 'Weather', viceCity: 'Leonida', sunny: 'Sunny', clear: 'Clear', clouds: 'Cloudy', overcast: 'Overcast', fog: 'Fog', drizzle: 'Drizzle', rain: 'Rain', thunder: 'Thunderstorm', hurricane: 'Hurricane', own: 'No report', ownSub: 'The station has nothing to report right now.',
        'tip.sunny': 'Not a cloud. Shades on, roof down.', 'tip.clear': 'A clear sky over the bay.', 'tip.clouds': 'Clouds on the move, dry underneath.', 'tip.overcast': 'Grey from the beach to the swamp.', 'tip.fog': 'You won’t see far. Lights on, foot off.', 'tip.drizzle': 'A little wet. The first drops make roads slick.', 'tip.rain': 'Wet roads: brake early.', 'tip.thunder': 'Lightning about. Stay off the water.', 'tip.hurricane': 'Stay inside if you can.', day: 'Day in the city', sunUp: 'Morning', noon: 'Noon', night: 'Night', past: 'Before this', until: 'from {t}', cycle: 'It changes by itself, so nobody knows what comes next.', fixed: 'It stays like this until the city says otherwise.' },
      fr: { app: 'Météo', viceCity: 'Leonida', sunny: 'Ensoleillé', clear: 'Dégagé', clouds: 'Nuageux', overcast: 'Couvert', fog: 'Brouillard', drizzle: 'Bruine', rain: 'Pluie', thunder: 'Orage', hurricane: 'Ouragan', own: 'Pas de bulletin', ownSub: 'La station n’a rien à signaler pour l’instant.',
        'tip.sunny': 'Pas un nuage. Lunettes de soleil, capote ouverte.', 'tip.clear': 'Un ciel dégagé sur la baie.', 'tip.clouds': 'Des nuages qui passent, sec en dessous.', 'tip.overcast': 'Du gris de la plage aux marais.', 'tip.fog': 'On ne voit pas loin. Phares allumés, pied levé.', 'tip.drizzle': 'Un peu d’eau. Les premières gouttes rendent la route glissante.', 'tip.rain': 'Route mouillée : freinez tôt.', 'tip.thunder': 'Des éclairs. Restez loin de l’eau.', 'tip.hurricane': 'Restez à l’abri si possible.', day: 'La journée en ville', sunUp: 'Matin', noon: 'Midi', night: 'Nuit', past: 'Avant ça', until: 'dès {t}', cycle: 'Il change tout seul : personne ne sait ce qui vient.', fixed: 'Il reste ainsi jusqu’à nouvel ordre.' } },
    open(ctx, p, fresh) {
      if (!fresh) return;
      let api, clock_, dot, was = '';
      const look = () => `${city.weather()}|${partOf(city.now())}`;
      const screen = seen('weather', 1000, {
        bare: true, title: 'x', ink: pale(city.weather(), city.now()) ? 'dark' : 'light',
        body(el, a) {
          api = a; was = look();
          const w = city.weather(), m = city.now(), sky = city.sky(), past = arr(sky.past).slice(1).filter((x) => city.weather(x.weather));
          clock_ = h('span', { class: 'num' }); dot = h('i', {}, h('u', {}, icon(partOf(m) === 'night' ? 'moon' : 'sun'))); a.screen.ink = pale(w, m) ? 'dark' : 'light';
          el.append(h('div', { class: `tl-air${pale(w, m) ? ' pale' : ''}` }, scene(w, m), h('div', { class: 'tl-air-head' }, h('span', { class: 'tl-place' }, icon('pin'), W('viceCity'), clock_), h('b', { style: { '--n': W(w ?? 'own').length } }, W(w ?? 'own')), h('p', {}, w ? W(`tip.${w}`) : W('ownSub')))),
            h('div', { class: 'tl-air-cards' }, m !== null && h('section', { class: 'card pad tl-arc' }, h('b', {}, W('day')), h('div', { class: 'tl-way' }, h('div', {}, dot)), h('div', { class: 'tl-way-t' }, ...[0, 6, 12, 18, 24].map((x) => h('span', {}, pad2(x))))),
              past.length ? K.list(past.map((x) => ({ icon: iconOf(x.weather, x.hour * 60), title: W(x.weather), right: typeof x.hour === 'number' ? W('until', { t: clk(x.hour, x.minute) }) : '' })), { title: W('past') }) : null, w && h('p', { class: 'note mid' }, W(sky.cycle ? 'cycle' : 'fixed'))));
        },
      }, () => { if (was !== look()) api.update(); const m = city.now(); clock_.textContent = city.text(); if (m !== null) dot.style.transform = `translateX(${(m / 14.4).toFixed(2)}%)`; });
      ctx.push(screen);
      ctx.watch('tools:sky', () => api?.update());
    },
    widget: {
      sizes: ['s', 'm'], on: ['state', 'tools:sky', 'open'],
      draw(el, size) { const w = city.weather(), m = city.now(); el.append(h('div', { class: `tl-w tl-w-sky ${size}${pale(w, m) ? ' pale' : ''}` }, scene(w, m, true), h('div', {}, h('span', {}, W('viceCity')), h('b', { style: { '--n': W(w ?? 'own').length } }, W(w ?? 'own')), h('span', { class: 'tl-w-line' }, icon(iconOf(w, m)), city.text())))); },
    },
  });

  // ================================================================== compass
  const P = (k, f) => OS.sayIn('compass', k, f);
  const WINDS = ['n', 'ne', 'e', 'se', 's', 'sw', 'w', 'nw'];
  const windOf = (deg) => P(WINDS[Math.round(deg / 45) % 8]);
  const metres = (m) => (m < 1000 ? `${Math.round(m)} m` : `${(m / 1000).toLocaleString(OS.state.lang, { maximumFractionDigits: 1 })} km`);
  OS.app({
    id: 'compass', icon: 'compass', group: 'tools', split: false,
    words: { en: { app: 'Compass', n: 'N', ne: 'NE', e: 'E', se: 'SE', s: 'S', sw: 'SW', w: 'W', nw: 'NW', where: 'Position', height: 'Height', save: 'Save this place', saved: 'Saved places', saveAsk: 'Name this place', placeName: 'Hideout, dock, best view…', done: 'Saved', to: 'To {name}', stop: 'Stop pointing', point: 'Point me there', map: 'Show on the map', way: 'Set a waypoint', wayDone: 'Waypoint set', wayNo: 'The map doesn’t answer.', rename: 'Rename', gone: 'No bearing', goneSub: 'The phone can’t tell where you are right now.', most: 'Twenty places at most.', noFace: 'No direction from the game' },
      fr: { app: 'Boussole', n: 'N', ne: 'NE', e: 'E', se: 'SE', s: 'S', sw: 'SO', w: 'O', nw: 'NO', where: 'Position', height: 'Altitude', save: 'Garder ce lieu', saved: 'Lieux gardés', saveAsk: 'Nommer ce lieu', placeName: 'Planque, quai, belle vue…', done: 'Gardé', to: 'Vers {name}', stop: 'Ne plus indiquer', point: 'M’indiquer la direction', map: 'Voir sur la carte', way: 'Placer un repère', wayDone: 'Repère placé', wayNo: 'La carte ne répond pas.', rename: 'Renommer', gone: 'Aucun cap', goneSub: 'Le téléphone ne sait pas où vous êtes.', most: 'Vingt lieux au plus.', noFace: 'Le jeu ne donne pas la direction' } },
    open(ctx, p, fresh) {
      if (!fresh) return;
      let here = null, goal = null, rose, big, sub, spot, up, mark, toward, off, on, list, busy = false;
      const places = () => arr(ctx.kept('places'));
      const bearing = (t) => (Math.atan2(t.x - here.x, t.y - here.y) * 180 / Math.PI + 360) % 360, far = (t) => Math.hypot(t.x - here.x, t.y - here.y);
      const paint = () => {
        on.hidden = !here; off.hidden = !!here;
        if (!here) return;
        const known = typeof here.heading === 'number', deg = known ? (360 - here.heading + 360) % 360 : 0; // the game counts the other way round
        turn(rose, -deg);
        big.textContent = known ? `${Math.round(deg) % 360}°` : '–'; sub.textContent = known ? windOf(deg) : P('noFace');
        spot.textContent = `${Math.round(here.x)}, ${Math.round(here.y)}`; up.textContent = `${Math.round(here.z)} m`;
        mark.style.opacity = goal ? 1 : 0; toward.hidden = !goal;
        if (goal) { turn(mark, bearing(goal)); toward.replaceChildren(icon('route'), h('span', { dir: 'auto' }, `${P('to', { name: goal.n })} · ${metres(far(goal))}`), icon('close')); }
        for (const e of list.querySelectorAll('[data-far]')) { const t = places()[e.dataset.far]; if (t) e.textContent = `${metres(far(t))} ${windOf(bearing(t))}`; }
      };
      const drawList = () => {
        const all = places();
        list.replaceChildren(...(all.length ? [K.list(all.map((t, i) => ({ icon: 'pin', title: t.n, k: `pl-${i}`, right: h('span', { 'data-far': i }), chevron: false, run: () => OS.menu([
          { icon: 'compass', label: P('point'), run: () => { goal = t; paint(); } }, OS.apps.has('maps') && { icon: 'map', label: P('map'), run: () => OS.go('maps', { x: t.x, y: t.y, z: t.z, name: t.n }) },
          { icon: 'route', label: P('way'), run: async () => { const r = await OS.game('waypoint', { x: t.x, y: t.y, z: t.z }); OS.toast(P(r?.ok ? 'wayDone' : 'wayNo'), r?.ok ? 'ok' : 'error'); } },
          { icon: 'edit', label: P('rename'), run: async () => { const n = await OS.prompt({ title: P('saveAsk'), value: t.n, max: 30 }); if (n) { ctx.keep('places', places().map((x, j) => (j === i ? { ...x, n } : x))); if (goal === t) goal = null; drawList(); } } },
          { icon: 'trash', label: OS.say('delete'), danger: true, run: () => { ctx.keep('places', places().filter((x, j) => j !== i)); if (goal === t) goal = null; drawList(); } }], t.n) })), { title: P('saved') })] : []));
        paint();
      };
      const save = async () => { if (!here) return; const at = { x: Math.round(here.x), y: Math.round(here.y), z: Math.round(here.z) }; if (places().length >= 20) return OS.toast(P('most'), 'error'); const n = await OS.prompt({ title: P('saveAsk'), text: `${at.x}, ${at.y}`, placeholder: P('placeName'), max: 30 }); if (!n) return; ctx.keep('places', [{ n, ...at }, ...places()]); OS.toast(P('done'), 'ok'); drawList(); };
      ctx.push(seen('compass', 250, {
        title: () => P('app'),
        body(el) {
          const ticks = Array.from({ length: 120 }, (_, i) => s('line', { class: i % 10 ? '' : 'ten', x1: 0, x2: 0, y1: -196, y2: i % 10 ? -186 : -176, transform: `rotate(${i * 3})` }));
          const text = (t, a, r, cls) => { const e = s('text', { class: cls, transform: `rotate(${a}) translate(0 ${-r})` }); e.textContent = t; return e; };
          mark = s('g', { class: 'tl-mark' }, s('path', { d: 'M0 -172l13 24a28 28 0 0 0-26 0z' }));
          rose = s('g', { class: 'tl-rose' }, ...ticks, ...[0, 90, 180, 270].map((a, i) => text(P('nesw'[i]), a, 128, i ? 'wind' : 'wind north')), ...[30, 60, 120, 150, 210, 240, 300, 330].map((a) => text(a, a, 150, 'deg')), s('path', { class: 'tip', d: 'M0 -198l10 -0-10 18-10-18z' }), mark);
          big = h('b'); sub = h('span'); spot = h('span', { class: 'num' }); up = h('span', { class: 'num' }); list = h('div', { class: 'tl-box' });
          toward = h('button', { class: 'tl-toward', hidden: true, 'data-k': 'toward', 'aria-label': P('stop'), onclick: () => { goal = null; paint(); } });
          on = h('div', { class: 'tl-find', hidden: true }, h('div', { class: 'tl-compass' }, s('svg', { viewBox: '-210 -210 420 420', 'aria-hidden': 'true' }, s('circle', { class: 'plate', r: 206 }), rose, s('path', { class: 'nose', d: 'M0 -209l9 -1 -9 32 -9 -32z' })), h('div', {}, big, sub)), h('div', { class: 'tl-box' }, toward, K.list([{ icon: 'pin', title: P('where'), right: spot }, { icon: 'upload', title: P('height'), right: up }]), K.button(P('save'), save, { kind: 'main', icon: 'plus', wide: true }), list));
          off = h('div', { class: 'tl-box', hidden: true }, K.empty('compass', P('gone'), P('goneSub')));
          el.append(on, off); drawList(); if (!here) off.hidden = true;
        },
      }, async () => { if (busy) return; busy = true; const r = await OS.game('here'); busy = false; here = r?.ok && r.data && typeof r.data === 'object' ? r.data : null; paint(); }));
    },
  });

  // ================================================================== tips
  // do: a button that shows it at once.
  const TIPS = [
    { id: 'fold', icon: 'fold', rows: 4, do: () => OS.fold(OS.state.form !== 'open'), when: () => !OS.state.inHand }, { id: 'two', icon: 'widgets', rows: 4, do: async () => { if (OS.state.form !== 'open') await OS.fold(true); OS.beside('notes'); }, when: () => !OS.state.inHand }, { id: 'pairs', icon: 'link', rows: 3 },
    { id: 'id', icon: 'id', rows: 4, do: () => OS.go('account'), when: () => OS.apps.has('account') }, { id: 'move', icon: 'home', rows: 4 }, { id: 'keys', icon: 'keypad', rows: 5 }, { id: 'pad', icon: 'game', rows: 6 }, { id: 'calls', icon: 'call-in', rows: 3 }, { id: 'pocket', icon: 'alarm', rows: 4 },
  ];
  // Little drawings that show the hand.
  function demo(kind) {
    const cap_ = (x, cls = '') => h('span', { class: `tl-cap ${cls}` }, x), pic = (vb, ...kids) => s('svg', { viewBox: vb }, ...kids), box = (x, y, w, h_, cls) => s('rect', { x, y, width: w, height: h_, class: cls }), txt = (x, y, v, cls) => { const e = s('text', { x, y, class: cls }); e.textContent = v; return e; };
    const page = (x, w) => [box(x, 24, w, 112, 'glass'), box(x + 10, 36, w * 0.45, 9, 'fg'), ...[56, 74, 92, 110].map((y) => box(x + 10, y, w - 20, 12, 'dim'))];
    const in_ = {
      fold: () => h('div', { class: 'tl-book' }, h('i', { class: 'r' }), h('i', { class: 'l' }), h('u')),
      two: () => pic('0 0 260 160', box(8, 16, 244, 128, 'body'), ...page(14, 114), ...page(132, 114), box(128, 24, 4, 112, 'ink'), box(124, 66, 12, 28, 'red')),
      pairs: () => pic('0 0 260 160', box(34, 42, 76, 76, 'glass'), box(150, 42, 76, 76, 'glass'), box(58, 66, 28, 28, 'fg'), box(174, 66, 28, 28, 'red'), box(110, 77, 40, 6, 'red')),
      id: () => pic('0 0 260 160', box(30, 20, 200, 120, 'glass'), box(30, 20, 200, 5, 'red'), s('circle', { cx: 74, cy: 78, r: 26, class: 'fg' }), box(116, 58, 92, 12, 'fg'), box(116, 80, 70, 8, 'dim'), box(116, 96, 82, 8, 'dim'), txt(44, 130, 'LEONIDA ID', 'cap')),
      move: () => h('div', { class: 'tl-mini' }, h('div', { class: 'page' }, h('i'), h('i'), h('i')), h('s'), h('em')),
      keys: () => h('div', { class: 'tl-caps' }, cap_('↑'), h('div', {}, cap_('←'), cap_('↓'), cap_('→')), h('div', {}, cap_('Enter', 'w'), cap_('⌫', 'w'))), pad: () => h('div', { class: 'tl-pad' }, cap_('Y', 'y'), cap_('X', 'x'), cap_('B', 'b'), cap_('A', 'a')),
      calls: () => h('div', { class: 'tl-says' }, ...['/phone', '/answer', '/hangup'].map((x) => h('code', {}, x))), pocket: () => h('div', { class: 'tl-bell' }, icon('alarm')),
    }[kind]();
    return h('div', { class: 'tl-demo', 'aria-hidden': 'true' }, in_);
  }
  const X = (k) => OS.sayIn('tips', k);
  OS.app({
    id: 'tips', icon: 'star', group: 'tools',
    words: { en: { app: 'Tips', hello: 'One phone, two sizes', helloSub: 'Nine short pages. Most have a button that shows it at once.', got: 'Got it', read: 'Read', next: 'Next tip', 'fold.do': 'Fold it now', 'two.do': 'Show me two apps', 'id.do': 'Open Leonida ID',
        'fold.t': 'Open and close', 'fold.s': 'It folds like a book', 'fold.1': 'Press the key at the side of the phone: it opens. Press it again: it closes.', 'fold.2': 'Closed, everything fits in one hand.', 'fold.3': 'Open, lists stay at the left and what you picked is at the right.', 'fold.4': 'Nothing is lost: what you typed, a call and a running game go on.',
        'two.t': 'Two apps at once', 'two.s': 'Side by side, half each', 'two.1': 'It takes the open phone. Closed, there is one app at a time.', 'two.2': 'The map beside your messages, the bank beside the calculator: any two.', 'two.3': 'Press into an app to use it. The other one stays where it is.', 'two.4': 'Home leaves both.',
        'pairs.t': 'Pairs', 'pairs.s': 'Two that belong together', 'pairs.1': 'With two apps side by side, press the mark on the line between them.', 'pairs.2': 'The mark turns red: from now on they open together.', 'pairs.3': 'Press it again and they go their own ways.',
        'id.t': 'Leonida ID', 'id.s': 'One name for everything', 'id.1': 'You choose it when you start the phone the first time.', 'id.2': 'Your handle works like a number: people find you by it.', 'id.3': 'Leonida Cloud keeps notes, photos and settings with your character, not with the phone.', 'id.4': 'Another phone in your pocket? Everything is on it already.',
        'move.t': 'Getting around', 'move.s': 'One bar does it all', 'move.1': 'Press the bar at the foot, or pull it up: home.', 'move.2': 'Pull it up and hold: every open app side by side.', 'move.3': 'Closed, drag from the left edge: one screen back.', 'move.4': 'Pull a sheet down to put it away.',
        'keys.t': 'With the keyboard', 'keys.s': 'Four arrows and Enter', 'keys.1': 'Arrows move the highlight, from the left side to the right as well.', 'keys.2': 'Enter presses what is lit.', 'keys.3': 'Left and right turn drums and sliders. Enter goes on to the next drum.', 'keys.4': 'Backspace or Esc goes back.', 'keys.5': 'Press a text field first, then type.',
        'pad.t': 'With a controller', 'pad.s': 'Every button has a job', 'pad.1': 'D-pad: move. Hold it to keep moving.', 'pad.2': 'A: press. B: back.', 'pad.3': 'X: home. Y: notifications.', 'pad.4': 'LB and RB: the tab beside this one.', 'pad.5': 'Right stick: scroll.', 'pad.6': 'In the keyboard X deletes, Y is a space, LB is shift.',
        'calls.t': 'Quick words', 'calls.s': 'For the chat box', 'calls.1': '/phone takes it out. /phone cars opens an app at once.', 'calls.2': '/answer takes a call without looking.', 'calls.3': '/hangup ends it.',
        'pocket.t': 'In your pocket', 'pocket.s': 'It works while it is away', 'pocket.1': 'Alarms and timers ring with the phone put away.', 'pocket.2': 'An alarm follows the city’s clock, or your own if you like.', 'pocket.3': 'Reminders that came due while you were gone are told when you are back.', 'pocket.4': 'What goes on now, a call or a timer, stands around the camera. Press it to go there.' },
      fr: { app: 'Astuces', hello: 'Un téléphone, deux tailles', helloSub: 'Neuf petites pages. La plupart ont un bouton qui montre tout de suite.', got: 'Compris', read: 'Lu', next: 'Astuce suivante', 'fold.do': 'Le plier maintenant', 'two.do': 'Montrer deux apps', 'id.do': 'Ouvrir Leonida ID',
        'fold.t': 'Ouvrir et fermer', 'fold.s': 'Il se plie comme un livre', 'fold.1': 'Appuyez sur la touche au bord du téléphone : il s’ouvre. Encore une fois : il se ferme.', 'fold.2': 'Fermé, tout tient dans une main.', 'fold.3': 'Ouvert, les listes restent à gauche et votre choix s’affiche à droite.', 'fold.4': 'Rien ne se perd : texte tapé, appel et partie en cours continuent.',
        'two.t': 'Deux apps à la fois', 'two.s': 'Côte à côte, moitié-moitié', 'two.1': 'Il faut le téléphone ouvert. Fermé, il montre une app à la fois.', 'two.2': 'La carte à côté des messages, la banque à côté de la calculatrice : n’importe lesquelles.', 'two.3': 'Appuyez dans une app pour l’utiliser. L’autre reste en place.', 'two.4': 'L’accueil quitte les deux.',
        'pairs.t': 'Paires', 'pairs.s': 'Deux qui vont ensemble', 'pairs.1': 'Avec deux apps côte à côte, appuyez sur la marque de la ligne entre elles.', 'pairs.2': 'La marque devient rouge : désormais, elles s’ouvrent ensemble.', 'pairs.3': 'Appuyez encore et chacune reprend sa route.',
        'id.t': 'Leonida ID', 'id.s': 'Un seul nom pour tout', 'id.1': 'Vous le choisissez au premier démarrage du téléphone.', 'id.2': 'Votre pseudo marche comme un numéro : on vous trouve grâce à lui.', 'id.3': 'Leonida Cloud garde notes, photos et réglages avec votre personnage, pas avec l’appareil.', 'id.4': 'Un autre téléphone en poche ? Tout y est déjà.',
        'move.t': 'Se déplacer', 'move.s': 'Une barre suffit', 'move.1': 'Appuyez sur la barre du bas, ou tirez-la vers le haut : accueil.', 'move.2': 'Tirez-la et maintenez : toutes les apps ouvertes côte à côte.', 'move.3': 'Fermé, glissez depuis le bord gauche : un écran en arrière.', 'move.4': 'Tirez une fiche vers le bas pour la fermer.',
        'keys.t': 'Au clavier', 'keys.s': 'Quatre flèches et Entrée', 'keys.1': 'Les flèches déplacent la sélection, du côté gauche au droit aussi.', 'keys.2': 'Entrée appuie sur ce qui est choisi.', 'keys.3': 'Gauche et droite tournent molettes et curseurs. Entrée passe à la molette suivante.', 'keys.4': 'Retour arrière ou Échap revient en arrière.', 'keys.5': 'Choisissez d’abord un champ de texte, puis tapez.',
        'pad.t': 'À la manette', 'pad.s': 'Chaque bouton a son rôle', 'pad.1': 'Croix : se déplacer. Maintenez pour continuer.', 'pad.2': 'A : appuyer. B : retour.', 'pad.3': 'X : accueil. Y : notifications.', 'pad.4': 'LB et RB : l’onglet d’à côté.', 'pad.5': 'Stick droit : défiler.', 'pad.6': 'Sur le clavier, X efface, Y est une espace, LB la majuscule.',
        'calls.t': 'Mots rapides', 'calls.s': 'Pour le chat', 'calls.1': '/phone sort le téléphone. /phone cars ouvre une app tout de suite.', 'calls.2': '/answer décroche sans regarder.', 'calls.3': '/hangup raccroche.',
        'pocket.t': 'Dans la poche', 'pocket.s': 'Il travaille même rangé', 'pocket.1': 'Réveils et minuteurs sonnent quand le téléphone est rangé.', 'pocket.2': 'Un réveil suit l’heure de la ville, ou la vôtre si vous voulez.', 'pocket.3': 'Les rappels échus en votre absence vous sont dits à votre retour.', 'pocket.4': 'Ce qui se passe, un appel ou un minuteur, s’affiche autour de la caméra. Appuyez pour y aller.' } },
    open(ctx, p, fresh) {
      if (!fresh) return;
      const read = () => arr(ctx.kept('read')); let first_;
      const page = (i) => { const v = TIPS[i]; return { title: X(`${v.id}.t`), onShow: () => { if (!read().includes(v.id)) ctx.keep('read', [...read(), v.id]); }, body(el) {
        const go = i + 1 < TIPS.length ? K.button(X('next'), () => { const run = OS.running.get('tips'); run.mark = TIPS[i + 1].id; run.auto = false; ctx.replace(page(i + 1)); }, { kind: 'main', wide: true }) : K.button(X('got'), () => ctx.pop(), { kind: 'main', wide: true });
        el.append(demo(v.id), h('p', { class: 'tl-lead' }, X(`${v.id}.s`)), h('ol', { class: 'card tl-steps' }, ...Array.from({ length: v.rows }, (_, n) => h('li', {}, h('i', {}, String(n + 1)), h('span', {}, X(`${v.id}.${n + 1}`))))), h('div', { class: 'tl-two' }, v.do && v.when() && K.button(X(`${v.id}.do`), v.do, { wide: true, k: 'do' }), go));
      } }; };
      ctx.detail = () => fillPane('tips', () => { const i = Math.max(0, TIPS.findIndex((v) => !read().includes(v.id))); OS.running.get('tips').mark = TIPS[i].id; ctx.push(page(i)); });
      ctx.watch('kept', (id) => { if (id === 'tips' && first_?.el.isConnected) first_.update(); });
      ctx.push({ title: () => X('app'), onShow: (a) => { first_ = a; }, body(el) { el.append(h('div', { class: 'tl-hello' }, h('b', {}, X('hello')), h('p', {}, X('helloSub')), h('div', {}, ...TIPS.map((v) => h('i', { class: read().includes(v.id) ? 'on' : '' })))), K.list(TIPS.map((v, i) => ({ icon: v.icon, title: X(`${v.id}.t`), sub: X(`${v.id}.s`), k: v.id, right: read().includes(v.id) ? icon('check') : null, run: () => ctx.push(page(i)) })))); } });
    },
    detail(ctx) { ctx.detail?.(); },
  });
})();
