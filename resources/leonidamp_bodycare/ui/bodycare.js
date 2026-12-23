// The body as the server tells it. Nothing is worked out here: what is pressed goes to the server, what it answers is drawn.
//
// To the page:    {words, theme, state, dir} opens it, {state} changes it, {close: true}. The controller comes from the
//                 platform itself: {type: "sixm-controller", action}
// From the page:  do {what, a, b}: treat ("bandage", part) or ("kit"), look (player number), close; ready: the page can take messages
//
// state: {name, health (percent, or none), parts: [{id, level: "whole" | "light" | "heavy", bleeding}], items: {bandage, kit: {n, text}},
//         people: [{id, name}], note}
//
// The figure (ui/body) is the one of the core's inventory, as masks that the page's own colours shine through:
// packaging/ui-kit/bodycare_figure.py makes them.
'use strict';
(() => {
  const $ = (id) => document.getElementById(id);
  const root = $('body'), NS = 'http://www.w3.org/2000/svg';
  const str = (v) => (typeof v === 'string' || typeof v === 'number' ? String(v) : '');
  const list = (v) => (Array.isArray(v) ? v : []); // Luau's empty table is {}
  const HEX = /^#[0-9a-f]{6}$/i, LEVELS = ['whole', 'light', 'heavy'];

  // Their right is on our left, so the figure and its cards never mirror. Where a part lies is in body/places.js, in units of
  // which the figure is 336 x 560: area, what a click takes; edge, where the line from the card ends; mark, where the drop of
  // a bleeding part stands. The chart has 320 x 420.
  const place = ([x, y]) => [34 + x * 0.7497, 1.1 + y * 0.7497].map((v) => Math.round(v * 10) / 10);
  const ROWS = [70, 210, 350];
  function lead(row, left, end) {
    const [x, y] = place(end), slant = Math.min(Math.abs(ROWS[row] - y), 46) * (left ? -1 : 1);
    return [[left ? 0 : 320, ROWS[row]], [x + slant, ROWS[row]], [x, y]];
  }
  const ORDER = ['head', 'right_arm', 'right_leg', 'chest', 'left_arm', 'left_leg'];
  // The core's own stamps, on a 24 x 24 grid (leonidamp_core/ui/icons.js), and three for the states.
  const ICONS = {
    bandage: 'M4.2 13.7l9.5-9.5a4.3 4.3 0 0 1 6.1 6.1l-9.5 9.5a4.3 4.3 0 0 1-6.1-6.1zM9.2 11l3.8 3.8 2-2L11.2 9zM11.5 11.2h1.2v1.2h-1.2z',
    kit: 'M9 4h6l1.5 1.5V7H22v13H2V7h5.5V5.5zM9.3 5.8V7h5.4V5.8zM10.7 9.5v2.7H8v2.6h2.7v2.7h2.6v-2.7H16v-2.6h-2.7V9.5z',
    drop: 'M12 2c4 5 6.5 8.4 6.5 12a6.5 6.5 0 0 1-13 0C5.5 10.4 8 7 12 2z',
    whole: 'M4 12.5l2.3-2.3 3.9 3.9 7.7-7.7 2.3 2.3-10 10z',
    light: 'M10.4 3h3.2l-.6 11.5h-2zM10.4 17.5h3.2V21h-3.2z',
    heavy: 'M6 3h3.2l-.6 11.5h-2zM6 17.5h3.2V21H6zM14.8 3H18l-.6 11.5h-2zM14.8 17.5H18V21h-3.2z',
    person: 'M8 2.5h8v8H8zM4 21.5v-5l4-4h8l4 4v5z',
  };

  function h(tag, props = {}, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(props)) k.startsWith('on') ? el.addEventListener(k.slice(2), v) : el.setAttribute(k, v);
    el.append(...kids);
    return el;
  }
  function s(tag, props = {}, ...kids) {
    const el = document.createElementNS(NS, tag);
    for (const [k, v] of Object.entries(props)) k.startsWith('on') ? el.addEventListener(k.slice(2), v) : el.setAttribute(k, v);
    el.append(...kids);
    return el;
  }
  const icon = (name) => s('svg', { viewBox: '0 0 24 24', class: 'icon', 'aria-hidden': 'true' }, s('path', { d: ICONS[name], 'fill-rule': 'evenodd' }));
  // Our letters are Latin ones, slanted and narrow. Others stand upright in the system's own type and need their height, as in
  // the core (ui/main.js, class `script`).
  const FOREIGN = /[\u0590-\u08ff\u0900-\u0eff\u1780-\u17ff\u3040-\u9fff\uac00-\ud7af\ufb1d-\ufdff\ufe70-\ufefc]/;
  const put = (el, text) => { if (el.textContent !== text) { el.textContent = text; el.classList.toggle('script', FOREIGN.test(text)); } };

  const named = (text) => { const el = h('span', { dir: 'auto' }); put(el, str(text)); return el; };

  let words = {}, state = null, picked = null, parts = {}, tools = {}, pad = false, shown = '', hinted = '', leaving = false;
  const word = (key) => str(words[key]);
  const tell = (what, a, b) => fetch('/do', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ what, a, b }) }).catch(() => {});

  // ---------------------------------------------------------------- drawn once

  function build() {
    const grid = s('g', { class: 'grid' });
    for (let y = 28; y < 420; y += 28) grid.append(s('path', { d: `M0 ${y}H320` }));
    for (let x = 20; x < 320; x += 28) grid.append(s('path', { d: `M${x} 0V420` }));
    const lines = s('g', { class: 'lines' }), areas = s('g', { class: 'areas', transform: 'translate(34 1.1) scale(.7497)' }), figure = h('div', { class: 'figure', 'aria-hidden': 'true' }), marks = s('g', { class: 'marks' });
    const sides = { left: h('div', { class: 'side' }), right: h('div', { class: 'side' }) };
    parts = {};
    for (const [i, id] of ORDER.entries()) {
      const f = window.FIGURE[id], left = i < 3, mark = place(f.mark);
      const line = s('path', { d: 'M' + lead(i % 3, left, f.edge).map((p) => p.join(' ')).join('L') });
      const group = h('div', { class: 'limb', style: `--rim: url(body/${id}.webp); --shape: url(body/${id}_shape.webp)` }, h('i', { class: 'fill' }), h('i', { class: 'rim' }));
      areas.append(s('path', { d: f.area, 'data-id': id, onclick: () => pick(id) }));
      const drop = s('g', { class: 'drop', transform: `translate(${mark[0] - 11} ${mark[1] - 11})` }, s('rect', { width: 22, height: 22 }), s('path', { d: ICONS.drop, transform: 'translate(3.5 3.5) scale(.625)' }));
      const card = h('button', { class: 'part m-item', 'data-id': id, tabindex: -1, onclick: () => pick(id) },
        h('i', { class: 'sign' }), h('span', {}, h('b', { class: 'display' }), h('small')), h('em', {}, icon('drop'), h('span')));
      card.append(h('i', { class: 'edge' }));
      (left ? sides.left : sides.right).append(card); lines.append(line); figure.append(group); marks.append(drop);
      parts[id] = { line, group, drop, card, sign: null };
    }
    const svg = s('svg', { viewBox: '0 0 320 420', 'aria-hidden': 'true' }, lines, marks, areas);
    const back = s('svg', { viewBox: '0 0 320 420', 'aria-hidden': 'true' }, grid);
    $('chart').replaceChildren(sides.left, h('div', { class: 'stage' }, back, figure, svg), sides.right);
    tools = {};
    for (const kind of ['bandage', 'kit']) {
      const b = h('button', { class: 'tool m-item', tabindex: -1, onclick: () => use(kind) }, icon(kind), h('span', {}, h('b', { class: 'display' }), h('small')), h('strong', { class: 'display' }), h('kbd', { class: 'kbd' }));
      tools[kind] = b;
    }
    $('tools').replaceChildren(tools.bandage, tools.kit);
  }

  // ---------------------------------------------------------------- pressing

  const of = (id) => list(state?.parts).find((p) => p.id === id);
  const hurt = (p) => p && p.level !== 'whole';
  const count = (kind) => Number(state?.items?.[kind]?.n) || 0;
  const can = (kind) => count(kind) > 0 && (kind === 'kit' ? list(state?.parts).some(hurt) : Boolean(hurt(of(picked))));

  function pick(id) { picked = id; draw(); }
  function use(kind) {
    if (!state) return;
    if (!can(kind)) return Motion.flash(tools[kind], 'm-error');
    tell('treat', kind, kind === 'bandage' ? picked : undefined);
  }
  // Once: a second press would reach whatever opened meanwhile.
  function shut() { if (!leaving) { leaving = true; tell('close'); } }
  // Along the cards: up and down on one side of the figure, left and right across it.
  function move(step, across) {
    const at = ORDER.indexOf(picked), side = Math.floor(at / 3), row = at % 3;
    if (across) { if (side !== (step > 0 ? 1 : 0)) pick(ORDER[(1 - side) * 3 + row]); } else pick(ORDER[side * 3 + (row + step + 3) % 3]);
  }
  function person(step) {
    const all = [...$('people').querySelectorAll('button')];
    if (all.length) all[step > 0 ? 0 : all.length - 1].click();
  }

  // ---------------------------------------------------------------- drawing

  // The worst wound first: what somebody opened the page for.
  function worst() {
    const weight = (p) => (hurt(p) ? LEVELS.indexOf(p.level) + (p.bleeding ? 10 : 0) : -1);
    return list(state.parts).reduce((a, b) => (weight(b) > weight(a) ? b : a), list(state.parts)[0])?.id ?? 'head';
  }
  const says = (p) => word(LEVELS.includes(p.level) ? p.level : 'whole');

  function draw() {
    put($('who').firstChild, str(state.name) || word('title'));
    const share = Number.isFinite(state.health) ? state.health : null;
    $('health').hidden = share === null;
    if (share !== null) {
      Motion.bar($('health').querySelector('i'), share / 100);
      $('health').querySelector('.bar').classList.toggle('is-low', share <= 35);
      Motion.count($('health').querySelector('strong'), share, (n) => `${n}%`);
    }
    for (const p of list(state.parts)) {
      const el = parts[p.id];
      if (!el) continue;
      const level = LEVELS.includes(p.level) ? p.level : 'whole', on = p.id === picked;
      for (const node of [el.line, el.group, el.card]) { node.dataset.level = level; node.toggleAttribute('data-on', on); }
      el.drop.toggleAttribute('data-on', p.bleeding === true);
      el.card.toggleAttribute('data-bleeding', p.bleeding === true);
      el.card.setAttribute('aria-pressed', on);
      if (el.sign !== level) { if (el.sign) Motion.flash(el.card.querySelector('.sign'), 'm-bump'); el.sign = level; el.card.querySelector('.sign').replaceChildren(icon(level)); }
      put(el.card.querySelector('b'), word(p.id)); put(el.card.querySelector('small'), says(p));
      put(el.card.querySelector('em span'), word('bleeding'));
      if (on) { el.line.parentNode.append(el.line); } // on top of its neighbours
    }
    const p = of(picked);
    put($('now').firstChild, state.note ? str(state.note) : word(picked));
    put($('now').lastChild, state.note ? '' : [p && says(p), p?.bleeding && word('bleeding')].filter(Boolean).join(' · '));
    $('now').toggleAttribute('data-fine', Boolean(state.note));
    for (const kind of ['bandage', 'kit']) {
      const b = tools[kind];
      put(b.querySelector('b'), word(kind));
      put(b.querySelector('small'), !count(kind) ? word('none') : kind === 'kit' ? word('kitHelp') : word(picked));
      put(b.querySelector('strong'), `${count(kind)}×`); b.querySelector('strong').title = str(state.items?.[kind]?.text);
      put(b.querySelector('kbd'), pad ? (kind === 'bandage' ? 'A' : 'X') : (kind === 'bandage' ? '1' : '2'));
      b.toggleAttribute('data-off', !can(kind)); b.setAttribute('aria-disabled', !can(kind));
    }
    const people = list(state.people), names = JSON.stringify(people);
    $('people').hidden = !people.length;
    if (shown !== names) {
      shown = names;
      $('people').lastElementChild.replaceChildren(...people.map((o) => h('button', { class: 'chip', tabindex: -1, onclick: () => tell('look', o.id) }, icon('person'), named(o.name))));
    }
    put($('people').firstElementChild, word('people'));
    foot();
  }
  function foot() {
    const keys = [['pick', pad ? '+' : '↑ ↓ ← →'], ...(list(state.people).length ? [['people', pad ? 'Y' : 'Tab']] : []), ['close', pad ? 'B' : 'Esc']];
    if (hinted !== (hinted = String(keys) + word('pick'))) $('hints').replaceChildren(...keys.map(([what, k]) => h('span', {}, h('kbd', { class: 'kbd' }, k), named(word(what)))));
  }

  // ---------------------------------------------------------------- keys, the controller, messages

  const KEYS = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Digit1: 'bandage', Numpad1: 'bandage', Enter: 'bandage', NumpadEnter: 'bandage', Digit2: 'kit', Numpad2: 'kit', Tab: 'person', Escape: 'close', Backspace: 'close' };
  const PAD = { up: 'up', down: 'down', left: 'left', right: 'right', accept: 'bandage', secondary: 'kit', tertiary: 'person', back: 'close' };
  function press(k) {
    if (k === 'up' || k === 'down') move(k === 'down' ? 1 : -1);
    else if (k === 'left' || k === 'right') move(k === 'right' ? 1 : -1, true);
    else if (k === 'person') person(1);
    else if (k === 'close') shut();
    else use(k);
  }
  addEventListener('keydown', (e) => {
    const k = KEYS[e.code];
    if (!state || !k || e.ctrlKey || e.altKey) return;
    e.preventDefault();
    if (leaving) return;
    if (e.repeat && !/^Arrow/.test(e.code)) return;
    if (pad) { pad = false; draw(); }
    press(k);
  });

  addEventListener('message', ({ data: m }) => {
    if (!m || typeof m !== 'object') return;
    if (m.close) { state = null; Motion.close(); return; }
    if (m.words) {
      words = m.words;
      document.documentElement.dir = m.dir === 'rtl' ? 'rtl' : 'ltr';
      for (const name of ['accent', 'surface']) if (HEX.test(m.theme?.[name])) document.documentElement.style.setProperty(`--${name}`, m.theme[name]);
      build();
      shown = ''; hinted = ''; leaving = false; state = m.state ?? {}; picked = worst();
      put($('title'), word('title')); put($('health').firstChild, word('health'));
      draw();
      Motion.open();
    } else if (m.state && state) { state = m.state; draw(); }
    if (m.type === 'sixm-controller' && state && !leaving && Object.hasOwn(PAD, m.action)) { if (!pad) { pad = true; draw(); } press(PAD[m.action]); }
  });
  fetch('/ready', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {});
})();
