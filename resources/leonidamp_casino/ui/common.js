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
  const calm = matchMedia('(prefers-reduced-motion: reduce)');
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

  const TONES = { 1: ['#e9e6f2', '#2b2d52'], 5: ['#d8486a', '#fff'], 25: ['#2f9c7a', '#fff'], 100: ['#3a3d66', '#fff'], 500: ['#8a63d2', '#fff'], 1000: ['#f29cbd', '#3b1730'], 5000: ['#f0c861', '#3a2a08'] };
  const VALUES = [5000, 1000, 500, 100, 25, 5, 1];
  const toneOf = (n) => TONES[VALUES.find((v) => v <= n) ?? 1];
  const short = (n) => (n >= 1000 && n % 100 === 0 ? `${n / 1000}k` : n >= 10000 ? `${Math.round(n / 1000)}k` : String(n));
  // One chip, seen from a little above.
  function chip(n, label = short(n)) {
    const [back, ink] = TONES[n] ?? toneOf(n);
    const g = [];
    for (let i = 0; i < 6; i++) g.push(svg('rect', { x: 17, y: .9, width: 6, height: 5.4, fill: n === 1 ? '#8d8aa6' : '#fff', opacity: .92, transform: `rotate(${i * 60} 20 20)` }));
    return svg('svg', { viewBox: '0 0 40 44', class: 'chip', 'aria-hidden': 'true' },
      svg('path', { d: 'M1 20v4a19 19 0 0 0 38 0v-4z', fill: back }), svg('path', { d: 'M1 20v4a19 19 0 0 0 38 0v-4z', fill: '#000', opacity: .38 }),
      svg('circle', { cx: 20, cy: 20, r: 19, fill: back }), ...g,
      svg('circle', { cx: 20, cy: 20, r: 12.6, fill: back, stroke: '#fff', 'stroke-opacity': .55, 'stroke-width': .9, 'stroke-dasharray': '2 1.3' }),
      Object.assign(svg('text', { x: 20, y: 20.6, 'text-anchor': 'middle', 'dominant-baseline': 'central', fill: ink, 'font-size': label.length > 3 ? 9.5 : label.length > 2 ? 11.5 : 14, 'font-weight': 700 }), { textContent: label }));
  }
  // The fewest chips that make `n`, the largest at the bottom; its value is on the top one.
  function stack(n, most = 5) {
    const out = [];
    let left = n;
    for (const v of VALUES) while (left >= v && out.length < most) { out.push(v); left -= v; }
    const el = h('span', { class: 'stack' }, out.map((v, i) => { const c = chip(v, i === out.length - 1 ? short(n) : ''); c.style.setProperty('--i', i); return c; }));
    el.style.setProperty('--n', out.length);
    return el;
  }

  // A number that runs to its new value.
  function run(el, to) {
    const from = Number(el.dataset.n ?? to), began = performance.now();
    el.dataset.n = to;
    if (from === to || calm.matches || document.hidden) { el.textContent = num(to); return; }
    const turn = el.dataset.turn = String(began);
    const step = (t) => {
      if (!el.isConnected || el.dataset.turn !== turn) return;
      const k = Math.min(1, Math.max(0, (t - began) / 500));
      el.textContent = num(from + (to - from) * (1 - (1 - k) ** 3));
      if (k < 1) requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  }

  // ---------------------------------------------------------------- the bar, the odds, the hints

  function bar() {
    const p = state?.purse ?? {}, lost = Number(p.lost) || 0;
    const had = $('purse').querySelector('.have b');
    if (!had) {
      $('purse').replaceChildren(h('span', { class: 'day' }), h('span', { class: 'have' }, chip(100, ''), h('b', {}), h('small', {}, word('chips'))));
    }
    run($('purse').querySelector('.have b'), Number(p.chips) || 0);
    $('purse').querySelector('.day').replaceChildren(...(lost ? [word(lost > 0 ? 'lost' : 'won'), h('b', {}, num(Math.abs(lost))), lost > 0 && p.limit > 0 && h('i', {}, `/ ${num(p.limit)}`)].filter(Boolean) : []));
  }
  function odds() {
    const rows = list(table.rows).map((r) => h('li', { class: r[2] && 'main' }, h('span', {}, str(r[0])), r[3] && h('i', {}, str(r[3])), h('b', {}, str(r[1]))));
    $('odds').replaceChildren(h('header', {}, h('h2', {}, word('info')), h('button', { tabindex: -1, onclick: () => info(false) }, word('close'))),
      ...(rows.length ? [h('ul', {}, rows)] : []), ...list(table.info).map((t) => h('p', {}, str(t))));
  }
  function info(on = $('odds').hidden) { $('odds').hidden = !on; $('info').setAttribute('aria-pressed', String(on)); }
  function hints() {
    if (!game) return;
    const key = ([what, kb, gp]) => (pad ? gp : kb) && h('span', {}, what, h('b', {}, pad ? gp : kb));
    $('hints').replaceChildren(...[...game.hints(), [word('info'), 'I', null], [word('leave'), 'Esc', 'B']].map(key).filter(Boolean));
  }
  function told(text, good) {
    const el = $('told');
    el.textContent = str(text); el.toggleAttribute('data-good', good === true); el.toggleAttribute('data-on', true);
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
    if (!$('odds').hidden && (k === 'leave' || k === 'info')) return info(false);
    if (k === 'info') return info();
    if (game.key?.(k)) return;
    if (k === 'leave') return tell('leave');
    const go = { left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1] }[k];
    if (go) move(...go); else if (k === 'do') press();
  }
  const KEYS = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down', Enter: 'do', NumpadEnter: 'do', Space: 'main', Escape: 'leave', KeyI: 'info', Backspace: 'undo', Delete: 'clear', KeyR: 'again', KeyD: 'double', KeyF: 'ready', KeyQ: 'less', KeyE: 'more', PageUp: 'less', PageDown: 'more' };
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

  function close() {
    game?.stop?.();
    clearTimeout(toldTimer);
    table = state = game = at = null;
    root.hidden = true;
    for (const el of [box, $('purse'), $('odds'), $('hints'), $('told')]) el.replaceChildren();
    $('told').removeAttribute('data-on');
  }
  function open(m) {
    close();
    if (!Object.hasOwn(window.GAMES, str(m.game))) return;
    table = m;
    const html = document.documentElement;
    const style = typeof m.theme === 'string' ? m.theme : m.theme?.style;
    html.dataset.theme = ['light', 'dark', 'auto'].includes(style) ? style : 'dark';
    for (const name of ['accent', 'surface', 'text']) {
      const key = name === 'text' ? '--fg' : '--' + name;
      if (HEX.test(m.theme?.[name])) html.style.setProperty(key, m.theme[name]);
      else html.style.removeProperty(key);
    }
    root.dataset.game = m.game;
    const s = m.setup ?? {};
    $('title').textContent = str(m.title);
    $('limits').replaceChildren(...(s.min ? [h('span', {}, word('min'), h('b', {}, num(s.min))), h('span', {}, word('max'), h('b', {}, num(s.max)))] : []));
    const main = list(m.rows).find((r) => r[2]);
    $('info').replaceChildren(h('i', {}, 'i'), main ? `${str(main[0])} ${str(main[1])}` : word('info'));
    $('leave').textContent = word('leave');
    odds(); info(false);
    root.hidden = false;
    game = window.GAMES[m.game];
    game.start(box, s);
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
    if (m.pad && PAD[m.pad]) { if (!pad) { pad = true; hints(); } key(PAD[m.pad]); }
  });
  addEventListener('load', () => { if (resource) fetch(`https://${resource}/ready`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {}); });

  // ---------------------------------------------------------------- the chips one bets with

  // The row of chips: which one is in hand, kept from one table to the next.
  let hand = 0;
  function rail(values, changed) {
    const el = h('div', { class: 'rail' });
    const set = (i) => { hand = Math.max(0, Math.min(values.length - 1, i)); [...el.children].forEach((b, k) => b.setAttribute('aria-pressed', String(k === hand))); changed?.(values[hand]); };
    values.forEach((v, i) => el.append(h('button', { tabindex: -1, 'data-go': true, onclick: () => set(i), title: num(v) }, chip(v))));
    set(Math.min(hand, values.length - 1));
    return { el, get value() { return values[hand]; }, set, step: (by) => set(hand + by) };
  }
  // A button with the key that does the same.
  const button = (name, what, go, kb, gp) => h('button', { class: `act ${name}`, tabindex: -1, 'data-go': true, 'data-key': kb, 'data-pad': gp, onclick: go }, h('span', {}, what), kb && h('kbd', {}, kb));

  // A bar that empties in `left` ms.
  function clock(el, left, whole) {
    el.getAnimations().forEach((a) => a.cancel());
    el.style.transform = `scaleX(${left > 0 ? 1 : 0})`;
    if (left > 0) el.animate([{ transform: `scaleX(${Math.min(1, left / (whole || left))})` }, { transform: 'scaleX(0)' }], { duration: left, fill: 'forwards' });
  }

  return { $, h, svg, str, list, map, num, short, word, tell, chip, stack, run, rail, button, clock, calm, told, point, hints, get state() { return state; }, get table() { return table; }, get pad() { return pad; } };
})();
