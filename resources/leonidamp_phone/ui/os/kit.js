// The parts every app is made of. All text goes in as text. Everything here can be reached by mouse, keys and controller.
'use strict';
OS.kit = (() => {
  const NS = 'http://www.w3.org/2000/svg', arr = OS.arr;
  const text = (t) => (typeof t === 'function' ? t() : t === null || t === undefined ? '' : String(t));
  // h('div', {class, onclick, style: {'--x': 1}, dataset: {}}, ...children)
  function h(tag, props = {}, ...kids) {
    const e = document.createElement(tag);
    for (const [k, v] of Object.entries(props ?? {})) {
      if (v === null || v === undefined || v === false) continue;
      if (k.startsWith('on') && typeof v === 'function') e.addEventListener(k.slice(2), v);
      else if (k === 'style' && typeof v === 'object') for (const [p, x] of Object.entries(v)) e.style.setProperty(p, x);
      else if (k === 'dataset') Object.assign(e.dataset, v);
      else if (k === 'value' || k === 'checked') e[k] = v;
      else e.setAttribute(k, v === true ? '' : v);
    }
    if (tag === 'button' && !props?.type) e.type = 'button';
    e.append(...kids.flat(3).filter((k) => k !== null && k !== undefined && k !== false && k !== ''));
    return e;
  }
  const s = (tag, props = {}, ...kids) => { const e = document.createElementNS(NS, tag); for (const [k, v] of Object.entries(props)) if (v !== undefined && v !== false && v !== null) e.setAttribute(k, v); e.append(...kids.flat().filter(Boolean)); return e; };
  // OS.icons: name -> path data (filled, 24 x 24), or {line: path} drawn as a stroke. From shell/icons.js.
  function icon(name, cls = '') {
    const d = OS.icons?.[name] ?? OS.icons?.dot ?? 'M12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z';
    const e = s('svg', { viewBox: '0 0 24 24', class: `ic ${cls}`.trim(), 'aria-hidden': 'true' });
    e.append(typeof d === 'string' ? s('path', { d, 'fill-rule': 'evenodd' }) : s('path', { d: d.line, fill: 'none', stroke: 'currentColor', 'stroke-width': d.w ?? 1.9, 'stroke-linecap': 'square', 'stroke-linejoin': 'miter' }));
    return e;
  }
  // The tile of an app, as on the home screen. OS.tiles[id] (shell/art.js) may draw its own.
  function tile(id, cls = '') {
    const spec = OS.apps.get(id) ?? {}, e = h('span', { class: `tile ${cls}`.trim(),   });
    const own = OS.tiles?.[id] && OS.safe(OS.tiles[id]);
    if (own) e.append(own); else if (spec.image) e.append(h('img', { src: spec.image, alt: '' })); else e.append(icon(spec.icon ?? 'app'));
    return e;
  }
  const button = (label, onclick, { kind = 'soft', icon: i, wide, disabled, k } = {}) => h('button', { class: `btn ${kind}${wide ? ' wide' : ''}`, onclick, disabled, 'data-k': k ?? text(label) }, i && icon(i), h('span', {}, text(label)));
  const iconButton = (i, label, onclick, { kind = '', disabled } = {}) => h('button', { class: `icb ${kind}`.trim(), onclick, disabled, 'aria-label': text(label), 'data-k': `i-${i}` }, icon(i));
  // A button that waits for its answer: pressed once, not twice.
  function once(fn) { let busy = false; return async (e) => { if (busy) return; busy = true; const b = e?.currentTarget; b?.classList.add('busy'); try { await fn(e); } finally { busy = false; b?.classList.remove('busy'); } }; }

  // row({icon, tint, lead, title, sub, right, badge, chevron, run, danger, disabled, k, lines, swipe: {icon, label, run}})
  function row(o) {
    const lead = o.lead ?? (o.icon && h('span', { class: 'row-ic' }, icon(o.icon)));
    const kids = [lead, h('span', { class: 'row-mid' }, h('span', { class: 'row-t', dir: 'auto' }, text(o.title)), o.sub !== undefined && o.sub !== null && o.sub !== '' && h('span', { class: `row-s${o.lines === 2 ? ' two' : ''}`, dir: 'auto' }, text(o.sub))),
      o.right !== undefined && o.right !== null && h('span', { class: 'row-r' }, o.right instanceof Node ? o.right : text(o.right)), o.badge ? h('b', { class: 'count' }, o.badge > 99 ? '99+' : String(o.badge)) : null, o.chevron ?? (o.run && !o.danger && !(o.right instanceof Node)) ? icon('next', 'go') : null];
    const cls = `row${o.danger ? ' danger' : ''}${o.unread ? ' unread' : ''}`;
    return o.run ? h('button', { class: cls, onclick: o.run, disabled: o.disabled, 'data-k': o.k ?? text(o.title) }, kids) : h('div', { class: cls, 'aria-disabled': o.disabled }, kids);
  }
  // A group of rows on one card: list(rows, {title, note})
  const list = (rows, { title, note } = {}) => h('section', { class: 'group' }, title && h('h2', { class: 'group-t' }, text(title)), h('div', { class: 'card rows' }, ...arr(rows).filter(Boolean).map((r) => (r instanceof Node ? r : row(r)))), note && h('p', { class: 'note' }, text(note)));
  const card = (...kids) => h('div', { class: 'card pad' }, ...kids);
  function toggle(on, change, label) {
    const e = h('button', { class: 'switch', 'data-small': true, role: 'switch', 'aria-checked': String(!!on), 'aria-label': text(label), 'data-k': `sw-${text(label)}` }, h('i'));
    e.addEventListener('click', (ev) => { ev.stopPropagation(); const v = e.getAttribute('aria-checked') !== 'true'; e.setAttribute('aria-checked', String(v)); OS.safe(change, v, () => e.setAttribute('aria-checked', String(!v))); });
    return e;
  }
  // A row with a switch: the whole row is pressed.
  function switchRow(o) {
    const sw = toggle(o.on, o.change, o.title), r = row({ ...o, right: sw, run: () => sw.click() });
    sw.tabIndex = -1; sw.dataset.skip = '';
    return r;
  }
  function slider(value, change, { min = 0, max = 1, step = 0.01, label = '', icon: i, end } = {}) {
    const e = h('div', { class: 'slider', role: 'slider', tabindex: 0, 'aria-label': text(label), 'aria-valuemin': min, 'aria-valuemax': max, 'data-k': `sl-${text(label)}`, 'data-slide': '' }, h('i', { class: 'fill' }), i && icon(i));
    const set = (v, tell) => { value = Math.min(max, Math.max(min, Math.round(v / step) * step)); e.style.setProperty('--v', (value - min) / (max - min)); e.setAttribute('aria-valuenow', +value.toFixed(3)); if (tell) OS.safe(change, +value.toFixed(3)); };
    const at = (ev) => { const r = e.getBoundingClientRect(); set(min + ((ev.clientX - r.left) / r.width) * (max - min), true); };
    e.addEventListener('pointerdown', (ev) => { e.setPointerCapture(ev.pointerId); at(ev); e.onpointermove = at; });
    e.addEventListener('pointerup', () => { e.onpointermove = null; OS.safe(end, value); });
    e.step = (d) => { set(value + d * Math.max(step, (max - min) / 20), true); OS.safe(end, value); };
    set(value);
    return e;
  }
  // segment([{id, label}], id, change)
  function segment(list_, at, change) {
    const items = arr(list_), e = h('div', { class: 'segment', role: 'tablist', style: { '--n': items.length, '--at': Math.max(0, items.findIndex((i) => i.id === at)) } }, h('i'), ...items.map((it, n) => h('button', { role: 'tab', 'aria-selected': String(it.id === at), 'data-k': `seg-${it.id}`, onclick: (ev) => { if (ev.currentTarget.getAttribute('aria-selected') === 'true') return; for (const b of e.querySelectorAll('button')) b.setAttribute('aria-selected', String(b === ev.currentTarget)); e.style.setProperty('--at', n); OS.safe(change, it.id); } }, text(it.label))));
    return e;
  }
  // field({value, label, placeholder, max, type: 'text'|'number'|'long', change(text), enter(text), k}): .value reads it
  function field(o = {}) {
    const long = o.type === 'long', e = h(long ? 'textarea' : 'input', { class: 'field', type: long ? null : 'text', inputmode: o.type === 'number' ? 'numeric' : null, placeholder: text(o.placeholder), maxlength: o.max ?? (long ? 2000 : 200), value: o.value ?? '', rows: long ? o.rows ?? 5 : null, 'data-k': o.k ?? `f-${text(o.label ?? o.placeholder)}`, 'aria-label': text(o.label ?? o.placeholder), autocomplete: 'off', spellcheck: 'false', dir: 'auto' });
    e.addEventListener('input', () => { if (o.type === 'number') { const v = e.value.replace(/[^\d]/g, ''); if (v !== e.value) e.value = v; } OS.safe(o.change, e.value); });
    e.addEventListener('keydown', (ev) => { if (ev.key === 'Enter' && (!long || ev.ctrlKey) && o.enter) { ev.preventDefault(); OS.safe(o.enter, e.value); } });
    return o.label ? Object.assign(h('label', { class: 'labelled' }, h('span', {}, text(o.label)), e), { input: e }) : e;
  }
  const search = (change, placeholder) => { let t; const f = h('input', { class: 'find', placeholder: placeholder ?? OS.say('search'), 'aria-label': OS.say('search'), 'data-k': 'find', maxlength: 60, autocomplete: 'off', spellcheck: 'false' }); f.addEventListener('input', () => { clearTimeout(t); t = setTimeout(() => change(f.value.trim()), 120); }); return h('label', { class: 'finder' }, icon('search'), f); };
  const hue = (t) => { let n = 7; for (const c of String(t ?? '')) n = (n * 31 + c.codePointAt(0)) % 360; return n; };
  function avatar(name, { size = 44, photo, seed, icon: i } = {}) {
    const letters = String(name ?? '').trim().split(/\s+/).slice(0, 2).map((p) => [...p][0] ?? '').join('').toUpperCase();
    const e = h('span', { class: 'avatar', style: { '--s': `${size}px`, '--h': hue(seed ?? name) }, 'aria-hidden': 'true' }, i ? icon(i) : /\p{L}/u.test(letters) ? letters : icon('person'));
    if (photo) OS.picture(photo, 'thumb').then((src) => { if (src) e.replaceChildren(h('img', { src, alt: '' })); });
    return e;
  }
  const empty = (i, title, sub, action) => h('div', { class: 'empty' }, h('span', { class: 'empty-ic' }, icon(i)), h('b', {}, text(title)), sub && h('p', {}, text(sub)), action);
  const skeleton = (n = 5) => h('div', { class: 'card rows', 'aria-busy': 'true' }, ...Array.from({ length: n }, () => h('div', { class: 'row' }, h('span', { class: 'sk round' }), h('span', { class: 'row-mid' }, h('span', { class: 'sk' }), h('span', { class: 'sk short' })))));
  const pill = (t, tone = '') => h('span', { class: `pill ${tone}`.trim() }, text(t));
  // Waits for data and draws: until then bones, and when it failed the reason with a way to try again.
  async function load(into, get, draw, bones = 5) {
    const mark = (into._load = {}), wait = setTimeout(() => { if (into._load === mark) into.replaceChildren(skeleton(bones)); }, 90);
    const r = await get();
    clearTimeout(wait);
    if (into._load !== mark || !into.isConnected && !into.parentNode) return;
    into.replaceChildren();
    if (!r?.ok) into.append(empty('alert', OS.why(OS.front() ?? 'os', r), null, button(OS.say('again'), () => load(into, get, draw, bones), { icon: 'refresh' })));
    else OS.safe(draw, r.data ?? {}, into);
    OS.focus?.keep();
  }
  // chart([{v, label}], {height, kind: 'bars'|'line', format}): the last one is the accent
  function chart(points, { height = 120, kind = 'bars', format = String } = {}) {
    const list_ = arr(points), max = Math.max(1, ...list_.map((p) => p.v)), min = kind === 'line' ? Math.min(...list_.map((p) => p.v)) : 0, w = 400, y = (v) => height - 6 - ((v - min) / (max - min || 1)) * (height - 14);
    if (kind === 'bars') return h('div', { class: 'bars', style: { '--ht': `${height}px` } }, ...list_.map((p, i) => h('span', { class: i === list_.length - 1 ? 'now' : '', title: format(p.v) }, h('i', { style: { '--v': Math.max(0.02, p.v / max) } }), h('small', {}, text(p.label)))));
    const at = (i) => (list_.length < 2 ? w / 2 : (i / (list_.length - 1)) * w), d = list_.map((p, i) => `${i ? 'L' : 'M'}${at(i).toFixed(1)} ${y(p.v).toFixed(1)}`).join('');
    return s('svg', { class: 'line', viewBox: `0 0 ${w} ${height}`, preserveAspectRatio: 'none', style: `height:${height}px` }, s('path', { class: 'area', d: `${d}L${w} ${height}L0 ${height}Z` }), s('path', { class: 'stroke', d, 'vector-effect': 'non-scaling-stroke' }));
  }
  // keypad(press(key), {letters, left, right}): 0-9 and two of one's own
  const LETTERS = { 2: 'ABC', 3: 'DEF', 4: 'GHI', 5: 'JKL', 6: 'MNO', 7: 'PQRS', 8: 'TUV', 9: 'WXYZ' };
  const keypad = (press, { letters = false, left, right } = {}) => h('div', { class: 'keypad' }, ...[1, 2, 3, 4, 5, 6, 7, 8, 9, left ?? '', 0, right ?? ''].map((k) => (k === '' ? h('span') : typeof k === 'object' ? h('button', { class: 'plain', onclick: k.run, 'aria-label': k.label, 'data-k': `kp-${k.icon ?? k.label}` }, k.icon ? icon(k.icon) : k.label) : h('button', { onclick: () => press(String(k)), 'data-k': `kp-${k}` }, String(k), letters && h('small', {}, LETTERS[k] ?? '\u00a0')))));

  // ---------------------------------------------------------------- sheets, questions, short words
  const over = document.getElementById('over'), open = []; // {el, back, close}
  function close(it, value) {
    const at = open.indexOf(it);
    if (at < 0) return;
    open.splice(at, 1);
    it.el.removeAttribute('data-layer'); it.el.classList.add('leaving');
    OS.move(it.box, { transform: it.alert ? 'scale(.94)' : 'translateY(105%)', opacity: it.alert ? '0' : '1' }, { ms: 280 });
    OS.move(it.dim, { opacity: '0' }, { ms: 240 }).then(() => it.el.remove());
    if (!it.alert && !open.length) document.getElementById('screen').classList.remove('sheeted');
    it.done(value); OS.focus?.last(); OS.pageSays();
  }
  function raise(box, { alert, done, keep }) {
    const it = { box, alert, keep, done, dim: h('div', { class: 'dim', onclick: () => keep || close(it) }) };
    it.el = h('div', { class: alert ? 'over alerting' : 'over sheeting', 'data-layer': 40 + open.length }, it.dim, box);
    open.push(it); over.append(it.el);
    OS.move(it.dim, { opacity: '1' }, { from: { opacity: '0' }, ms: 260 });
    OS.move(box, { transform: 'translateY(0) scale(1)', opacity: '1' }, alert ? { from: { transform: 'scale(1.12)', opacity: '0' }, ms: 340, ease: OS.EASE.pop } : { from: { transform: 'translateY(100%)', opacity: '1' }, ms: 460 });
    if (!alert) document.getElementById('screen').classList.add('sheeted');
    OS.focus?.first(); OS.pageSays();
    return it;
  }
  // sheet({title, body(el, api), actions, tall}): api.close(value), api.update(). Resolves with the value.
  function sheet(o) {
    let it;
    const p = new Promise((done) => {
      const body = h('div', { class: 'sheet-body' }), box = h('div', { class: `sheet${o.tall ? ' tall' : ''}` }, h('i', { class: 'grab' }), h('header', {}, h('b', { dir: 'auto' }, text(o.title)), iconButton('close', OS.say('close'), () => close(it), { kind: 'round' })), body);
      const api = { el: body, box, close: (v) => close(it, v), update: () => { const y = body.scrollTop; body.replaceChildren(); OS.safe(o.body, body, api); body.scrollTop = y; OS.focus?.keep(); } };
      api.update();
      if (o.actions) box.append(h('footer', {}, ...arr(OS.safe(o.actions, api))));
      it = raise(box, { done, keep: o.keep });
      const grab = box.querySelector('header'), mark = box.querySelector('.grab');
      for (const g of [grab, mark]) OS.drag(g, { move: (dx, dy) => { box._move?.cancel(); box.style.transform = `translateY(${Math.max(0, dy)}px)`; }, end: (dx, dy, vx, vy) => { if (dy > 130 || vy > 0.6) close(it); else OS.move(box, { transform: 'translateY(0) scale(1)' }, { ms: 300 }); } });
    });
    return p;
  }
  // confirm({title, text, yes, no, danger}) -> true or false
  function confirm(o) {
    let it;
    return new Promise((done) => {
      const box = h('div', { class: 'alert', role: 'alertdialog' }, h('b', { dir: 'auto' }, text(o.title)), o.text && h('p', { dir: 'auto' }, text(o.text)), h('div', { class: 'alert-bs' }, button(o.no ?? OS.say('cancel'), () => close(it, false)), button(o.yes ?? OS.say('ok'), () => close(it, true), { kind: o.danger ? 'danger' : 'main' })));
      it = raise(box, { alert: true, done: (v) => done(v === true) });
    });
  }
  // prompt({title, text, value, placeholder, max, type}) -> text or null
  function prompt(o) {
    let it;
    return new Promise((done) => {
      const send = () => { const v = f.value.trim(); if (v || o.empty) close(it, v); else f.focus(); };
      const f = field({ ...o, label: null, enter: send, k: 'prompt' });
      const box = h('div', { class: 'alert', role: 'alertdialog' }, h('b', { dir: 'auto' }, text(o.title)), o.text && h('p', { dir: 'auto' }, text(o.text)), f, h('div', { class: 'alert-bs' }, button(OS.say('cancel'), () => close(it)), button(o.yes ?? OS.say('ok'), send, { kind: 'main' })));
      it = raise(box, { alert: true, done: (v) => done(v ?? null) });
      if (!OS.state.inHand) setTimeout(() => f.focus(), 60);
    });
  }
  // menu([{icon, label, run, danger}], title): a list from the foot
  const menu = (items, title) => { let api; return sheet({ title: title ?? '', body: (el, a) => { api = a; el.append(list(arr(items).filter(Boolean).map((i) => ({ icon: i.icon, tint: i.tint, title: i.label, sub: i.sub, right: i.right, danger: i.danger, disabled: i.disabled, chevron: false, run: () => { api.close(i.id ?? true); OS.safe(i.run); } })))); } }); };
  // amount({title, max, from, min}) -> a whole number or null: a keypad on a sheet
  function amount(o) {
    let v = '';
    return sheet({ title: o.title, body: (el, api) => { const show = h('div', { class: 'amount', 'aria-live': 'polite' }), note = h('p', { class: 'note mid' }, text(o.text)); const go = button(o.yes ?? OS.say('next'), () => api.close(Number(v)), { kind: 'main', wide: true }); const draw = () => { const n = Number(v || 0); show.textContent = OS.money(n); go.disabled = n < (o.min ?? 1) || n > (o.max ?? 1e9); show.classList.toggle('bad', n > (o.max ?? 1e9)); }; const type = (k) => { if (v.length < 9) v = (v + k).replace(/^0+/, ''); draw(); };
      el.append(show, note, keypad(type, { left: { label: '00', run: () => type('00') }, right: { icon: 'erase', label: OS.say('erase'), run: () => { v = v.slice(0, -1); draw(); } } }), go); draw(); } }).then((n) => (typeof n === 'number' ? n : null));
  }
  let gone = 0;
  function toast(t, kind = '') { const e = document.getElementById('toast'); e.replaceChildren(h('span', { class: kind }, kind === 'error' ? icon('alert') : kind === 'ok' ? icon('check') : null, text(t))); OS.move(e, { transform: 'translate(-50%,0)', opacity: '1' }, { from: { transform: 'translate(-50%,24px)', opacity: '0' }, ms: 320, ease: OS.EASE.pop }); clearTimeout(gone); gone = setTimeout(() => OS.move(e, { transform: 'translate(-50%,16px)', opacity: '0' }, { ms: 220 }), 2600); }
  Object.assign(OS, { sheet, confirm, prompt, menu, amount, toast });
  // Shell surfaces (control centre, notices, switcher, search) join here: OS.surfaces.push({isOpen, close})
  OS.surfaces = [];
  OS.overOpen = () => open.length > 0 || OS.surfaces.some((x) => x.isOpen());
  OS.backOver = () => { if (open.length) { close(open.at(-1)); return true; } const x = OS.surfaces.find((y) => y.isOpen()); if (x) { x.close(); return true; } return false; };
  OS.closeOver = () => { while (open.length) close(open.at(-1)); for (const x of OS.surfaces) if (x.isOpen()) x.close(); };
  return { h, s, text, icon, tile, button, iconButton, once, row, list, card, toggle, switchRow, slider, segment, field, search, avatar, hue, empty, skeleton, pill, load, chart, keypad };
})();
OS.addWords('os', {
  en: { back: 'Back', search: 'Search', close: 'Close', cancel: 'Cancel', ok: 'OK', next: 'Next', done: 'Done', save: 'Save', delete: 'Delete', edit: 'Edit', add: 'Add', send: 'Send', again: 'Try again', erase: 'Erase', now: 'now', minutes: '{n} min', hours: '{n} h', inSoon: 'in a moment', inMin: 'in {n} min', inHours: 'in {n} h', inDays: 'in {n} days', realTime: 'your own time', space: 'space', none: 'None',
    'why.other': 'That didn’t work. Try again.', 'why.lost': 'No connection. Try again.', 'why.timeout': 'No answer yet. Look before you try again.', 'why.missing': 'This service isn’t running.', 'why.slow': 'One moment, please.', 'why.invalid': 'Check what you entered.', 'why.no_phone': 'You need your phone and free hands.', 'why.not_enough_money': 'Not enough money.', 'why.storage': 'Phone storage doesn’t answer.', 'why.full': 'There is no room for more.', 'why.not_found': 'Not found.', 'why.not_allowed': 'You can’t do that.' },
  fr: { back: 'Retour', search: 'Rechercher', close: 'Fermer', cancel: 'Annuler', ok: 'OK', next: 'Suivant', done: 'Terminé', save: 'Enregistrer', delete: 'Supprimer', edit: 'Modifier', add: 'Ajouter', send: 'Envoyer', again: 'Réessayer', erase: 'Effacer', now: 'à l’instant', minutes: '{n} min', hours: '{n} h', inSoon: 'dans un instant', inMin: 'dans {n} min', inHours: 'dans {n} h', inDays: 'dans {n} jours', realTime: 'votre heure à vous', space: 'espace', none: 'Aucun',
    'why.other': 'Ça n’a pas marché. Réessayez.', 'why.lost': 'Pas de connexion. Réessayez.', 'why.timeout': 'Pas encore de réponse. Regardez avant de réessayer.', 'why.missing': 'Ce service ne tourne pas.', 'why.slow': 'Un instant, s’il vous plaît.', 'why.invalid': 'Vérifiez votre saisie.', 'why.no_phone': 'Il vous faut votre téléphone et les mains libres.', 'why.not_enough_money': 'Pas assez d’argent.', 'why.storage': 'La mémoire du téléphone ne répond pas.', 'why.full': 'Il n’y a plus de place.', 'why.not_found': 'Introuvable.', 'why.not_allowed': 'Vous ne pouvez pas faire ça.' },
});
