// LeonidaOS, the heart of the page: state, the way to the server, words, apps and their screens, motion and gestures.
// The contract for apps is in docs/APPS.md. Nothing is decided here: the server checks every deed again.
//
// From the game: {action, data}: open, close, state, push, notice, island, part, nav, pad, scroll, typed, device, ext.
// To the game:   POST /ask {app, op, data} -> {ok, data} | {ok: false, why, text}; /game {what, ...}; /close; /typing; /page.
'use strict';
const OS = (() => {
  const $ = (id) => document.getElementById(id);
  const html = document.documentElement, device = $('device'), screenEl = $('screen');
  const post = (name, body = {}) => fetch(`/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }).then((r) => r.json()).catch(() => null);
  const arr = (v) => (Array.isArray(v) ? v : v && typeof v === 'object' ? Object.values(v) : []); // Luau's empty table is {}
  const report = (e) => { console.error(e); };
  const safe = (fn, ...a) => { try { return fn?.(...a); } catch (e) { report(e); } };

  // ------------------------------------------------------------------ state
  // me {name, number, citizenid}, money {cash, bank}, job, world {hour, minute, weather}, has {resource: true}, kept {app: {key: value}},
  // off {app: true}, phone {item, label}, config. `skew`: the server's clock minus this one, in seconds.
  const state = { me: {}, money: {}, job: {}, world: {}, has: {}, kept: {}, phone: {}, config: {}, badges: {}, notices: [], open: false, inHand: false, locked: false, lang: 'en', dir: 'ltr', currency: '$', skew: 0, call: null, form: 'cover', account: null };
  const hears = new Map();
  const on = (name, fn) => { if (!hears.has(name)) hears.set(name, new Set()); hears.get(name).add(fn); return () => hears.get(name)?.delete(fn); };
  const fire = (name, ...a) => { for (const fn of [...(hears.get(name) ?? [])]) safe(fn, ...a); };
  const now = () => Math.floor(Date.now() / 1000 + state.skew);

  // ------------------------------------------------------------------ words
  const words = {};
  const addWords = (space, sets) => { for (const [lang, set] of Object.entries(sets ?? {})) for (const [k, v] of Object.entries(set)) (words[lang] ??= {})[`${space}.${k}`] = v; };
  const say = (space, key, fields) => {
    const at = (l, s) => words[l]?.[`${s}.${key}`];
    const t = at(state.lang, space) ?? at(state.lang, 'os') ?? at('en', space) ?? at('en', 'os') ?? key;
    return String(t).replace(/\{(\w+)\}/g, (all, f) => (fields && f in fields ? String(fields[f]) : all));
  };
  const has = (space, key) => !!(words.en?.[`${space}.${key}`] ?? words.en?.[`os.${key}`]);
  const why = (space, r) => r?.text || (r?.why && has(space, `why.${r.why}`) ? say(space, `why.${r.why}`) : say('os', 'why.other'));

  // ------------------------------------------------------------------ the server
  const pics = new Map(), parts = new Map();
  async function ask(app, op, data = {}) { const from = Date.now(); return (await post('ask', { app, op, data })) ?? { ok: false, why: Date.now() - from > 9000 ? 'timeout' : 'lost' }; }
  // Pictures come three at a time, and the sixty used last are kept.
  let busy = 0;
  const queue = [], turn = () => { if (busy < 3 && queue.length) { busy++; queue.shift()(); } };
  // A big thing in pieces: a photo by its id -> data: URL, or null. Kept while the phone lives.
  function picture(id, size = 'full') {
    const key = `${size}:${id}`;
    if (!pics.has(key)) {
      pics.set(key, new Promise((give) => {
        queue.push(() => {
          let over = false;
          const done = (v) => { if (over) return; over = true; clearTimeout(t); parts.delete(key); busy--; if (v === null) pics.delete(key); give(v); turn(); };
          const t = setTimeout(() => done(null), 20000);
          const get = (tries) => { parts.set(key, { got: 0, list: [], done }); ask('photos', 'get', { id, size }).then((r) => { if (r.ok) return; if (r.why === 'slow' && tries) setTimeout(() => get(tries - 1), 250); else done(null); }); };
          get(4);
        });
        turn();
      }));
      if (pics.size > 60) pics.delete(pics.keys().next().value);
    } else { const had = pics.get(key); pics.delete(key); pics.set(key, had); }
    return pics.get(key);
  }
  function part({ key, i, n, s }) {
    const p = parts.get(key);
    if (!p || p.list[i - 1] !== undefined) return;
    p.list[i - 1] = s;
    if (++p.got === n) { parts.delete(key); p.done(p.list.join('')); }
  }

  // ------------------------------------------------------------------ motion: transform and opacity only, stopped and taken over anywhere
  const reduced = () => html.dataset.motion === 'reduced' || matchMedia('(prefers-reduced-motion: reduce)').matches;
  // A damped spring as a CSS easing: `bounce` 0 to 0.3.
  const spring = (bounce = 0) => {
    const z = 1 - bounce, w = 9.2, out = [];
    for (let i = 0; i <= 40; i++) {
      const t = i / 40;
      const x = z >= 1 ? 1 - (1 + w * t) * Math.exp(-w * t) : 1 - Math.exp(-z * w * t) * (Math.cos(w * Math.sqrt(1 - z * z) * t) + (z / Math.sqrt(1 - z * z)) * Math.sin(w * Math.sqrt(1 - z * z) * t));
      out.push(i === 40 ? 1 : +x.toFixed(4));
    }
    return `linear(${out.join(',')})`;
  };
  const EASE = { glide: spring(0), pop: spring(0.22), out: 'cubic-bezier(.16,1,.3,1)', in: 'cubic-bezier(.4,0,1,1)' };
  // From where it is now (or `from`) to `to`; stays there. Resolves when done or taken over.
  function move(el, to, { from, ms = 420, ease = EASE.glide, delay = 0 } = {}) {
    if (!el) return Promise.resolve();
    const cs = getComputedStyle(el), start = {};
    for (const k of Object.keys(to)) start[k] = from?.[k] ?? cs[k === 'transform' ? 'transform' : k];
    if (start.transform === 'none') start.transform = 'translate(0,0)';
    el._move?.cancel();
    Object.assign(el.style, to);
    if (reduced()) { el._move = null; if (!('opacity' in to)) return Promise.resolve(); }
    const a = el.animate(reduced() ? [{ opacity: start.opacity }, { opacity: to.opacity }] : [start, to], { duration: reduced() ? 100 : ms, easing: reduced() ? 'linear' : ease, delay: reduced() ? 0 : delay, fill: 'backwards' });
    el._move = a;
    return a.finished.then(() => { if (el._move === a) el._move = null; return true; }, () => { if (el._move === a) el._move = null; return false; });
  }

  // ------------------------------------------------------------------ apps
  const apps = new Map(), running = new Map(); // id -> spec; id -> {ctx, el, stack, tabs}
  let front = null; // the app in front, or null: home
  function app(spec) {
    if (!spec?.id) return;
    addWords(spec.id, spec.words);
    apps.set(spec.id, spec);
    fire('apps');
  }
  const appName = (id) => { const s = apps.get(id); return s ? (s.label ?? say(id, 'app')) : id; };
  const shown = (s) => !s.hidden && (!s.when || !!safe(s.when, state)) && !state.kept.os?.off?.[s.id] && !arr(state.config.off).includes(s.id);
  const badge = (id) => (state.badges[id] || 0);
  function setBadge(id, n) { if (state.badges[id] !== n) { state.badges[id] = n; fire('badge', id, n); } }

  const el = (cls, tag = 'div') => { const e = document.createElement(tag); e.className = cls; return e; };
  function makeCtx(id, run) {
    const ends = [];
    const ctx = {
      id, root: run.el, lang: (key, fields) => say(id, key, fields), why: (r) => why(id, r),
      ask: (op, data) => ask(id, op, data),
      // The usual way: tells what went wrong by itself, gives the data or null.
      async get(op, data) { const r = await ask(id, op, data); if (!r.ok) { OS.toast(why(id, r), 'error'); return null; } return r.data ?? true; },
      push: (screen) => pushScreen(run, screen, true), pop: () => { if (!popScreen(run)) return home(); if (run.panes) { run.from = 0; setTimeout(() => { if (running.get(id) === run && front) fill(run); }, 210); } }, replace: (screen) => { dropTop(run); return pushScreen(run, screen, false); },
      tabs: (list, at) => setTabs(run, list, at),
      on: (event, fn) => { ends.push(on(`push:${id}:${event}`, fn)); }, watch: (event, fn) => { ends.push(on(event, fn)); },
      every: (ms, fn) => { const t = setInterval(() => { if (state.open && onScreen().includes(id)) safe(fn); }, ms); ends.push(() => clearInterval(t)); },
      keep: (key, value) => keep(id, key, value), kept: (key, other) => state.kept[id]?.[key] ?? other,
      _end() { for (const f of ends.splice(0)) safe(f); },
    };
    return ctx;
  }
  const saves = new Map();
  function keep(id, key, value) {
    (state.kept[id] ??= {})[key] = value;
    if (value === null || value === undefined) delete state.kept[id][key];
    clearTimeout(saves.get(id));
    saves.set(id, setTimeout(() => { const mine = saves.get(id); ask('os', 'keep', { app: id, data: JSON.stringify(state.kept[id] ?? {}) }).then((r) => { if (saves.get(id) === mine) saves.delete(id); if (!r.ok) OS.toast(why('os', r), 'error'); }); }, 500));
    fire('kept', id, key);
  }

  // ------------------------------------------------------------------ screens of an app
  // screen {title, large = true, right: [{icon, label, run}], body(el, api), foot(el, api), bare, onShow, onHide, search(text)}
  function build(run, screen) {
    const K = OS.kit, e = el('scr'), head = el('scr-head'), body = el('scr-body'), api = { el: e, body, screen };
    e.dataset.layer = '10';
    if (screen.bare) e.classList.add('bare');
    api.update = () => {
      const y = body.scrollTop, k = body.contains(document.activeElement) ? document.activeElement.dataset.k : null;
      api.stop?.(); body.replaceChildren();
      if (screen.large !== false && screen.title && !screen.bare) body.append(K.h('h1', { class: 'large', dir: 'auto' }, K.text(screen.title)));
      if (screen.search) body.append(api.searchBox ??= K.search((t) => safe(screen.search, t, api)));
      safe(screen.body, body, api);
      body.scrollTop = y;
      if (k) body.querySelector(`[data-k="${CSS.escape(k)}"]`)?.focus();
      if (run.stack[0] === api) here(run);
      OS.focus?.keep();
    };
    api.setTitle = (t) => { screen.title = t; e.querySelector('.scr-title').textContent = t; const l = body.querySelector('.large'); if (l) l.textContent = t; };
    api.setRight = (list) => { const r = e.querySelector('.scr-right'); r.replaceChildren(...arr(list).filter(Boolean).map((b) => K.iconButton(b.icon, b.label, b.run, b))); };
    if (!screen.bare) {
      const first = run.stack.length === 0;
      const prev = run.stack.at(-1)?.screen.title;
      head.append(first ? el('scr-left') : K.h('button', { class: 'scr-back', type: 'button', onclick: back, 'aria-label': say('os', 'back') }, K.icon('back'), K.h('span', { dir: 'auto' }, typeof prev === 'string' && prev.length < 13 ? prev : say('os', 'back'))),
        K.h('div', { class: 'scr-title', dir: 'auto' }, K.text(screen.title ?? '')), el('scr-right'));
      if (screen.large === false) e.classList.add('small');
      e.append(head);
      api.setRight(screen.right);
      body.addEventListener('scroll', () => e.classList.toggle('scrolled', body.scrollTop > (screen.large === false ? 4 : 46)), { passive: true });
    }
    e.append(body);
    if (screen.foot) { const f = el('scr-foot'); e.append(f); e.classList.add('footed'); safe(screen.foot, f, api); }
    api.update();
    return api;
  }
  // In two panes the row that was pressed at the left stays marked.
  const here = (run) => { for (const b of run.stack[0]?.el.querySelectorAll('.here') ?? []) b.classList.remove('here'); if (run.panes && run.mark && run.stack.length > 1) [...run.stack[0].el.querySelectorAll(`[data-k="${CSS.escape(run.mark)}"]`)].find((b) => !b.closest('.scr-head, .finder, .segment'))?.classList.add('here'); };
  function pushScreen(run, screen, animate) {
    // Pressed at the left: the right side begins anew.
    if (run.panes && run.from === 0) { while (run.stack.length > 1) dropTop(run); run.stack[0]?.el.classList.remove('under'); }
    const under = run.stack.at(-1), api = build(run, screen);
    api.el.dataset.at = run.stack.length;
    run.stack.push(api);
    run.host.append(api.el);
    run.el.classList.toggle('deep', run.stack.length > 1);
    if (run.panes && under) {
      // Two panes: the first screen stays, what follows comes in at its side.
      if (run.stack.length > 2) under.el.classList.add('under');
      if (animate && front === run.id) move(api.el, { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: `translateX(${state.dir === 'rtl' ? -28 : 28}px)`, opacity: '0' }, ms: 300, ease: EASE.out });
      here(run);
      safe(under.screen.onHide, under);
    } else if (animate && under && front === run.id) {
      move(api.el, { transform: 'translate(0,0)' }, { from: { transform: `translateX(${state.dir === 'rtl' ? '-100%' : '100%'})` }, ms: 460 }).then(() => { if (run.stack.at(-1) !== under) under.el.classList.add('under'); });
      move(under.el, { transform: `translateX(${state.dir === 'rtl' ? '26%' : '-26%'})` }, { ms: 460 });
      safe(under.screen.onHide, under);
    } else if (under) under.el.classList.add('under');
    under?.el.removeAttribute('data-layer');
    run.auto = false;
    safe(screen.onShow, api);
    OS.focus?.first();
    pageSays();
    return api;
  }
  function dropTop(run) { const t = run.stack.pop(); if (t) { safe(t.screen.onHide, t); safe(t.screen.onClose, t); t.el.remove(); } }
  function popScreen(run, fast) {
    if (run.stack.length < 2) return false;
    const t = run.stack.pop(), under = run.stack.at(-1);
    t.el.removeAttribute('data-layer'); t.el.style.pointerEvents = 'none';
    under.el.classList.remove('under'); under.el.dataset.layer = '10';
    run.el.classList.toggle('deep', run.stack.length > 1);
    if (run.panes) { move(t.el, { transform: `translateX(${state.dir === 'rtl' ? -28 : 28}px)`, opacity: '0' }, { ms: 200, ease: EASE.in }).then(() => t.el.remove()); under.el.style.transform = ''; here(run); }
    else {
      move(t.el, { transform: `translateX(${state.dir === 'rtl' ? '-100%' : '100%'})` }, { ms: fast ? 260 : 400 }).then(() => t.el.remove());
      move(under.el, { transform: 'translate(0,0)' }, { ms: fast ? 260 : 400 });
    }
    safe(t.screen.onHide, t); safe(t.screen.onClose, t); safe(under.screen.onShow, under);
    OS.focus?.last(); pageSays();
    return true;
  }
  // Tabs along the foot: [{id, icon, label, screen, badge}]. Each keeps its own place.
  function setTabs(run, list, at) {
    const K = OS.kit;
    run.bar?.remove();
    run.tabs = list; run.kept = {};
    run.bar = K.h('nav', { class: 'tabs', 'data-layer-too': '10' }, ...list.map((t) => K.h('button', { type: 'button', class: 'tab', 'data-tab': t.id, 'data-k': `tab-${t.id}`, onclick: () => showTab(run, t.id) }, K.icon(t.icon), K.h('span', {}, t.label))), el('tab-mark'));
    run.el.append(run.bar); run.el.classList.add('tabbed');
    run.bar.style.setProperty('--n', list.length);
    showTab(run, at ?? list[0].id);
    return { badge: (id, n) => { const b = run.bar.querySelector(`[data-tab="${id}"]`); if (b) { if (n) b.dataset.badge = n > 99 ? '99+' : n; else delete b.dataset.badge; } }, show: (id) => showTab(run, id) };
  }
  function showTab(run, id) {
    const i = run.tabs.findIndex((t) => t.id === id), was = run.tabs.findIndex((t) => t.id === run.tab);
    if (i < 0) return;
    if (run.tab === id) { if (run.panes) { while (run.stack.length > 2) popScreen(run, true); } else while (run.stack.length > 1) popScreen(run, true); run.stack[0]?.body.scrollTo({ top: 0, behavior: reduced() ? 'auto' : 'smooth' }); return; }
    for (const s of run.stack.splice(0)) { safe(s.screen.onHide, s); safe(s.screen.onClose, s); s.el.remove(); }
    run.tab = id;
    run.bar.style.setProperty('--at', i);
    for (const b of run.bar.querySelectorAll('.tab')) b.setAttribute('aria-selected', b.dataset.tab === id);
    const t = run.tabs[i], api = pushScreen(run, typeof t.screen === 'function' ? t.screen() : t.screen, false);
    if (wide(run)) fill(run);
    if (was >= 0) move(api.el, { opacity: '1', transform: 'translate(0,0)' }, { from: { opacity: '.55', transform: `translateX(${i > was ? 18 : -18}px)` }, ms: 220, ease: EASE.out });
  }

  // ------------------------------------------------------------------ opening, home, switching
  const rectOf = (tile) => { if (!tile?.isConnected) return null; const a = tile.getBoundingClientRect(), b = screenEl.getBoundingClientRect(); return a.width ? { x: a.left - b.left, y: a.top - b.top, w: a.width, h: a.height, W: b.width, H: b.height } : null; };
  const tileOf = (id) => [...document.querySelectorAll(`[data-app="${CSS.escape(id)}"] .tile`)].find((t) => t.closest('.on, #home') && t.getBoundingClientRect().width);
  // The app as small as its tile, wherever on the screen it will be.
  const small = (r, el_) => {
    if (!r) return 'scale(.88)';
    const k = scale(), a = screenEl.getBoundingClientRect(), W = el_.offsetWidth * k, H = el_.offsetHeight * k, x = el_.offsetLeft * k + W / 2, y = el_.offsetTop * k + H / 2;
    return a.width ? `translate(${((r.x + r.w / 2 - x) / W) * 100}%, ${((r.y + r.h / 2 - y) / H) * 100}%) scale(${r.w / W}, ${r.h / H})` : 'scale(.88)';
  };

  // ------------------------------------------------------------------ closed, open, two panes, two apps
  const SIZE = { cover: [512, 744], open: [1056, 744], tall: [512, 1024] };
  let pair = null; // [left, right] while two apps are side by side
  const wide = (run) => state.form === 'open' && !(pair?.includes(run.id)) && apps.get(run.id)?.split !== false;
  // The apps that are seen now. Whoever leaves the screen hears hide(), whoever comes back show(): however it happened.
  const onScreen = () => (pair && state.form === 'open' ? pair : front ? [front] : []);
  let vis = [];
  function settle(fresh) {
    const now_ = [...onScreen()], gone = vis.filter((x) => !now_.includes(x)), come = now_.filter((x) => !vis.includes(x) && x !== fresh);
    vis = now_;
    for (const x of gone) if (running.has(x)) safe(apps.get(x)?.hide, running.get(x).ctx);
    for (const x of come) if (running.has(x)) safe(apps.get(x)?.show, running.get(x).ctx);
  }
  // The right pane isn't left empty where the app can say what belongs there.
  function fill(run) {
    if (!run.panes || run.stack.length !== 1) return;
    const spec = apps.get(run.id);
    if (spec?.detail) { run.from = null; run.mark = null; safe(spec.detail, run.ctx); run.auto = run.stack.length > 1; }
  }
  // Puts one app where it belongs: after a fold, and when it gets or loses a neighbour.
  function arrange(run) {
    const side = pair && state.form === 'open' ? pair.indexOf(run.id) : -1, panes = wide(run);
    run.el.classList.toggle('half', side >= 0); run.el.classList.toggle('second', side === 1);
    if (run.panes && !panes && run.auto) { while (run.stack.length > 1) dropTop(run); run.auto = false; }
    if (run.panes !== panes) run.from = null;
    run.panes = panes;
    run.el.classList.toggle('panes', panes);
    run.stack.forEach((t, i) => {
      const last = i === run.stack.length - 1, seen = last || (panes && i === 0);
      t.el._move?.cancel(); t.el.style.opacity = ''; t.el.style.transform = seen ? '' : `translateX(${state.dir === 'rtl' ? '26%' : '-26%'})`;
      t.el.classList.toggle('under', !seen);
      if (last) t.el.dataset.layer = '10'; else t.el.removeAttribute('data-layer');
    });
    run.el.classList.toggle('deep', run.stack.length > 1);
    fill(run); here(run);
  }
  function sides() {
    const on = onScreen();
    for (const run of running.values()) { arrange(run); if (front) run.el.classList.toggle('gone', !on.includes(run.id)); if (on.includes(run.id)) { run.el._move?.cancel(); run.el.style.transform = ''; run.el.style.opacity = ''; run.el.style.zIndex = 5; } }
    screenEl.classList.toggle('two', on.length === 2);
    settle();
  }
  const size = (el_, form) => { el_.style.setProperty('--w', `${SIZE[form][0]}px`); el_.style.setProperty('--h', `${SIZE[form][1]}px`); };
  function setForm(form) {
    if (!SIZE[form]) return;
    const was = state.form;
    if (was !== form) for (const run of running.values()) for (const t of run.stack) if (t.el.isConnected) (t.spots ??= {})[was] = t.body.scrollTop;
    state.form = form; html.dataset.form = form; screenEl.dataset.f = form; // the picture on a turning leaf keeps its own
    if (!leafing) size(device, form); // while it turns there is room for both halves
    size(screenEl, form); fit();
    if (was !== form || !running.size) {
      sides();
      // Where a list was in this form before: open, it may have been too short to scroll.
      for (const run of running.values()) for (const t of run.stack) if (t.spots?.[form] && !t.body.scrollTop) t.body.scrollTop = t.spots[form];
      fire('form', form); fire('screen');
    }
  }
  // A picture of the screen as it is, to turn with the leaf: only what is seen, with scrolled places, typed text and drawings.
  const unseen = '.gone, .under, [hidden], #lock:not(.on), #keys:not(.on), #toast';
  function still() {
    const later = [], inApp = screenEl.classList.contains('in-app');
    const copy = (e) => {
      const t = e.cloneNode(false);
      if (e.nodeType === 1) {
        t.removeAttribute('data-layer');
        if (e.scrollTop || e.scrollLeft) later.push([t, e.scrollTop, e.scrollLeft]);
        if (e.tagName === 'INPUT' || e.tagName === 'TEXTAREA') t.value = e.value;
        if (e.tagName === 'CANVAS' && e.width) safe(() => t.getContext('2d').drawImage(e, 0, 0));
        if (e._move) { const cs = getComputedStyle(e); t.style.transform = cs.transform; t.style.opacity = cs.opacity; }
        for (const c of e.childNodes) if (c.nodeType !== 1 || !(c.matches(unseen) || (inApp && (c.id === 'home' || c.id === 'wall')))) t.append(copy(c));
      }
      return t;
    };
    const c = copy(screenEl);
    c.id = ''; c.classList.add('still'); c.inert = true; size(c, state.form);
    c.scrolls = () => { for (const [t, y, x] of later) { t.scrollTop = y; t.scrollLeft = x; } };
    return c;
  }
  let leafing = null; // the turn that is going on: {to, back(), end()}
  const TURN = 720;
  // Opens or shuts the phone like a book: the front goes over the hinge. It starts at once, with what is on the screen;
  // the new arrangement is worked out behind the leaf, before its other side is seen. Asked for the other way in the middle,
  // it turns back from where it is.
  function fold(open_, quiet) {
    const to = open_ ? 'open' : 'cover';
    if (state.inHand) return Promise.resolve();
    if (!quiet && pref('open') !== !!open_) keep('os', 'open', !!open_);
    if (leafing) { if (leafing.to !== to) leafing.back(); return leafing.done; }
    if (state.form === to) return Promise.resolve();
    OS.keyboard?.hide(); if (carry?.held) hand.end(); // what is in the hand is let go first
    if (reduced() || !state.open) { setForm(to); fire('folded', to); return Promise.resolve(); }
    cool(); const mark = document.activeElement, first = still();
    const leaf = el('leaf'), face = el('leaf-face'), rear = el('leaf-back'), base = el('leaf-base'), shade = el('leaf-shade');
    leaf.append(face, rear); (open_ ? face : rear).append(first);
    device.classList.add('turning', open_ ? 'opening' : 'closing');
    hop?.finish(); size(device, 'open'); place('open');
    device.append(base, leaf, shade); first.scrolls();
    const over = 'rotateY(-180deg)', time = { duration: TURN, easing: 'cubic-bezier(.5,.04,.16,1)', fill: 'both' };
    const moves = [leaf.animate(open_ ? [{ transform: 'rotateY(0deg)' }, { transform: over }] : [{ transform: over }, { transform: 'rotateY(0deg)' }], time), shade.animate(open_ ? [{ opacity: 1 }, { opacity: 0 }] : [{ opacity: 0 }, { opacity: 0.7 }], { ...time, easing: open_ ? 'cubic-bezier(.3,0,.4,1)' : 'ease-in' }), device.animate(way(open_), time)];
    OS.sound?.(open_ ? 'unlock' : 'lock');
    let worked = false, done;
    // Everything that costs time, once the leaf is on its way.
    const work = () => {
      if (worked) return;
      worked = true;
      if (!open_) { const right = still(); base.append(right); device.classList.add('based'); right.scrolls(); /* seen first: what isn't laid out can't scroll */ }
      setForm(to);
      if (open_) device.classList.add('based');
    };
    // The other side of the leaf, just before it is seen: what an app had to ask for has come by then.
    let sided = false;
    const side = () => { if (sided) return; sided = true; const next = still(); (open_ ? rear : face).replaceChildren(next); next.scrolls(); };
    // Another app came to the front in the middle of the turn (a call was answered): the leaf shows it too.
    const news = on('front', () => setTimeout(() => { if (leafing === mine && sided) { sided = false; side(); } }, 40));
    const end = () => {
      if (!leafing) return;
      work(); news();
      const form = leafing.to;
      leafing = null;
      for (const m of moves) { m.onfinish = null; }
      if (state.form !== form) setForm(form); else { size(device, form); fit(); }
      device.classList.remove('turning', 'opening', 'closing', 'based');
      for (const m of moves) m.cancel();
      leaf.remove(); base.remove(); shade.remove();
      if (mark?.isConnected && mark !== document.body && mark.tagName !== 'BUTTON') mark.focus({ preventScroll: true });
      fire('folded', form); OS.focus?.keep(); done();
    };
    leafing = { to, done: new Promise((f) => { done = f; }), end, back() { this.to = this.to === 'open' ? 'cover' : 'open'; for (const m of moves) m.reverse(); }, moved: () => moves[2].effect.setKeyframes(way(open_)) };
    const mine = leafing;
    moves[0].onfinish = end;
    requestAnimationFrame(() => setTimeout(() => { if (leafing === mine) work(); }, 0));
    setTimeout(() => { if (leafing === mine) { work(); side(); } }, TURN * 0.27);
    setTimeout(() => { if (leafing === mine && moves[0].playState !== 'running') end(); }, TURN * 3);
    return leafing.done;
  }
  // Beside the app in front: fifty-fifty. Closed, it simply opens.
  function beside(id, params) {
    if (state.form !== 'open' || !front || id === front) return open(id, params);
    const spec = apps.get(id);
    if (!spec || !shown(spec)) return null;
    const one = pair ? pair[0] : front;
    const fresh = !running.has(id), run = running.get(id) ?? start(id);
    pair = [one === id ? front : one, id]; if (pair[0] === pair[1]) pair = [front, id];
    front = id; run.at = Date.now();
    if (fresh || params) { run.from = 0; safe(spec.open, run.ctx, params ?? {}, fresh); vis.push(id); }
    sides(); trim();
    move(run.el, { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: `translateX(${state.dir === 'rtl' ? '-60%' : '60%'})`, opacity: '0' }, ms: 440 });
    fire('front', id); fire('pair', pair); OS.focus?.first(); pageSays();
    return run.ctx;
  }
  // One of the two goes, the other gets the room. No id: the one that isn't in front.
  function alone(id) {
    if (!pair) return;
    const stay = id ? pair.find((x) => x !== id) : front;
    const s1 = (pair[0] === stay) === (state.dir !== 'rtl') ? '-' : '';
    pair = null; front = stay; sides();
    move(running.get(stay)?.el, { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: `translateX(${s1}28px)`, opacity: '.4' }, ms: 320, ease: EASE.out });
    fire('front', front); fire('pair', null); OS.focus?.first(); pageSays();
  }
  const joined = () => { const p = state.kept.os?.pairs ?? {}; return !!pair && (p[pair[0]] === pair[1] || p[pair[1]] === pair[0]); };
  function join(on_) {
    if (!pair) return;
    const p = Object.fromEntries(Object.entries(state.kept.os?.pairs ?? {}).filter(([a, b]) => !pair.includes(a) && !pair.includes(b)));
    if (on_) p[pair[0]] = pair[1];
    keep('os', 'pairs', p); fire('pair', pair);
  }
  function start(id) {
    const spec = apps.get(id), e = el('app'), run = { id, el: e, host: el('app-host'), stack: [], at: Date.now() };
    e.dataset.id = id;
    e.append(run.host);
    $('apps').append(e);
    e.addEventListener('pointerdown', () => { if (pair && front !== id && pair.includes(id)) { front = id; fire('front', id); pageSays(); } }, true);
    e.addEventListener('click', (ev) => { const at = ev.target.closest?.('.scr')?.dataset.at; run.from = at === undefined ? run.from : Number(at); if (run.from === 0) { const k = ev.target.closest('[data-k]')?.dataset.k; if (k) run.mark = k; } }, true);
    e.append(el('no-detail'));
    run.ctx = makeCtx(id, run);
    running.set(id, run);
    return run;
  }
  function open(id, params, from) {
    const spec = apps.get(id);
    if (!spec || !shown(spec) && !params?.force) { OS.toast(say('os', 'why.missing'), 'error'); return null; }
    if (state.locked) { state.after = [id, params]; fire('unlock?'); return null; }
    OS.closeOver?.();
    // Two that belong together come together.
    const mate = state.form === 'open' && !front && !params ? (() => { const p = state.kept.os?.pairs ?? {}, b = p[id] ?? Object.keys(p).find((k) => p[k] === id); return b && apps.has(b) && shown(apps.get(b)) ? [p[id] ? id : b, p[id] ? b : id] : null; })() : null;
    if (mate) {
      const r = rectOf(from ?? tileOf(id));
      front = null; pair = null; open(mate[0], { together: true }, from); beside(mate[1]);
      const a = running.get(mate[0]);
      if (a) move(a.el, { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: small(r, a.el), opacity: '.35' }, ms: 480 });
      return running.get(id)?.ctx;
    }
    let run = running.get(id);
    const fresh = !run;
    if (front === id && !fresh) { if (params) { run.from = 0; safe(spec.open, run.ctx, params, false); } return run.ctx; }
    if (pair?.includes(id)) { front = id; if (params) { run.from = 0; safe(spec.open, run.ctx, params, false); } sides(); trim(); fire('front', id); OS.focus?.first(); pageSays(); return run.ctx; }
    if (pair && front) pair[pair.indexOf(front)] = id; else pair = null;
    const old = front && running.get(front);
    if (fresh) run = start(id);
    front = id; run.at = Date.now();
    run.el.classList.remove('gone'); arrange(run);
    const r = old ? null : rectOf(from ?? tileOf(id));
    run.el.classList.remove('gone'); run.el.style.zIndex = 5;
    screenEl.classList.add('in-app');
    if (fresh || params) { run.from = 0; safe(spec.open, run.ctx, params?.together ? {} : params ?? {}, fresh); if (!vis.includes(id)) vis.push(id); }
    settle(); fill(run);
    if (old && old !== run) { old.el.style.zIndex = 1; setTimeout(() => { if (front !== old.id && !pair?.includes(old.id)) old.el.classList.add('gone'); }, 420); }
    move(run.el, { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: small(r, run.el), opacity: r ? '.35' : '0' }, ms: 480, ease: EASE.glide });
    if (!old) move($('home'), { transform: 'scale(1.12)', opacity: '0' }, { ms: 420 });
    trim(); fire('front', id); fire('screen'); OS.focus?.first(); pageSays();
    return run.ctx;
  }
  function home(fast) {
    OS.closeOver?.(); OS.keyboard?.hide();
    if (!front) { fire('home'); return; }
    const run = running.get(front), r = rectOf(tileOf(front)), other = pair && running.get(pair.find((x) => x !== front));
    front = null; pair = null; screenEl.classList.remove('two'); settle();
    if (other) { move(other.el, { transform: 'scale(.88)', opacity: '0' }, { ms: 300 }).then(() => { if (front !== other.id) other.el.classList.add('gone'); }); }
    screenEl.classList.remove('in-app');
    move($('home'), { transform: 'scale(1)', opacity: '1' }, { from: fast ? undefined : { transform: 'scale(1.12)', opacity: getComputedStyle($('home')).opacity }, ms: 460 });
    move(run.el, { transform: small(r, run.el), opacity: '0' }, { ms: 400 }).then(() => { if (front !== run.id) { run.el.classList.add('gone'); } });
    fire('front', null); fire('screen'); fire('home'); OS.focus?.first(); pageSays();
  }
  function quit(id) {
    const run = running.get(id), was = front === id;
    if (!run) return;
    if (pair?.includes(id)) alone(id); else if (was) home(true);
    safe(apps.get(id)?.close, run.ctx); run.ctx._end();
    running.delete(id);
    setTimeout(() => run.el.remove(), was ? 420 : 0);
    fire('running');
  }
  // Six at most stay open: the oldest behind goes. One that works in the background says so (`background: true`).
  function trim() { const list = [...running.values()].filter((r) => r.id !== front && !pair?.includes(r.id) && !apps.get(r.id)?.background).sort((a, b) => a.at - b.at); while (list.length > 5) quit(list.shift().id); fire('running'); }
  function back() {
    if (OS.keyboard?.up()) return OS.keyboard.hide();
    if (OS.backOver?.()) return;
    const run = front && running.get(front);
    if (!run) { if (!state.inHand) shut(); return; }
    if (safe(run.stack.at(-1)?.screen.onBack, run.stack.at(-1)) === true) return;
    // In two panes the right side is where one is: its first screen has nothing under it.
    if (run.panes && run.stack.length === 2 && (run.auto || apps.get(run.id)?.detail)) return home();
    if (popScreen(run)) return;
    // Of two apps only the one in front goes: the other gets the room.
    if (pair && state.form === 'open') return alone(front);
    home();
  }
  function shut() { post('close'); }
  // What the game's side needs to know: at the first screen (B puts the phone away), whether something scrolls.
  let said = '';
  function pageSays() {
    const run = front && running.get(front), s = { root: !front && !OS.overOpen?.(), scroll: !!(run || OS.overOpen?.()), app: front };
    const t = JSON.stringify(s);
    if (t !== said && state.open) { said = t; post('page', s); }
  }

  // ------------------------------------------------------------------ gestures with the mouse
  const scale = () => screenEl.getBoundingClientRect().width / screenEl.offsetWidth || 1;
  // drag(el, {start(e, x, y), move(dx, dy, e), end(dx, dy, vx, vy)}): in the page's own pixels. start may answer false.
  function drag(target, { start, move: mv, end }) {
    target.addEventListener('pointerdown', (e) => {
      if (e.button) return;
      const k = scale(), r = screenEl.getBoundingClientRect(), x0 = e.clientX, y0 = e.clientY;
      if (start && start(e, (x0 - r.left) / k, (y0 - r.top) / k) === false) return;
      let px = x0, py = y0, t = e.timeStamp, vx = 0, vy = 0, frame = 0, last = e, went = false;
      const go = (ev) => {
        const dt = Math.max(1, ev.timeStamp - t);
        vx = vx * 0.6 + ((ev.clientX - px) / dt / k) * 0.4; vy = vy * 0.6 + ((ev.clientY - py) / dt / k) * 0.4;
        px = ev.clientX; py = ev.clientY; t = ev.timeStamp; last = ev;
        if (!went && Math.hypot(px - x0, py - y0) < 5 * k) return;
        if (!went) { went = true; try { target.setPointerCapture(e.pointerId); } catch { /* gone */ } }
        frame ||= requestAnimationFrame(() => { frame = 0; mv?.((px - x0) / k, (py - y0) / k, last); });
      };
      const stop = (ev) => {
        removeEventListener('pointermove', go); removeEventListener('pointerup', stop); removeEventListener('pointercancel', stop);
        cancelAnimationFrame(frame);
        if (ev.timeStamp - t > 90) vx = vy = 0;
        if (went) { const no = (c) => { c.stopPropagation(); c.preventDefault(); }; addEventListener('click', no, { capture: true, once: true }); setTimeout(() => removeEventListener('click', no, true), 30); }
        end?.((px - x0) / k, (py - y0) / k, vx, vy, went);
      };
      addEventListener('pointermove', go); addEventListener('pointerup', stop); addEventListener('pointercancel', stop);
    });
  }
  // The bar at the foot: pressed or pulled up = home; pulled up and held = the open apps.
  function gestures() {
    const bar = $('bar');
    let run = null, held = 0;
    drag(bar, {
      start: () => { run = front && running.get(front); },
      move: (dx, dy) => { const up = Math.max(0, -dy); if (run) { run.el._move?.cancel(); const s = Math.max(0.45, 1 - up / 900); run.el.style.transform = `translate(${dx * 0.6}px, ${-up * 0.55}px) scale(${s})`; run.el.classList.add('held'); } held = up; },
      end: (dx, dy, vx, vy, went) => {
        run?.el.classList.remove('held');
        if (state.locked) return fire('unlock?');
        if (!went) return OS.overOpen?.() ? OS.closeOver() : front ? home() : (state.inHand || shut());
        if (held > 170 && Math.abs(vy) < 0.25 && OS.switcher) { run && move(run.el, { transform: 'translate(0,0)' }, { ms: 300 }); return OS.switcher(true); }
        if (vy < -0.25 || held > 120) return home();
        if (run) move(run.el, { transform: 'translate(0,0)' }, { ms: 360, ease: EASE.pop });
      },
    });
    // From the side: back, following the hand.
    let r2 = null, top = null, under = null;
    drag($('apps'), {
      start: (e, x) => { const w = screenEl.offsetWidth, at = state.dir === 'rtl' ? w - x : x; r2 = front && running.get(front); if (at > 22 || !r2 || r2.panes || pair || r2.stack.length < 2) return false; top = r2.stack.at(-1).el; under = r2.stack.at(-2).el; under.classList.remove('under'); return true; },
      move: (dx) => { const s = state.dir === 'rtl' ? -1 : 1, d = Math.max(0, dx * s), w = screenEl.offsetWidth; top._move?.cancel(); under._move?.cancel(); top.style.transform = `translateX(${d * s}px)`; under.style.transform = `translateX(${(-0.26 * w + d * 0.26) * s}px)`; },
      end: (dx, dy, vx) => { const s = state.dir === 'rtl' ? -1 : 1; if (dx * s > 150 || vx * s > 0.4) back(); else { move(top, { transform: 'translate(0,0)' }, { ms: 260 }); move(under, { transform: `translateX(${-26 * s}%)` }, { ms: 260 }); } },
    });
  }

  // ------------------------------------------------------------------ the phone comes out and goes away
  function merge(s) {
    if (!s) return;
    if (s.now) state.skew = s.now - Date.now() / 1000;
    for (const [k, v] of Object.entries(s)) if (k === 'world') { state.world = { ...state.world, ...v }; setClock(state.world); } else if (k !== 'now' && k !== 'notices') state[k] = v;
    if (Array.isArray(state.kept)) state.kept = {};
    for (const k of Object.keys(state.kept)) if (Array.isArray(state.kept[k])) state.kept[k] = {};
    if (s.notices) state.notices = arr(s.notices);
    html.lang = state.lang; html.dir = state.dir;
    look(true); fire('state');
  }
  const LOOK = { theme: 'dark', wall: 'leonida', accent: null, clock: 'bold', lock: true, dnd: false, sounds: true, open: false, icons: 'theme', motion: null, size: 1, tile: 1, side: 'right', x: null, y: null, bright: 1, text: 1, off: {} };
  const pref = (k) => state.kept.os?.[k] ?? state.config[k] ?? LOOK[k];
  function look(glide) {
    html.dataset.theme = pref('theme') === 'auto' ? (state.world.hour >= 7 && state.world.hour < 19 ? 'light' : 'dark') : pref('theme');
    html.dataset.motion = pref('motion') ?? state.motion ?? 'full';
    html.dataset.side = pref('side');
    const a = pref('accent');
    if (a) html.style.setProperty('--accent', a); else html.style.removeProperty('--accent');
    html.style.setProperty('--bright', pref('bright'));
    html.style.setProperty('--type', pref('text'));
    tiles();
    fit(glide); fire('look');
  }
  // ---- size and place. One scale for closed and open, so that nothing jumps when it folds. x and y are parts of the free room,
  // 0 at the left and the top: so the place holds in every window, and the open phone lies as far to a side as the closed one.
  const RIM = 24, MX = 34, MY = 26, NEAR = 16; // the frame, the margins at the sides and above, and how near an edge draws (in the window's pixels)
  let trying = null, at = { z: 1, left: 0, top: 0, w: 0, h: 0 }, hop = null;
  const wish = (k, lo, hi) => { const v = trying && k in trying ? trying[k] ?? state.config[k] ?? LOOK[k] : pref(k), n = v === null || v === '' ? NaN : Number(v); return Number.isFinite(n) ? Math.min(hi, Math.max(lo, n)) : null; };
  const spot = () => ({ x: wish('x', 0, 1) ?? { left: 0, middle: 0.5 }[pref('side')] ?? 1, y: wish('y', 0, 1) ?? 1 });
  // 56 % of the window's height closed; in a small window as much as reading needs (at 720 it just clears the ID line of the HUD); and always whole, open too, with the fold key beside it.
  const zoom = () => Math.min(Math.max(0.65, Math.min((innerHeight * 0.56) / 768, (innerWidth * 0.62) / 1080)) * (wish('size', 0.75, 1.35) ?? 1), innerHeight / (768 + 2 * MY), innerWidth / (1080 + 2 * MX + 32));
  function box(form, z) { const { x, y } = spot(), w = (SIZE[form][0] + RIM) * z, h = (SIZE[form][1] + RIM) * z, rx = innerWidth - w - 2 * MX * z, ry = innerHeight - h - 2 * MY * z; return { z, w, h, rx, ry, left: Math.round(MX * z + x * rx), top: Math.round(MY * z + y * ry) }; }
  function place(form) {
    const z = +zoom().toFixed(4), s = device.style;
    s.zoom = z;
    if (form === 'tall') { s.left = s.top = ''; return; }
    at = box(form, z);
    s.left = `${at.left / z}px`; s.top = `${at.top / z}px`;
    s.perspectiveOrigin = `50% ${(10 + spot().y * 80).toFixed(1)}%`; // seen from the side of the near edge: there the turning leaf doesn't grow out of the window
    device.dataset.key = spot().x < 0.5 ? 'right' : 'left'; // the fold key lies where there is more room
  }
  // While it turns the device has the size and the place of the open phone; from where the closed one lies it slides there and back,
  // a little ahead of the leaf (sin), so that at the edge of the window the leaf has its room when it comes over.
  const way = (open_) => { const from = (box('cover', at.z).left - at.left) / at.z - 544, list = Array.from({ length: 13 }, (_, i) => ({ translate: `${(from * (1 - Math.sin((i / 12) * Math.PI / 2))).toFixed(2)}px` })); return open_ ? list : list.reverse(); };
  function fit(glide) {
    if (state.inHand) { hop?.cancel(); for (const k of ['zoom', 'left', 'top', 'translate']) device.style[k] = ''; return; }
    const was = at, cs = glide === true && !carry?.held ? getComputedStyle(device) : null, [tx, ty] = cs ? cs.translate.split(' ').map((v) => parseFloat(v) || 0) : [], big = (parseFloat(cs?.scale) || 1) * (was.z / zoom()); // translate: none, "x" or "x y"
    place(leafing ? 'open' : state.form);
    if (leafing) { if (at.z !== was.z || at.left !== was.left) leafing.moved(); return; }
    if (!cs || !state.open || state.form === 'tall' || reduced() || (at.left === was.left && at.top === was.top && Math.abs(big - 1) < 0.001 && !tx && !ty)) return;
    const from = (side, room, d = 0) => `${d * (was.z / at.z) + (was[side] + was[room] / 2 - at[side] - at[room] / 2) / at.z}px`; // from middle to middle
    hop?.cancel();
    hop = device.animate([{ translate: `${from('left', 'w', tx)} ${from('top', 'h', ty)}`, scale: big }, { translate: '0px 0px', scale: 1 }], { duration: 260, easing: EASE.out });
  }
  addEventListener('resize', () => fit());
  const tiles = () => html.style.setProperty('--tile', wish('tile', 0.8, 1.25) ?? 1);
  // Shows {size, tile, x, y} at once and keeps nothing; without anything, what is kept is shown again.
  function tryLook(v) { trying = v ? { ...trying, ...v } : null; tiles(); if (!v || 'size' in v || 'x' in v || 'y' in v) fit(); }
  const drop = (...keys) => { if (!trying) return; for (const k of keys) delete trying[k]; if (!Object.keys(trying).length) trying = null; };

  // Moving the phone by hand: a dark layer over the screen, and the phone follows the pointer or the arrow keys.
  let carry = null;
  function carrying() {
    if (carry) return carry.done;
    if (state.inHand || !state.open || state.locked) return Promise.resolve(false);
    leafing?.end(); OS.keyboard?.hide(); document.activeElement?.blur(); OS.closeOver?.();
    const { h, icon } = OS.kit, button = (k, cls, run) => h('button', { class: `btn ${cls}`, type: 'button', 'data-k': k, onclick: run }, say('os', k));
    const veil = h('section', { id: 'carry', 'data-layer': '65', 'aria-label': say('os', 'arrange') }, h('div', { class: 'carry-box' }, icon('place'), h('b', {}, say('os', 'arrange')), h('p', {}, say('os', 'arrange.hint')), h('div', { class: 'carry-bs' }, button('arrange.reset', '', () => { trying = { ...trying, x: null, y: null }; fit(true); }), button('done', 'main', () => end(true)))));
    let give;
    const end = (kept_) => {
      if (!carry) return;
      const { x = null, y = null } = trying ?? {}, moved = !!trying && ('x' in trying || 'y' in trying);
      carry = null; drop('x', 'y'); device.style.translate = '';
      if (kept_ && moved) { keep('os', 'x', x); keep('os', 'y', y); }
      look(true);
      screenEl.classList.remove('arranging'); veil.removeAttribute('data-layer'); veil.classList.add('leaving');
      move(veil, { opacity: '0' }, { ms: 180 }).then(() => veil.remove());
      OS.focus?.last(); pageSays(); give(!!kept_);
    };
    // By keys: a step at a time, and the middle isn't stepped over.
    const step = (dx, dy) => {
      const now_ = spot(), next = (v, d, room) => { if (!d || room <= 0) return v; const n = Math.min(1, Math.max(0, v + d / room)); return +((v - 0.5) * (n - 0.5) < 0 ? 0.5 : n).toFixed(4); };
      trying = { ...trying, x: next(now_.x, dx, at.rx), y: next(now_.y, dy, at.ry) }; fit(true);
    };
    carry = { done: new Promise((f) => { give = f; }), end, key(d, fine) {
      const n = fine ? 4 : 28, to = { left: [-n, 0], right: [n, 0], up: [0, -n], down: [0, n] }[d];
      if (to) { if (!leafing && !carry.held) step(...to); } else if (d === 'enter') end(true); else end(false);
    } };
    drag(veil, hand); screenEl.append(veil); screenEl.classList.add('arranging');
    move(veil, { opacity: '1' }, { from: { opacity: '0' }, ms: 200 });
    OS.focus?.first(); pageSays();
    return carry.done;
  }
  // Under the hand it moves by transform alone; let go, it lies there.
  const hand = {
    start: (e) => { if (!carry || leafing || e.target.closest('button')) return false; carry.held = { k: scale(), ...spot() }; hop?.finish(); },
    move: (dx, dy) => {
      const g = carry?.held; if (!g || leafing) return;
      // Near an edge or the middle it goes there by itself.
      const go = (from, d, room) => { if (room <= 0) return from; const v = Math.min(1, Math.max(0, from + (d * g.k) / room)), near = [0, 0.5, 1].find((s) => Math.abs(v - s) * room < NEAR); return +(near ?? v).toFixed(4); };
      if (!g.to) trying = { ...trying, x: g.x, y: g.y }; // news from the server doesn't pull it out of the hand
      g.to = { x: go(g.x, dx, at.rx), y: go(g.y, dy, at.ry) };
      device.style.translate = `${((g.to.x - g.x) * at.rx) / at.z}px ${((g.to.y - g.y) * at.ry) / at.z}px`;
    },
    end: (dx, dy, vx, vy, went) => { if (went) hand.move(dx, dy); const g = carry?.held; device.style.translate = ''; if (!g) return; carry.held = null; if (g.to) { trying = { ...trying, ...g.to }; fit(); } },
  };
  drag($('frame'), hand);
  addEventListener('keydown', (e) => {
    if (!carry || OS.focus?.mine?.() === false) return; // in a call the game's side reads the keys and sends them as nav
    const d = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Enter: 'enter', ' ': 'enter', Escape: 'back', Backspace: 'back' }[e.key];
    if (!d) return;
    e.preventDefault(); e.stopImmediatePropagation();
    if (e.repeat && (d === 'enter' || d === 'back')) return; // the key that began this may still be down
    carry.key(d, e.shiftKey);
  }, true);

  // The first fold after loading would pay for compiling: once, while the phone lies still, a picture is taken, and the frame is painted
  // clipped as it is in the turn, closed and open, too faint to be seen: what draws its shadow and its metal is ready then.
  let warmed = false, soon = 0, faint = [];
  const cool = () => { clearTimeout(soon); for (const f of faint.splice(0)) f.remove(); };
  const warm = () => {
    if (warmed) return;
    cool();
    soon = setTimeout(() => (window.requestIdleCallback ?? ((f) => setTimeout(f, 100)))(() => {
      if (warmed || !state.open || state.inHand || reduced()) return;
      if (leafing || device._move || hop?.playState === 'running') return warm();
      warmed = true; safe(still);
      faint = ['frame', 'frame open'].map((c) => { const f = el('warm'); f.append(el(c)); return f; });
      const other = state.form === 'open' ? 'cover' : 'open', wall = el('warm-wall'); // the other form's wallpaper is read from its file then too
      size(wall, other); safe(OS.shell?.paint, wall, pref('wall'), other); faint[0].append(wall); device.append(...faint); soon = setTimeout(cool, 400);
    }, { timeout: 3000 }), 700);
  };
  let leaving = 0;
  const edge = (n) => `${spot().y < 0.4 ? -n : n}%`; // it comes and goes over the edge that is near
  function show(d) {
    leafing?.end(); carry?.end(false); cool();
    clearTimeout(leaving);
    state.inHand = d.inhand === true;
    html.toggleAttribute('data-hand', state.inHand);
    merge(d.state);
    setForm(state.inHand ? 'tall' : d.form ?? (state.open ? state.form : pref('open') ? 'open' : 'cover'));
    const was = state.open;
    state.open = true; device.hidden = false;
    said = '';
    if (!was) {
      if (!state.inHand) move(device, { transform: 'translate(0,0)', opacity: '1' }, { from: { transform: `translateY(${edge(60)}) scale(.96)`, opacity: '0' }, ms: 520 });
      else { device.style.transform = ''; device.style.opacity = ''; }
      // With a passcode it is asked for each time, whatever brings the phone out; a call is answered from the island all the same.
      state.locked = !!Number(state.account?.locked) || (pref('lock') !== false && !d.app && !state.call);
      fire('open', d); warm();
    }
    if (d.app) { if (state.locked && !Number(state.account?.locked)) { state.locked = false; fire('unlocked'); } open(d.app, d.params); }
    OS.focus?.first(); pageSays();
  }
  function away() {
    if (!state.open) return;
    leafing?.end(); cool();
    state.open = false;
    OS.keyboard?.hide(); document.activeElement?.blur(); OS.closeOver?.();
    fire('shut');
    if (state.inHand || reduced()) { device.hidden = true; return; }
    move(device, { transform: `translateY(${edge(50)}) scale(.97)`, opacity: '0' }, { ms: 240, ease: EASE.in });
    leaving = setTimeout(() => { if (!state.open) device.hidden = true; }, 240);
  }
  function reset() { leafing?.end(); carry?.end(false); tryLook(); for (const t of saves.values()) clearTimeout(t); saves.clear(); for (const id of [...running.keys()]) quit(id); front = null; pair = null; vis = []; state.after = null; Object.assign(state, { account: null, locked: false, me: {}, kept: {}, badges: {}, notices: [], call: null }); pics.clear(); fire('reset'); }

  const actions = {
    open: show, close: away, reset, state: merge, part, extra: (d) => fire('extra', d),
    kept: (d) => { if (saves.has(d.app)) return; state.kept[d.app] = Array.isArray(d.data) ? {} : d.data; if (d.app === 'os') look(true); fire('kept', d.app); },
    push: (d) => { if (d.app === 'os' && d.event === 'badge') setBadge(d.data.app, d.data.n); if (d.app === 'os' && d.event === 'patch') merge(d.data); fire(`push:${d.app}:${d.event}`, d.data); fire('push', d); },
    notice: (d) => OS.notify?.(d), island: (d) => (d.spec ? OS.island?.show({ ...d.spec, id: d.id }) : OS.island?.hide(d.id)),
    app: (d) => open(d.app, d.params), ext: (d) => fire('ext', d),
    nav: (d) => (carry ? carry.key(d) : OS.focus?.nav(d)), pad: (d) => OS.focus?.pad(d), scroll: (d) => OS.focus?.scroll(d), typed: (d) => OS.focus?.typed(d.text), device: (d) => { html.dataset.device = d; },
  };
  addEventListener('message', ({ data }) => { if (data && typeof data === 'object' && Object.hasOwn(actions, data.action)) safe(actions[data.action], data.data ?? {}); });

  const money = (n) => (n < 0 ? '-' : '') + state.currency + Math.abs(Math.round(Number(n) || 0)).toLocaleString('en-US');
// The clock of the phone is the clock of the game, everywhere: what happened is told in the time the city had then. The day
  // stays the real one. `real: true` is for what people agree on outside the game (Calendar), and says so on the screen.
  const mark = { at: 0, min: 0, ms: 2000, on: false }; // at the real time `at` (ms) the city's clock said `min` minutes
  function setClock(w) {
    if (!Number.isFinite(w?.hour)) return;
    const min = w.hour * 60 + (w.minute ?? 0), t = Date.now(), ms = Number.isFinite(w.minute_ms) ? w.minute_ms : mark.ms;
    // Kept as it is while it is right: else the times of old messages would walk up and down by a minute.
    const off = mark.on && ms === mark.ms ? Math.abs((((minuteAt(t) - min) % 1440) + 2160) % 1440 - 720) : 9999;
    if (off > 1.6) Object.assign(mark, { at: t, min: min + 0.5, ms, on: true });
  }
  const minuteAt = (ms) => mark.min + (mark.ms > 0 ? (ms - mark.at) / mark.ms : 0);
  const two = (n) => String(n).padStart(2, '0');
  const cityTime = (t) => { const m = ((Math.floor(minuteAt((t - state.skew) * 1000)) % 1440) + 1440) % 1440; return `${two(Math.floor(m / 60))}:${two(m % 60)}`; };
  function time(t, opts = { hour: '2-digit', minute: '2-digit' }) {
    const { real, hour, minute, ...day } = opts, say_ = (o) => new Intl.DateTimeFormat(state.lang, { hourCycle: 'h23', ...o }).format(new Date(t * 1000));
    if (hour === undefined && minute === undefined) return say_(day);
    if (real || !mark.on) return say_({ ...day, hour, minute });
    return Object.values(day).some((v) => v !== undefined) ? `${say_(day)}, ${cityTime(t)}` : cityTime(t);
  }
  // How long until then: "in 5 min", "in 3 h", "in 2 days". The city's clock goes round too often to name an hour of it far ahead.
  const until = (t) => { const d = Math.max(0, t - now()); return d < 90 ? say('os', 'inSoon') : d < 5400 ? say('os', 'inMin', { n: Math.round(d / 60) }) : d < 129600 ? say('os', 'inHours', { n: Math.round(d / 3600) }) : say('os', 'inDays', { n: Math.round(d / 86400) }); };
  // "now", "5 min", "3 h", "Mon", "3 Dec"
  const ago = (t) => { const d = now() - t; if (d < 60) return say('os', 'now'); if (d < 3600) return say('os', 'minutes', { n: Math.floor(d / 60) }); if (d < 43200) return say('os', 'hours', { n: Math.floor(d / 3600) }); return d < 6 * 86400 ? time(t, { weekday: 'short' }) : time(t, { day: 'numeric', month: 'short' }); };

  return { state, on, fire, now, app, apps, running, shown, appName, badge, setBadge, open: (id, params, from) => open(id, params, from), go: (id, params) => open(id, params), home, back, quit, shut,
    ask, post, game: (what, data = {}) => post('game', { what, ...data }), picture, forgetPicture: (id) => { for (const k of [...pics.keys()]) if (k.endsWith(`:${id}`)) pics.delete(k); }, keep, pref, setPref: (k, v) => { drop(k); keep('os', k, v); look(true); }, tryLook, arrange: carrying, arranging: (go) => { if (go === false) carry?.end(false); return !!carry; },
    say: (k, f) => say('os', k, f), sayIn: say, addWords, why, move, EASE, spring, reduced, drag, scale, gestures, money, time, ago, until, cityTime, arr, safe, front: () => front, pair: () => pair, fold, setForm, beside, alone, join, joined, wide: () => state.form === 'open', pageSays, look, screen: screenEl, device,
    sound: (name) => { if (pref('sounds') && !pref('dnd')) post('game', { what: 'sound', name }); } };
})();
