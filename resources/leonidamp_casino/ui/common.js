// What the games of the casino share: messages, chips, the way around with keys or a controller. Nothing is drawn by lot here.
//
// To the page:    {open: {game, id, title, words, theme, info, rows, setup}}, {state}, {told, good}, {pad: "a"}, {close: true}
// From the page:  do {id, what, a, b}
//
// A game is window.GAMES[name] = {start(box), state(new, old), key(name) -> true when it used it, hints() -> [[word, keys, pad]], stop()}
'use strict';
window.GAMES = {};
const C = (() => {
  const $ = (id) => document.getElementById(id);
  const root = $('casino'), box = $('game');
  const str = (v) => (typeof v === 'string' || typeof v === 'number' ? String(v) : '');
  const list = (v) => (Array.isArray(v) ? v : []); // Luau's empty table is {} or []
  const map = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
  const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : null;
  const HEX = /^#[0-9a-f]{6}$/i;
  const calm = Motion.reduced;
  const num = (n) => Math.round(n).toLocaleString('en-US');

  function h(tag, props = {}, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(props)) {
      if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (v === true) el.setAttribute(k, '');
      else if (v !== false && v !== null && v !== undefined) el.setAttribute(k, v);
    }
    el.append(...kids.flat().filter((k) => k !== null && k !== undefined && k !== false));
    return el;
  }
  function svg(tag, props = {}, ...kids) {
    const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
    for (const [k, v] of Object.entries(props)) if (v !== null && v !== undefined) el.setAttribute(k, v);
    el.append(...kids.flat().filter(Boolean));
    return el;
  }

  let table = null, state = null, game = null, pad = false, keys = false, at = null, toldTimer = 0;
  const word = (key) => str(table?.words?.[key]);
  const tell = (what, a, b) => {
    if (!table) return;
    if (resource) fetch(`https://${resource}/do`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id: table.id, what, a, b }) }).catch(() => {});
    else dispatchEvent(new CustomEvent('told', { detail: { what, a, b } }));
  };

  // ---------------------------------------------------------------- chips

  // White, red and black only: what a chip is worth is written on it, and its marks tell it from its neighbours. [face, ink, marks]
  const W = '#fff', K = '#0b0b0c', R = 'var(--accent)';
  const TONES = { 1: [W, K, '#8a8a91'], 5: [R, W, W], 25: [K, W, W], 100: [W, K, R], 500: [K, W, R], 1000: [R, W, K], 5000: [W, R, K] };
  const VALUES = [5000, 1000, 500, 100, 25, 5, 1];
  const short = (n) => (n >= 1000 && n % 100 === 0 ? `${n / 1000}k` : n >= 10000 ? `${Math.round(n / 1000)}k` : String(n));
  // One chip: a square block with slanted marks on its edges.
  function chip(n, label = short(n)) {
    const [face, ink, marks] = TONES[n] ?? TONES[VALUES.find((v) => v <= n) ?? 1];
    return svg('svg', { viewBox: '0 0 40 45', class: 'token', 'aria-hidden': 'true' },
      svg('path', { d: 'M0 0h40v45H0z', fill: face }), svg('path', { d: 'M0 40h40v5H0z', opacity: .45 }),
      svg('path', { d: 'M15 0h13l-2 5H13zM14 35h13l-2 5H12zM0 14h5v10l-5 2zM35 16l5-2v12h-5z', fill: marks }),
      svg('path', { d: 'M.5.5h39v44H.5z', fill: 'none', stroke: ink, opacity: .55 }),
      Object.assign(svg('text', { x: 19.5, y: 20.8, 'text-anchor': 'middle', 'dominant-baseline': 'central', fill: ink, 'font-size': label.length > 3 ? 13 : label.length > 2 ? 16 : 20 }), { textContent: label }));
  }
  // The fewest chips that make `n`, the largest at the bottom; its value is on the top one.
  function stack(n, most = 5) {
    const out = [];
    let left = n;
    for (const v of VALUES) while (left >= v && out.length < most) { out.push(v); left -= v; }
    return h('span', { class: 'stack' }, out.map((v, i) => { const c = chip(v, i === out.length - 1 ? short(n) : ''); c.style.setProperty('--i', i); return c; }));
  }

  // ---------------------------------------------------------------- the bar, the odds, the hints

  function bar() {
    const p = state?.purse ?? {}, lost = Number(p.lost) || 0;
    if (!$('purse').firstChild) $('purse').append(h('span', { class: 'day' }), h('span', { class: 'have' }, h('small', {}, word('chips')), h('b')));
    Motion.count($('purse').querySelector('.have b'), Number(p.chips) || 0, num);
    $('purse').querySelector('.day').replaceChildren(...(lost ? [word(lost > 0 ? 'lost' : 'won'), h('b', {}, num(Math.abs(lost))), lost > 0 && p.limit > 0 && h('i', {}, `/ ${num(p.limit)}`)].filter(Boolean) : []));
  }
  function odds() {
    const rows = list(table.rows).map((r) => h('li', { class: r[2] && 'main' }, h('span', {}, str(r[0])), r[3] && h('i', {}, str(r[3])), h('b', {}, str(r[1]))));
    $('odds').replaceChildren(h('header', {}, h('h2', {}, word('info')), h('button', { class: 'btn btn-ghost act', tabindex: -1, onclick: () => info(false) }, word('close'))),
      ...(rows.length ? [h('ul', {}, rows)] : []), ...list(table.info).map((t) => h('p', {}, str(t))));
  }
  let shown = false, folding = 0;
  function info(on = !shown, now = false) {
    const el = $('odds');
    shown = on;
    $('info').setAttribute('aria-pressed', String(on));
    clearTimeout(folding);
    const out = !on && !now && !el.hidden && !calm();
    el.toggleAttribute('data-out', out);
    if (out) folding = setTimeout(() => { el.hidden = true; }, 140); else el.hidden = !on;
  }
  function hints() {
    if (!game) return;
    const key = ([what, kb, gp]) => (pad ? gp : kb) && h('span', {}, h('b', { class: 'kbd' }, pad ? gp : kb), what);
    $('hints').replaceChildren(...[...game.hints(), [word('info'), 'I', null], [word('leave'), 'Esc', 'B']].map(key).filter(Boolean));
  }
  function told(text, good) {
    const el = $('told');
    el.textContent = str(text); el.toggleAttribute('data-good', good === true); el.toggleAttribute('data-on', true);
    if (!good) Motion.flash(el, 'm-error');
    clearTimeout(toldTimer); toldTimer = setTimeout(() => el.removeAttribute('data-on'), 3600);
  }

  // ---------------------------------------------------------------- the way around: whatever has data-go, by where it is on the screen

  const goals = () => [...root.querySelectorAll('[data-go]')].filter((el) => !el.disabled && el.offsetParent !== null);
  const middle = (el) => { const r = el.getBoundingClientRect(); return [r.left + r.width / 2, r.top + r.height / 2, r]; };
  function point(el) {
    if (at && at !== el) { at.removeAttribute('data-at'); at.dispatchEvent(new Event('mouseleave')); }
    at = el;
    if (at && (keys || pad)) { at.setAttribute('data-at', ''); at.dispatchEvent(new Event('mouseenter')); }
  }
  function move(dx, dy) {
    const all = goals();
    if (!at || !all.includes(at)) return point(all.find((el) => el.dataset.go === 'first') ?? all[0] ?? null);
    const [x, y] = middle(at);
    let best = null, least = Infinity;
    for (const el of all) {
      if (el === at) continue;
      const [a, b] = middle(el), along = (a - x) * dx + (b - y) * dy, aside = Math.abs((a - x) * dy) + Math.abs((b - y) * dx);
      if (along < 2) continue;
      const d = along + aside * 3.2;
      if (d < least) [best, least] = [el, d];
    }
    if (best) point(best);
  }
  const press = () => { if (at && goals().includes(at)) at.click(); else move(0, 0); };

  function key(k) {
    if (!table) return;
    if (shown && (k === 'leave' || k === 'info')) return info(false);
    if (k === 'info') return info();
    if (game.key?.(k)) return;
    if (k === 'leave') return tell('leave');
    const go = { left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1] }[k];
    if (go) move(...go); else if (k === 'do') press();
  }
  const KEYS = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down', Enter: 'do', NumpadEnter: 'do', Space: 'main', Escape: 'leave', KeyI: 'info', Backspace: 'undo', Delete: 'clear', KeyR: 'again', KeyD: 'double', KeyF: 'ready', KeyQ: 'less', KeyE: 'more', PageUp: 'less', PageDown: 'more' };
  // What the platform tells the page that has the focus: {type: "sixm-controller", action}.
  const CONTROLLER = { accept: 'a', back: 'b', secondary: 'x', tertiary: 'y', page_up: 'lb', page_down: 'rb', up: 'up', down: 'down', left: 'left', right: 'right' };
  const PAD = { a: 'do', b: 'leave', x: 'undo', y: 'ready', lb: 'less', rb: 'more', up: 'up', down: 'down', left: 'left', right: 'right' };
  addEventListener('keydown', (e) => {
    if (!table || e.ctrlKey || e.altKey || e.target.tagName === 'INPUT' && !/^(Enter|NumpadEnter|Escape|ArrowUp|ArrowDown)$/.test(e.code)) return;
    const digit = /^(?:Digit|Numpad)([0-9])$/.exec(e.code), k = digit ? digit[1] : KEYS[e.code];
    if (!k) return;
    e.preventDefault();
    if (e.repeat && !/^Arrow/.test(e.code)) return;
    if (pad || !keys) { pad = false; keys = /^Arrow/.test(e.code) || keys; hints(); }
    key(k);
  });
  addEventListener('mousemove', (e) => { if ((e.movementX || e.movementY) && (keys || pad)) { keys = pad = false; point(null); hints(); } });

  // ---------------------------------------------------------------- messages

  function wipe() {
    if (table) return; // opened again meanwhile
    root.hidden = true;
    for (const el of [box, $('purse'), $('odds'), $('hints'), $('told')]) el.replaceChildren();
    $('told').removeAttribute('data-on');
  }
  // From here on nothing is taken in any more; the picture fades by itself.
  function shut() {
    game?.stop?.();
    clearTimeout(toldTimer);
    table = state = game = at = null;
  }
  function close() { if (table) { shut(); Motion.close(wipe); } else if (!root.classList.contains('is-closing')) wipe(); }
  function open(m) {
    if (!Object.hasOwn(window.GAMES, str(m.game))) return close();
    shut(); wipe();
    table = m;
    const html = document.documentElement;
    Motion.configure(m.theme, m.motion, 'dark');
    for (const name of ['accent', 'surface', 'text']) {
      const key = name === 'text' ? '--fg' : '--' + name;
      if (HEX.test(m.theme?.[name])) html.style.setProperty(key, m.theme[name]);
      else html.style.removeProperty(key);
    }
    root.dataset.game = m.game;
    const s = m.setup ?? {};
    $('title').replaceChildren(h('span', {}, str(m.title)));
    $('limits').replaceChildren(...(s.min ? [h('span', {}, word('min'), h('b', {}, num(s.min))), h('span', {}, word('max'), h('b', {}, num(s.max)))] : []));
    const main = list(m.rows).find((r) => r[2]);
    $('info').replaceChildren(h('i', { class: 'kbd' }, 'i'), main ? `${str(main[0])} ${str(main[1])}` : word('info'));
    $('leave').replaceChildren(word('leave'));
    odds(); info(false, true);
    root.hidden = false;
    Motion.open();
    game = window.GAMES[m.game];
    game.start(box, s);
    box.querySelectorAll('.m-item').forEach(Motion.item);
    hints();
  }
  $('info').addEventListener('click', () => info());
  $('leave').addEventListener('click', () => tell('leave'));
  addEventListener('message', (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object') return;
    if (m.close) return close();
    if (m.open) return open(m.open);
    if (!table) return;
    if (m.state) {
      const old = state;
      state = m.state;
      bar();
      game.state(state, old);
      if (at && !at.isConnected) point(null);
      hints();
    }
    if (m.told) { told(m.told, m.good); game.refused?.(); }
    const button = m.type === 'sixm-controller' ? CONTROLLER[m.action] : m.pad;
    if (button && PAD[button]) { if (!pad) { pad = true; hints(); } key(PAD[button]); }
  });
  addEventListener('load', () => { if (resource) fetch(`https://${resource}/ready`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {}); });

  // ---------------------------------------------------------------- the chips one bets with

  // The row of chips: which one is in hand, kept from one table to the next, unless the game says where to `begin`. One mark slides under it.
  let hand = 0;
  function rail(values, changed, begin) {
    let i = Math.min(begin ?? hand, values.length - 1);
    const el = h('div', { class: 'rail' }, h('i', { class: 'pick' }), values.map((v, k) => h('button', { tabindex: -1, 'data-go': true, onclick: () => set(k), title: num(v) }, chip(v))));
    function set(to) {
      i = Math.max(0, Math.min(values.length - 1, to));
      if (begin === undefined) hand = i;
      el.style.setProperty('--at', i);
      el.querySelectorAll('button').forEach((b, k) => b.setAttribute('aria-pressed', String(k === i)));
      changed?.(values[i]);
    }
    set(i);
    return { el, get value() { return values[i]; }, set, step: (by) => set(i + by) };
  }
  // A button with the key that does the same.
  const button = (name, what, go, kb, gp) => h('button', { class: `btn btn-${name === 'main' ? 'primary' : 'ghost'} act ${name}`, tabindex: -1, 'data-go': true, 'data-key': kb, 'data-pad': gp, onclick: go }, h('span', {}, what), kb && h('kbd', { class: 'kbd' }, kb));

  // The line every table speaks with. A win is the plate and a number that counts up to it; it never says more than the server did.
  function sayer(clocked) {
    const text = h('strong'), what = h('small'), bar = h('i');
    let value = h('b'), was;
    const el = h('div', { class: 'say' }, h('div', {}, text, h('span', {}, what, value)), clocked && h('p', { class: 'clock' }, bar));
    return { el, bar, set(line, label = '', amount = '', win = 0, format = (n) => `+${num(n)}`) {
      if (text.textContent !== line) { text.textContent = line; Motion.flash(text, 'm-swap'); }
      what.textContent = label;
      el.toggleAttribute('data-won', win > 0);
      const now = win > 0 ? format(win) : amount;
      if (now === was) return;
      was = now;
      const next = h('b'); value.replaceWith(next); value = next; // a count that still runs ends with its element
      if (win > 0) { Motion.count(value, 0, format); Motion.count(value, win, format); } else value.textContent = amount;
    } };
  }
  // A bar that empties in `left` ms: how long one still has, so it lasts that long. In steps of a second when things should keep still.
  function clock(el, left, whole) {
    el.getAnimations().forEach((a) => a.cancel());
    el.style.transform = `scaleX(${left > 0 ? 1 : 0})`;
    if (left > 0) el.animate([{ transform: `scaleX(${Math.min(1, left / (whole || left))})` }, { transform: 'scaleX(0)' }], { duration: left, fill: 'forwards', easing: calm() ? `steps(${Math.ceil(left / 1000)})` : 'linear' });
  }

  return { $, h, svg, str, list, map, num, short, word, tell, chip, stack, rail, button, sayer, clock, calm, told, point, hints, get state() { return state; }, get table() { return table; }, get pad() { return pad; } };
})();
