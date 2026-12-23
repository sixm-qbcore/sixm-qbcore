// What the pages of the homes share: elements, words, asking the game, the plan of a home, dialogs. Nothing of a home here.
// interior.js, with a root of its own, takes h, icon, fill, latin, name, plate, put, mark, PAD and toward from here.
//
// To the page:    {action, ...}: "open" {mode: "home" | "staff", words, lang, dir, currency, theme, motion, ...}, "close",
//                 and what homes.js and staff.js say at their beginning.
// From the page:  do {what, ...}, answered {ok, value} or {ok: false, text}, the words for why not. ready {} when it is loaded.
'use strict';
const Kit = (() => {
  const html = document.documentElement, root = document.getElementById('homes');
  const str = (v) => (typeof v === 'string' || typeof v === 'number' ? String(v) : '');
  const list = (v) => (Array.isArray(v) ? v : []); // Luau's empty table is {}
  let words = {}, sign = '$', lang = 'en', page = null, shown = false;

  function h(tag, props = {}, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(props)) {
      if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (v === true) el.setAttribute(k, '');
      else if (v !== false && v !== null && v !== undefined) el.setAttribute(k, v);
    }
    el.append(...kids.flat(2).filter((k) => k !== null && k !== undefined && k !== false && k !== ''));
    return el;
  }
  const NS = 'http://www.w3.org/2000/svg';
  function s(tag, props = {}, ...kids) {
    const el = document.createElementNS(NS, tag);
    for (const [k, v] of Object.entries(props)) if (v !== undefined && v !== false) el.setAttribute(k, v);
    el.append(...kids.flat().filter(Boolean));
    return el;
  }
  const icon = (name) => s('svg', { viewBox: '0 0 24 24', class: 'icon', 'aria-hidden': 'true' }, s('path', { d: ICONS[name] ?? ICONS.home, 'fill-rule': 'evenodd' }));

  // A word of the server's language, {name} filled in.
  const fill = (text, fields) => str(text).replace(/\{(\w+)\}/g, (all, name) => (fields && name in fields ? str(fields[name]) : all));
  const w = (key, fields) => fill(words[key] ?? key, fields);
  const money = (n) => sign + Math.round(Number(n) || 0).toLocaleString('en-US');
  const date = (t) => new Intl.DateTimeFormat(lang, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }).format(new Date(Number(t) * 1000));
  // Ours has Latin letters only: other scripts are written upright in the system's type, in their own direction.
  const latin = (text) => !/[^\u0000-ɏḀ-ỿ -₿]/.test(text);
  const name = (text, tag = 'span', props = {}) => h(tag, { ...props, dir: 'auto', class: `${props.class ?? ''} name${latin(str(text)) ? '' : ' script'}`.trim() }, str(text));
  const plate = (text, tag = 'h1') => h(tag, { class: `plate display${latin(str(text)) ? '' : ' script'}${str(text).length > 22 ? ' long' : ''}` }, h('span', { dir: 'auto' }, str(text)));

  const ask = (what, data = {}) => fetch('/do', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ what, ...data }) })
    .then((r) => r.json()).catch(() => null).then((r) => r ?? { ok: false, text: w('lost') });

  // How often a rent is paid, as the server has it: 7 days unless its owner says otherwise.
  const span = (days) => (!days || days === 7 ? w('aWeek') : w('everyDays', { n: days }));
  const often = (days) => (!days || days === 7 ? w('everyWeek') : w('everyDays', { n: days })); // the same within a sentence

  const button = (kind, text, onclick, more = {}) => h('button', { type: 'button', class: `btn btn-${kind}`, onclick, 'data-k': text, ...without(more, 'icon') }, more.icon && icon(more.icon), h('span', {}, text));
  const without = (o, key) => { const { [key]: _, ...rest } = o; return rest; };

  // ---------------------------------------------------------------- the plan of a home, seen from above, north up
  // inside {corners, bottom, top}, doors [{x, y, locked}], places {storage: {x, y}}, me {x, y}, on: the door or corner that is meant

  const PLACE_ICONS = { storage: 'box', wardrobe: 'hanger', garage: 'car', wake: 'bed' };
  const corners = (inside) => (inside ? list(inside.corners) : []);
  function floor(inside) {
    const c = corners(inside);
    let sum = 0;
    c.forEach((a, i) => { const b = c[(i + 1) % c.length]; sum += a.x * b.y - b.x * a.y; });
    return Math.abs(sum) / 2;
  }
  function plan({ inside, doors, places, me, on, numbers, wide: withMe, tall }) {
    const W = 400, H = tall ? 480 : 220, PAD = 34, c = corners(inside), ds = list(doors), ps = Object.entries(places ?? {}).filter(([, at]) => at && Number.isFinite(at.x));
    const all = [...c, ...ds, ...ps.map(([, at]) => at), ...(withMe && me ? [me] : [])];
    if (!all.length) return h('div', { class: 'plan none' }, icon('area'), h('span', {}, w('noPlan')));
    const xs = all.map((p) => p.x), ys = all.map((p) => p.y), x0 = Math.min(...xs), y1 = Math.max(...ys), wide = Math.max(...xs) - x0, high = y1 - Math.min(...ys);
    const k = Math.min((W - 2 * PAD) / Math.max(wide, 4), (H - 2 * PAD) / Math.max(high, 4));
    const X = (p) => +((W - wide * k) / 2 + (p.x - x0) * k).toFixed(1), Y = (p) => +((H - high * k) / 2 + (y1 - p.y) * k).toFixed(1);
    const step = [1, 2, 5, 10, 20, 50, 100].find((m) => m * k >= 28) ?? 200;
    const el = s('svg', { viewBox: `0 0 ${W} ${H}`, class: 'plan', role: 'img', 'aria-label': w('plan') });
    if (c.length > 1) el.append(s(c.length > 2 ? 'polygon' : 'polyline', { class: 'walls', points: c.map((p) => `${X(p)},${Y(p)}`).join(' ') }));
    if (numbers) c.forEach((p, i) => el.append(s('rect', { class: on === i + 1 ? 'corner on' : 'corner', x: X(p) - 4, y: Y(p) - 4, width: 8, height: 8 })));
    ps.forEach(([key, at]) => { const g = s('svg', { x: X(at) - 10, y: Y(at) - 10, width: 20, height: 20, viewBox: '0 0 24 24', class: 'place' }, s('rect', { x: -3, y: -3, width: 30, height: 30 }), s('path', { d: ICONS[PLACE_ICONS[key]] ?? ICONS.pin, 'fill-rule': 'evenodd' })); el.append(g); });
    ds.forEach((d, i) => el.append(s('rect', { class: i ? 'door' : 'door main', x: X(d) - 6, y: Y(d) - 6, width: 12, height: 12 })));
    if (me && Number.isFinite(me.x) && X(me) > 0 && X(me) < W && Y(me) > 0 && Y(me) < H) el.append(s('circle', { class: 'me', cx: X(me), cy: Y(me), r: 5 }));
    el.append(s('path', { class: 'scale', d: `M14 ${H - 16}v5h${(step * k).toFixed(1)}v-5` }));
    const t = s('text', { class: 'metres', x: 20 + step * k, y: H - 10 }); t.textContent = `${step} m`; el.append(t);
    return el;
  }

  // ---------------------------------------------------------------- drawing again without losing the place

  // A function among `kids` is asked once the place is known: for what takes elements of the old drawing into the new one.
  function put(box, ...kids) {
    const on = document.activeElement, key = box.contains(on) ? on.dataset.k : null;
    const scrolls = [...box.querySelectorAll('[data-scroll]')].map((e) => [e.dataset.scroll, e.scrollTop]);
    const range = key && on.matches('input[type="text"], textarea') ? [on.selectionStart, on.selectionEnd] : null;
    box.replaceChildren(...kids.map((k) => (typeof k === 'function' ? k() : k)).flat(3).filter(Boolean));
    for (const [k, top] of scrolls) { const e = box.querySelector(`[data-scroll="${k}"]`); if (e) e.scrollTop = top; }
    if (key) { const e = [...box.querySelectorAll('[data-k]')].find((b) => b.dataset.k === key); e?.focus({ preventScroll: true }); if (e && range) e.setSelectionRange(...range); }
    requestAnimationFrame(edges);
  }
  // Where a list goes on below, its foot fades.
  function edges() { for (const e of root.querySelectorAll('[data-scroll]')) e.toggleAttribute('data-more', e.scrollHeight - e.scrollTop - e.clientHeight > 6); }
  root.addEventListener('scroll', edges, true);
  const KIND = { house: 'home', flat: 'door', business: 'shop', garage: 'car' };
  const called = (e) => str(e?.label) || str(e?.name) || w('unnamed');
  // One mark slides along a rail. At its first place it stands at once.
  function mark(box) {
    const m = box?.querySelector('.m-select'), on = box?.querySelector('[aria-current="true"]');
    if (!m) return;
    m.hidden = !on;
    if (!on) return;
    m.classList.toggle('still', !m.dataset.set); m.dataset.set = 1;
    Motion.select(box, on);
  }
  const marks = () => root.querySelectorAll('[data-marks]').forEach(mark);
  addEventListener('resize', () => requestAnimationFrame(() => { marks(); edges(); }));
  // The other part of a page comes from the side it lies on.
  function swap(el, back) {
    el.style.setProperty('--dir', (back ? -1 : 1) * (html.dir === 'rtl' ? -1 : 1));
    el.classList.remove('m-swap'); void el.offsetWidth; el.classList.add('m-swap');
  }

  // ---------------------------------------------------------------- a question over the page

  // {title, text, rows: [[label, value]], body: elements, yes, danger, blocked: it can't be done as things are, run: async () => answer}. Shuts when the answer is good.
  let dialog = null;
  function confirm(o) {
    drop(true);
    const before = document.activeElement, note = h('p', { class: 'note', role: 'status' });
    const yes = button(o.danger ? 'accent' : 'primary', o.yes, go), no = button('ghost', w('cancel'), () => drop());
    const box = h('form', { class: 'panel m-pop ask', onsubmit: (e) => { e.preventDefault(); go(); } }, h('header', {}, plate(o.title, 'h2')),
      o.text && h('p', { class: 'text' }, o.text), o.rows && h('dl', { class: 'rows' }, o.rows.filter(Boolean).map(([a, b, cls]) => h('div', { class: cls }, h('dt', {}, a), h('dd', {}, b)))), o.body, note, h('footer', {}, no, yes));
    const scrim = h('div', { class: 'scrim' }, box);
    let busy = false;
    async function go() {
      if (busy || o.blocked || dialog?.scrim !== scrim) return;
      const wrong = o.check?.();
      if (wrong) return tell(wrong);
      busy = true; yes.disabled = no.disabled = true; box.toggleAttribute('data-busy', true);
      const r = await o.run();
      if (dialog?.scrim !== scrim) return;
      busy = false;
      if (r?.ok) return drop();
      yes.disabled = no.disabled = false; box.removeAttribute('data-busy');
      tell(r?.text ?? w('lost'));
      yes.focus();
    }
    if (o.blocked) yes.disabled = true;
    function tell(text) { note.textContent = text; note.dataset.bad = ''; Motion.flash(note, 'm-error'); }
    dialog = { scrim, before, busy: () => busy };
    root.append(scrim);
    (box.querySelector('input, textarea, [data-first]') ?? no).focus();
  }
  function drop(now) {
    const d = dialog;
    if (!d || (!now && d.busy())) return false;
    dialog = null;
    const gone = () => d.scrim.remove();
    if (now || Motion.reduced()) gone(); else { d.scrim.classList.add('is-leaving'); setTimeout(gone, 200); }
    if (d.before?.isConnected) d.before.focus({ preventScroll: true });
    return true;
  }

  // A line at the foot of the page: what came of the last thing. One at a time.
  let timer = 0;
  function told(text, bad) {
    const el = root.querySelector('#told');
    if (!el || !text) return;
    clearTimeout(timer);
    el.textContent = text; el.toggleAttribute('data-bad', !!bad); el.hidden = false;
    if (bad) Motion.flash(el, 'm-error');
    timer = setTimeout(() => { el.hidden = true; }, 6000);
  }

  // ---------------------------------------------------------------- open and shut

  const pages = {}; // mode -> {open(message), message(message), key(event), shut()}
  function shut(quiet) {
    if (!shown) return;
    shown = false;
    if (!quiet) ask('close'); // the focus goes back as the exit begins
    drop(true); pages[page]?.shut?.();
    Motion.close(() => { if (!shown) root.replaceChildren(); });
  }
  const PAD = { up: 'up', down: 'down', left: 'left', right: 'right', accept: 'a', back: 'b', secondary: 'x', tertiary: 'y', page_up: 'lb', page_down: 'rb' };
  addEventListener('message', ({ data: m }) => {
    if (!m || typeof m !== 'object' || typeof m.action !== 'string') return;
    if (m.type === 'sixm-controller') return pad(PAD[m.action]); // the runtime tells the page that has the focus
    if (m.action === 'close') return shut(true);
    if (m.action === 'open') {
      if (!pages[m.mode]) return;
      words = m.words ?? words; sign = str(m.currency) || sign;
      try { lang = new Intl.DateTimeFormat(str(m.lang) || 'en').resolvedOptions().locale; } catch { lang = 'en'; }
      html.lang = lang; html.dir = m.dir === 'rtl' ? 'rtl' : 'ltr';
      drop(true);
      page = m.mode; shown = true; root.dataset.mode = page;
      pages[page].open(m);
      root.querySelectorAll('[data-in]').forEach((el, i) => Motion.item(el, i));
      Motion.open(); marks(); edges();
      return;
    }
    pages[page]?.message?.(m);
  });
  // The nearest of `all` from `on` in a direction of the screen: edge to edge, and rather in line than aside.
  function toward(to, on, all) {
    const a = on.getBoundingClientRect(), side = to === 'left' || to === 'right', k = to === 'right' || to === 'down' ? 1 : -1;
    let best = null, least = Infinity;
    for (const e of all) {
      if (e === on) continue;
      const r = e.getBoundingClientRect(), gap = side ? (k > 0 ? r.left - a.right : a.left - r.right) : (k > 0 ? r.top - a.bottom : a.top - r.bottom);
      if (gap < -2) continue;
      const off = side ? Math.max(0, r.top - a.bottom, a.top - r.bottom) : Math.max(0, r.left - a.right, a.left - r.right), mid = side ? Math.abs(r.top + r.bottom - a.top - a.bottom) : Math.abs(r.left + r.right - a.left - a.right);
      const d = Math.max(0, gap) + off * 3 + mid * 0.25;
      if (d < least) { least = d; best = e; }
    }
    return best;
  }
  function back(e) { if (dialog) drop(); else if (!pages[page].key?.(e)) shut(); }
  // A controller: the nearest thing in a direction, A presses it, B goes back, LB and RB turn the tabs.
  const targets = () => [...(dialog?.scrim ?? root).querySelectorAll('button:enabled, input, textarea')].filter((b) => b.checkVisibility());
  // Where nothing has the focus yet, it goes to the main deed.
  function move(to) {
    const all = targets(), on = document.activeElement;
    (all.includes(on) ? toward(to, on, all) : all.find((b) => b.matches('.btn-primary, .btn-accent')) ?? all[0])?.focus({ focusVisible: true });
  }
  function pad(key) {
    if (!shown || !key) return;
    if (!dialog && pages[page].pad?.(key)) return;
    if (key === 'b') return back({ key: 'Escape' });
    if ((key === 'lb' || key === 'rb') && !dialog) {
      const all = [...root.querySelectorAll('.rail button')], next = all[all.findIndex((b) => b.getAttribute('aria-current') === 'true') + (key === 'rb' ? 1 : -1)];
      next?.click(); next?.focus({ focusVisible: true });
      return;
    }
    if (key === 'a') { const on = document.activeElement; if (targets().includes(on)) on.click(); else move(); } else if (['up', 'down', 'left', 'right'].includes(key)) move(key);
  }
  addEventListener('keydown', (e) => {
    if (!shown || e.isComposing) return;
    if (e.key === 'Escape') { e.preventDefault(); return back(e); }
    // The arrows go to the nearest thing, but within a text they are the text's.
    const to = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right' }[e.key], own = e.target.matches?.('textarea') || (e.target.matches?.('input') && (to === 'left' || to === 'right'));
    if (dialog) { // Tab stays in the question
      if (to && !own) { e.preventDefault(); return move(to); }
      if (e.key !== 'Tab') return;
      const all = [...dialog.scrim.querySelectorAll('button:enabled, input, textarea')], at = all.indexOf(document.activeElement);
      e.preventDefault(); all[(at + (e.shiftKey ? -1 : 1) + all.length) % all.length]?.focus();
      return;
    }
    // Up and down go along a rail or a list.
    const row = e.target.closest?.('[data-marks] button');
    if (row && (e.key === 'ArrowDown' || e.key === 'ArrowUp')) {
      const all = [...row.closest('[data-marks]').querySelectorAll('button:enabled')], next = all[all.indexOf(row) + (e.key === 'ArrowDown' ? 1 : -1)];
      e.preventDefault(); next?.focus(); if (next?.closest('.rail')) next.click();
      return;
    }
    if (!pages[page].key?.(e) && to && !own) { e.preventDefault(); move(to); }
  });
  addEventListener('load', () => { fetch('/ready', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {}); });

  const close = () => h('button', { type: 'button', class: 'btn btn-ghost shut', title: w('close'), 'aria-label': w('close'), 'data-k': 'shut', onclick: () => shut() }, icon('cross'));
  return { root, h, icon, str, list, w, fill, latin, PAD, toward, money, date, name, plate, ask, button, plan, floor, corners, put, mark, swap, confirm, drop, told, shut, close, pages, PLACE_ICONS, KIND, called, span, often, shown: () => shown && page };
})();
