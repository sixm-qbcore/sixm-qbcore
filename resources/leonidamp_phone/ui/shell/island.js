// The island around the camera: what goes on now (a call, a timer, a ride, music), notices as they come, and a quiet word
// beside the game while the phone is away. Square: two halves slide apart, a plate comes out of them: only transform and opacity
// move. What a spec takes: OS.island.show({id, kind, app, icon, tint, name, photo, left, right, title, text, progress, until,
// since, ring, actions: [{icon, label, kind, run | ask: [app, op, data]}], open}).
'use strict';
OS.island = (() => {
  const K = OS.kit, { h, s, icon } = K, state = OS.state, root = document.getElementById('island');
  const REST = 40, WIDE = 116, PIECE = 84, SPLIT = 94, CARD = 472, HIGH = 26, ASIDE = -18; // ASIDE: the pill makes room for the second one's dot
  const slotL = h('span', { class: 'isl-slot' }), slotR = h('span', { class: 'isl-slot end' });
  const left = h('span', { class: 'isl-half' }, slotL), right = h('span', { class: 'isl-half r' }, slotR), dot = h('button', { class: 'isl-dot', 'data-skip': '', hidden: true });
  const pill = h('div', { class: 'isl' }, dot, h('span', { class: 'isl-mid' }), left, right, h('i', { class: 'isl-cam' })), card = h('div', { class: 'isl-card', role: 'status', hidden: true });
  root.append(pill, card);
  const peek = h('div', { id: 'peek', hidden: true, 'aria-live': 'polite' });
  document.body.append(peek);

  const items = new Map(); // id -> spec, the newest last
  const queue = []; // notices that wait for their banner
  let banner = null, opened = null, half = REST, gone = 0, over = false, main = null, second = null, cardOf = null;

  // ---------------------------------------------------------------- words of a notice and of an activity
  const words = (d) => ({ ...d, title: d.title ?? (d.titleKey ? OS.sayIn(d.app, d.titleKey, d.fields) : OS.appName(d.app)), text: d.text ?? (d.textKey ? OS.sayIn(d.app, d.textKey, d.fields) : '') });
  const two = (n) => String(n).padStart(2, '0');
  const span = (t) => { t = Math.max(0, Math.round(t)); return t >= 3600 ? `${Math.floor(t / 3600)}:${two(Math.floor(t / 60) % 60)}:${two(t % 60)}` : `${Math.floor(t / 60)}:${two(t % 60)}`; };
  const clockOf = (x) => (x.until ? span(x.until - OS.now()) : x.since ? span(OS.now() - x.since) : null);
  const iconOf = (x) => x.icon ?? (x.kind === 'call' ? 'phone' : x.kind === 'music' ? 'music' : x.kind === 'timer' ? 'timer' : OS.apps.get(x.app)?.icon ?? 'dot');
  const face = (x, size) => (x.name || x.photo ? K.avatar(x.name, { size, photo: x.photo }) : h('span', { class: 'isl-ic', style: { '--s': `${size}px` } }, icon(iconOf(x))));
  const ring = (p) => { const e = s('svg', { viewBox: '0 0 24 24', class: 'isl-ring' }, s('circle', { cx: 12, cy: 12, r: 9 }), s('circle', { cx: 12, cy: 12, r: 9, class: 'p', pathLength: 100, 'stroke-dasharray': `${Math.round(Math.min(1, Math.max(0, p)) * 100)} 100` })); return e; };
  const waves = () => h('span', { class: 'isl-waves' }, h('i'), h('i'), h('i'), h('i'));
  const target = (x) => { const o = x.open ?? x.app; return typeof o === 'function' ? o : typeof o === 'string' ? () => OS.go(o, x.params) : o?.app ? () => OS.go(o.app, o.params) : null; };
  const targetApp = (x) => (typeof x.open === 'string' ? x.open : x.open?.app ?? x.app);
  const rings = (x) => x.ring === true;

  // ---------------------------------------------------------------- at rest and with something going on
  // What is in front already isn't said twice. A call goes before everything else.
  function shown() {
    const list = [...items.values()].filter((x) => rings(x) || !(targetApp(x) && targetApp(x) === OS.front() && !state.locked)).reverse();
    return list.sort((a, b) => (b.kind === 'call') - (a.kind === 'call'));
  }
  const slide = (e, x, more = '') => OS.move(e, { transform: `translateX(${x.toFixed(1)}px)${more}` }, { ms: 380, ease: OS.EASE.glide });
  function fill(x) {
    const right_ = x.right ?? clockOf(x);
    slotL.replaceChildren(face(x, 18), ...(x.left ? [h('b', { dir: 'auto' }, K.text(x.left))] : []));
    slotR.replaceChildren(...(right_ !== null && right_ !== undefined && right_ !== '' ? [h('b', { class: 'num' }, K.text(right_))] : x.progress !== undefined && x.progress !== null ? [ring(x.progress)] : x.kind === 'music' ? [waves()] : [h('i', { class: 'isl-live' })]));
  }
  function base() {
    const list = shown(), was = main;
    main = list[0] ?? null; second = list[1] ?? null;
    let to = REST;
    if (main) { fill(main); for (const e of [slotL, slotR]) e.querySelector('b')?.classList.remove('gone');
      // A word is never cut: what doesn't fit isn't there, and the picture and the number stand for it.
      const room = (second ? SPLIT : WIDE) - 14; if (slotL.scrollWidth > room) slotL.querySelector('b')?.classList.add('gone'); if (slotR.scrollWidth > room) slotR.querySelector('b')?.classList.add('gone');
      const need = Math.max(slotL.scrollWidth, slotR.scrollWidth) + 16; to = Math.min(second ? SPLIT : WIDE, Math.max(REST + 22, need)); }
    pill.classList.toggle('live', !!main);
    if (to !== half || (!!second) !== !dot.hidden) {
      half = to;
      slide(left, -half); slide(right, half - PIECE); slide(pill, second ? ASIDE : 0);
      if (second) { dot.hidden = false; slide(dot, half + 6, ' scale(1)'); } else if (!dot.hidden) OS.move(dot, { transform: `translateX(${half - 30}px) scale(.6)` }, { ms: 300 }).then(() => { if (!second) dot.hidden = true; });
    } else if (main && !was) bump();
    if (second) dot.replaceChildren(face(second, 18));
  }
  const bump = () => OS.move(pill, { transform: `translateX(${second ? ASIDE : 0}px) scale(1)` }, { from: { transform: `translateX(${second ? ASIDE : 0}px) scale(1.05,1.08)` }, ms: 260, ease: OS.EASE.out });

  // ---------------------------------------------------------------- the card
  function act(a) {
    return K.once(async () => {
      if (a.run) return void (await a.run());
      const r = a.ask && (await OS.ask(a.ask[0], a.ask[1], a.ask[2] ?? {}));
      if (r && !r.ok) OS.toast(OS.why(a.ask[0], r), 'error');
    });
  }
  function drawSpec(x) {
    const acts = OS.arr(x.actions).slice(0, 3), t = clockOf(x), right_ = t ?? x.right;
    const go = target(x);
    return [h('button', { class: 'isl-main', 'data-k': 'isl-open', onclick: () => { fold(); go?.(); } }, face(x, 46), h('span', { class: 'isl-words' }, h('b', { dir: 'auto' }, K.text(x.title ?? x.name ?? x.left ?? OS.appName(x.app))), h('span', { dir: 'auto' }, K.text(x.text ?? (x.app ? OS.appName(x.app) : '')))),
      right_ !== null && right_ !== undefined && right_ !== '' ? h('span', { class: `isl-big num${t ? '' : ' s'}` }, K.text(right_)) : x.kind === 'music' ? waves() : null),
    x.progress !== undefined && x.progress !== null ? h('div', { class: 'isl-bar' }, h('i', { style: { '--v': Math.min(1, Math.max(0, x.progress)) } })) : null,
    acts.length ? h('div', { class: `isl-acts n${acts.length}` }, ...acts.map((a, n) => h('button', { class: `isl-act ${a.kind ?? ''}`, 'data-k': `isl-${n}`, 'data-first': a.kind === 'ok' ? '' : null, 'aria-label': K.text(a.label), onclick: act(a) }, icon(a.icon ?? 'dot'), h('span', {}, K.text(a.label))))) : null].filter(Boolean);
  }
  function drawBanner(d) {
    return [h('button', { class: 'isl-main', 'data-skip': '', onclick: () => press(d) }, K.tile(d.app, 'mid'), h('span', { class: 'isl-words' }, h('small', {}, h('span', { dir: 'auto' }, OS.appName(d.app)), h('span', {}, OS.say('now'))), h('b', { dir: 'auto' }, K.text(d.title)), d.text ? h('span', { class: 'two', dir: 'auto' }, K.text(d.text)) : null))];
  }
  // Grows out of the pill, and back into it.
  const seed = () => `translateY(4px) scale(${((half * 2) / CARD).toFixed(3)},${(HIGH / Math.max(60, card.offsetHeight)).toFixed(3)})`;
  function grow(of, kids, layer) {
    const fresh = card.hidden || card.classList.contains('leaving'), before = fresh ? 0 : card.offsetHeight, inner = h('div', { class: 'isl-in' }, ...kids);
    cardOf = of;
    card.hidden = false; card.classList.remove('leaving'); card.replaceChildren(inner);
    if (layer) card.dataset.layer = '70'; else card.removeAttribute('data-layer');
    if (fresh) {
      OS.move(card, { transform: 'translateY(0) scale(1)', opacity: '1' }, { from: { transform: seed(), opacity: '1' }, ms: 360, ease: OS.EASE.glide });
      OS.move(inner, { opacity: '1', transform: 'translateY(0)' }, { from: { opacity: '0', transform: 'translateY(-8px)' }, ms: 240, delay: 70, ease: OS.EASE.out });
    } else {
      OS.move(card, { transform: 'translateY(0) scale(1)', opacity: '1' }, { from: { transform: `translateY(0) scale(1,${(before / Math.max(1, card.offsetHeight)).toFixed(3)})`, opacity: '1' }, ms: 380 });
      OS.move(inner, { opacity: '1' }, { from: { opacity: '0' }, ms: 220 });
    }
    pill.classList.add('under');
  }
  function shrink() {
    if (card.hidden || card.classList.contains('leaving')) return;
    const had = card.dataset.layer;
    card.classList.add('leaving'); card.removeAttribute('data-layer'); cardOf = null;
    OS.move(card.firstChild, { opacity: '0' }, { ms: 100, ease: OS.EASE.out });
    OS.move(card, { transform: seed(), opacity: '1' }, { ms: 260 }).then((all) => { if (all !== false && card.classList.contains('leaving')) { card.hidden = true; card.classList.remove('leaving'); } });
    setTimeout(() => { if (!cardOf) pill.classList.remove('under'); }, OS.reduced() ? 0 : 150);
    if (had) OS.focus?.last();
  }
  function draw() {
    base();
    if (!state.open) { card.hidden = true; card.classList.remove('leaving'); card.removeAttribute('data-layer'); cardOf = null; pill.classList.remove('under'); return; }
    const x = opened && items.get(opened);
    if (x) { if (cardOf === x) return; grow(x, drawSpec(x), true); OS.focus?.first(); } else if (banner) { if (cardOf !== banner) grow(banner, drawBanner(banner), false); } else shrink();
  }
  function unfold(id) { if (!items.has(id)) return; opened = id; draw(); OS.pageSays(); }
  function fold() { if (!opened) return; opened = null; draw(); OS.pageSays(); }

  // ---------------------------------------------------------------- notices
  function nextBanner() {
    clearTimeout(gone);
    banner = opened ? null : queue.shift() ?? null;
    if (banner) gone = setTimeout(waitOut, 4800);
    draw();
  }
  function waitOut() { if (over) { gone = setTimeout(waitOut, 900); return; } nextBanner(); }
  function press(d) { if (banner === d) nextBanner(); OS.fire('notice:open', d); if (OS.apps.has(d.app)) OS.go(d.app, d.params); }
  function notify(raw) {
    if (!raw?.app) return;
    const own = !raw.id, d = words({ ...raw, id: raw.id ?? `page-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`, at: raw.at ?? OS.now() });
    const muted = OS.pref('quiet')?.[d.app], here = state.open && !state.locked && OS.front() === d.app;
    if (!d.brief) { state.notices = [{ ...d, own }, ...state.notices.filter((n) => n.id !== d.id)].slice(0, 50); OS.fire('notices', d); }
    if (d.quiet || muted || OS.pref('dnd')) return;
    OS.sound('note');
    if (!state.open) return whisper(d);
    if (here || state.locked && !d.brief) return;
    queue.push(d); if (queue.length > 4) queue.shift();
    if (!banner && !opened) nextBanner();
  }

  // ---------------------------------------------------------------- beside the game, while the phone is away
  let peeked = null, peekGone = 0;
  function whisper(d) { if (state.inHand || document.documentElement.hasAttribute('data-hand')) return; peeked = d; clearTimeout(peekGone); peekGone = setTimeout(() => { peeked = null; aside(); }, 6000); aside(true); }
  let peekKey = '', peekFrom = 24;
  // Where the phone comes out, as large as the phone's own words: the same share of the free room as the phone has (x, y), or its side at the bottom.
  function seat() {
    const z = parseFloat(OS.device.style.zoom) || innerHeight / 1372, k = Math.max(0.72, z * 1.06), MX = 34 * z, MY = 26 * z, side = OS.pref('side'), x = OS.pref('x'), y = OS.pref('y'), part = (v) => Math.min(1, Math.max(0, Number(v)));
    const fx = Number.isFinite(x) ? part(x) : side === 'middle' ? 0.5 : side === 'left' ? 0 : 1, fy = Number.isFinite(y) ? part(y) : 1;
    peek.style.zoom = k.toFixed(3); peekFrom = fx < 0.5 ? -24 : 24;
    peek.style.left = `${((MX + fx * Math.max(0, innerWidth - 2 * MX - peek.offsetWidth * k)) / k).toFixed(1)}px`; peek.style.top = `${((MY + fy * Math.max(0, innerHeight - 2 * MY - peek.offsetHeight * k)) / k).toFixed(1)}px`;
  }
  function aside(fresh) {
    const call = [...items.values()].find(rings), hand = document.documentElement.hasAttribute('data-hand');
    const it = !state.open && !hand ? call ?? peeked : null, key = it ? `${it.id}:${it.title}:${it.text}` : '';
    if (key === peekKey && !fresh) return;
    const was = peekKey; peekKey = key;
    if (!it) { if (state.open || !was) { peek.hidden = true; return; } OS.move(peek, { transform: `translateX(${peekFrom * 0.7}px)`, opacity: '0' }, { ms: 160, ease: OS.EASE.in }).then(() => { if (!peekKey) peek.hidden = true; }); return; }
    peek.hidden = false;
    peek.classList.toggle('ringing', !!call);
    peek.replaceChildren(call ? face(call, 44) : K.tile(it.app, 'mid'), h('span', { class: 'isl-words' }, h('small', {}, h('span', {}, call ? OS.say('call.in') : OS.appName(it.app))), h('b', { dir: 'auto' }, K.text(it.title ?? it.name ?? it.left)), h('span', { class: 'two', dir: 'auto' }, call ? OS.say('call.peek') : K.text(it.text))));
    seat();
    OS.move(peek, { transform: 'translateX(0)', opacity: '1' }, { from: { transform: `translateX(${peekFrom}px)`, opacity: '0' }, ms: 360, ease: OS.EASE.out });
  }

  // ---------------------------------------------------------------- touched
  let hold = 0, held = false;
  pill.addEventListener('pointerdown', (e) => {
    if (e.button) return;
    held = false;
    const x = e.target.closest('.isl-dot') ? second : main;
    OS.move(pill, { transform: `translateX(${second ? ASIDE : 0}px) scale(.96)` }, { ms: 160, ease: OS.EASE.out });
    clearTimeout(hold); hold = setTimeout(() => { held = true; bump(); if (x) unfold(x.id); }, 380);
  });
  addEventListener('pointerup', () => { if (hold) { clearTimeout(hold); hold = 0; if (!held) bump(); } });
  pill.addEventListener('click', (e) => { if (held) return; const x = e.target.closest('.isl-dot') ? second : main; if (!x) return OS.fire('island'); const go = target(x); if (rings(x) || !go) unfold(x.id); else go(); });
  card.addEventListener('pointerenter', () => { over = true; }); card.addEventListener('pointerleave', () => { over = false; });
  OS.drag(card, {
    move: (dx, dy) => { card._move?.cancel(); const up = Math.min(0, dy), down = Math.max(0, dy); card.style.transform = `translate(${banner && !opened ? dx * 0.7 : 0}px,${up + down * 0.12}px) scale(${1 - Math.min(0.08, -up / 900)})`; },
    end: (dx, dy, vx, vy, went) => {
      if (!went) return;
      if (dy < -26 || vy < -0.35) { if (opened) fold(); else nextBanner(); return; }
      if (banner && !opened && (Math.abs(dx) > 120 || Math.abs(vx) > 0.6)) { const d = banner; OS.move(card, { transform: `translate(${Math.sign(dx) * 520}px,0) scale(1)`, opacity: '0' }, { ms: 220, ease: OS.EASE.out }).then(() => { card.hidden = true; pill.classList.remove('under'); cardOf = null; if (banner === d) nextBanner(); }); return; }
      OS.move(card, { transform: 'translateY(0) scale(1)' }, { ms: 320, ease: OS.EASE.pop });
    },
  });
  // Unfolding isn't pressing elsewhere: a call goes on ringing.
  addEventListener('pointerdown', (e) => { if (opened && !root.contains(e.target) && !e.target.closest?.('#foldkey')) fold(); }, true);

  // ---------------------------------------------------------------- the clock of it: only while something is counted
  let beat = 0;
  function tick() {
    let counts = false;
    for (const x of items.values()) { if (x.until && x.until < OS.now() - 60) { items.delete(x.id); draw(); } if (x.until || x.since) counts = true; }
    if (state.open) {
      if (main && clockOf(main) && x_right()) x_right().textContent = main.right ?? clockOf(main);
      const x = opened && items.get(opened), big = card.querySelector('.isl-big');
      if (x && big && clockOf(x)) big.textContent = clockOf(x);
    }
    if (!counts) { clearInterval(beat); beat = 0; }
  }
  const x_right = () => slotR.querySelector('b');

  function show(x) {
    if (!x?.id) return;
    const old = items.get(x.id), it = { ...x };
    if (!old) items.delete(x.id);
    items.set(x.id, it);
    if ((it.until || it.since) && !beat) beat = setInterval(tick, 500);
    if (rings(it) && !(old && rings(old))) { opened = it.id; clearTimeout(gone); banner = null; } else if (opened === it.id && old) { if (rings(old) && !rings(it)) opened = null; else if (cardOf === old) { cardOf = it; card.firstChild.replaceChildren(...drawSpec(it)); OS.focus?.keep(); } }
    draw(); aside(); OS.fire('activity');
    if (!opened && !banner && queue.length) nextBanner();
  }
  function hide(id) {
    if (!items.delete(id)) return;
    if (opened === id) opened = null;
    draw(); aside(); OS.pageSays(); OS.fire('activity');
    if (!opened && !banner && queue.length) nextBanner();
  }

  OS.surfaces.push({ isOpen: () => !!opened, close: fold });
  OS.on('front', base); OS.on('pair', base);
  OS.on('look', () => { if (!cardOf) base(); if (!peek.hidden) seat(); });
  addEventListener('resize', () => { if (!peek.hidden) seat(); });
  OS.on('open', () => { peeked = null; peek.hidden = true; peekKey = ''; const c = [...items.values()].find(rings); if (c) opened = c.id; draw(); });
  OS.on('shut', () => { queue.length = 0; banner = null; clearTimeout(gone); opened = null; draw(); setTimeout(aside, 260); });
  OS.on('locked', base); OS.on('unlocked', () => { queue.length = 0; base(); });
  OS.on('reset', () => { items.clear(); queue.length = 0; banner = opened = peeked = null; draw(); aside(); });
  OS.notify = notify; OS.noticeWords = words;
  for (const [e, x] of [[left, -REST], [right, REST - PIECE]]) e.style.transform = `translateX(${x}px)`;
  return { show, hide, unfold, fold, get: (id) => items.get(id), list: () => [...items.values()], of: (kind) => [...items.values()].reverse().find((x) => x.kind === kind), face, clockOf, act, target };
})();
OS.addWords('os', {
  en: { 'call.in': 'Incoming call', 'call.peek': 'Take out your phone to answer' },
  fr: { 'call.in': 'Appel entrant', 'call.peek': 'Sortez votre téléphone pour répondre' },
});
