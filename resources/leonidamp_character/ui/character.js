// The screen where a character gets a face. It knows nothing of the game: the Luau side says what there is
// to choose, and hears what was chosen.
//
// To the page:    {action: 'open', catalogue, look, name, sub, strings, theme, ready}
//                 {action: 'stock', parts: {part: text}}   the choices, in as many messages as it takes, before 'open':
//                   'id;colour;tag' one after the other with '|' between, 'id id id' for the colours of a style
//                 {action: 'look', look, waiting}   what the character wears now; waiting: a part being made
//                 {action: 'note', text}   said above the button, for a few seconds
//                 {action: 'close'}
//                 leave: the label of a way out without a change; pay: 'Pay {price}', in a shop, where parts have {price}
// From the page:  leave {}   change {look, part}   turn {by}   zoom {by}   focus {on, light, side}   before {on}   done {look}
//
// catalogue: [{id, label, icon, focus, light, parts: [{id, label, kind, none, side, options}]}]
//   light: shown in light clothes, for the skin to be seen    side: how far to turn them, in degrees
//   kind 'tiles': options {id, label, thumb, tag}    'tones': {id, color}    'steps': {id}, in order
//   An option of 'tiles' may have {all: [ids]}: the colours of one style, its own id first.
//   A part of kind 'tones' after a 'tiles' one is its colour. A part may have {sheet: {src, cols, rows}}: one
//   picture with all its thumbnails, and then each option {at}: which one is its own, from 0.
// look: {part id: option id}; a part left out wears nothing.
'use strict';

