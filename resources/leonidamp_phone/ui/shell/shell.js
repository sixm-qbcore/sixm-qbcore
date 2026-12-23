// What is around the apps: status bar, lock screen, home with its pages, widgets and library, search, control and notice centre,
// the open apps, the first start, and the apps other resources bring. Nothing here decides anything; it is kept with OS.setPref.
'use strict';
OS.shell = (() => {
  const K = OS.kit, { h, s, icon, text } = K, { state, move, EASE, pref, setPref } = OS, say = OS.say, arr = OS.arr;
  const $ = (id) => document.getElementById(id), screen = OS.screen, html = document.documentElement;
  const add = (id, props = {}) => { const e = h('section', { id, hidden: true, ...props }); screen.append(e); return e; };
  const wall = $('wall'), home = $('home'), lock = $('lock'), status = $('status');
  const shownApp = (id) => OS.apps.has(id) && OS.shown(OS.apps.get(id));
  const two = (n) => String(n).padStart(2, '0');
  if (OS.icons) OS.icons.columns ??= { line: 'M3.500 4.500h17v15h-17zM12 4.500v15' };
  const at = (e, axis = 'm41') => new DOMMatrix(getComputedStyle(e).transform)[axis];
  // What moves the highlight into view must never move the screen itself.
  screen.addEventListener('scroll', () => { screen.scrollTop = screen.scrollLeft = 0; });

  // ------------------------------------------------------------------ time: always the city's clock (OS.time), the day is the real one
  const clock = () => { const t = OS.time(OS.now()), [H, M] = t.split(':').map(Number); return { H, M, text: t }; };
  const date = (o = { weekday: 'long', day: 'numeric', month: 'long' }) => { const t = OS.time(OS.now(), o); return t[0].toUpperCase() + t.slice(1); };
  const SKY = { clear: 'sun', extrasunny: 'sun', sunny: 'sun', cloudy: 'cloud', clouds: 'cloud', overcast: 'cloud', rain: 'rain', clearing: 'rain', drizzle: 'rain', thunder: 'storm', storm: 'storm', hurricane: 'storm', fog: 'fog', foggy: 'fog', smog: 'fog', haze: 'fog', wind: 'wind', windy: 'wind', snow: 'snow' };
  const weather = () => { const t = String(state.world?.weather ?? '').toLowerCase().replace(/[^a-z]/g, ''); return SKY[t] ?? (t ? Object.entries(SKY).find(([k]) => t.includes(k))?.[1] ?? null : null); };
  const isNight = () => { const { H } = clock(); return H < 6 || H >= 20; };
  const weatherIcon = () => { const w = weather(); return w === 'sun' && isNight() ? 'moon' : w; };

  // ------------------------------------------------------------------ wallpapers: open, the same picture shows more at both sides
  const PLAIN = { name: { en: 'Plain', fr: 'Uni' }, tone: 'dark', css: 'linear-gradient(118deg, #0b0b0c 62%, #e3173e 62% 66%, #141416 66%)', blur: '#101012' };
  const wallOf = (id) => (String(id).startsWith('photo:') ? { photo: String(id).slice(6), tone: 'dark' } : OS.walls?.[id] ?? OS.walls?.leonida ?? PLAIN);
  function paint(e, id = pref('wall'), form = state.form) {
    const w = wallOf(id), key = `${id}:${form === 'open' ? 'open' : 'cover'}:${w === PLAIN}`;
    if (e.dataset.wall === key) return;
    e.dataset.wall = key;
    if (!w.photo) { e.style.background = (form === 'open' && w.wide) || w.css; e.style.backgroundSize = 'cover'; e.style.backgroundPosition = 'center'; return; }
    e.style.background = '#131315 center/cover';
    OS.picture(w.photo, 'full').then((src) => { if (e.dataset.wall !== key) return; if (src) e.style.backgroundImage = `url("${src}")`; else { delete e.dataset.wall; paint(e, 'leonida', form); } });
  }
  // Behind what lies over the home screen: nearly black (or white), with a breath of the wallpaper: a few plain gradients, or a photo blurred once.
  function haze() {
    const i = h('i'), e = h('div', { class: 'haze' }, i);
    e.now = () => { const id = pref('wall'), w = wallOf(id); if (e.dataset.wall === id) return; e.dataset.wall = id; e.classList.toggle('pic', !!w.photo); i.style.background = w.photo ? '#2a2a2e' : w.blur ?? w.base ?? w.css; if (w.photo) OS.picture(w.photo, 'thumb').then((src) => { if (src && e.dataset.wall === id) i.style.background = `url("${src}") center/cover`; }); };
    return e;
  }
  const tone = () => wallOf(pref('wall')).tone ?? 'dark';

  function look() {
    const l = pref('lang');
    if (l && l !== state.lang) { state.lang = l; html.lang = l; }
    paint(wall); if (state.locked) paint(lockWall); for (const e of screen.querySelectorAll('.on > .haze')) e.now?.();
    html.dataset.tone = tone(); html.dataset.wall = String(pref('wall')).split(':')[0]; html.toggleAttribute('data-photo', String(pref('wall')).startsWith('photo:'));
    ink();
  }

  // ------------------------------------------------------------------ status bar
  const stTime = h('b', { class: 'num' }), stDuty = h('i', { class: 'st-duty', hidden: true }), stBell = icon('bell-off', 'st-bell'), stLock = icon('lock', 'st-lock');
  status.append(h('div', { class: 'st-l' }, stTime, stDuty, stBell), h('div', { class: 'st-r' }, stLock, icon('signal'), icon('wifi'), icon('battery', 'st-bat')));
  const working = () => !!(state.job?.name && state.job.name !== 'unemployed');
  function bar() {
    const t = clock().text;
    if (stTime.textContent !== t) { stTime.textContent = t; OS.fire('minute'); }
    stDuty.hidden = !(working() && state.job.duty); stBell.classList.toggle('gone', !pref('dnd')); stLock.classList.toggle('gone', !state.locked);
    status.classList.toggle('locked', state.locked);
  }
  // White or black, by what lies under it.
  let inkFrame = 0;
  function ink() {
    if (inkFrame) return;
    inkFrame = requestAnimationFrame(() => {
      inkFrame = 0;
      const id = OS.front(), run = id && OS.running.get(id), top = run?.stack.at(-1);
      let to;
      const own = html.dataset.theme === 'light' ? 'dark' : 'light';
      if (panel || deck.isOpen() || searching || (!state.locked && !run && atLib() && (!two_() || library.classList.contains('broad')))) to = own;
      else if (state.locked || !run) to = tone() === 'light' ? 'dark' : 'light';
      else to = top?.screen.ink ?? OS.apps.get(id)?.ink ?? (html.dataset.theme === 'light' ? 'dark' : 'light');
      if (setup.isOpen()) to = setup.dark() ? 'light' : 'dark';
      // Open, the library may lie at the right half only.
      const right = two_() && !state.locked && !run && !setup.isOpen() && atLib() ? (html.dataset.theme === 'light' ? 'dark' : 'light') : to;
      if (status.dataset.ink !== to) status.dataset.ink = to;
      if (status.dataset.right !== right) status.dataset.right = right;
    });
  }
  new MutationObserver(ink).observe($('apps'), { childList: true, subtree: true });
  // A minute of the city is two seconds long: looked at often, written only when it changed.
  setInterval(() => { if (state.open) bar(); }, 250);

  // ------------------------------------------------------------------ the next thing: calendar, alarms, jobs name theirs with OS.next(fn)
  const nexts = [];
  OS.next = (fn) => { nexts.push(fn); };
  function coming() {
    const list = nexts.map((fn) => OS.safe(fn)).filter((x) => x?.title && (!x.at || x.at > OS.now() - 60)).sort((a, b) => (a.at ?? 0) - (b.at ?? 0));
    if (list[0]) return { icon: 'calendar', ...list[0], when: list[0].at ? list[0].city ? OS.time(list[0].at) : OS.until(list[0].at) : null };
    const live = OS.island.list().find((x) => x.kind !== 'call' && (x.title || x.left));
    if (live) return { title: live.title ?? live.left, text: live.text ?? '', icon: live.icon ?? 'timer', app: live.app, open: live.open, when: OS.island.clockOf(live) };
    const n = state.notices.find((x) => shownApp(x.app));
    if (n) { const w = OS.noticeWords(n); return { title: w.title, text: w.text, icon: OS.apps.get(n.app).icon, app: n.app, params: n.params, when: OS.ago(n.at) }; }
    if (working()) return { title: state.job.label, text: say(state.job.duty ? 'duty.on' : 'duty.off'), icon: 'briefcase', app: shownApp('jobs') ? 'jobs' : null };
    return { title: say('quiet'), text: say('quiet.text'), icon: 'check' };
  }

  // ------------------------------------------------------------------ the city as a poster in black, white and red: its sky at this hour, its weather
  const HOURS = [[0, 9, 14], [4.8, 13, 26], [6.6, 40, 96], [9, 196, 236], [17, 200, 238], [18.8, 34, 78], [20.6, 12, 26], [24, 9, 14]];
  const TOWERS = [[0, 60, 30], [28, 96, 24], [50, 70, 38], [86, 132, 22], [106, 84, 32], [136, 160, 24], [158, 104, 30], [186, 64, 30], [214, 120, 24], [236, 184, 22], [256, 92, 38], [292, 138, 22], [312, 74, 36], [346, 110, 28], [372, 60, 34], [404, 88, 26], [428, 52, 40]];
  const grey = (v) => { const x = Math.round(v).toString(16).padStart(2, '0'); return `#${x}${x}${x}`; };
  function city(size) {
    const { H, M } = clock(), t = H + M / 60, i = Math.max(1, HOURS.findIndex(([x]) => x > t)), a = HOURS[i - 1], b = HOURS[i], k = (t - a[0]) / (b[0] - a[0]), w = weather(), dull = w && w !== 'sun' && w !== 'wind';
    let top = a[1] + (b[1] - a[1]) * k, low = a[2] + (b[2] - a[2]) * k; if (dull) { top *= 0.72; low *= 0.8; }
    const day = t >= 6 && t < 19.6, f = day ? (t - 6) / 13.6 : ((t - 19.6 + 24) % 24) / 10.4, hh = size === 'l' ? 278 : 162, base = hh - 22, light = top > 110;
    const x = 250 + f * 150, y = base - 20 - Math.sin(Math.PI * f) * (hh * 0.52), r = size === 'l' ? 58 : 36, id = `c${Math.random().toString(36).slice(2, 8)}`;
    const e = s('svg', { viewBox: `0 0 464 ${hh}`, preserveAspectRatio: 'xMidYMax slice', class: 'city', 'aria-hidden': 'true' });
    e.append(s('defs', {}, s('linearGradient', { id, x1: 0, y1: 0, x2: 0, y2: 1 }, s('stop', { offset: 0, 'stop-color': grey(top) }), s('stop', { offset: 0.92, 'stop-color': grey(low) }))), s('rect', { width: 464, height: hh, fill: `url(#${id})` }));
    e.append(s('path', { d: `M330 0h134v${hh}H${330 - hh * 0.36}z`, fill: light ? '#fff' : '#fff', opacity: light ? 0.28 : 0.035 }));
    if (!day && !dull) for (let n = 0; n < 24; n++) e.append(s('rect', { x: (n * 97) % 460, y: (n * 43) % (hh * 0.55), width: n % 4 ? 1.4 : 2.2, height: n % 4 ? 1.4 : 2.2, fill: '#fff', opacity: 0.3 + ((n * 7) % 5) / 10 }));
    if (day) { e.append(s('circle', { cx: x, cy: y, r, fill: '#e3173e', opacity: dull ? 0.5 : 1 })); if (y > base - 70) for (let n = 0; n < 5; n++) e.append(s('rect', { x: x - r - 2, y: y + 4 + n * (r / 5.500), width: r * 2 + 4, height: 1.4 + n * 0.9, fill: grey(low) })); } else e.append(s('circle', { cx: x, cy: y, r: r * 0.6, fill: '#f2f2f2', opacity: dull ? 0.4 : 1 }), s('circle', { cx: x - r * 0.22, cy: y - r * 0.1, r: r * 0.54, fill: grey(top + 2) }));
    if (dull) for (const [cx, cy, z] of [[330, 0.2, 1.3], [250, 0.36, 0.9], [410, 0.42, 1]]) e.append(s('path', { d: 'M-52 14h100l8-14-12-14h-18l-8-16h-34l-8 14h-20z', transform: `translate(${cx} ${hh * cy}) scale(${z})`, fill: light ? '#8a8a91' : '#4a4a50', opacity: 0.85 }));
    const h_ = size === 'l' ? 0.86 : 0.5, far = light ? '#a9a9ae' : '#232327', near = light ? '#0b0b0c' : '#050506', lit = t < 6.8 || t > 18;
    for (const [bx, bh, bw] of TOWERS) e.append(s('rect', { x: (bx * 1.1 + 22) % 460, y: base - bh * h_ * 0.95, width: bw * 0.8, height: bh * h_, fill: far }));
    TOWERS.forEach(([bx, bh, bw], n) => {
      const top_ = base - bh * h_ * 0.62; e.append(s('path', { d: `M${bx} ${base}V${top_ + (n % 3 === 1 ? 7 : 0)}L${bx + bw} ${top_}V${base}z`, fill: near }));
      if (lit) for (let j = 0; j < 6; j++) if ((n + j * 5) % 3) e.append(s('rect', { x: bx + 5 + (j % 2) * (bw - 14), y: top_ + 11 + Math.floor(j / 2) * 10, width: 3, height: 4, fill: (n * 3 + j) % 11 === 0 ? '#e3173e' : '#f2f2f2', opacity: 0.75 }));
    });
    e.append(s('rect', { x: 0, y: base, width: 464, height: 22, fill: near }), s('rect', { x: 0, y: base, width: 464, height: 1.5, fill: '#e3173e' }));
    if (w === 'rain' || w === 'storm') for (let n = 0; n < 40; n++) { const rx = (n * 61) % 470, ry = (n * 37) % (hh - 40); e.append(s('path', { d: `M${rx} ${ry}l-5 15`, stroke: '#fff', 'stroke-width': 1.4, opacity: 0.38 })); }
    if (w === 'storm') e.append(s('path', { d: 'M336 40l-20 38h14l-10 34 32-46h-16l12-26z', fill: '#e3173e' }));
    if (w === 'fog') for (let n = 0; n < 5; n++) e.append(s('rect', { x: -20 + n * 34, y: hh * 0.5 + n * 13, width: 350, height: 6, fill: '#fff', opacity: 0.16 }));
    e.dataset.light = light ? '1' : '';
    return e;
  }

  // ------------------------------------------------------------------ widgets: the shell's own and those of the apps. Boxes at --tile 1: s 218 x 162, m 444 x 162, l 444 x 278
  const WIDGETS = {
    city: { sizes: ['m', 's', 'l'], name: () => say('w.city'), on: ['minute', 'state'], app: 'weather', draw(e, size) { const w = weather(), sky = city(size); e.classList.add('w-city'); if (sky.dataset.light) e.classList.add('lit'); e.append(sky, h('div', { class: 'w-city-t' }, h('b', { class: 'num' }, clock().text), h('span', {}, date(size === 's' ? { weekday: 'short', day: 'numeric', month: 'short' } : undefined))), ...(w && size !== 's' ? [h('div', { class: 'w-city-w' }, icon(weatherIcon()), h('span', {}, say(`sky.${w}`)))] : [])); } },
    money: { sizes: ['s', 'm'], name: () => say('w.money'), on: ['state'], app: 'wallet', draw(e) { e.classList.add('w-money'); e.append(h('span', { class: 'w-h' }, say('bank'), icon('wallet')), h('b', { class: 'num w-n', style: { '--l': OS.money(state.money.bank).length } }, OS.money(state.money.bank)), h('span', { class: 'w-f' }, h('span', {}, say('cash')), h('b', { class: 'num' }, OS.money(state.money.cash)))); } },
    next: { sizes: ['s', 'm'], name: () => say('w.next'), on: ['minute', 'state', 'notices', 'activity'], open: () => { const x = coming(); return x.open ? OS.island.target(x) : x.app ? () => OS.go(x.app, x.params) : null; }, draw(e) { const x = coming(); e.classList.add('w-next'); e.append(h('span', { class: 'w-h' }, h('span', {}, x.when ?? say('w.next')), icon(x.icon)), h('b', { dir: 'auto' }, text(x.title)), x.text && x.text !== x.when ? h('span', { class: 'w-sub', dir: 'auto' }, text(x.text)) : ''); } },
    latest: { sizes: ['m'], name: () => say('notices'), on: ['minute', 'state', 'notices'], open: () => () => show('nc'), draw(e) { const l = state.notices.filter((n) => OS.apps.has(n.app)).slice(0, 2); e.classList.add('w-latest'); e.append(h('span', { class: 'w-h' }, say('notices'), h('i', { class: 'num' }, state.notices.length ? String(state.notices.length) : '')), ...(l.length ? l.map((n) => { const w = OS.noticeWords(n); return h('div', { class: 'w-row' }, K.tile(n.app, 'sm'), h('span', {}, h('b', { dir: 'auto' }, text(w.title)), h('span', { dir: 'auto' }, text(w.text))), h('small', {}, OS.ago(n.at))); }) : [h('div', { class: 'w-row none' }, icon('check'), h('span', {}, h('b', {}, say('quiet')), h('span', {}, say('quiet.text'))))])); } },
  };
  const widgetOf = (id) => { if (WIDGETS[id]) return WIDGETS[id]; const a = OS.apps.get(id); return a?.widget && OS.shown(a) ? { ...a.widget, sizes: a.widget.sizes ?? ['s'], name: () => OS.appName(id), app: id } : null; };
  function drawWidget(id, size) {
    const w = widgetOf(id), box = h('div', { class: `w w-${size}`, 'data-w': id });
    const draw = () => { box.replaceChildren(); box.className = `w w-${size}`; OS.safe(w.draw, box, size); box._at = Date.now(); };
    draw(); box._draw = draw;
    return box;
  }
  // Redrawn when what they show changes, and only while somebody can see them.
  let widgetEars = [], stale = false;
  function listen() {
    for (const f of widgetEars.splice(0)) f();
    const by = new Map();
    for (const e of home.querySelectorAll('.it .w')) for (const ev of arr(widgetOf(e.dataset.w)?.on ?? ['state'])) { if (!by.has(ev)) by.set(ev, []); by.get(ev).push(e); }
    for (const [ev, list] of by) widgetEars.push(OS.on(ev, () => { if (!state.open || OS.front()) { stale = true; return; } for (const e of list) refresh(e, ev); }));
  }
  // With the minute only what it changes: the sky each ten minutes of the city, a list when a line of it reads differently.
  const same = { next: () => { const x = coming(); return [x.title, x.text, x.when]; }, latest: () => state.notices.slice(0, 2).map((n) => [n.id, OS.ago(n.at)]) };
  function onMinute(e) {
    const id = e.dataset.w;
    if (id === 'city') { const c = clock(), k = `${c.H}:${Math.floor(c.M / 10)}:${weather()}`, b = e.querySelector('.w-city-t b'); if (e._min === k && b) { b.textContent = c.text; return true; } e._min = k; return false; }
    if (!same[id]) return false;
    const k = JSON.stringify(same[id]()); if (e._min === k) return true; e._min = k; return false;
  }
  const refresh = (e, ev) => { if (turning()) { late.add(e); return; } if (ev === 'minute' && onMinute(e)) return; if (ev === 'state') { const k = JSON.stringify([state.money, state.job, state.world?.weather]); if (WIDGETS[e.dataset.w] && e._k === k) return; e._k = k; } OS.safe(e._draw); };
  const freshen = () => { if (stale && state.open) { stale = false; for (const e of home.querySelectorAll('.it .w')) OS.safe(e._draw); } };

  // ------------------------------------------------------------------ home: what lies where. A page is a list of keys, 'bills' or
  // 'w:money:s'. It is laid in bands: a band of tiles, or one of widgets. Closed one page is seen; open two, left and right of the
  // fold, and before the first one lies the board: widgets only, for which the closed phone has no room.
  const CW = 128, MOST = 9, DOCK = 4;
  const geo = () => (state.form === 'tall' ? { W: 512, U: 66, Y: 66, rows: 12 } : state.form === 'open' ? { W: 528, U: 58, Y: 57, rows: MOST } : { W: 512, U: 58, Y: 57, rows: MOST });
  const two_ = () => state.form === 'open', wide = () => (two_() ? 1056 : 512), tall = () => (state.form === 'tall' ? 1024 : 744);
  const GROUPS = ['talk', 'city', 'money', 'tools', 'play', 'system'];
  const FIRST = ['maps', 'contacts', 'photos', 'taxi', 'cars', 'homes', 'jobs', 'bills', 'sos', 'music', 'chirps', 'settings'], DOCKED = ['phone', 'messages', 'camera', 'wallet', 'photos', 'maps', 'settings', 'notes'];
  const isW = (k) => k.startsWith('w:'), idOf = (k) => (isW(k) ? k.split(':')[1] : k), sizeOf = (k) => (isW(k) ? k.split(':')[2] : 't');
  const cells = (k) => ({ t: [1, 2], s: [2, 3], m: [4, 3], l: [4, 5] })[sizeOf(k)] ?? [4, 3];
  const valid = (k) => (isW(k) ? !!widgetOf(idOf(k))?.sizes.includes(sizeOf(k)) : shownApp(k));
  const everyApp = () => [...OS.apps.values()].filter((a) => OS.shown(a)).sort((a, b) => GROUPS.indexOf(a.group ?? 'tools') - GROUPS.indexOf(b.group ?? 'tools')).map((a) => a.id);
  function pack(keys, rows = MOST) {
    const bands = [], rest = [], pos = new Map(); let used = 0;
    for (const k of keys) {
      const [w, hh] = cells(k); let b = null, c = -1;
      for (const x of bands) { if (hh > x.h || (hh !== x.h && isW(k))) continue; for (let i = 0; i + w <= 4 && c < 0; i++) if (x.free.slice(i, i + w).every(Boolean)) c = i; if (c >= 0) { b = x; break; } }
      if (!b) { if (used + hh > rows) { rest.push(k); continue; } b = { y: used, h: hh, free: [true, true, true, true] }; bands.push(b); used += hh; c = 0; }
      for (let i = c; i < c + w; i++) b.free[i] = false;
      pos.set(k, { c, r: b.y + (b.h - hh) / 2, w, h: hh });
    }
    // Icons have more air above them than widgets: where they come first, the page begins as high as one with a widget.
    if (pos.size && !isW([...pos.keys()][0])) for (const p of pos.values()) p.up = 11;
    return { pos, rest };
  }
  let model = null, page = 0, editing = false;
  function byDefault() {
    const all = everyApp(), dock = DOCKED.filter((a) => all.includes(a)).slice(0, DOCK);
    const left = all.filter((a) => !dock.includes(a)).sort((a, b) => (FIRST.indexOf(a) + 1 || 99) - (FIRST.indexOf(b) + 1 || 99));
    return { dock, board: ['w:city:l', 'w:money:s', 'w:next:s', 'w:latest:m'], pages: [['w:city:m', ...left.slice(0, 12)], left.slice(12)], away: [] };
  }
  // The kept one, with new apps at the end and what no longer fits on the page after.
  function arrange() {
    const kept = pref('home'), first = byDefault();
    const m = kept?.pages ? { dock: arr(kept.dock), board: kept.board ? arr(kept.board) : first.board, pages: arr(kept.pages).map(arr), away: arr(kept.away) } : first;
    const has = new Set([...m.dock, ...m.pages.flat(), ...m.away]);
    for (const id of everyApp()) if (!has.has(id)) (m.pages.at(-1) ?? (m.pages.push([]), m.pages[0])).push(id);
    return settle(m);
  }
  function settle(m) {
    const over = pack(m.board.filter(valid), 11).rest;
    if (over.length) { m.board = m.board.filter((k) => !over.includes(k)); (m.pages[1] ??= []).unshift(...over.filter((k) => !m.pages.flat().includes(k))); }
    for (let i = 0; i < m.pages.length; i++) {
      const { rest } = pack(m.pages[i].filter(valid));
      if (rest.length) { m.pages[i] = m.pages[i].filter((k) => !rest.includes(k)); (m.pages[i + 1] ??= []).unshift(...rest); }
    }
    if (!editing) m.pages = m.pages.filter((p, i) => i === 0 || p.some(valid));
    if (!m.pages.length) m.pages.push([]);
    return m;
  }
  const save = () => setPref('home', { dock: model.dock, board: model.board, pages: model.pages.filter((p, i) => i === 0 || p.length), away: model.away });
  // The columns side by side as they are seen: {list, rows} for the board and the pages, then the library in what is left of its spread.
  function columns() {
    const out = model.pages.map((list, n) => ({ list, n, rows: geo().rows }));
    if (two_()) out.unshift({ list: model.board, n: -1, rows: 11 });
    out.push({ lib: true, span: two_() && out.length % 2 === 0 ? 2 : 1 });
    return out;
  }
  const per = () => (two_() ? 2 : 1), spreads = () => Math.ceil((model.pages.length + (two_() ? 1 : 0) + 1) / per());
  const spreadOf = (n) => (two_() ? Math.floor((n + 1) / 2) : n), atLib = () => !!model && page === spreads() - 1;
  // What of a list is seen here: open, the board's widgets aren't there twice, and tiles of the second page move up into the room;
  // in the hand the first page takes the small widgets of the board along.
  function firstOpen() {
    const on = new Set(model.board.filter(valid).map(idOf)), l = model.pages[0].filter((k) => valid(k) && (!isW(k) || !on.has(idOf(k))));
    for (const k of model.pages[1] ?? []) { if (!valid(k) || isW(k)) continue; if (pack([...l, k]).rest.length) break; l.push(k); }
    return l;
  }
  function seen(col) {
    let l = col.list.filter(valid);
    if (two_() && col.n === 1) { const up = new Set(firstOpen()); return l.filter((k) => !up.has(k)); }
    if (col.n !== 0) return l;
    if (two_()) return firstOpen();
    if (state.form === 'tall') { const more = model.board.filter((k) => valid(k) && sizeOf(k) === 's' && !l.some((x) => isW(x) && idOf(x) === idOf(k))).slice(0, 2), i = l.findIndex((k) => !isW(k)); l = [...l.slice(0, i < 0 ? l.length : i), ...more, ...(i < 0 ? [] : l.slice(i))]; }
    return l;
  }

  // ------------------------------------------------------------------ home: drawn
  const pages = h('div', { class: 'pages' }), dock = h('div', { class: 'dock' }), dots = h('div', { class: 'dots', tabindex: 0, role: 'slider', 'data-slide': '', 'data-k': 'dots' }), float = h('div', { class: 'float' });
  const editBar = h('div', { class: 'edit-bar' });
  home.append(h('div', { class: 'home-dim' }), pages, dots, dock, editBar, float);
  dots.step = (d) => go(page + d);
  const library = h('div', { class: 'pg lib' });
  const badgeOf = (id) => { const n = OS.badge(id); return n ? h('b', { class: 'count tb' }, n > 99 ? '99+' : n === true ? '' : String(n)) : null; };
  const tileButton = (id, { label = true, run } = {}) => h('button', { class: 'ap', 'data-app': id, 'data-k': `app-${id}`, 'aria-label': OS.appName(id), onclick: (e) => (run ? run(e) : OS.open(id, undefined, e.currentTarget.querySelector('.tile'))) }, h('span', { class: 'ap-t' }, K.tile(id), badgeOf(id)), label && h('span', { class: 'ap-n', dir: 'auto' }, OS.appName(id)));
  const cross = (key) => h('button', { class: 'it-x', 'data-skip': '', 'aria-label': say('remove'), onclick: (ev) => { ev.stopPropagation(); take(key); } }, icon('close'));
  function item(key, label = true) {
    const id = idOf(key), e = h('div', { class: `it ${isW(key) ? `wid ${sizeOf(key)}` : 'til'}`, 'data-key': key });
    if (isW(key)) {
      const w = widgetOf(id), box = drawWidget(id, sizeOf(key));
      const run = (ev) => { if (ev?.target.closest?.('button') && ev.target.closest('button') !== e) return; if (editing) return choose(key); const f = w.open ? w.open() : shownApp(w.app) ? () => OS.open(w.app, w.params, box) : null; f?.(); };
      box.tabIndex = 0; box.setAttribute('role', 'button'); box.setAttribute('aria-label', w.name()); box.dataset.k = key;
      box.addEventListener('click', run); box.addEventListener('keydown', (ev) => { if (ev.key === 'Enter' && ev.target === box) run(); });
      e.append(h('div', { class: 'it-in' }, box));
    } else e.append(h('div', { class: 'it-in' }, tileButton(key, { label, run: (ev) => (editing ? choose(key) : OS.open(key, undefined, ev.currentTarget.querySelector('.tile'))) })));
    if (editing) e.append(cross(key));
    return e;
  }
  const spot = (p, more = 0) => { const g = geo(); return `translate(${more + (g.W - 4 * CW) / 2 + p.c * CW}px, ${g.Y + p.r * g.U - (p.up ?? 0)}px)`; };
  function place(it, p) { const g = geo(); it.style.transform = spot(p); it.classList.toggle('r', p.c > 1); it.style.width = `${p.w * CW}px`; it.style.height = `${p.h * g.U}px`; }
  let sig = '', content = '';
  // A tile or widget is made once and then only moved: folding places them anew and draws nothing. One that wasn't on the
  // screen for a while is brought up to date when the turn is over.
  const made = new Map(), turning = () => OS.device.classList.contains('turning');
  function had(key, dk) {
    const at_ = `${dk ? 'dk' : 'pg'}:${key}`; let e = made.get(at_);
    if (!e) { e = item(key, !dk); if (dk) e.classList.add('dk'); made.set(at_, e); return e; }
    if (e.classList.contains('dk') !== !!dk) e.classList.toggle('dk', !!dk);
    e.classList.remove('hole', 'out');
    const w = isW(key) && e.querySelector('.w'); if (w && !e.isConnected && Date.now() - w._at > 4000) { if (turning()) { const b = w.querySelector('.w-city-t b'); if (b) b.textContent = clock().text; late.add(w); } else w._draw(); /* the hour on the leaf is right at once */ }
    return e;
  }
  const late = new Set();
  function render(force) {
    if (!OS.apps.size) return;
    // Asked for in the middle of a turn: it is put in order with the turn, not half in the new form.
    if (model && wasForm !== state.form) return refold();
    if (!editing || !model) model = arrange();
    const now = JSON.stringify([model, everyApp().map((id) => [OS.appName(id), OS.apps.get(id).icon]), state.lang, editing, state.form, pref('icons')]);
    if (now === sig && !force) return;
    sig = now;
    const inside = JSON.stringify([everyApp().map((id) => [OS.appName(id), OS.apps.get(id).icon]), state.lang, editing, pref('icons')]), anew = inside !== content;
    if (anew) { content = inside; made.clear(); }
    page = Math.min(page, spreads() - 1);
    const g = geo(), cols = columns();
    pages.replaceChildren(...cols.map((col, i) => {
      const e = col.lib ? library : h('div', { class: `pg${col.n < 0 ? ' board' : ''}`, 'data-n': col.n });
      if (!col.lib) { const { pos } = pack(seen(col), col.rows); for (const [key, p] of pos) { const it = had(key); place(it, p); e.append(it); } if (editing) e.append(h('i', { class: 'pg-edge' })); if (!pos.size && col.n < 0) e.append(h('button', { class: 'pg-add', 'data-k': 'pg-add', onclick: () => { edit(true); gallery(); } }, icon('plus'), h('span', {}, say('widgets')))); }
      e.style.width = `${g.W * (col.span ?? 1)}px`; e.style.transform = `translateX(${i * g.W}px)`;
      return e;
    }));
    library.classList.toggle('broad', cols.at(-1).span === 2);
    dock.replaceChildren(...model.dock.filter(valid).map((id) => { const e = had(id, true); e.style.transform = e.style.width = e.style.height = ''; return e; }));
    dock.classList.toggle('none', !model.dock.some(valid) && !editing);
    if (anew) drawLibrary(); drawDots(); rest(); listen(); OS.focus?.keep();
  }
  function drawDots() {
    const n = spreads() - 1;
    dots.setAttribute('aria-label', say('pages')); dots.setAttribute('aria-valuenow', page + 1); dots.setAttribute('aria-valuemax', n + 1); dots.setAttribute('aria-valuemin', 1);
    dots.replaceChildren(...Array.from({ length: n + 1 }, (_, i) => h('i', { class: `${i === page ? 'on' : ''}${i === n ? ' lb' : ''}`, onclick: () => go(i) }, i === n && icon('grid'))));
  }
  // Only what is seen is there for the eye, the highlight and the zoom of an app.
  function rest() { pages.style.transform = `translateX(${-page * wide()}px)`; [...pages.children].forEach((e, i) => e.classList.toggle('gone', Math.floor(i / per()) !== page)); home.classList.toggle('at-lib', atLib()); }
  const showAll = () => { for (const e of pages.children) e.classList.remove('gone'); };
  function go(n, { fast } = {}) {
    n = Math.max(0, Math.min(spreads() - 1, n));
    if (n === page && !fast) { const x = at(pages); if (Math.abs(x + page * wide()) < 1) return rest(); }
    showAll(); page = n; ink(); drawDots(); home.classList.toggle('at-lib', atLib());
    move(pages, { transform: `translateX(${-n * wide()}px)` }, { ms: fast ? 320 : 440 }).then((all) => { if (all !== false) { rest(); if (page === n) OS.focus?.keep(); } });
    if (OS.focus?.current && html.hasAttribute('data-keys')) requestAnimationFrame(() => { const e = pages.children[n * per()]?.querySelector('.ap, .w, input'); if (e && !dots.classList.contains('focus')) OS.focus.mark(e, false); });
  }
  const spreadWith = (id) => { const i = columns().findIndex((c) => !c.lib && seen(c).includes(id)); return i < 0 ? -1 : Math.floor(i / per()); };
  // While an app covers home, home goes to the page the app lives on: there it shrinks to its tile.
  OS.on('front', (id) => { ink(); if (id) setTimeout(() => { if (OS.front() !== id || !model || wasForm !== state.form) return; const n = spreadWith(id); if (!atLib() && !model.dock.includes(id) && n >= 0 && n !== page) { page = n; drawDots(); rest(); } }, 460); else freshen(); });

  // ---- library
  let find = '';
  function drawLibrary() {
    const body = h('div', { class: 'lib-body scroll' }), box = K.search((t) => { find = t.toLowerCase(); list(); }, say('lib.search'));
    const list = () => {
      const all = everyApp().filter((id) => !find || OS.appName(id).toLowerCase().includes(find));
      body.replaceChildren(h('div', { class: 'lib-c' }, ...(find ? [h('section', { class: 'lib-g' }, h('div', { class: 'lib-t' }, ...all.map((id) => tileButton(id))))] : GROUPS.map((g) => [g, all.filter((id) => (OS.apps.get(id).group ?? 'tools') === g)]).filter(([, l]) => l.length).map(([g, l]) => h('section', { class: 'lib-g' }, h('h2', {}, say(`g.${g}`), h('i', { class: 'num' }, String(l.length))), h('div', { class: 'lib-t' }, ...l.map((id) => tileButton(id))))))));
      if (!all.length) body.replaceChildren(h('p', { class: 'lib-none' }, say('none.found')));
    };
    find = ''; list();
    library.replaceChildren(h('header', { class: 'lib-h' }, h('h1', { class: 'plate' }, say('library')), h('button', { class: 'chip', 'data-k': 'lib-edit', onclick: () => edit(true) }, icon('edit'), say('edit.home')), box), body);
  }

  // ---- moving things about: hold a tile, or "Edit" in the library. What is moved hangs on the pointer; the others make room
  let held = null, flip = 0, holding = 0;
  function edit(on) {
    if (editing === !!on) return;
    if (on && !model) return;
    editing = !!on;
    home.classList.toggle('editing', editing);
    if (!editing) { clearTimeout(flip); model = settle(model); save(); }
    if (editing && atLib()) page = 0;
    editBar.replaceChildren(...(editing ? [K.button(say('widgets'), gallery, { icon: 'plus' }), h('span'), K.button(say('done'), () => edit(false), { kind: 'main' })] : []));
    render(true);
    if (editing) move(editBar, { transform: 'translateY(0)', opacity: '1' }, { from: { transform: 'translateY(-24px)', opacity: '0' }, ms: 320, ease: EASE.out });
    ink(); OS.pageSays(); OS.focus?.first();
  }
  const lists = () => [model.dock, model.board, ...model.pages];
  const pull = (key) => { for (const l of lists()) { const i = l.indexOf(key); if (i >= 0) l.splice(i, 1); } };
  function take(key) {
    pull(key); made.delete(`pg:${key}`); made.delete(`dk:${key}`);
    if (!isW(key) && !model.away.includes(key)) model.away.push(key);
    const e = home.querySelector(`.it[data-key="${CSS.escape(key)}"]`);
    if (e) move(e.querySelector('.it-in'), { transform: 'scale(.6)', opacity: '0' }, { ms: 180, ease: EASE.out }).then(() => { e.remove(); flow(); }); else render(true);
    save();
  }
  // With the keys, or a press without a move: the same as words.
  function choose(key) {
    const l = [model.board, ...model.pages].find((x) => x.includes(key)), i = l?.indexOf(key) ?? -1, p = model.pages.indexOf(l), w = isW(key), name = w ? widgetOf(idOf(key)).name() : OS.appName(key);
    const swap = (d) => { l.splice(i, 1); l.splice(i + d, 0, key); render(true); save(); setTimeout(() => choose(key), 30); };
    const to = (n) => { pull(key); (n < 0 ? model.board : (model.pages[n] ??= [])).push(key); settle(model); render(true); save(); go(n < 0 ? 0 : spreadOf(n)); };
    OS.menu([i > 0 && { icon: 'back', label: say('mv.before'), run: () => swap(-1) }, i >= 0 && i < l.length - 1 && { icon: 'next', label: say('mv.after'), run: () => swap(1) }, { icon: 'grid', label: say('mv.page', { n: p + 2 }), run: () => to(p + 1) }, p > 0 && { icon: 'grid', label: say('mv.page', { n: p }), run: () => to(p - 1) }, w && l !== model.board && { icon: 'widgets', label: say('mv.board'), run: () => to(-1) },
      !w && !model.dock.includes(key) && model.dock.filter(valid).length < DOCK && { icon: 'download', label: say('mv.dock'), run: () => { pull(key); model.dock.push(key); render(true); save(); } }, { icon: 'close', label: say(w ? 'mv.gone' : 'mv.lib'), danger: true, run: () => take(key) }], name);
  }
  function gallery() {
    const ids = [...Object.keys(WIDGETS), ...everyApp().filter((id) => OS.apps.get(id).widget)], has = new Set([...model.board, ...model.pages.flat()]);
    OS.sheet({ title: say('widgets'), tall: true, body: (e, api) => { for (const id of ids) { const w = widgetOf(id); if (!w) continue; e.append(h('section', { class: 'gal' }, h('h2', { class: 'group-t' }, w.name()), h('div', { class: 'gal-l' }, ...w.sizes.map((z) => { const key = `w:${id}:${z}`, in_ = has.has(key); return h('button', { class: `gal-w ${z}`, disabled: in_, 'data-k': key, onclick: () => { api.close(); const l = two_() && page === 0 ? model.board : model.pages[Math.min(two_() ? page * 2 - 1 : page, model.pages.length - 1)]; l.unshift(key); settle(model); render(true); save(); } }, drawWidget(id, z), h('i', { class: 'gal-a' }, icon(in_ ? 'check' : 'plus'))); })))); } } });
  }
  // The places anew, without drawing the tiles again.
  function flow() { columns().forEach((col, i) => { const e = pages.children[i]; if (!e || col.lib) return; const { pos } = pack(seen(col), col.rows); for (const it of e.querySelectorAll('.it')) { const p = pos.get(it.dataset.key); it.classList.toggle('out', !p); if (p) place(it, p); } }); }
  function lift(e, x, y) {
    const key = e.dataset.key, a = e.getBoundingClientRect(), b = screen.getBoundingClientRect(), k = OS.scale();
    held = { key, e, x0: (a.left - b.left) / k, y0: (a.top - b.top) / k, x, y, w: a.width / k, h: a.height / k };
    const twin = e.cloneNode(true); twin.querySelector('.it-x')?.remove(); twin.className = `${e.className} lifted`; twin.style.width = `${held.w}px`; twin.style.height = `${held.h}px`; twin.style.transform = `translate(${held.x0}px,${held.y0}px)`;
    held.twin = twin; float.replaceChildren(twin); e.classList.add('hole');
    move(twin.firstChild, { transform: 'scale(1.06)' }, { ms: 200, ease: EASE.out });
  }
  // Its (unseen) place goes along to column i.
  function host(i) { const to = pages.children[i]; if (!to || held.e.parentNode === to) return; held.e.classList.remove('dk'); to.append(held.e); redock(); }
  function turn() {
    const n = page + held.edge;
    if (n < 0) return;
    if (n >= spreads() - 1 && held.edge > 0) {
      // Past the last page a new one begins, unless the last one is still empty.
      if (!two_() || atLib() || spreads() - 1 <= n) { if (!model.pages.at(-1).some((k) => valid(k) && k !== held.key)) return; pull(held.key); model.pages.push([held.key]); const was = page; render(true); held.e = home.querySelector(`.pg .it[data-key="${CSS.escape(held.key)}"]`) ?? held.e; held.e.classList.add('hole'); page = was; rest(); go(spreadOf(model.pages.length - 1)); held.at = null; flip = setTimeout(turn, 900); return; }
    }
    go(n); held.at = null;
    const col = columns()[n * per()];
    if (!col.lib && (col.n >= 0 || isW(held.key))) { pull(held.key); col.list.push(held.key); host(n * per()); flow(); }
    flip = setTimeout(turn, 900);
  }
  function carry(dx, dy) {
    const g = geo(), x = held.x0 + dx, y = held.y0 + dy, cx = x + held.w / 2, cy = y + held.h / 2, px = held.x + dx;
    held.twin.style.transform = `translate(${x}px,${y}px)`;
    const edge = px < 24 ? -1 : px > wide() - 24 ? 1 : 0;
    if (edge !== held.edge) { clearTimeout(flip); held.edge = edge; if (edge) flip = setTimeout(turn, 480); }
    if (edge) return;
    const half = two_() && cx > g.W ? 1 : 0, lx = cx - half * g.W;
    // Over the dock?
    if (!isW(held.key) && cy > dockTop() && (half || !two_())) {
      const others = model.dock.filter((k) => k !== held.key && valid(k)), i = Math.max(0, Math.min(others.length, Math.floor((lx - (g.W - (others.length + 1) * CW) / 2) / CW)));
      if (others.length < DOCK && held.at !== `d${i}`) { held.at = `d${i}`; pull(held.key); model.dock.splice(i, 0, held.key); redock(); flow(); }
      return;
    }
    const ci = page * per() + half, col = columns()[ci];
    if (!col || col.lib || (col.n < 0 && !isW(held.key))) return;
    const c = Math.max(0, Math.min(3, Math.floor((lx - (g.W - 4 * CW) / 2) / CW))), r = Math.max(0, (cy - g.Y) / g.U), here = `${ci}:${c}:${Math.floor(r)}`;
    if (held.at === here) return;
    held.at = here;
    const { pos } = pack(seen(col), col.rows), on = (p) => p && c >= p.c && c < p.c + p.w && r >= p.r && r < p.r + p.h;
    if (on(pos.get(held.key))) return;
    const hit = seen(col).find((k) => k !== held.key && on(pos.get(k))), l = (hit && [model.board, ...model.pages].find((x) => x.includes(hit))) ?? col.list, was = l.indexOf(held.key), after = hit && was >= 0 && was < l.indexOf(hit);
    pull(held.key);
    if (hit && l.includes(hit)) l.splice(l.indexOf(hit) + (after ? 1 : 0), 0, held.key); else l.push(held.key);
    host(ci); flow();
  }
  const dockTop = () => tall() - (state.form === 'tall' ? 148 : 134);
  function redock() { const by = new Map([...dock.children].map((e) => [e.dataset.key, e])); dock.replaceChildren(...model.dock.filter(valid).map((k) => by.get(k) ?? (k === held?.key ? held.e : item(k, false)))); for (const e of dock.children) { e.classList.add('dk'); e.style.transform = e.style.width = e.style.height = ''; } }
  function drop() {
    clearTimeout(flip);
    const it = held; held = null;
    if (!it) return;
    model = settle(model); save();
    // Where it lands: the place in the list, not where it is on its way.
    const b = screen.getBoundingClientRect(), k = OS.scale(), g = geo(); let to = null;
    columns().forEach((col, i) => { if (col.lib || Math.floor(i / per()) !== page) return; const p = pack(seen(col), col.rows).pos.get(it.key); if (p) to = spot(p, (i % per()) * g.W); });
    if (!to && it.e.isConnected) { const a = it.e.getBoundingClientRect(); to = `translate(${(a.left - b.left) / k}px,${(a.top - b.top) / k}px)`; }
    move(it.twin.firstChild, { transform: 'scale(1)' }, { ms: 220, ease: EASE.out });
    move(it.twin, { transform: to ?? it.twin.style.transform }, { ms: 260, ease: EASE.out }).then(() => { it.twin.remove(); render(true); });
  }

  // ---- the hand on home: pages to the side, search from above, hold to edit
  let grip = null;
  OS.drag(home, {
    start(e, x, y) {
      if (e.target.closest('input, .it-x, .edit-bar, .slider')) return false;
      const it = e.target.closest('.it');
      grip = { x0: at(pages), it, x, y, way: null, lib: !!e.target.closest('.lib') };
      clearTimeout(holding);
      if (!editing && !grip.lib) holding = setTimeout(() => { if (!grip || grip.way) return; const key = grip.it?.dataset.key; edit(true); grip.edited = true; const again = key && home.querySelector(`.it[data-key="${CSS.escape(key)}"]`); if (again) { lift(again, x, y); grip.way = 'carry'; } }, 460);
      return true;
    },
    move(dx, dy) {
      if (!grip) return;
      if (!grip.way) {
        clearTimeout(holding);
        if (editing && grip.it) { lift(grip.it, grip.x, grip.y); grip.way = 'carry'; } else if (Math.abs(dx) > Math.abs(dy)) { grip.way = 'side'; pages._move?.cancel(); showAll(); } else grip.way = dy > 0 && !editing && !grip.lib ? 'down' : 'no';
      }
      if (grip.way === 'carry') return held && carry(dx, dy);
      if (grip.way === 'side') { let x = grip.x0 + dx; const min = -(spreads() - 1) * wide(); if (x > 0) x *= 0.32; if (x < min) x = min + (x - min) * 0.32; pages.style.transform = `translateX(${x}px)`; } else if (grip.way === 'down') searchPull(dy);
    },
    end(dx, dy, vx, vy, went) {
      clearTimeout(holding);
      const g = grip; grip = null;
      if (held) return drop();
      if (g?.edited) { const no = (c) => { c.stopPropagation(); c.preventDefault(); }; addEventListener('click', no, { capture: true, once: true }); setTimeout(() => removeEventListener('click', no, true), 30); return; }
      if (g?.way === 'side') { const n = dx < -120 || vx < -0.35 ? 1 : dx > 120 || vx > 0.35 ? -1 : 0; go(page + n, { fast: true }); if (!n) move(pages, { transform: `translateX(${-page * wide()}px)` }, { ms: 320 }).then((all) => all !== false && rest()); } else if (g?.way === 'down') searchDrop(dy, vy); else if (!went && editing && !g?.it) edit(false);
    },
  });
  let wheel = 0;
  home.addEventListener('wheel', (e) => {
    const lib = e.target.closest('.lib-body');
    if (lib && !(e.deltaY < 0 && lib.scrollTop <= 0) && !e.deltaX) return;
    if (Date.now() - wheel < 420 || !model) return;
    wheel = Date.now(); go(page + (e.deltaY + e.deltaX > 0 ? 1 : -1));
  }, { passive: true });
  // At the edge of a page the arrow goes on to the next one.
  const atHome = () => state.open && !OS.front() && !OS.overOpen() && !state.locked && !setup.isOpen() && model;
  function edge(d, before) { if ((d === 'left' || d === 'right') && before && atHome() && OS.focus.current() === before && pages.contains(before)) go(page + (d === 'right' ? 1 : -1)); }
  const nav = OS.focus.nav;
  OS.focus.nav = (d) => { const before = OS.focus.current(); nav(d); edge(d, before); };
  let keyFrom = null;
  addEventListener('keydown', (e) => { keyFrom = e.key.startsWith('Arrow') ? OS.focus.current() : null; }, true);
  addEventListener('keydown', (e) => { if (keyFrom && !state.inHand && !(document.activeElement instanceof HTMLInputElement)) edge(e.key === 'ArrowRight' ? 'right' : e.key === 'ArrowLeft' ? 'left' : '', keyFrom); });
  OS.on('pad:side', (d) => { if (atHome()) go(page + d); });
  let came = false; // home() just left an app: stay where its tile is
  OS.on('front', (id) => { if (!id) { came = true; setTimeout(() => { came = false; }, 0); } });
  OS.on('home', () => { if (came || !model) return; if (editing) return edit(false); if (page) go(0); });
  // Folded or unfolded: the same page stays in sight.
  let wasForm = state.form;
  let behind = false; // an app covers home: it is put in order when the turn is over
  function refold() {
    behind = !!OS.front() && turning();
    if (behind || wasForm === state.form) return;
    const from = wasForm; wasForm = state.form;
    if (!model) return;
    if (held) { float.replaceChildren(); held = grip = null; clearTimeout(flip); model = settle(model); }
    const n = model.pages.length, a = from === 'open', b = two_();
    if (a !== b) { const lib = page === Math.ceil((n + (a ? 1 : 0) + 1) / (a ? 2 : 1)) - 1; page = lib ? spreads() - 1 : b ? Math.floor((page + 1) / 2) : Math.max(0, page * 2 - 1); }
    pages._move?.cancel(); render(true);
  }
  OS.on('folded', () => { if (behind) { behind = false; refold(); } for (const w of late) if (w.isConnected) w._draw(); late.clear(); });
  OS.on('front', (id) => { if (!id && behind) { behind = false; if (wasForm !== state.form) { const t = OS.device.classList.contains('turning'); OS.device.classList.remove('turning'); refold(); OS.device.classList.toggle('turning', t); } } });

  // ------------------------------------------------------------------ search, pulled down on home
  const searchEl = add('search', { class: 'sur' }), searchBody = h('div', { class: 'sr-body scroll' }), searchBg = haze();
  let searching = false, asked = '', people = null;
  const searchBox = K.search((t) => { asked = t; results(); });
  searchEl.append(searchBg, h('div', { class: 'sr-in' }, h('div', { class: 'sr-top' }, searchBox, h('button', { class: 'sr-x', 'data-k': 'sr-x', onclick: () => searchClose() }, h('span', {}, ''))), searchBody));
  const field = searchBox.querySelector('input');
  field.addEventListener('keydown', (e) => { if (e.key === 'Enter') searchBody.querySelector('button')?.click(); });
  function searchPull(dy) { if (!searching) ready(searchEl); const f = Math.min(1, Math.max(0, dy) / 150); searchBg.style.opacity = f; searchEl.lastChild.style.opacity = f; searchEl.lastChild.style.transform = `translateY(${-40 * (1 - f)}px)`; pages.style.opacity = 1 - f * 0.7; }
  function ready(e) { e.hidden = false; e.classList.add('on'); e.querySelector('.haze').now(); }
  function searchDrop(dy, vy) { if (dy > 70 || vy > 0.4) searchOpen(); else searchClose(true); }
  function searchOpen() {
    if (!atHome() && !searching) return;
    ready(searchEl); searching = true; searchEl.dataset.layer = '20'; asked = ''; field.value = ''; field.placeholder = say('search.all'); searchEl.querySelector('.sr-x span').textContent = say('cancel');
    results(); ink();
    move(searchBg, { opacity: '1' }, { ms: 260 }); move(searchEl.lastChild, { opacity: '1', transform: 'translateY(0)' }, { from: { transform: 'translateY(-40px)', opacity: searchEl.lastChild.style.opacity || '0' }, ms: 380 }); move(pages, { opacity: '0', transform: `translateX(${-page * wide()}px)` }, { ms: 220 });
    if (!state.inHand) setTimeout(() => searching && field.focus(), 60);
    if (!people && shownApp('contacts')) OS.ask('contacts', 'list').then((r) => { people = r.ok ? arr(r.data?.contacts ?? r.data?.list ?? r.data).filter((c) => c?.name) : null; if (searching && asked) results(); });
    OS.focus.first(); OS.pageSays();
  }
  function searchClose(quiet) {
    if (!searching && !quiet) return;
    const was = searching; searching = false; searchEl.removeAttribute('data-layer'); field.blur();
    move(searchBg, { opacity: '0' }, { ms: 220 }); move(pages, { opacity: '1', transform: `translateX(${-page * wide()}px)` }, { ms: 260 });
    move(searchEl.lastChild, { opacity: '0', transform: 'translateY(-30px)' }, { ms: 220 }).then(() => { if (!searching) { searchEl.hidden = true; searchEl.classList.remove('on'); } });
    ink(); if (was) { OS.focus.last(); OS.pageSays(); }
  }
  function results() {
    const q = asked.toLowerCase(), hit = (t) => String(t).toLowerCase().includes(q), out = [];
    const all = everyApp();
    if (!q) {
      const last = [...OS.running.values()].sort((a, b) => b.at - a.at).map((r) => r.id), near = [...new Set([...last, ...all])].filter((id) => all.includes(id)).slice(0, 8);
      out.push(h('h2', { class: 'sr-h' }, say('sr.near')), h('div', { class: 'sr-apps' }, ...near.map((id) => tileButton(id))));
    } else {
      const start = (id) => (OS.appName(id).toLowerCase().startsWith(q) ? 0 : 1), apps = all.filter((id) => hit(OS.appName(id))).sort((a, b) => start(a) - start(b)).slice(0, 8), folk = arr(people).filter((c) => hit(c.name) || hit(c.number)).slice(0, 5), sets = shownApp('settings') ? arr(OS.settingsPages?.()).filter((p) => hit(p.title) || hit(p.words ?? '')).slice(0, 5) : [];
      if (apps.length) out.push(h('div', { class: 'sr-apps' }, ...apps.map((id) => tileButton(id))));
      if (folk.length) out.push(h('h2', { class: 'sr-h' }, OS.appName('contacts')), h('div', { class: 'sr-list' }, ...folk.map((c) => K.row({ lead: K.avatar(c.name, { size: 42, photo: c.photo }), title: c.name, sub: c.number, k: `c-${c.number}`, run: () => OS.go('contacts', { id: c.id, number: c.number }), right: shownApp('messages') ? '' : null }))));
      if (sets.length) out.push(h('h2', { class: 'sr-h' }, OS.appName('settings')), h('div', { class: 'sr-list' }, ...sets.map((p) => K.row({ icon: p.icon, title: p.title, k: `s-${p.id}`, run: () => OS.go('settings', { page: p.id }) }))));
      if (!out.length) out.push(h('p', { class: 'lib-none' }, say('none.found')));
    }
    searchBody.replaceChildren(...out); OS.focus.keep();
  }

  // ------------------------------------------------------------------ notices, on the lock screen and in their centre
  const openGroups = new Set(), read = new Set();
  let telling = 0;
  // What was swept away in one go goes to the server in one go: it wants a breath between two of them.
  function tell() { if (telling) return; telling = setTimeout(() => { telling = 0; const ids = [...read].slice(0, 50); if (!ids.length) return; for (const id of ids) read.delete(id); OS.ask('os', 'seen', { ids }).then(() => read.size && tell()); }, 300); }
  function clear(list) {
    const ids = new Set(list.map((n) => n.id));
    const all = state.notices.every((n) => ids.has(n.id));
    state.notices = state.notices.filter((n) => !ids.has(n.id));
    if (all) { read.clear(); OS.ask('os', 'seen', {}); } else { for (const n of list) if (!n.own) read.add(n.id); tell(); }
    OS.fire('notices');
  }
  function groups() {
    const by = new Map();
    for (const n of state.notices) { if (!OS.apps.has(n.app) && !n.title) continue; if (!by.has(n.app)) by.set(n.app, []); by.get(n.app).push(n); }
    return [...by.entries()];
  }
  function notice(n, { stack = 0, run }) {
    const w = OS.noticeWords(n), e = h('div', { class: `nt${stack ? ` st${Math.min(2, stack)}` : ''}` }), b = h('button', { class: 'nt-b', 'data-k': `n-${n.id}`, onclick: run ?? (() => { clear([n]); if (OS.apps.has(n.app)) OS.go(n.app, n.params); }) }, K.tile(n.app, 'mid'), h('span', { class: 'isl-words' }, h('small', {}, h('span', { dir: 'auto' }, OS.appName(n.app)), h('span', {}, OS.ago(n.at))), h('b', { dir: 'auto' }, text(w.title)), w.text && h('span', { class: 'two', dir: 'auto' }, text(w.text)), stack ? h('em', {}, say('more', { n: stack })) : null));
    e.append(b);
    OS.drag(b, {
      move: (dx, dy) => { if (Math.abs(dy) > Math.abs(dx) && !e._side) return; e._side = true; b._move?.cancel(); b.style.transform = `translateX(${dx}px)`; b.style.opacity = 1 - Math.min(0.7, Math.abs(dx) / 420); },
      end: (dx, dy, vx, vy, went) => { if (!went || !e._side) return; e._side = false; if (Math.abs(dx) > 130 || Math.abs(vx) > 0.5) move(b, { transform: `translateX(${Math.sign(dx || vx) * 500}px)`, opacity: '0' }, { ms: 220, ease: EASE.out }).then(() => clear(stack ? state.notices.filter((x) => x.app === n.app) : [n])); else move(b, { transform: 'translateX(0)', opacity: '1' }, { ms: 320, ease: EASE.pop }); },
    });
    return e;
  }
  function drawNotices(into, max) {
    const y = into.scrollTop;
    into.replaceChildren(...groups().slice(0, max).map(([app, list]) => {
      const wide = openGroups.has(app) || list.length === 1;
      return h('section', { class: 'ng' }, wide && list.length > 1 && h('header', {}, h('b', { dir: 'auto' }, OS.appName(app)), h('button', { class: 'chip', 'data-k': `nl-${app}`, onclick: () => { openGroups.delete(app); OS.fire('notices'); } }, say('less')), h('button', { class: 'chip', 'data-k': `nx-${app}`, onclick: () => clear(list) }, say('clear'))),
        ...(wide ? list.slice(0, 20).map((n) => notice(n, {})) : [notice(list[0], { stack: list.length - 1, run: () => { openGroups.add(app); OS.fire('notices'); } })]));
    }));
    into.scrollTop = y; OS.focus?.keep();
  }

  // ------------------------------------------------------------------ control centre and notice centre: pulled down from above, or Y
  const shade = add('shade', { class: 'sur' }), shadeBg = haze(), ncEl = h('div', { class: 'nc' }), ccEl = h('div', { class: 'cc' });
  const shadeIn = h('div', { class: 'sh-in' }, ncEl, ccEl);
  shade.append(shadeBg, shadeIn);
  let panel = null; // 'nc' | 'cc' | null
  const can = () => state.open && !setup.isOpen();
  function drawNC() {
    const n = state.notices.length, list = h('div', { class: 'nc-l scroll' });
    ncEl.replaceChildren(h('header', {}, h('div', {}, h('h1', { class: 'plate' }, say('notices')), h('span', {}, date())), n ? h('button', { class: 'chip', 'data-k': 'nc-all', onclick: () => clear([...state.notices]) }, icon('close'), say('clear.all')) : null), list);
    if (n) drawNotices(list, 20); else list.append(h('div', { class: 'nc-none' }, icon('bell'), h('b', {}, say('quiet')), h('p', {}, say('no.notices'))));
  }
  const tog = (id, i, label, on, run, more = '') => h('button', { class: `cc-t ${on ? 'on' : ''} ${more}`.trim(), 'data-k': `cc-${id}`, 'aria-pressed': on === undefined ? null : String(!!on), onclick: run }, icon(i), h('span', {}, label));
  const jump = (app, params) => () => { shut(); OS.go(app, params); };
  // On or off duty from here, where the job allows it; else the reason is said.
  async function flipDuty() { const on = !state.job.duty, r = await OS.ask('jobs', 'duty', { on }); if (!r.ok) return OS.toast(OS.why('jobs', r), 'error'); state.job.duty = on; bar(); drawCC(); }
  function drawCC() {
    const flipPref = (k, v) => () => { setPref(k, v); drawCC(); }, dark = html.dataset.theme === 'dark', j = state.job ?? {};
    const live = OS.island.of('music') ?? OS.island.list().find((x) => x.kind !== 'call');
    const now = live ? h('div', { class: 'cc-big now' }, h('button', { class: 'cc-now', 'data-k': 'cc-now', onclick: () => { const f = OS.island.target(live); shut(); f?.(); } }, OS.island.face(live, 44), h('span', { class: 'isl-words' }, h('b', { dir: 'auto' }, text(live.title ?? live.left ?? OS.appName(live.app))), h('span', { dir: 'auto' }, text(live.text ?? live.right ?? OS.island.clockOf(live) ?? '')))), arr(live.actions).length ? h('div', { class: 'cc-acts' }, ...arr(live.actions).slice(0, 3).map((a, n) => h('button', { 'data-k': `cc-a${n}`, 'aria-label': text(a.label), onclick: OS.island.act(a) }, icon(a.icon)))) : null)
      : h('button', { class: 'cc-big now idle', 'data-k': 'cc-now', disabled: !shownApp('music'), onclick: jump('music') }, icon('music'), h('b', {}, say('no.music')), h('span', {}, say(shownApp('music') ? 'open.music' : 'no.music2')));
    const me = h('div', { class: 'cc-big me' }, h('button', { class: 'cc-now', 'data-k': 'cc-me', onclick: jump(shownApp('account') ? 'account' : 'settings') }, K.avatar(state.account?.name ?? state.me.name, { size: 44, photo: state.account?.photo ?? state.me.photo }), h('span', { class: 'isl-words' }, h('b', { dir: 'auto' }, text(state.account?.name ?? state.me.name)), h('span', { class: 'num' }, text(state.me.number)))),
      working() ? h(shownApp('jobs') ? 'button' : 'div', { class: `cc-duty${j.duty ? ' on' : ''}`, 'data-k': 'cc-duty', 'aria-pressed': String(!!j.duty), onclick: shownApp('jobs') ? K.once(flipDuty) : null }, h('i'), h('span', { dir: 'auto' }, h('b', {}, j.label), say(j.duty ? 'duty.on' : 'duty.off'))) : null);
    const cuts = [['clock', 'timer', say('timer'), { tab: 'timer' }], ['calculator', 'calculator', null], ['camera', 'camera', null], ['notes', 'note', null], ['wallet', 'wallet', null], ['maps', 'map', null], ['radio', 'radio', null]].filter(([a]) => shownApp(a)).slice(0, 3);
    ccEl.replaceChildren(h('header', {}, h('h1', { class: 'plate' }, say('controls')), shownApp('settings') && h('button', { class: 'chip', 'data-k': 'cc-set', onclick: jump('settings', { page: null }) }, icon('settings'), OS.appName('settings'))), h('div', { class: 'cc-g' }, me, now,
      tog('dnd', 'bell-off', say('dnd.short'), pref('dnd'), flipPref('dnd', !pref('dnd')), 'moon'), tog('snd', pref('sounds') ? 'volume' : 'mute', say('sounds'), pref('sounds'), flipPref('sounds', !pref('sounds'))), tog('thm', dark ? 'moon' : 'sun', say(dark ? 'dark' : 'light'), dark, flipPref('theme', dark ? 'light' : 'dark')), state.inHand ? tog('mot', 'motion', say('motion.short'), html.dataset.motion !== 'reduced', flipPref('motion', html.dataset.motion === 'reduced' ? 'full' : 'reduced')) : tog('fld', two_() ? 'fold' : 'unfold', say(two_() ? 'fold' : 'unfold'), undefined, () => { shut(); setTimeout(() => OS.fold(!two_()), 160); }),
      h('div', { class: 'cc-w' }, K.slider(pref('bright'), (v) => html.style.setProperty('--bright', v), { min: 0.3, max: 1, step: 0.05, icon: 'brightness', label: say('bright'), end: (v) => setPref('bright', +v.toFixed(2)) })), h('div', { class: 'cc-w' }, K.slider(pref('text'), (v) => html.style.setProperty('--type', v), { min: 0.9, max: 1.25, step: 0.05, icon: 'text-size', label: say('text.size'), end: (v) => setPref('text', +v.toFixed(2)) })),
      ...cuts.map(([a, i, l, p]) => tog(a, i, l ?? OS.appName(a), undefined, jump(a, p))), tog('lck', 'lock', say('lock'), undefined, () => { shut(); setTimeout(lockNow, 120); })));
    OS.focus?.keep();
  }
  // Open, both lie side by side on one page.
  function pullStart(p) { drawn = p; ready(shade); const both = two_(); ncEl.classList.toggle('gone', !both && p === 'cc'); ccEl.classList.toggle('gone', !both && p === 'nc'); if (both || p === 'nc') drawNC(); if (both || p === 'cc') drawCC(); }
  let drawn = null;
  function pullTo(p, f) { shadeBg.style.opacity = f; const e = shadeIn; e.style.opacity = Math.min(1, f * 1.3); e.style.transform = `translateY(${-70 * (1 - f)}px)`; }
  function show(p) {
    if (!can()) return;
    const from = panel;
    if (from === p) return;
    if (drawn !== p || from) pullStart(p);
    if (searching) searchClose();
    panel = p; shade.dataset.layer = '50'; status.classList.add('over');
    move(shadeBg, { opacity: '1' }, { from: from ? undefined : { opacity: shadeBg.style.opacity || '0' }, ms: 280 });
    move(shadeIn, { opacity: '1', transform: 'translateY(0)' }, { from: +shadeIn.style.opacity > 0 && !from ? undefined : { opacity: '0', transform: 'translateY(-48px)' }, ms: 340, ease: EASE.out });
    ink(); OS.focus.first(); OS.pageSays();
  }
  function shut() {
    if (!panel && !drawn) return;
    const p = panel ?? drawn, was = panel; panel = null; drawn = null;
    shade.removeAttribute('data-layer'); status.classList.remove('over');
    move(shadeBg, { opacity: '0' }, { ms: 260 });
    move(shadeIn, { opacity: '0', transform: 'translateY(-40px)' }, { ms: 200 }).then(() => { if (!panel && !drawn) { shade.hidden = true; shade.classList.remove('on'); } });
    ink(); if (was) { OS.focus.last(); OS.pageSays(); }
  }
  const pullEl = h('div', { id: 'pull', 'aria-hidden': 'true' }); screen.append(pullEl);
  let pulling = null;
  OS.drag(pullEl, {
    start: (e, x) => { if (!can() || panel) return false; pulling = x > wide() * 0.62 ? 'cc' : 'nc'; return true; },
    move: (dx, dy) => { if (drawn !== pulling) pullStart(pulling); pullTo(pulling, Math.min(1, Math.max(0, dy) / 260)); },
    end: (dx, dy, vx, vy, went) => { if (!went) return show(pulling); if (dy > 90 || vy > 0.35) show(pulling); else shut(); },
  });
  OS.drag(shade, {
    start: (e) => !!panel && !e.target.closest('.slider, .nt'),
    move: (dx, dy) => { if (panel) { const f = 1 + Math.min(0, dy) / 420; pullTo(panel, Math.max(0, f)); } },
    end: (dx, dy, vx, vy, went) => { if (!panel) return; if (!went) return; if (dy < -80 || vy < -0.4) shut(); else { move(shadeBg, { opacity: '1' }, { ms: 200 }); move(shadeIn, { opacity: '1', transform: 'translateY(0)' }, { ms: 260 }); } },
  });
  shade.addEventListener('click', (e) => { if (panel && !e.target.closest('button, .slider, .cc-big')) shut(); });
  OS.on('pad:y', () => { if (!can()) return; if (!panel) show('nc'); else if (panel === 'nc' && !two_()) show('cc'); else shut(); });
  OS.on('island', () => { if (!panel) show('nc'); });

  // ------------------------------------------------------------------ lock screen: closed all on one page, open the clock at the left of the fold
  const lockWall = h('div', { class: 'lk-wall' }), lockIn = h('div', { class: 'lk-in' }), lockClock = h('div', { class: 'lk-c' }), lockWidgets = h('div', { class: 'lk-w' }), lockList = h('div', { class: 'lk-n scroll' }), lockPad = h('div', { class: 'lk-p' }), lockFoot = h('div', { class: 'lk-f' });
  lockIn.append(h('div', { class: 'lk-a' }, lockClock, lockWidgets), lockList, lockPad); lock.append(lockWall, lockIn, lockFoot);
  // Four ways to show the time. Also drawn small in Settings.
  const CLOCKS = ['bold', 'tall', 'line', 'calm'];
  function clockFace(style = pref('clock')) {
    const { H, M } = clock(), k = CLOCKS.includes(style) ? style : 'bold', d = h('span', { class: 'ck-d' }, date());
    return h('div', { class: `ck ck-${k}` }, d, k === 'tall' ? h('b', { class: 'num' }, h('span', {}, two(H)), h('span', {}, two(M))) : h('b', { class: 'num' }, h('span', {}, two(H)), h('i', {}, ':'), h('span', {}, two(M))));
  }
  function drawLock() {
    if (!state.locked) return;
    lockClock.replaceChildren(clockFace());
    const w = weather(), x = coming(), small = state.notices.length > 0;
    lockWidgets.replaceChildren(...[w && h('span', { class: 'lw' }, icon(weatherIcon()), h('span', {}, h('b', {}, say(`sky.${w}`)), h('small', {}, say('city')))), h('span', { class: 'lw' }, icon(small && working() ? 'briefcase' : x.icon), h('span', {}, h('b', { dir: 'auto' }, text(small && working() ? state.job.label : small ? state.phone.label : x.title)), h('small', { dir: 'auto' }, text(small && working() ? say(state.job.duty ? 'duty.on' : 'duty.off') : small ? state.me.number : x.when ?? x.text))))].filter(Boolean));
    lock.dataset.many = Math.min(3, groups().length);
    // Closed there is room for three; the others are one press away.
    const most = state.form === 'cover' ? 3 : state.form === 'open' ? 5 : 6, left_ = groups().length - most;
    drawNotices(lockList, most); if (left_ > 0) lockList.append(h('button', { class: 'chip', 'data-k': 'lk-more', onclick: () => show('nc') }, icon('bell'), say('more', { n: left_ })));
    lockFoot.replaceChildren(shownApp('notes') ? h('button', { class: 'lk-q', 'data-k': 'lk-notes', 'aria-label': OS.appName('notes'), onclick: () => OS.go('notes', { new: true }) }, icon('note')) : h('span'), pad ? h('button', { class: 'lk-u', 'data-k': 'lk-no', onclick: () => ask(false) }, h('span', {}, say('cancel'))) : h('button', { class: 'lk-u', 'data-k': 'lk-open', 'data-first': '', onclick: () => unlock() }, h('i'), h('span', {}, say('lk.open'))), shownApp('camera') ? h('button', { class: 'lk-q', 'data-k': 'lk-cam', 'aria-label': OS.appName('camera'), onclick: () => OS.go('camera') }, icon('camera')) : h('span'));
  }

  // ---- the code of the account, when it has one: the server says whether it is right, and how long to wait after wrong ones
  let pad = null; // {code, wait: until when}
  const codeLength = () => { const n = Number(state.account?.locked); return n === 4 || n === 6 ? n : 0; };
  function ask(on) {
    if (!!pad === on) return;
    pad = on ? { code: '', wait: 0 } : null;
    if (!on) state.after = null;
    lock.classList.toggle('asks', on);
    if (on) { drawPad(); move(lockPad, { transform: 'translateY(0)', opacity: '1' }, { from: { transform: 'translateY(20px)', opacity: '0' }, ms: 280, ease: EASE.out }); }
    drawLock(); OS.focus.first(); OS.pageSays();
  }
  let padHint = null, padCells = null, padBeat = 0;
  function drawPad() {
    padHint = h('p', { class: 'pd-h', role: 'status' }, say('pd.ask')); padCells = h('div', { class: 'pd-c' }, ...Array.from({ length: codeLength() }, () => h('i')));
    lockPad.replaceChildren(padHint, padCells, K.keypad(type, { left: { label: '?', run: forgot }, right: { icon: 'erase', label: say('erase'), run: () => type('') } }));
    const q = lockPad.querySelector('[data-k="kp-?"]'); if (q) q.setAttribute('aria-label', say('pd.lost'));
    if (Number(state.account?.wait) > OS.now()) waiting(Number(state.account.wait));
    const first = lockPad.querySelector('.keypad button'); if (first) first.dataset.first = '';
  }
  // Forgotten: with the ID card in the pocket at once, without it a day after asking.
  function forgot() {
    const by = (way) => async () => { const r = await OS.ask('account', 'reset', { way }); if (!r.ok) return OS.toast(OS.why('account', r), 'error'); if (r.data?.done) { if (state.account) state.account.locked = null; pad = null; lock.classList.remove('asks'); unlock(true); OS.toast(say('pd.gone'), 'ok'); } else if (r.data?.at) OS.toast(say('pd.at', { t: OS.until(r.data.at) })); };
    OS.menu([{ icon: 'id', label: say('pd.card'), sub: say('pd.card.sub'), run: by('card') }, { icon: 'clock', label: say('pd.day'), sub: say('pd.day.sub'), run: by('wait') }], say('pd.lost'));
  }
  const dotsOf = () => [...(padCells?.children ?? [])].forEach((e, i) => e.classList.toggle('on', i < pad.code.length));
  function waiting(until_) { pad.wait = until_; clearInterval(padBeat); const tick = () => { const s_ = pad ? pad.wait - OS.now() : 0; if (s_ <= 0) { clearInterval(padBeat); lockPad.classList.remove('waits'); if (pad) padHint.textContent = say('pd.ask'); return; } lockPad.classList.add('waits'); padHint.textContent = say('pd.wait', { n: s_ > 90 ? `${Math.ceil(s_ / 60)} min` : `${s_} s` }); }; tick(); padBeat = setInterval(tick, 1000); }
  async function type(k) {
    if (!pad || pad.busy || pad.wait > OS.now()) return;
    pad.code = k === '' ? pad.code.slice(0, -1) : (pad.code + k).slice(0, codeLength()); dotsOf(); OS.sound('key');
    if (pad.code.length < codeLength()) return;
    pad.busy = true;
    const r = await OS.ask('account', 'unlock', { code: pad.code });
    if (!pad) return;
    pad.busy = false;
    const right = r.ok && r.data !== false && r.data?.right !== false && r.data?.ok !== false;
    if (right) { pad = null; lock.classList.remove('asks'); return unlock(true); }
    pad.code = ''; dotsOf();
    const wait = Number(r.wait ?? r.data?.wait ?? 0), till = Number(r.data?.until ?? 0);
    padHint.textContent = !r.ok && r.why && !['wrong', 'code'].includes(r.why) ? OS.why('account', r) : say(r.data?.left ? 'pd.left' : 'pd.wrong', { n: r.data?.left });
    if (!OS.reduced()) padCells.animate([{ transform: 'translateX(-6px)' }, { transform: 'translateX(5px)' }, { transform: 'translateX(-2px)' }, { transform: 'none' }], { duration: 260 });
    if (wait > 0 || till > OS.now()) waiting(till > OS.now() ? till : OS.now() + wait);
  }
  addEventListener('keydown', (e) => { if (!pad || !state.open || !/^(\d|Backspace)$/.test(e.key)) return; e.preventDefault(); e.stopImmediatePropagation(); type(e.key === 'Backspace' ? '' : e.key); }, true);
  OS.surfaces.push({ isOpen: () => !!pad, close: () => ask(false) });

  function lockShow(anim) {
    pad = null; lock.classList.remove('asks'); paint(lockWall); lock.classList.add('on'); drawLock();
    for (const e of [lockWall, lockIn, lockFoot]) { e._move?.cancel(); e.style.transform = ''; e.style.opacity = ''; }
    if (anim) { move(lockWall, { opacity: '1' }, { from: { opacity: '0' }, ms: 220 }); move(lockIn, { opacity: '1', transform: 'translateY(0)' }, { from: { opacity: '0', transform: 'translateY(-30px)' }, ms: 360, ease: EASE.out }); move(lockFoot, { opacity: '1', transform: 'translateY(0)' }, { from: { opacity: '0', transform: 'translateY(24px)' }, ms: 360, ease: EASE.out }); }
    bar(); ink();
  }
  function lockNow() { if (state.locked || !state.open) return; OS.closeOver(); if (editing) edit(false); state.locked = true; OS.sound('lock'); lockShow(true); OS.fire('locked'); OS.focus.first(); OS.pageSays(); }
  function unlock(sure) {
    if (!state.locked) return;
    if (codeLength() && sure !== true) return ask(true);
    state.locked = false; OS.fire('unlocked'); OS.sound('unlock');
    const after = state.after; state.after = null;
    if (after) OS.open(...after); else if (!OS.front()) arrive();
    OS.focus.first(); OS.pageSays();
  }
  function lockGone() {
    if (!lock.classList.contains('on')) return;
    pad = null; lock.classList.remove('asks');
    move(lockIn, { transform: 'translateY(-120px)', opacity: '0' }, { ms: 260, ease: EASE.out }); move(lockFoot, { transform: 'translateY(-40px)', opacity: '0' }, { ms: 160, ease: EASE.out });
    // Home has the same picture behind it: there the wall is gone at once, and the tiles come while the clock still leaves.
    move(lockWall, { opacity: '0' }, { ms: OS.front() || state.after ? 300 : 70 }).then(() => { if (!state.locked) lock.classList.remove('on'); });
    bar(); ink();
  }
  // The home screen comes towards the hand: the wallpaper settles, the tiles land row by row.
  function arrive() {
    render(); freshen();
    move(wall, { transform: 'scale(1)' }, { from: { transform: 'scale(1.08)' }, ms: 560 });
    if (!model || atLib()) return;
    const g = geo();
    for (let i = 0; i < per(); i++) for (const e of pages.children[page * per() + i]?.querySelectorAll('.it') ?? []) { const r = Math.round((new DOMMatrix(e.style.transform).m42 - g.Y) / g.U / 2); move(e.querySelector('.it-in'), { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: `translate(${two_() ? (i ? 34 : -34) : 0}px,${two_() ? 0 : 26 + r * 8}px)`, opacity: '0' }, ms: 340, delay: r * 18, ease: EASE.out }); }
    move(dock, { transform: 'translateY(0)' }, { from: { transform: 'translateY(120px)' }, ms: 380 });
  }
  OS.drag(lock, {
    start: (e) => state.locked && !pad && !e.target.closest('.nt'),
    move: (dx, dy) => { const up = Math.max(0, -dy); lockIn._move?.cancel(); lockIn.style.transform = `translateY(${-up * 0.8}px)`; lockIn.style.opacity = 1 - Math.min(0.85, up / 320); lockFoot.style.transform = `translateY(${-up * 0.4}px)`; lockFoot.style.opacity = 1 - Math.min(1, up / 180); },
    end: (dx, dy, vx, vy, went) => { if (!state.locked || pad || !went) return; const back = () => { move(lockIn, { transform: 'translateY(0)', opacity: '1' }, { ms: 300, ease: EASE.out }); move(lockFoot, { transform: 'translateY(0)', opacity: '1' }, { ms: 260, ease: EASE.out }); }; if (dy < -100 || vy < -0.4) { if (codeLength()) back(); return unlock(); } back(); },
  });
  lock.addEventListener('click', (e) => { if (!pad && !e.target.closest('button, .nt')) unlock(); });
  lock.addEventListener('wheel', (e) => { if (e.deltaY > 0 && !pad && !e.target.closest('.lk-n')) unlock(); }, { passive: true });

  // ------------------------------------------------------------------ the open apps: the real ones, small, side by side. Two that belong
  // together lie on one card. Open, a card pulled down (or its button) goes beside the one in front.
  const deck = (() => {
    const veil = h('div', { id: 'deck-veil', hidden: true }, haze()), top = add('deck', { class: 'sur' }), names = h('div', { class: 'dk-n' }), strip = h('div', { class: 'dk-s', tabindex: 0, role: 'slider', 'data-slide': '', 'data-first': '', 'data-k': 'deck' }), foot = h('div', { class: 'dk-f' }), zones = h('div', { class: 'dk-z' }, h('i'), h('i'));
    veil.append(zones); screen.append(veil); top.append(strip, names, foot);
    const size = () => ({ open: [0.5, 560, -14], cover: [0.62, 346, -8], tall: [0.62, 346, -22] })[state.form];
    let on = false, list = [], mid = 0, throwing = false, turned = 0;
    const el = (id) => OS.running.get(id)?.el;
    const place = (id, i, off = 0, up = 0) => { const [S, gap, y] = size(), e = el(id), W = wide(), own = e ? e.offsetLeft + e.offsetWidth / 2 - W / 2 : 0; return `translate(${((i - mid) * gap + off + own * (S - 1)).toFixed(1)}px,${y + up}px) scale(${S})`; };
    const each = (fn) => list.forEach((ids, i) => ids.forEach((id) => el(id) && fn(el(id), id, i)));
    function lay(off = 0, ms = 0) {
      const [, gap] = size();
      each((e, id, i) => { const to = { transform: place(id, i, off), opacity: '1' }; e.classList.toggle('dk-on', Math.abs((i - mid) * gap + off) < gap * 2); e.style.zIndex = 5; if (ms) move(e, to, { ms }); else { e._move?.cancel(); Object.assign(e.style, to); } });
      list.forEach((_, i) => { const n = names.children[i], x = `translateX(${(i - mid) * gap + off}px)`; if (ms) move(n, { transform: x, opacity: i === mid ? '1' : '.6' }, { ms }); else { n._move?.cancel(); n.style.transform = x; n.style.opacity = '1'; } });
      strip.setAttribute('aria-label', (list[mid] ?? []).map(OS.appName).join(', '));
      const b = foot.querySelector('[data-k=deck-two]'); if (b) b.disabled = !canBeside(mid);
    }
    const canBeside = (i) => state.form === 'open' && list.length > 1 && list[i]?.length === 1;
    const label = (ids) => h('div', { class: 'dk-l' }, ...ids.map((id) => K.tile(id, 'sm')), h('b', { dir: 'auto' }, ids.map(OS.appName).join(' + ')));
    function draw() { names.replaceChildren(...list.map(label)); foot.replaceChildren(K.button(say('deck.close'), () => toss(mid), { icon: 'close', k: 'deck-x' }), ...(state.form === 'open' && list.length > 1 ? [K.button(say('deck.two'), () => beside(mid, 1), { icon: 'columns', k: 'deck-two' })] : []), K.button(say('deck.all'), all, { k: 'deck-all' })); }
    function gather() {
      const ids = [...OS.running.values()].sort((a, b) => b.at - a.at).map((r) => r.id), front = OS.front(), now = OS.pair(), kept = pref('pairs') ?? {}, out = [];
      if (front) ids.sort((a, b) => (b === front) - (a === front));
      for (const id of ids) { if (out.flat().includes(id)) continue; const mate = now?.includes(id) ? now : state.form === 'open' ? (kept[id] ? [id, kept[id]] : Object.keys(kept).filter((k) => kept[k] === id).map((k) => [k, id])[0]) : null; out.push(mate && mate.every((x) => ids.includes(x)) ? [...mate] : [id]); }
      return out;
    }
    const halves = () => each((e, id, i) => { if (state.form !== 'open') return; const two = list[i].length === 2; e.classList.toggle('half', two); e.classList.toggle('second', two && list[i][1] === id); });
    function open() {
      if (on || !state.open || state.locked || setup.isOpen()) return;
      list = gather();
      if (!list.length) return OS.toast(say('deck.none'));
      OS.closeOver(); on = true; mid = 0;
      veil.hidden = top.hidden = false; top.classList.add('on'); veil.classList.add('on'); top.dataset.layer = '45'; screen.classList.add('decked'); veil.firstChild.now();
      each((e) => e.classList.add('dk-on')); halves();
      each((e, id, i) => { if (e.classList.contains('gone')) { e._move?.cancel(); e.style.transform = place(id, i, 160); e.style.opacity = '0'; } });
      move(veil, { opacity: '1' }, { from: { opacity: '0' }, ms: 240 }); move(foot, { opacity: '1', transform: 'translateY(0)' }, { from: { opacity: '0', transform: 'translateY(20px)' }, ms: 320, ease: EASE.out });
      draw(); lay(0, 420); ink(); OS.focus.first(); OS.pageSays();
    }
    function done(keep = []) {
      on = false; top.removeAttribute('data-layer'); top.classList.remove('on', 'aims'); veil.classList.remove('aims'); top.hidden = true; screen.classList.remove('decked');
      move(veil, { opacity: '0' }, { ms: 220 }).then(() => { if (!on) { veil.hidden = true; veil.classList.remove('on'); } });
      each((e, id) => {
        if (keep.includes(id)) { e.classList.remove('gone', 'dk-on'); return; }
        move(e, { opacity: '0', transform: e.style.transform }, { ms: 160 }).then(() => { if (on) return; e.classList.remove('dk-on'); if (OS.front() !== id && !OS.pair()?.includes(id)) e.classList.add('gone'); });
      });
      ink(); OS.pageSays();
    }
    const grown = (ids, from) => ids.forEach((id) => el(id) && move(el(id), { transform: 'translate(0px,0px) scale(1)', opacity: '1' }, { from: from?.[id] ? { transform: from[id], opacity: '1' } : undefined, ms: 420 }));
    function close() {
      if (!on || throwing) return;
      const f = OS.front(), stay = OS.pair() ?? (f ? [f] : []);
      if (!OS.pair() && f) el(f)?.classList.remove('half', 'second');
      done(stay); grown(stay); OS.focus.last();
    }
    const where = (ids) => Object.fromEntries(ids.filter(el).map((id) => [id, getComputedStyle(el(id)).transform]));
    function pick(i) {
      const ids = list[i];
      if (!on || throwing || !ids) return;
      if (ids.includes(OS.front())) return close();
      const from = where(ids);
      if (ids.length === 2) { done(ids); if (OS.pair()) OS.alone(OS.pair().find((x) => x !== OS.front())); OS.open(ids[0], { together: true }); OS.beside(ids[1]); } else { done(ids); if (OS.pair()) OS.alone(); OS.open(ids[0]); }
      grown(ids, from);
    }
    // Card i beside the one in front (or the one before it): side 0 left, 1 right.
    function beside(i, side) {
      if (!canBeside(i)) return;
      const id = list[i][0], f = OS.front(), mate = f && f !== id ? f : list.find((_, n) => n !== i)[0], from = where([id, mate]);
      done([id, mate]); if (OS.pair()) OS.alone(OS.pair().find((x) => x !== OS.front()));
      const [a, b] = side ? [mate, id] : [id, mate];
      if (OS.front() !== a) OS.open(a, { together: true });
      OS.beside(b); grown([a, b], from);
    }
    function toss(i) {
      const ids = list[i];
      if (!ids || throwing) return;
      throwing = true;
      move(names.children[i], { opacity: '0' }, { ms: 140 });
      Promise.all(ids.map((id) => move(el(id), { transform: place(id, i, 0, -800), opacity: '0' }, { ms: 220, ease: EASE.in }))).then(() => {
        for (const id of ids) OS.quit(id);
        throwing = false; if (!on) return;
        list.splice(i, 1); mid = Math.max(0, Math.min(mid, list.length - 1));
        if (!list.length) { done(); OS.focus.first(); return; }
        draw(); lay(0, 320);
      });
    }
    function all() { if (throwing) return; throwing = true; each((e, id, i) => move(e, { transform: place(id, i, 0, -800), opacity: '0' }, { ms: 240, delay: i * 30, ease: EASE.in })); const gone = list.flat(); setTimeout(() => { for (const id of gone) OS.quit(id); throwing = false; list = []; if (on) done(); OS.focus.first(); }, OS.reduced() ? 20 : 300); }
    strip.step = (d) => { mid = Math.max(0, Math.min(list.length - 1, mid + d)); lay(0, 320); };
    strip.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.stopPropagation(); pick(mid); } });
    const hit = (px, py) => { const [S, gap, y] = size(), W = wide(), H = tall(); if (Math.abs(py - H / 2 - y) > H * S / 2) return -1; return list.findIndex((_, i) => Math.abs(px - (W / 2 + (i - mid) * gap)) < W * S / 2); };
    let way = null, on_ = -1, x0 = 0, pressed = 0;
    const aim = (dx) => (x0 + dx < wide() / 2 ? 0 : 1);
    OS.drag(strip, {
      start: (e, px, py) => { way = null; x0 = px; on_ = hit(px, py); return on; },
      move: (dx, dy) => {
        if (throwing) return;
        way ??= Math.abs(dy) > Math.abs(dx) && on_ >= 0 ? (dy < 0 || !canBeside(on_) ? 'up' : 'down') : 'side';
        // Aside at first and then down: it is meant for a half all the same.
        if (way === 'side' && dy > 70 && on_ >= 0 && canBeside(on_)) { way = 'down'; lay(0, 160); }
        if (way === 'side') return lay((mid === 0 && dx > 0) || (mid === list.length - 1 && dx < 0) ? dx * 0.35 : dx);
        for (const id of list[on_]) { const e = el(id); e._move?.cancel(); e.style.transform = way === 'up' ? place(id, on_, 0, Math.min(0, dy) + Math.max(0, dy) * 0.15) : place(id, on_, dx, dy); }
        // What is in the hand lies over everything, and the others step back.
        if (way === 'down') { for (const id of list[on_]) el(id).style.zIndex = 7; veil.classList.toggle('aims', dy > 60); top.classList.toggle('aims', dy > 60); zones.dataset.at = aim(dx); each((e, id, i) => { if (i !== on_) { e._move?.cancel(); e.style.opacity = dy > 60 ? 0.28 : 1; } }); }
      },
      end: (dx, dy, vx, vy, went) => {
        top.classList.remove('aims'); veil.classList.remove('aims');
        if (!went) { pressed = Date.now(); return on_ >= 0 ? pick(on_) : close(); }
        if (way === 'up') { if (dy < -130 || vy < -0.5) toss(on_); else lay(0, 300); return; }
        if (way === 'down') { if (dy > 60) beside(on_, aim(dx)); else lay(0, 300); return; }
        const n = Math.round(-dx / size()[1] - vx * 0.6); mid = Math.max(0, Math.min(list.length - 1, mid + (n || (dx < -80 ? 1 : dx > 80 ? -1 : 0)))); lay(0, 340);
      },
    });
    strip.addEventListener('click', () => { if (on && Date.now() - pressed > 400) pick(mid); });
    top.addEventListener('wheel', (e) => { if (Date.now() - turned < 260) return; turned = Date.now(); strip.step(e.deltaY + e.deltaX > 0 ? 1 : -1); }, { passive: true });
    OS.surfaces.push({ isOpen: () => on, close });
    // Folded meanwhile: the cards are dealt again.
    const redeal = () => { if (!on) return; each((e) => e.classList.remove('half', 'second')); list = gather(); mid = Math.min(mid, list.length - 1); halves(); draw(); lay(); };
    return { open, close, isOpen: () => on, redeal };
  })();
  OS.switcher = (on) => (on === false ? deck.close() : deck.open());

  // ------------------------------------------------------------------ the first start. Up to eight steps; closed one under the other, open with a
  // picture at the left. It is there for every new character, and again from Settings.
  const wordmark = (size = 64) => h('div', { class: 'wm', style: { '--s': `${size}px` } }, mark(), h('b', {}, 'Leonida', h('i', {}, 'OS')));
  // Its sign: the red sun behind two leaves of a phone.
  function mark() { const e = s('svg', { viewBox: '0 0 64 64', class: 'mk', 'aria-hidden': 'true' }); e.append(s('path', { d: 'M0 0h64v64H0z', fill: '#0b0b0c' }), s('circle', { cx: 32, cy: 33, r: 19, fill: '#e3173e' }), s('path', { d: 'M9 40h46M9 46h46', stroke: '#0b0b0c', 'stroke-width': 3 }), s('path', { d: 'M34.5 4L25 60h4l9.500-56z', fill: '#f2f2f2' }), s('path', { d: 'M.75.75h62.500v62.500H.75z', fill: 'none', stroke: '#f2f2f2', 'stroke-opacity': 0.3, 'stroke-width': 1.5 })); return e; }
  const setup = (() => {
    const e = add('setup', { class: 'sur' }), bg = h('div', { class: 'su-bg' }), art = h('div', { class: 'su-art' }), bar_ = h('header', { class: 'su-bar' }), host = h('div', { class: 'su-host' });
    e.append(bg, art, bar_, host);
    let step = 0, sub = 0, on = false, again = false, greet = 0, api = null;
    const HELLO = ['Hello', 'Bonjour', 'Hola', '\u09B9\u09CD\u09AF\u09BE\u09B2\u09CB', 'Ciao', 'Ol\u00E1', 'Hallo', 'Merhaba'];
    // A small phone that opens like the real one.
    const small = (kids = []) => h('div', { class: 'fp' }, h('i', { class: 'fp-r' }, kids[1]), h('span', { class: 'fp-leaf' }, h('i', { class: 'fp-f' }), h('i', { class: 'fp-b' }, kids[0])));
    // Settled when the step is first come to: an account that is made on the way must not take its own steps away.
    let acc = null;
    const accountSteps = () => acc ?? (state.account ? [] : arr(OS.accountSetup?.steps).filter((x) => !x.when || OS.safe(x.when, state)));
    const swap = (key, value) => () => { const q = { ...(pref('quiet') ?? {}) }; if (value) delete q[key]; else q[key] = true; setPref('quiet', q); };
    const STEPS = [
      { id: 'hello', full: true, yes: () => say('su.start'), art: () => { const w = h('b', { class: 'plate' }, HELLO[0]); let i = 0; clearInterval(greet); greet = setInterval(() => { if (!state.open || !w.isConnected) return; i = (i + 1) % HELLO.length; w.textContent = HELLO[i]; move(w, { transform: 'translateX(0)', opacity: '1' }, { from: { transform: 'translateX(-18px)', opacity: '0' }, ms: 320, ease: EASE.out }); }, 1700); return [small(), h('div', { class: 'su-greet' }, w)]; },
        body: () => [wordmark(58), h('p', {}, say('su.text'))] },
      { id: 'lang', title: 'su.lang', text: 'su.lang.text', art: () => [h('b', { class: 'su-huge' }, state.lang.toUpperCase())], body: () => [languages(() => to(step, 0, true))] },
      { id: 'look', title: 'su.look', text: 'su.look.text', art: () => [preview()], body: () => [themes(true), iconStyles(), h('h3', { class: 'group-t' }, say('wall')), h('div', { class: 'su-strip' }, wallGrid(99, () => 0))] },
      { id: 'size', title: 'su.size', text: 'su.size.text', skip: () => true, when: () => !state.inHand && !!OS.sizing, art: () => [small()], body: () => OS.sizing() },
      { id: 'account', skip: () => accountSteps()[sub]?.skip, when: () => accountSteps().length > 0, art: () => [idCard()], body: () => { const x = accountSteps()[sub], box = h('div', { class: 'su-acc' }); api = { el: box, step: sub, update() { const k = document.activeElement?.dataset?.k; box.replaceChildren(); OS.safe(x.body, box, api); if (k) box.querySelector(`[data-k="${CSS.escape(k)}"]`)?.focus(); OS.focus?.keep(); }, next: () => next(), back: () => back(), redraw: () => { art.replaceChildren(idCard()); } }; OS.safe(x.body, box, api); return [h('h1', { class: 'su-h' }, h('span', { class: 'plate' }, text(x.title))), x.text && h('p', {}, text(x.text)), box]; } },
      { id: 'told', title: 'su.told', text: 'su.told.text', skip: () => true, art: () => [h('div', { class: 'su-notes' }, ...['messages', 'wallet', 'jobs', 'sos'].filter(shownApp).slice(0, 4).map((id) => h('div', { class: 'su-note' }, K.tile(id, 'mid'), h('span', {}, h('b', {}, OS.appName(id)), h('i'), h('i')))))],
        body: () => [K.list([K.switchRow({ icon: 'volume', title: say('sounds'), on: pref('sounds'), change: (v) => { setPref('sounds', v); if (v) OS.sound('note'); } }), ...['phone', 'messages', 'wallet', 'bills', 'jobs', 'homes', 'chirps'].filter(shownApp).slice(0, state.form === 'tall' ? 7 : 5).map((id) => K.switchRow({ lead: K.tile(id, 'sm'), title: OS.appName(id), on: !pref('quiet')?.[id], change: (v) => swap(id, v)() }))])] },
      { id: 'try', title: 'su.try', text: 'su.try.text', skip: () => true, when: () => !state.inHand, art: () => [small(['maps', 'messages'].map((id) => K.tile(id, 'mid')))], body: () => [K.list([
        { icon: state.form === 'open' ? 'check' : 'unfold', title: say(state.form === 'open' ? 'su.try.done' : 'su.try.open'), sub: say('su.try.open.sub'), lines: 2, chevron: false, k: 'su-fold', run: () => OS.fold(state.form !== 'open') },
        { icon: 'columns', title: say('su.try.two'), sub: say('su.try.two.sub'), lines: 2 }, { icon: 'link', title: say('su.try.pair'), sub: say('su.try.pair.sub'), lines: 2 }]), K.switchRow({ icon: 'unfold', title: say('open.first'), on: pref('open') === true, change: (v) => setPref('open', v) })] },
      { id: 'ready', full: true, mine: true, yes: () => say('su.done'), art: () => [], body: () => [h('h1', { class: 'su-h big' }, h('span', { class: 'plate' }, say('su.ready', { name: String(state.account?.name ?? state.me.name ?? '').split(' ')[0] }))), h('p', {}, say('su.ready.text')), h('div', { class: 'su-num' }, h('span', {}, state.account?.handle ? `@${String(state.account.handle).replace(/^@/, '')}` : say('su.number')), h('b', { class: 'num' }, state.me.number ?? ''))] },
    ];
    const list = () => STEPS.filter((x) => !x.when || x.when());
    const preview = () => { const w = h('div', { class: 'su-pre' }); paint(w); w.append(clockFace('bold'), h('div', { class: 'su-pre-t' }, ...everyApp().slice(0, 4).map((id) => K.tile(id, 'mid')))); return w; };
    const idCard = () => h('div', { class: 'su-id' }, h('span', {}, h('b', {}, 'LEONIDA ID'), mark()), K.avatar(state.account?.name ?? state.me.name, { size: 92, photo: state.account?.photo }), h('b', { class: 'su-id-n', dir: 'auto' }, text(state.account?.name ?? state.me.name)), h('span', { class: 'num' }, text(state.me.number)));
    function to(n, k = 0, same) {
      const all = list();
      if (n >= all.length) return finish();
      clearInterval(greet);
      const old = host.lastElementChild, back_ = n < step || (n === step && k < sub), it = all[n];
      if (it.id === 'account') acc ??= accountSteps();
      step = n; sub = k; e.dataset.step = it.id; e.classList.toggle('full', !!it.full);
      if (it.full) paint(bg, it.mine ? pref('wall') : OS.walls?.leonida ? 'leonida' : 'plain');
      e.dataset.ink = it.full ? (it.mine ? tone() : 'dark') : '';
      art.replaceChildren(...arr(OS.safe(it.art)).filter(Boolean));
      bar_.replaceChildren(n || k ? h('button', { class: 'su-back', 'data-k': 'su-back', 'aria-label': say('back'), onclick: back }, icon('back')) : h('span', { class: 'su-back' }), h('div', { class: 'su-pro', role: 'progressbar', 'aria-valuemin': 1, 'aria-valuemax': all.length, 'aria-valuenow': n + 1, 'aria-label': say('su.step', { n: n + 1, of: all.length }) }, ...all.map((_, i) => h('i', { class: i < n ? 'did' : i === n ? 'on' : '' }))), (OS.safe(it.skip) || (again && n < all.length - 1)) ? h('button', { class: 'su-skip', 'data-k': 'su-skip', onclick: () => (again && it.id === 'hello' ? finish() : to(step + 1)) }, say(again && it.id === 'hello' ? 'close' : 'su.skip')) : h('span', { class: 'su-skip' }));
      const view = h('div', { class: 'su-v' }, h('div', { class: 'su-in scroll' }, it.title && h('h1', { class: 'su-h' }, h('span', { class: 'plate' }, say(it.title))), it.text && h('p', {}, say(it.text)), ...arr(OS.safe(it.body)).filter(Boolean)), h('footer', {}, K.button(OS.safe(it.yes) ?? say('next'), next, { kind: 'main', wide: true, k: 'su-next' })));
      view.querySelector('footer .btn').dataset.first = '';
      for (const x of [...host.children]) if (x !== old) x.remove();
      host.append(view);
      if (same) old?.remove(); else {
        if (old) { old.style.pointerEvents = 'none'; old.classList.add('leaving'); move(old, { transform: `translateX(${back_ ? 60 : -60}px)`, opacity: '0' }, { ms: 160, ease: EASE.in }).then(() => old.remove()); }
        [...view.firstChild.children, view.lastChild].slice(0, 9).forEach((x, i) => move(x, { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: old ? `translateX(${back_ ? -36 : 36}px)` : 'translateY(16px)', opacity: '0' }, ms: 340, delay: (old ? 60 : 200) + i * 32, ease: EASE.out }));
        for (const x of view.querySelectorAll('.su-h .plate')) { x.classList.add('wipe'); }
        for (const x of art.children) move(x, { opacity: '1' }, { from: { opacity: '0' }, ms: 300 });
      }
      OS.focus.first(); ink();
    }
    let busy = false;
    async function next() {
      if (busy) return;
      const it = list()[step];
      if (it?.id === 'account') {
        const all = accountSteps(), x = all[sub]; busy = true;
        const b = host.querySelector('.su-v:last-child footer .btn'); b?.classList.add('busy');
        let r = true; try { r = await x.next?.(api); } catch (err) { console.error(err); r = false; } finally { busy = false; b?.classList.remove('busy'); }
        if (r === false || !on) return;
        if (sub + 1 < all.length) return to(step, sub + 1);
      }
      to(step + 1);
    }
    function back() { if (!on || busy) return false; if (sub) to(step, sub - 1); else if (step) to(step - 1); else return false; return true; }
    function open(redo) {
      state.locked = false; lock.classList.remove('on');
      if (on) return;
      on = true; again = redo === true; step = sub = 0; acc = null; e.hidden = false; e.classList.add('on'); e.dataset.layer = '35'; e._move?.cancel(); e.style.opacity = e.style.transform = '';
      host.replaceChildren(); to(0); OS.pageSays();
      if (redo) move(e, { opacity: '1' }, { from: { opacity: '0' }, ms: 260 });
    }
    function finish() { if (!on) return; on = false; clearInterval(greet); setPref('setup', true); e.removeAttribute('data-layer'); render(true); arrive(); move(e, { opacity: '0', transform: 'scale(1.06)' }, { ms: 340 }).then(() => { if (!on) { e.hidden = true; host.replaceChildren(); art.replaceChildren(); e.classList.remove('on'); } }); OS.sound('unlock'); ink(); OS.focus.first(); OS.pageSays(); }
    const quit_ = () => { if (!on) return; on = false; clearInterval(greet); e.hidden = true; e.removeAttribute('data-layer'); e.classList.remove('on'); host.replaceChildren(); };
    OS.on('form', () => { if (!on) return; const it = list()[step]; if (it?.full) paint(bg, it.mine ? pref('wall') : OS.walls?.leonida ? 'leonida' : 'plain'); if (it?.id === 'try') to(step, sub, true); });
    const coreBack = OS.back;
    OS.back = () => { if (on && !OS.overOpen()) { if (!OS.keyboard?.up() && back()) return; if (OS.keyboard?.up()) return OS.keyboard.hide(); if (!state.inHand) OS.shut(); return; } coreBack(); };
    return { open, quit: quit_, isOpen: () => on, step: () => list()[step]?.id, dark: () => (list()[step]?.full ? (list()[step].mine ? tone() !== 'light' : true) : html.dataset.theme === 'dark') };
  })();

  // ------------------------------------------------------------------ choices that the first start and Settings share
  const pick = (box, ev) => { for (const b of box.children) b.setAttribute('aria-pressed', String(b === ev.currentTarget)); };
  function themes(auto) {
    const e = h('div', { class: 'thm', role: 'group', 'aria-label': say('theme') }), all = auto ? ['dark', 'light', 'auto'] : ['dark', 'light'];
    e.append(...all.map((t) => h('button', { class: 'thm-b', 'data-k': `thm-${t}`, 'aria-pressed': String(pref('theme') === t), onclick: (ev) => { pick(e, ev); setPref('theme', t); } }, h('span', { class: `thm-p ${t}` }, h('i'), h('i'), h('i')), h('b', {}, say(t)))));
    return e;
  }
  function iconStyles() {
    const e = h('div', { class: 'ics', role: 'group', 'aria-label': say('icons') });
    e.append(...['theme', 'colour'].map((t) => h('button', { class: 'ics-b', 'data-k': `ic-${t}`, 'aria-pressed': String((pref('icons') ?? 'theme') === t), onclick: (ev) => { pick(e, ev); setPref('icons', t); } }, h('span', {}, ...['phone', 'maps', 'music'].map((id) => { const own = OS.tiles?.[id] && OS.safe(OS.tiles[id], t); return own ? h('i', { class: 'tile sm' }, own) : null; })), h('b', {}, say(`icons.${t}`)))));
    return e;
  }
  const LANGS = { en: 'English', fr: 'Fran\u00E7ais' };
  // Another language: every word anew. Apps that are open in the old one end; they open again in the new one.
  function speak(lang) { if (!LANGS[lang] || lang === state.lang) return; setPref('lang', lang); for (const id of [...OS.running.keys()]) if (id !== OS.front()) OS.quit(id); OS.running.get(OS.front())?.stack.forEach((x) => x.update()); render(true); OS.fire('lang', lang); }
  function languages(change) {
    const e = h('div', { class: 'lng', role: 'group', 'aria-label': say('language') });
    e.append(...Object.entries(LANGS).map(([id, name]) => h('button', { class: 'lng-b', 'data-k': `lang-${id}`, lang: id, 'aria-pressed': String(state.lang === id), onclick: (ev) => { pick(e, ev); speak(id); change?.(id); } }, h('b', {}, name), icon('check'))));
    return e;
  }
  const wallIds = () => Object.keys(OS.walls ?? {}).length ? Object.keys(OS.walls) : ['plain'];
  function wallGrid(max = 99, change) {
    const now = pref('wall'), e = h('div', { class: 'wls' }), ids = wallIds().slice(0, max);
    e.append(...ids.map((id) => { const p = h('span', { class: 'wl-p' }); paint(p, id, 'cover'); return h('button', { class: 'wl', 'data-k': `wl-${id}`, 'aria-pressed': String(now === id), onclick: (ev) => { pick(e, ev); setPref('wall', id); change?.(id); } }, p, h('span', { class: 'wl-n' }, wallOf(id).name?.[state.lang] ?? wallOf(id).name?.en ?? id), icon('check')); }));
    return e;
  }

  // ------------------------------------------------------------------ apps of other resources: tables from the server, drawn with the kit
  function extra(d) {
    if (!d?.id) return;
    const old = OS.apps.get(d.id);
    if (d.gone) { if (!old?.extra) return; OS.quit(d.id); OS.apps.delete(d.id); OS.fire('apps'); return; }
    if (old && !old.extra) return;
    if (old && old.label === d.label && old.icon === d.icon && old.tint === d.tint) return;
    const draw = (ctx, sc) => {
      const act = (action, value) => K.once(async () => { const r = await ctx.get('action', { action, value: typeof value === 'function' ? value() : value }); if (r && typeof r === 'object') { if (r.push) ctx.push(draw(ctx, r)); else ctx.replace(draw(ctx, r)); } });
      return { title: text(sc.title ?? OS.appName(d.id)), body(e) {
        if (sc.text) e.append(h('p', { class: 'ex-t', dir: 'auto' }, text(sc.text)));
        const rows = arr(sc.rows);
        if (rows.length) e.append(K.list(rows.map((r) => ({ icon: r.icon, title: r.title, sub: r.sub, lines: 2, right: r.right, run: r.action ? act(r.action) : null }))));
        if (sc.input) { const f = K.field({ placeholder: sc.input.placeholder, max: 500, enter: () => send() }), send = act(sc.input.action, () => f.value); e.append(f, K.button(sc.input.label ?? say('send'), send, { kind: 'tint', wide: true })); }
        for (const b of arr(sc.buttons)) e.append(K.button(b.label, act(b.action), { kind: b.main ? 'tint' : 'soft', wide: true }));
        if (!sc.text && !rows.length && !sc.input && !arr(sc.buttons).length) e.append(K.empty(d.icon, OS.appName(d.id), say('ex.empty')));
      } };
    };
    OS.app({ id: d.id, extra: true, label: d.label, icon: d.icon, tint: d.tint, group: 'city', open(ctx, params, fresh) { if (!fresh) return; const api = ctx.push({ title: d.label, body(e) { K.load(e, () => ctx.ask('open'), (data) => { if (data && typeof data === 'object') ctx.replace(draw(ctx, data)); }); } }); return api; } });
  }

  // ------------------------------------------------------------------ hearing
  let dirty = 0;
  const later = () => { if (!dirty) dirty = requestAnimationFrame(() => { dirty = 0; render(); }); };
  OS.surfaces.push({ isOpen: () => !!panel, close: shut }, { isOpen: () => searching, close: () => searchClose() }, { isOpen: () => editing, close: () => edit(false) });
  OS.on('extra', extra);
  OS.on('ready', () => { render(); look(); bar(); });
  OS.on('apps', later); OS.on('look', () => { look(); if (model && sig && !sig.endsWith(`${JSON.stringify(pref('icons'))}]`)) later(); });
  // Folded or unfolded, whatever lies open stays open and finds its place in the new form at once.
  OS.on('form', () => { look(); refold(); if (state.locked) drawLock(); if (panel) pullStart(panel); if (searching) results(); deck.redeal(); });
  // In the hand the phone is out before the server has said whose it is: the first start waits for that, and goes when it isn't one.
  function hello() { if (!state.me?.citizenid || pref('setup') === true) return false; setup.open(); return true; }
  // The city's clock comes every few seconds: only what changed is drawn again, and nothing under a finger.
  let lockKey = '', ccKey = '';
  function redraw() {
    if (state.locked) { const k = JSON.stringify([state.job, weather(), state.lang, state.notices.map((n) => n.id), [...openGroups], coming()]); if (k !== lockKey) { lockKey = k; drawLock(); } }
    if (panel === 'cc' || (panel && two_())) { const k = JSON.stringify([state.job, state.me, state.lang, OS.island.list().map((x) => [x.id, x.title, x.left, x.text, x.actions?.map((a) => a.icon)])]); if (k !== ccKey && !ccEl.querySelector('.slider:active')) { ccKey = k; drawCC(); } }
  }
  OS.on('state', () => { later(); bar(); redraw(); if (state.open && !OS.front() && !setup.isOpen() && !state.call && !OS.overOpen()) hello(); });
  OS.on('activity', redraw);
  OS.on('kept', (app, key) => { if (app === 'os') { if (!key && setup.isOpen() && pref('setup') === true) { setup.quit(); if (!OS.front()) arrive(); } if (!editing && (key === 'home' || key === 'off' || !key)) later(); bar(); } });
  OS.on('badge', (id) => { for (const e of document.querySelectorAll(`#home .ap[data-app="${CSS.escape(id)}"] .ap-t, #search .ap[data-app="${CSS.escape(id)}"] .ap-t`)) { e.querySelector('.tb')?.remove(); const b = badgeOf(id); if (b) { e.append(b); if (state.open) move(b, { transform: 'scale(1)' }, { from: { transform: 'scale(.3)' }, ms: 380, ease: EASE.pop }); } } });
  OS.on('notices', () => { if (state.locked) drawLock(); if (panel === 'nc' || (panel && two_())) drawNC(); });
  OS.on('minute', () => { if (state.locked) lockClock.replaceChildren(clockFace()); });
  OS.on('unlock?', unlock); OS.on('unlocked', lockGone);
  OS.on('open', (d) => {
    render(); look(); bar(); freshen(); people = null;
    if (!d?.app && !state.call && hello()) return;
    if (setup.isOpen()) setup.quit();
    if (state.locked) lockShow(false); else { lock.classList.remove('on'); if (!OS.front() && !d?.app) arrive(); }
  });
  OS.on('shut', () => { state.after = null; if (drawn) shut(); openGroups.clear(); if (editing) edit(false); });
  OS.on('reset', () => { model = null; sig = ''; page = 0; people = null; pad = null; setup.quit(); });

  return { paint, wallOf, wallIds, wallGrid, themes, iconStyles, languages, LANGS, clockFace, CLOCKS, wordmark, mark, setup: () => { OS.home(true); setTimeout(() => setup.open(true), 80); }, lock: lockNow, edit: () => { OS.home(true); setTimeout(() => edit(true), 60); }, reset: () => { page = 0; model = null; setPref('home', null); render(true); }, clear, panel: show, search: searchOpen, page: go, date, clock, weather };
})();
OS.addWords('os', {
  en: { 'sky.sun': 'Clear', 'sky.cloud': 'Cloudy', 'sky.rain': 'Rain', 'sky.storm': 'Storm', 'sky.fog': 'Fog', 'sky.wind': 'Windy', 'sky.snow': 'Snow', city: 'Outside now', bank: 'Bank', cash: 'Cash', 'w.city': 'The city', 'w.money': 'Money', 'w.next': 'Next', quiet: 'All quiet', 'quiet.text': 'Nothing needs you now', 'duty.on': 'On duty', 'duty.off': 'Off duty', 'g.talk': 'People', 'g.city': 'City', 'g.money': 'Money', 'g.tools': 'Tools', 'g.play': 'Play', 'g.system': 'Phone', library: 'Library', 'lib.search': 'Find an app', 'none.found': 'Nothing found.', 'edit.home': 'Edit home screen', widgets: 'Widgets', remove: 'Remove', pages: 'Pages', 'search.all': 'Apps, people, settings', 'sr.near': 'At hand',
    'mv.before': 'Move forward', 'mv.after': 'Move back', 'mv.page': 'Move to page {n}', 'mv.dock': 'Put in the dock', 'mv.gone': 'Remove from home', 'mv.lib': 'Only in the library',
    more: '{n} more', less: 'Show less', clear: 'Clear', 'clear.all': 'Clear all', notices: 'Notices', 'no.notices': 'What comes in while you’re busy waits here.', controls: 'Controls', 'dnd.short': 'Quiet', sounds: 'Sounds', dark: 'Dark', light: 'Light', auto: 'Auto', 'motion.short': 'Motion', bright: 'Brightness', 'text.size': 'Text size', timer: 'Timer', lock: 'Lock', 'no.music': 'Nothing playing', 'open.music': 'Open Music', 'no.music2': 'Activities show up here',
    'lk.open': 'Swipe up or press', 'deck.close': 'Close app', 'deck.all': 'Close all', 'deck.none': 'No open apps', 'su.text': 'Your people, your money, your city. On a phone that opens like a book.', 'su.number': 'Your number', 'su.start': 'Get started', 'su.skip': 'Later', 'su.step': 'Step {n} of {of}', 'su.lang': 'Your language', 'su.lang.text': 'The whole phone speaks it. You can change it at any time in Settings.', 'su.look': 'Your look', 'su.look.text': 'By day, by night, and what lies behind it all.', 'su.size': 'Size and place', 'su.size.text': 'As large as you like, wherever it is not in your way.', 'su.told': 'What reaches you', 'su.told.text': 'Everything is kept in your notices. Choose what may also make itself heard.', 'su.try': 'One phone, two sizes', 'su.try.text': 'Closed for the street. Open for the big picture.', 'su.try.open': 'Unfold it now', 'su.try.done': 'It’s open. Fold it again', 'su.try.open.sub': 'The button at its edge does the same, at any time.', 'su.try.two': 'Two apps side by side', 'su.try.two.sub': 'Open, pull a card in the app switcher to the left or the right half.', 'su.try.pair': 'Keep them as a pair', 'su.try.pair.sub': 'Press the mark between them: from then on they open together.', 'su.ready': 'It’s yours, {name}', 'su.ready.text': 'Swipe down for notices and controls, up to go home. The rest you’ll find by playing with it.', 'su.done': 'Let’s go', theme: 'Theme', wall: 'Wallpaper', language: 'Language', icons: 'Icons', 'icons.theme': 'Plates', 'icons.colour': 'Colour', 'open.first': 'Take it out unfolded', 'pd.ask': 'Enter your code', 'pd.wrong': 'Wrong code', 'pd.wait': 'Wait {n}', 'pd.left': 'Wrong code. {n} tries left', 'pd.lost': 'Code forgotten?', 'pd.card': 'Show my ID card', 'pd.card.sub': 'It must be on you. The code goes at once.', 'pd.day': 'Wait a day', 'pd.day.sub': 'Ask now, and again tomorrow: then it goes.', 'pd.gone': 'The code is gone. Set a new one in your account.', 'pd.at': 'Asked for. Come back {t}.', 'mv.board': 'To the left side of the open phone', 'deck.two': 'Side by side', 'ex.empty': 'Nothing here yet.' },
  fr: { 'sky.sun': 'Dégagé', 'sky.cloud': 'Nuageux', 'sky.rain': 'Pluie', 'sky.storm': 'Orage', 'sky.fog': 'Brouillard', 'sky.wind': 'Venteux', 'sky.snow': 'Neige', city: 'Dehors', bank: 'Banque', cash: 'Espèces', 'w.city': 'La ville', 'w.money': 'Argent', 'w.next': 'À suivre', quiet: 'Tout est calme', 'quiet.text': 'Rien ne presse pour l’instant', 'duty.on': 'En service', 'duty.off': 'Hors service', 'g.talk': 'Contacts', 'g.city': 'Ville', 'g.money': 'Argent', 'g.tools': 'Outils', 'g.play': 'Loisirs', 'g.system': 'Téléphone', library: 'Applis', 'lib.search': 'Trouver une appli', 'none.found': 'Aucun résultat.', 'edit.home': 'Modifier l’accueil', widgets: 'Widgets', remove: 'Retirer', pages: 'Pages', 'search.all': 'Applis, contacts, réglages', 'sr.near': 'Sous la main',
    'mv.before': 'Avancer', 'mv.after': 'Reculer', 'mv.page': 'Vers la page {n}', 'mv.dock': 'Mettre dans le dock', 'mv.gone': 'Retirer de l’accueil', 'mv.lib': 'Seulement dans Applis',
    more: '{n} de plus', less: 'Réduire', clear: 'Effacer', 'clear.all': 'Tout effacer', notices: 'Avis', 'no.notices': 'Ce qui arrive pendant que vous êtes pris attend ici.', controls: 'Commandes', 'dnd.short': 'Silence', sounds: 'Sons', dark: 'Sombre', light: 'Clair', auto: 'Auto', 'motion.short': 'Effets', bright: 'Luminosité', 'text.size': 'Taille du texte', timer: 'Minuteur', lock: 'Verrouiller', 'no.music': 'Aucune lecture', 'open.music': 'Ouvrir Musique', 'no.music2': 'Les activités s’affichent ici',
    'lk.open': 'Glissez ou appuyez', 'deck.close': 'Fermer', 'deck.all': 'Tout fermer', 'deck.none': 'Aucune appli ouverte', 'su.text': 'Vos proches, votre argent, votre ville. Sur un téléphone qui s’ouvre comme un livre.', 'su.number': 'Votre numéro', 'su.start': 'Commencer', 'su.skip': 'Plus tard', 'su.step': 'Étape {n} sur {of}', 'su.lang': 'Votre langue', 'su.lang.text': 'Tout le téléphone la parle. À changer quand vous voulez dans Réglages.', 'su.look': 'Votre style', 'su.look.text': 'De jour, de nuit, et ce qu’il y a derrière.', 'su.size': 'Taille et place', 'su.size.text': 'Aussi grand que vous voulez, là où il ne gêne pas.', 'su.told': 'Ce qui vous parvient', 'su.told.text': 'Tout reste dans vos avis. Choisissez ce qui peut aussi se faire entendre.', 'su.try': 'Un téléphone, deux formats', 'su.try.text': 'Fermé pour la rue. Ouvert pour voir grand.', 'su.try.open': 'Dépliez-le', 'su.try.done': 'Il est ouvert. Repliez-le', 'su.try.open.sub': 'Le bouton sur le bord fait pareil, à tout moment.', 'su.try.two': 'Deux applis côte à côte', 'su.try.two.sub': 'Ouvert, tirez une carte des applis ouvertes vers la moitié gauche ou droite.', 'su.try.pair': 'Gardez-les ensemble', 'su.try.pair.sub': 'Appuyez sur la marque entre les deux : elles s’ouvriront ensemble.', 'su.ready': 'Il est à vous, {name}', 'su.ready.text': 'Glissez vers le bas pour les avis et commandes, vers le haut pour l’accueil. Le reste se découvre.', 'su.done': 'C’est parti', theme: 'Thème', wall: 'Fond d’écran', language: 'Langue', icons: 'Icônes', 'icons.theme': 'Plaques', 'icons.colour': 'Couleur', 'open.first': 'Le sortir déplié', 'pd.ask': 'Entrez votre code', 'pd.wrong': 'Code incorrect', 'pd.wait': 'Attendez {n}', 'pd.left': 'Code incorrect. Encore {n} essais', 'pd.lost': 'Code oublié ?', 'pd.card': 'Montrer ma carte d’identité', 'pd.card.sub': 'Elle doit être sur vous. Le code part aussitôt.', 'pd.day': 'Attendre un jour', 'pd.day.sub': 'Demandez maintenant, puis demain : il partira.', 'pd.gone': 'Le code est effacé. Mettez-en un nouveau dans votre compte.', 'pd.at': 'C’est demandé. Revenez {t}.', 'mv.board': 'À gauche du téléphone ouvert', 'deck.two': 'Côte à côte', 'ex.empty': 'Rien ici pour l’instant.' },
});