(() => {
  const $ = (id) => document.getElementById(id);
  const STRINGS = {
    all: 'All', none: 'None', undo: 'Undo', random: 'Random', before: 'Before', done: 'Done', random_this: 'Random {what}',
    turn: 'Turn', zoom: 'Zoom', drag: 'Drag', wheel: 'Wheel', shaping: 'Shaping the face', coloring: 'Putting the colour on', choose: 'Choose', step: '{n} of {max}',
    less: 'Less', more: 'More', variant: 'Colour', natural: 'Natural', tag_young: 'Young', tag_adult: 'Adult', tag_old: 'Older', title: 'New character',
  };
  let s = STRINGS, stock = {}, catalogue = [], look = {}, first = {}, past = [], waiting = null;
  let cat = null, tab = null, tag = null, open = false, focus = null, extra, pay = null, ready = '', way = 1;

  const t = (key, vars = {}) => (s[key] ?? key).replace(/\{(\w+)\}/g, (all, name) => vars[name] ?? all);
  const list = (value) => (Array.isArray(value) ? value.filter((v) => v && typeof v === 'object') : []); // Luau's empty table is {}
  const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : null;
  function tell(name, body) {
    if (resource) fetch(`https://${resource}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }).catch(() => {});
    else window.dispatchEvent(new CustomEvent('told', { detail: { name, body } }));
  }

  function h(tag_, props = {}, ...kids) {
    const el = document.createElement(tag_);
    for (const [k, v] of Object.entries(props)) {
      if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (v === true) el.setAttribute(k, '');
      else if (v !== false && v !== null && v !== undefined) el.setAttribute(k, v);
    }
    el.append(...kids.flat().filter((k) => k !== null && k !== undefined && k !== false));
    return el;
  }
  function icon(name) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', '0 0 24 24'); svg.setAttribute('class', 'icon'); svg.setAttribute('aria-hidden', 'true');
    const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    path.setAttribute('d', ICONS[name] ?? ICONS.face); path.setAttribute('fill-rule', 'evenodd');
    svg.append(path);
    return svg;
  }
  const HEX = /^#[0-9a-f]{6}$/i;
  function painted(el, color) { el.style.setProperty('--c', HEX.test(color) ? color : 'var(--muted)'); return el; } // never into the markup

  // Pick the more legible foreground using the same sRGB contrast rule as the core UI.
  function foreground(hex) {
    const [r, g, b] = [1, 3, 5].map((i) => {
      const v = parseInt(hex.slice(i, i + 2), 16) / 255;
      return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b + 0.05 > Math.sqrt(0.0525) ? 'black' : 'var(--white)';
  }
  function applyTheme(theme) {
    const root = document.documentElement;
    for (const name of ['accent', 'surface']) {
      const value = theme?.[name];
      // Empty values restore the shared skin when a persistent page is opened again.
      const color = typeof value === 'string' && HEX.test(value) ? value : '';
      root.style.setProperty(`--${name}`, color);
      root.style.setProperty(`--on-${name}`, color && foreground(color));
    }
    root.toggleAttribute('data-surface', Boolean(root.style.getPropertyValue('--surface')));
  }

  const mains = (c) => c.parts.filter((p, i) => !colourOf(c, i));
  const colourOf = (c, i) => c.parts[i].kind === 'tones' && i > 0 && c.parts[i - 1].kind === 'tiles';
  const colour = (c, part) => { const i = c.parts.indexOf(part) + 1; return c.parts[i] && colourOf(c, i) ? c.parts[i] : null; };
  const has = (o, id) => o.id === id || Boolean(o.all?.includes(id));
  const option = (part) => part.options.find((o) => has(o, look[part.id])) ?? null;
  const money = (n) => '$' + n.toLocaleString('en-US');
  const label = (part, o) => o.label || `${part.options.indexOf(o) + 1}`;

  // ---------------------------------------------------------------- changes

  function set(changes, part) {
    const next = { ...look };
    for (const [k, v] of Object.entries(changes)) { if (v === null) delete next[k]; else next[k] = v; }
    if (JSON.stringify(next) === JSON.stringify(look)) return;
    past.push(look);
    if (past.length > 60) past.shift();
    look = next;
    tell('change', { look, part });
    paint();
  }
  function undo() {
    if (!past.length) return;
    look = past.pop();
    tell('change', { look, part: null });
    paint();
  }
  // Someone plausible, not a circus: what can be left out mostly is.
  function random(cats) {
    const changes = {};
    for (const c of cats) for (const p of c.parts) {
      if (!p.options.length || p.random === false) continue;
      const o = p.options[Math.floor(Math.random() * p.options.length)], ids = o.all ?? [o.id];
      changes[p.id] = p.none && Math.random() < 0.6 ? null : ids[Math.floor(Math.random() * ids.length)];
    }
    set(changes, null);
  }

  // ---------------------------------------------------------------- drawing

  function choice(part, o, extra) {
    const on = () => (o ? has(o, look[part.id]) : look[part.id] === undefined);
    const b = extra(h('button', { 'aria-pressed': 'false', title: o ? label(part, o) : t('none'), onclick: () => set({ [part.id]: o ? o.id : null }, part.id) }));
    b.sync = () => { b.setAttribute('aria-pressed', String(on())); b.toggleAttribute('data-waiting', Boolean(waiting === part.id && on())); };
    b.sync();
    return b;
  }
  // Boxes of one size in columns, and the one mark that slides to the chosen one.
  function grid(cls, cols, kids, chosen = 'aria-pressed') {
    const mark = h('i', { class: 'mark' }), el = h('div', { class: `grid ${cls}` }, kids, mark);
    el.style.setProperty('--cols', cols);
    el.sync = () => {
      for (const b of kids) b.sync?.();
      const at = kids.findIndex((b) => b.getAttribute?.(chosen) === 'true');
      mark.hidden = at < 0;
      if (at < 0) return;
      mark.style.setProperty('--x', at % cols);
      mark.style.setProperty('--y', Math.floor(at / cols));
    };
    el.sync();
    return el;
  }
  function piece({ src, cols, rows }, at) {
    const el = h('i', { class: 'thumb' });
    el.style.backgroundImage = `url("${encodeURI(String(src))}")`;
    el.style.backgroundSize = `${cols * 100}% ${rows * 100}%`;
    el.style.backgroundPosition = `${cols > 1 ? (at % cols) / (cols - 1) * 100 : 0}% ${rows > 1 ? Math.floor(at / cols) / (rows - 1) * 100 : 0}%`;
    return el;
  }
  const tile = (part, o) => choice(part, o, (b) => {
    b.className = 'tile';
    if (part.sheet && Number.isInteger(o?.at)) b.append(piece(part.sheet, o.at));
    else if (o?.thumb) b.append(h('img', { src: o.thumb, alt: '', decoding: 'async', loading: 'lazy', draggable: 'false', onerror: (e) => e.target.replaceWith(icon(cat.icon)) }));
    else b.append(icon(o ? cat.icon : 'none'));
    b.append(h('span', { class: 'name' }, o ? label(part, o) : t('none')));
    return b;
  });
  const tones = (part, cols) => grid('tones', cols, part.options.map((o) => choice(part, o, (b) => {
    b.className = 'tone'; b.setAttribute('aria-label', label(part, o)); return painted(b, o.color);
  })));

  function measure(part) {
    const all = part.options, last = Math.max(1, all.length - 1);
    const at = () => all.findIndex((o) => o.id === look[part.id]);
    const go = (i) => set({ [part.id]: all[Math.max(0, Math.min(all.length - 1, i))].id }, part.id);
    const by = (n) => go(at() < 0 ? Math.floor(all.length / 2) : at() + n); // from its natural size: the middle
    const steps = h('div', { class: 'steps', role: 'slider', tabindex: '0', 'aria-label': part.label, 'aria-valuemin': 1, 'aria-valuemax': all.length },
      h('div', { class: 'line' }, h('i', { class: 'ticks' }, all.length > 16 ? null : all.map(() => h('b'))), h('i', { class: 'rule' }), h('i', { class: 'fill' }), h('i', { class: 'knob' })));
    const flow = () => (getComputedStyle(steps).direction === 'rtl' ? -1 : 1);
    let held = null;
    const pick = (e) => { const p = (e.clientX - held.left) / held.width; go(Math.round((held.flow < 0 ? 1 - p : p) * last)); };
    steps.addEventListener('pointerdown', (e) => { const { left, width } = steps.firstChild.getBoundingClientRect(); held = { left, width, flow: flow() }; steps.setPointerCapture(e.pointerId); pick(e); });
    steps.addEventListener('pointermove', (e) => { if (held) pick(e); });
    for (const end of ['pointerup', 'pointercancel']) steps.addEventListener(end, () => { held = null; });
    steps.addEventListener('keydown', (e) => {
      const n = { ArrowRight: flow(), ArrowLeft: -flow(), ArrowUp: 1, ArrowDown: -1 }[e.key];
      if (n) by(n); else if (e.key === 'Home') go(0); else if (e.key === 'End') go(all.length - 1); else return;
      e.preventDefault();
    });
    const top = h('div', { class: 'top' }, h('span', { class: 'what' }, part.label));
    const nudge = (n, name, words) => h('button', { class: 'nudge', title: words, 'aria-label': `${part.label}: ${words}`, onclick: () => by(n) }, icon(name));
    const el = h('div', { class: 'measure' }, top, nudge(-1, 'less', part.less || t('less')), steps, nudge(1, 'more', part.more || t('more')));
    let shown;
    el.sync = () => {
      const now = at();
      if (now === shown) return;
      const words = now < 0 ? t('natural') : t('step', { n: now + 1, max: all.length });
      const free = part.none && now >= 0; // back to what weight and muscle make
      if (shown === undefined || free !== (shown >= 0 && part.none)) {
        if (top.children[1]) top.children[1].remove();
        top.append(free ? h('button', { class: 'value', title: t('natural'), 'aria-label': `${part.label}: ${t('natural')}`, onclick: () => { set({ [part.id]: null }, part.id); steps.focus({ focusVisible: false }); } }, h('span'), icon('undo')) : h('span', { class: 'value' }, h('span')));
      }
      top.children[1].firstChild.textContent = words;
      steps.setAttribute('aria-valuetext', words);
      if (now < 0) steps.removeAttribute('aria-valuenow'); else { steps.setAttribute('aria-valuenow', now + 1); Motion.bar(steps, now / last); }
      el.toggleAttribute('data-natural', now < 0);
      shown = now;
    };
    el.sync();
    return el;
  }

  // What a part is now: its number or name, and its colour.
  function worn(c, p) {
    const o = option(p), col = colour(c, p), dot = o && (p.kind === 'tones' ? o.color : col && option(col)?.color);
    return [p.kind === 'tones' ? null : o ? label(p, o) : t('none'), dot ? painted(h('i', { class: 'dot' }), dot) : null].filter(Boolean);
  }
  // A place with many parts says how many are worn.
  function summary(c) {
    const ms = mains(c);
    if (ms.every((p) => p.kind === 'steps')) return [];
    if (!c.short && ms.length < 3) return worn(c, ms[0]);
    return [String(ms.filter((p) => look[p.id] !== undefined).length || t('none'))];
  }

  function show(c, part) {
    const moved = c !== cat;
    way = cat && catalogue.indexOf(c) < catalogue.indexOf(cat) || !moved && mains(c).indexOf(part) < mains(c).indexOf(tab) ? -1 : 1;
    cat = c;
    const ms = mains(c);
    const stepped = ms.length > 0 && ms.every((p) => p.kind === 'steps');
    tab = part && ms.includes(part) ? part : ms[0];
    tag = null;
    $('title').firstElementChild.textContent = c.label;
    if (moved) {
      const cols = [1, 2, 4].includes(ms.length) ? 2 : 3, empty = -ms.length % cols + cols;
      const cells = ms.map((p) => {
        const b = h('button', { role: 'tab', onclick: () => show(c, p) }, h('span', { class: 'what', title: p.label }, p.label), h('span', { class: 'now' }));
        b.sync = () => { b.setAttribute('aria-selected', String(p === tab)); b.lastChild.replaceChildren(...worn(c, p)); };
        return b;
      });
      const rest = h('i', { class: 'rest' });
      rest.style.gridColumnStart = `span ${empty}`;
      $('tabs').replaceChildren(...(stepped || ms.length < 2 ? [] : [grid('', cols, [...cells, ...(empty < cols ? [rest] : [])], 'aria-selected')]));
    }
    $('price').hidden = !tab.price || stepped;
    $('price').textContent = tab.price ? money(tab.price) : '';
    const on = (!stepped && tab.focus) || c.focus || 'face';
    const now = `${on} ${Boolean(c.light)} ${tab.side || 0}`;
    if (moved || now !== focus) tell('focus', { on, light: Boolean(c.light), side: tab.side || 0 });
    focus = now;
    fill(stepped ? ms : null);
    extra = undefined;
    extras(stepped);
    sync();
  }

  // New choices come from the side their name stands at.
  function swap(el) {
    if ($('creator').classList.contains('is-open') && !Motion.reduced()) { el.style.setProperty('--dir', way); el.classList.add('m-swap'); }
    return el;
  }
  function fill(measures) {
    const box = $('scroll');
    box.scrollTop = 0;
    if (measures) {
      $('chips').replaceChildren();
      box.replaceChildren(swap(h('div', { class: 'measures' }, measures.map(measure))));
      return;
    }
    const tags = ['young', 'adult', 'old', ...new Set(tab.options.map((o) => o.tag))].filter((x, i, all) => x && all.indexOf(x) === i && tab.options.some((o) => o.tag === x));
    const shown = tab.options.filter((o) => !tag || o.tag === tag);
    $('chips').replaceChildren(...(tags.length < 2 ? [] : [null, ...tags].map((x) => h('button', { class: 'chip', 'aria-pressed': String(x === tag), onclick: () => { tag = x; fill(null); $('chips').children[[null, ...tags].indexOf(x)].focus({ focusVisible: false }); } },
      x ? t(`tag_${x}`) : t('all'), h('small', {}, String(x ? tab.options.filter((o) => o.tag === x).length : tab.options.length))))));
    box.replaceChildren(swap(tab.kind === 'tones' ? tones(tab, 6) : grid('tiles', 4, [...(tab.none ? [tile(tab, null)] : []), ...shown.map((o) => tile(tab, o))])));
    const at = box.querySelector('[aria-pressed="true"]');
    if (at) box.scrollTop = Math.max(0, at.offsetTop - box.clientHeight / 2);
  }

  // Under the tiles: the colours a hair or a beard can have, or those of the style that is worn.
  function extras(stepped) {
    const col = !stepped && tab && colour(cat, tab), o = !stepped && tab?.kind === 'tiles' ? option(tab) : null;
    const now = col ? col.id : o?.all?.length > 1 ? `${tab.id} ${o.id}` : null;
    if (now === extra) return;
    extra = now;
    $('extras').replaceChildren(...(col ? [h('div', { class: 'extra' }, h('div', { class: 'what' }, col.label), tones(col, 11))]
      : now ? [h('div', { class: 'extra' }, measure({ id: tab.id, label: t('variant'), options: o.all.map((id) => ({ id })), bare: true }))] : []));
  }

  function sync() {
    for (const el of document.querySelectorAll('#dock .grid, #dock .measure')) el.sync?.();
    const o = tab && tab.kind !== 'steps' ? option(tab) : null;
    $('count').textContent = !tab || tab.kind === 'steps' ? '' : o ? t('step', { n: tab.options.indexOf(o) + 1, max: tab.options.length }) : String(tab.options.length);
  }

  function paint() {
    if (cat) extras(mains(cat).every((p) => p.kind === 'steps'));
    sync();
    $('undo').disabled = !past.length;
    $('wait').hidden = !waiting;
    $('wait').textContent = t(/color$/.test(waiting ?? '') ? 'coloring' : 'shaping');
    $('done').disabled = Boolean(waiting);
    if (pay) {
      const total = catalogue.flatMap((c) => c.parts).reduce((sum, p) => sum + (p.price && look[p.id] !== undefined && look[p.id] !== first[p.id] ? p.price : 0), 0);
      const same = JSON.stringify(look) === JSON.stringify(first);
      const button = $('done');
      if (total) {
        if (!button.firstElementChild) button.replaceChildren(h('span')); // a new one: it counts from this sum
        Motion.count(button.firstElementChild, total, (n) => pay.replace('{price}', money(n)));
      } else button.textContent = same ? ready : t('done');
      $('done').onclick = () => (same ? tell('leave', {}) : tell('done', { look }));
    }
  }

  // ---------------------------------------------------------------- the character: turn, come closer

  const stage = $('stage');
  let turning = null, turned = 0, queued = false;
  stage.addEventListener('pointerdown', (e) => { turning = e.clientX; stage.setPointerCapture(e.pointerId); stage.classList.add('turning'); });
  stage.addEventListener('pointermove', (e) => {
    if (turning === null) return;
    turned += (e.clientX - turning) / window.innerHeight * 240; // degrees
    turning = e.clientX;
    if (!queued) { queued = true; setTimeout(() => { queued = false; tell('turn', { by: turned }); turned = 0; }, 33); }
  });
  for (const end of ['pointerup', 'pointercancel']) stage.addEventListener(end, () => { turning = null; stage.classList.remove('turning'); });
  stage.addEventListener('wheel', (e) => tell('zoom', { by: Math.sign(e.deltaY) }), { passive: true });

  function before(on) {
    if ($('creator').hasAttribute('data-before') === on) return;
    $('creator').toggleAttribute('data-before', on);
    $('before').toggleAttribute('data-held', on);
    tell('before', { on });
  }
  addEventListener('pointerup', () => before(false));
  addEventListener('blur', () => before(false));
  addEventListener('keydown', (e) => { if (open && !e.repeat && e.key === 'Escape' && !$('leave').hidden) { e.preventDefault(); tell('leave', {}); } });
  addEventListener('keydown', (e) => { if (open && e.ctrlKey && e.key.toLowerCase() === 'z') { e.preventDefault(); undo(); } });

  // ---------------------------------------------------------------- messages

  // One left out keeps its place, so that the others keep their picture.
  const unpack = (text) => text.split('|').map((x, at) => {
    const [ids, color, tag] = x.split(';'), all = ids.split(' ');
    return ids && { id: all[0], at, color: color || undefined, tag: tag || undefined, all: all.length > 1 ? all : undefined };
  }).filter(Boolean);

  let noted = 0;
  function note(text) {
    clearTimeout(noted);
    $('note').textContent = text || ''; $('note').hidden = !text;
    if (text) noted = setTimeout(note, 5000);
  }

  function start(m) {
    note('');
    s = { ...STRINGS, ...(m.strings && typeof m.strings === 'object' ? m.strings : {}) };
    catalogue = list(m.catalogue).map((c) => ({ ...c, parts: list(c.parts).map((p) => ({ ...p, options: p.options ? list(p.options) : unpack(stock[p.id] ?? '') })).filter((p) => p.options.length) })).filter((c) => c.parts.length);
    stock = {};
    look = { ...(m.look ?? {}) }; first = { ...look }; past = []; waiting = null; cat = null;
    if (!catalogue.length) return;
    applyTheme(m.theme);
    $('who').textContent = m.name || t('title');
    $('sub').textContent = m.sub || '';
    $('rail').replaceChildren(grid('', 1, catalogue.map((c, i) => {
      const b = Motion.item(h('button', { 'data-id': c.id, onclick: () => show(c) }, icon(c.icon), h('span', { class: 'what' }, c.label), h('span', { class: 'now' })), i);
      b.sync = () => {
        b.setAttribute('aria-current', String(c === cat));
        b.toggleAttribute('data-changed', c.parts.some((p) => look[p.id] !== first[p.id]));
        b.lastChild.replaceChildren(...summary(c));
      };
      return b;
    }), 'aria-current'));
    $('tools').replaceChildren(
      h('button', { id: 'undo', onclick: undo }, icon('undo'), t('undo')),
      h('button', { id: 'random', title: t('random'), onclick: (e) => random(e.shiftKey && cat ? [cat] : catalogue.filter((c) => c.random !== false)) }, icon('dice'), t('random')),
      h('button', { id: 'before', onpointerdown: () => before(true) }, icon('before'), t('before')));
    $('done').textContent = m.ready || t('done');
    pay = m.pay || null; ready = m.ready || t('done');
    $('done').onclick = () => tell('done', { look });
    $('leave').hidden = !m.leave; $('leave').textContent = m.leave || ''; $('leave').onclick = () => tell('leave', {});
    const hint = (key, words) => h('span', {}, h('kbd', { class: 'kbd' }, key), words);
    $('hints').replaceChildren(hint(t('drag'), t('turn')), hint(t('wheel'), t('zoom')), hint('Ctrl Z', t('undo')), m.leave ? hint('Esc', m.leave) : '');
    $('creator').hidden = false;
    open = true;
    Motion.open(); // before the choices: they scroll to the chosen one
    show(catalogue[0]);
    paint();
  }

  addEventListener('message', (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object') return;
    if (m.action === 'open') start(m);
    else if (m.action === 'note' && open) note(m.text);
    else if (m.action === 'stock') Object.assign(stock, m.parts);
    else if (m.action === 'close') { open = false; before(false); Motion.close(() => { if (!open) $('creator').hidden = true; }); }
    else if (m.action === 'look' && open) {
      if (m.look && typeof m.look === 'object') look = { ...m.look };
      waiting = m.waiting || null;
      paint();
    }
  });

  if (!resource && new URLSearchParams(location.search).has('demo')) document.head.append(h('script', { src: 'demo.js' }));
})();
