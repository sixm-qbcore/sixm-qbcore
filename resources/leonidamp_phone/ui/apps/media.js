// Camera, Photos and Chirps. A photo comes from the game as a PNG in pieces, is cropped and made a JPEG here, and goes up in
// pieces (POST /photo); the server looks at it again. OS.photos.pick() lets any app choose one without leaving.
// The way of a photo follows HEADKNOCKA Phone Lite by HEADKNOCKA Scripts, used with permission.
'use strict';
{
  const K = OS.kit, h = K.h, arr = OS.arr;
  const W = (k, f) => OS.sayIn('photos', k, f);
  const later = (ms) => new Promise((r) => setTimeout(r, ms));

  // ------------------------------------------------------------------ long things in pieces, by a key of ours
  const waits = new Map();
  addEventListener('message', ({ data }) => {
    if (data?.action !== 'part') return;
    const { key, i, n, s } = data.data ?? {}, w = waits.get(key);
    if (!w || w.list[i - 1] !== undefined) return;
    w.list[i - 1] = s;
    if (++w.got === n) { waits.delete(key); w.done(w.list.join('')); }
  });
  const big = (key, ms = 15000) => new Promise((done) => { waits.set(key, { got: 0, list: [], done }); setTimeout(() => { if (waits.delete(key)) done(null); }, ms); });

  // ------------------------------------------------------------------ pictures: a few asked for at a time, the seen ones at once
  const have = new Map(), line = [];
  let busy = 0;
  const next = () => {
    if (busy >= 5 || !line.length) return;
    const { key, id, size, done } = line.shift();
    busy++;
    (async () => {
      let src = await OS.picture(id, size);
      if (!src) { await later(1400); src = await OS.picture(id, size); }
      busy--;
      if (src) { have.set(key, src); if (have.size > 90) have.delete(have.keys().next().value); }
      done(src); next();
    })();
    next();
  };
  const asked = new Map();
  function pic(id, size) {
    const key = `${size}:${id}`;
    if (have.has(key)) return Promise.resolve(have.get(key));
    if (!asked.has(key)) asked.set(key, new Promise((done) => { line.push({ key, id, size, done }); next(); }).finally(() => asked.delete(key)));
    return asked.get(key);
  }
  // Loads when it comes near the screen, and fades in unless it was there before.
  const eye = new IntersectionObserver((list) => { for (const e of list) if (e.isIntersecting) { eye.unobserve(e.target); e.target._load?.(); } }, { rootMargin: '240px' });
  function image(id, size, cls = '') {
    const img = h('img', { class: `ph-img ${cls}`.trim(), alt: '', draggable: 'false' });
    const put = (src) => { if (src) { img.src = src; img.classList.add('on'); } else img.parentElement?.classList.add('lost'); };
    const now = have.get(`${size}:${id}`);
    if (now) { img.classList.add('at-once'); put(now); } else { img._load = () => pic(id, size).then(put); eye.observe(img); }
    return img;
  }

  // ------------------------------------------------------------------ the library, shared by the apps here
  const lib = { list: null, max: 40, hears: new Set() };
  const changed = () => { for (const fn of [...lib.hears]) OS.safe(fn); };
  async function library(fresh) {
    if (lib.list && !fresh) return { ok: true, data: lib.list };
    const r = await OS.ask('photos', 'list');
    if (r.ok) { lib.list = arr(r.data.photos); lib.max = r.data.max; changed(); }
    return r;
  }
  const ups = new Map();
  OS.on('push:photos:saved', ({ key, photo }) => {
    if (lib.list) { lib.list.unshift(photo); if (lib.list.length > lib.max) library(true); }
    (OS.state.photos ??= {}).last = photo.id;
    ups.get(key)?.({ ok: true, photo });
    changed(); OS.fire('photo', photo);
  });
  OS.on('push:photos:failed', ({ key, why }) => ups.get(key)?.({ ok: false, why }));
  OS.on('reset', () => { lib.list = null; have.clear(); draft = null; changed(); });

  const canvas = (w, ht) => Object.assign(document.createElement('canvas'), { width: Math.max(1, Math.round(w)), height: Math.max(1, Math.round(ht)) });
  const picture = (src) => new Promise((done) => { const i = new Image(); i.onload = () => done(i); i.onerror = () => done(null); i.src = src; });
  // The middle of `from` in the ratio (width / height; 0: as it is), at most `side` pixels.
  function crop(from, ratio, side, cx = 0.5, cy = 0.5) {
    const w = from.width, ht = from.height, cw = ratio ? Math.min(w, ht * ratio) : w, ch = ratio ? Math.min(ht, w / ratio) : ht, k = Math.min(1, side / Math.max(cw, ch)), c = canvas(cw * k, ch * k), g = c.getContext('2d');
    g.imageSmoothingQuality = 'high';
    g.drawImage(from, (w - cw) * cx, (ht - ch) * cy, cw, ch, 0, 0, c.width, c.height);
    return c;
  }
  const letters = (c, q) => c.toDataURL('image/jpeg', q).replace(/^data:[^,]*,/, '');
  // Up to the server: {ok, photo} or {ok: false, why}
  let count = 0;
  async function upload(c) {
    let q = 0.72, full = letters(c, q);
    while (full.length > 399000) { if (q > 0.5) q -= 0.11; else c = crop(c, 0, Math.max(c.width, c.height) * 0.8); full = letters(c, q); }
    const small = crop(c, 1, 200), thumb = letters(small, 0.7), key = `up-${Date.now().toString(36)}-${++count}`, size = 24000, n = Math.ceil(full.length / size);
    let answer = null;
    const said = new Promise((done) => { const end = (r) => { answer = r; ups.delete(key); done(r); }; ups.set(key, end); setTimeout(() => ups.has(key) && end({ ok: false, why: 'timeout' }), 25000); });
    for (let i = 0; i <= n && !answer; i++) {
      const r = await OS.post('photo', { key, i, n, s: i ? full.slice((i - 1) * size, i * size) : thumb });
      if (!r?.ok) ups.get(key)?.({ ok: false, why: 'lost' });
    }
    const r = await said;
    if (r.ok) { have.set(`full:${r.photo.id}`, `data:image/jpeg;base64,${full}`); have.set(`thumb:${r.photo.id}`, `data:image/jpeg;base64,${thumb}`); changed(); }
    return r;
  }

  const dayOf = (t) => { const a = new Date(t * 1000), b = new Date(OS.now() * 1000), y = new Date(b); y.setDate(b.getDate() - 1); return a.toDateString() === b.toDateString() ? W('today') : a.toDateString() === y.toDateString() ? W('yesterday') : OS.time(t, { weekday: 'long', day: 'numeric', month: 'long' }); };
  const cell = (p, run, mark, wide) => Object.assign(h('button', { class: `ph${mark ? ' marked' : ''}${wide ? ` ${wide}` : ''}`, 'data-k': `ph-${p.id}`, 'aria-label': `${dayOf(p.at)} ${OS.time(p.at)}`, 'aria-pressed': mark === undefined ? null : String(!!mark), onclick: () => run(p) }, image(p.id, wide && wide !== 'half' ? 'full' : 'thumb'), p.fav && h('span', { class: 'ph-fav' }, K.icon('heart')), mark !== undefined && h('span', { class: 'ph-mark' }, mark && K.icon('check'))), { _run: run, _wide: wide });
  // No holes at the end: a day of 3, 6, ... has one big, of 4, 7, ... a wide one, of 2, 5, ... two halves.
  const span = (i, n) => (n % 3 === 0 ? i === 0 && 'lead' : n % 3 === 1 ? i === 0 && 'wide' : i < 2 && 'half') || '';
  const plain = (list, run, marks) => h('div', { class: 'ph-grid plain' }, ...list.map((p) => cell(p, run, marks ? marks.has(p.id) : undefined)));
  function byDay(list, run, marks) {
    const days = new Map();
    for (const p of list) { const d = dayOf(p.at); if (!days.has(d)) days.set(d, []); days.get(d).push(p); }
    return [...days].map(([d, ps]) => h('section', { class: `ph-day${ps.length === 1 ? ' solo' : ''}`, style: { '--c': Math.max(2, Math.min(6, ps.length)) } }, h('h2', {}, d), h('div', { class: 'ph-grid' }, ...ps.map((p, i) => cell(p, run, marks ? marks.has(p.id) : undefined, span(i, ps.length))))));
  }
  const toCamera = () => (OS.apps.has('camera') ? K.button(W('toCamera'), () => OS.go('camera'), { icon: 'camera', kind: 'main' }) : null);
  const nothing = () => K.empty('photo', W('none'), W('noneSub'), toCamera());

  // A photo of one's own for another app: OS.photos.pick() -> id or null, on a sheet over that app.
  const pick = () => OS.sheet({ title: W('pick'), tall: true, body: (el, api) => { K.load(el, () => library(), () => el.append(...(lib.list.length ? byDay(lib.list, (p) => api.close(p.id)) : [K.empty('photo', W('none'), W('pickNone'))]))); } }).then((id) => (typeof id === 'string' ? id : null));
  OS.photos = { pick, image, pic, upload, library };

  // ------------------------------------------------------------------ Photos: looks. Each is a CSS filter, then a colour laid over it
  const LOOKS = [
    { id: 'none', css: '' },
    { id: 'neon', css: 'contrast(1.12) saturate(1.45)', over: ['#ff2f92', '#2b5bff'], mode: 'soft-light', much: 0.42 },
    { id: 'dusk', css: 'sepia(.22) saturate(1.3) contrast(1.04)', over: ['#ff9b54', '#6a2c91'], mode: 'soft-light', much: 0.5 },
    { id: 'noon', css: 'brightness(1.1) saturate(1.22) contrast(1.05)', over: ['#fff1c4', '#ffd27a'], mode: 'soft-light', much: 0.32 },
    { id: 'glades', css: 'saturate(.86) contrast(1.06) hue-rotate(-8deg)', over: ['#bfe3a1', '#0f4d3f'], mode: 'soft-light', much: 0.5 },
    { id: 'pier', css: 'contrast(.88) brightness(1.08) saturate(.78)', over: ['#cfe3ee', '#8a7f95'], mode: 'lighten', much: 0.22 },
    { id: 'silver', css: 'grayscale(1) contrast(1.22) brightness(1.03)' },
  ];
  function paint(from, look, light = {}) {
    const c = canvas(from.width, from.height), g = c.getContext('2d'), l = LOOKS.find((x) => x.id === look) ?? LOOKS[0];
    g.filter = `${l.css} brightness(${1 + (light.bright ?? 0) * 0.5}) contrast(${1 + (light.contrast ?? 0) * 0.45}) saturate(${1 + (light.colour ?? 0) * 0.8})`.trim();
    g.drawImage(from, 0, 0); g.filter = 'none';
    if (l.over) { const s = g.createLinearGradient(0, 0, 0, c.height); s.addColorStop(0, l.over[0]); s.addColorStop(1, l.over[1]); g.globalCompositeOperation = l.mode; g.globalAlpha = l.much; g.fillStyle = s; g.fillRect(0, 0, c.width, c.height); }
    return c;
  }
  const dark = { 'data-theme': 'dark' };

  function editor(ctx, id, done) {
    const st = { turn: 0, flip: false, ratio: 0, cx: 0.5, cy: 0.5, look: 'none', light: { bright: 0, contrast: 0, colour: 0 }, tab: 'look' };
    let base = null, turned = null, stage, tools, wait = 0, save;
    const turn = () => { const q = st.turn % 2, c = canvas(q ? base.height : base.width, q ? base.width : base.height), g = c.getContext('2d'); g.translate(c.width / 2, c.height / 2); g.rotate((st.turn * Math.PI) / 2); if (st.flip) g.scale(-1, 1); g.drawImage(base, -base.width / 2, -base.height / 2); turned = c; };
    const result = () => paint(crop(turned, st.ratio, 960, st.cx, st.cy), st.look, st.light);
    const draw = () => { cancelAnimationFrame(wait); wait = requestAnimationFrame(() => { if (turned && stage?.isConnected) { const c = result(); c.className = 'ed-pic'; stage.replaceChildren(c); } }); };
    const RATIOS = [{ id: 0, k: 'free' }, { id: 1, k: 'square' }, { id: 0.8, k: 'portrait' }, { id: 16 / 9, k: 'wide' }];
    const parts = {
      look: () => { const s = crop(turned, 1, 116); return h('div', { class: 'ed-looks' }, ...LOOKS.map((l) => h('button', { class: 'ed-look', 'aria-pressed': String(l.id === st.look), 'data-k': `look-${l.id}`, onclick: (e) => { st.look = l.id; for (const b of tools.querySelectorAll('.ed-look')) b.setAttribute('aria-pressed', String(b === e.currentTarget)); { const b = e.currentTarget, row = b.parentElement; row.scrollTo({ left: b.offsetLeft - (row.clientWidth - b.offsetWidth) / 2, behavior: OS.reduced() ? 'auto' : 'smooth' }); } draw(); } }, paint(s, l.id), h('span', {}, W(`look.${l.id}`))))); },
      crop: () => h('div', { class: 'ed-crop' }, K.segment(RATIOS.map((r) => ({ id: r.id, label: W(`ratio.${r.k}`) })), st.ratio, (r) => { st.ratio = r; st.cx = st.cy = 0.5; draw(); }), h('div', { class: 'ed-turn' }, K.button(W('turn'), () => { st.turn = (st.turn + 1) % 4; turn(); draw(); }, { icon: 'refresh' }), K.button(W('mirror'), () => { st.flip = !st.flip; turn(); draw(); }, { icon: 'flip' })), h('p', { class: 'note mid' }, W('cropHint'))),
      light: () => h('div', { class: 'ed-light' }, ...['bright', 'contrast', 'colour'].map((k) => h('label', {}, h('span', {}, W(`light.${k}`)), K.slider(st.light[k], (v) => { st.light[k] = v; draw(); }, { min: -1, max: 1, step: 0.05, label: W(`light.${k}`) })))),
    };
    const show = () => { if (turned) tools.replaceChildren(parts[st.tab]()); };
    ctx.push({ title: W('edit'), bare: true, ink: 'light', body(el) {
      stage = h('div', { class: 'ed-stage' }, h('span', { class: 'vw-wait' })); tools = h('div', { class: 'ed-tools' });
      save = K.button(OS.say('save'), K.once(async () => { if (!turned) return; const r = await upload(result()); if (!r.ok) return OS.toast(ctx.why(r), 'error'); OS.sound('sent'); OS.toast(W('savedNew'), 'ok'); done(r.photo); }), { kind: 'main', k: 'ed-save' });
      el.append(h('div', { class: 'ed', ...dark }, h('header', {}, K.button(OS.say('cancel'), () => ctx.pop(), { k: 'ed-cancel' }), h('b', {}, W('edit')), save), stage, tools, h('div', { class: 'ed-tabs' }, K.segment(['look', 'crop', 'light'].map((t) => ({ id: t, label: W(`tab.${t}`) })), st.tab, (t) => { st.tab = t; show(); }))));
      let x0, y0;
      OS.drag(stage, { start: () => { if (st.tab !== 'crop' || !st.ratio) return false; x0 = st.cx; y0 = st.cy; }, move: (dx, dy) => { st.cx = Math.min(1, Math.max(0, x0 - dx / 220)); st.cy = Math.min(1, Math.max(0, y0 - dy / 220)); draw(); } });
      if (turned) { show(); draw(); }
    } });
    pic(id, 'full').then(async (src) => { base = src && (await picture(src)); if (!base) return OS.toast(W('gone'), 'error'); turn(); show(); draw(); OS.focus?.keep(); });
  }

  // ------------------------------------------------------------------ Photos: one after the other
  // `list` in its order, or one id that somebody shared ({own: false}).
  function viewer(ctx, get, id, { own = true, more = {} } = {}) {
    let list = get(), at = Math.max(0, list.findIndex((p) => p.id === id)), zoom = 1, x = 0, y = 0, track, stage, bars, top, busyMove = false, tap = 0, box;
    const now = () => list[at];
    const place = () => { const img = track.querySelector('.now .vw-in'); if (img) img.style.transform = `translate(${x}px, ${y}px) scale(${zoom})`; };
    const limit = () => { const mx = (stage.offsetWidth * (zoom - 1)) / 2, my = (stage.offsetHeight * (zoom - 1)) / 2; x = Math.min(mx, Math.max(-mx, x)); y = Math.min(my, Math.max(-my, y)); };
    const setZoom = (z, px = 0, py = 0) => { const k = Math.min(4, Math.max(1, z)); x = px - ((px - x) * k) / zoom; y = py - ((py - y) * k) / zoom; zoom = k; if (zoom === 1) x = y = 0; limit(); place(); stage.classList.toggle('zoomed', zoom > 1); };
    const pane = (p, cls) => { const e = h('div', { class: `vw-pane ${cls}` }); if (!p) return e; const inn = h('div', { class: 'vw-in' }), full = have.get(`full:${p.id}`), img = h('img', { alt: '', draggable: 'false' }); if (full) img.src = full; else { inn.append(h('span', { class: 'vw-wait' })); pic(p.id, 'full').then((s) => { inn.querySelector('.vw-wait')?.remove(); if (s) { img.src = s; } else inn.replaceChildren(h('div', { class: 'vw-gone' }, K.icon('photo'), h('p', {}, W('gone')))); }); } inn.append(img); e.append(inn); return e; };
    const act = (icon, label, run, cls = '') => h('button', { class: `vw-act ${cls}`, 'data-k': `vw-${icon}`, onclick: run }, K.icon(icon), h('span', {}, label));
    function draw() {
      const p = now();
      if (!p) return ctx.pop();
      zoom = 1; x = y = 0; stage.classList.remove('zoomed');
      track._move?.cancel(); track.style.transform = 'translate(0,0)';
      track.replaceChildren(pane(list[at - 1], 'before'), pane(p, 'now'), pane(list[at + 1], 'after'));
      top.replaceChildren(K.iconButton('back', OS.say('back'), () => ctx.pop(), { kind: 'glass' }), h('div', { class: 'vw-when' }, h('b', {}, p.at ? dayOf(p.at) : W('shared')), p.at && h('span', {}, `${OS.time(p.at)}${list.length > 1 ? `  ·  ${W('of', { n: at + 1, all: list.length })}` : ''}`)),
        own ? h('button', { class: `icb glass${p.fav ? ' loved' : ''}`, 'data-k': 'vw-fav', 'aria-label': W('fav'), 'aria-pressed': String(!!p.fav), onclick: () => love(p) }, K.icon('heart')) : h('span', { class: 'icb ghost' }));
      bars.replaceChildren(...(own ? [act('share', W('share'), () => share(p)), act('edit', OS.say('edit'), () => editor(ctx, p.id, (n) => { ctx.pop(); list = get(); at = Math.max(0, list.findIndex((q) => q.id === n.id)); draw(); })), act('wallpaper', W('wall'), () => wallpaper(p)), act('folder', W('album'), () => toAlbum(ctx, [p.id])), act('trash', OS.say('delete'), () => remove(ctx, [p.id]).then((yes) => { if (yes) { list = get(); at = Math.min(at, list.length - 1); if (list.length) draw(); else ctx.pop(); } }))]
        : [act('download', W('keep'), K.once(async () => { const src = await pic(p.id, 'full'), i = src && (await picture(src)), r = i ? await upload(crop(i, 0, 960)) : { ok: false, why: 'not_found' }; OS.toast(r.ok ? W('kept') : ctx.why(r), r.ok ? 'ok' : 'error'); }))]));
      OS.focus?.keep();
    }
    async function love(p) { p.fav = !p.fav; draw(); const b = top.querySelector('[data-k="vw-fav"]'); if (p.fav) OS.move(b, { transform: 'scale(1)' }, { from: { transform: 'scale(.6)' }, ms: 420, ease: OS.EASE.pop }); const r = await ctx.ask('fav', { id: p.id, on: p.fav }); if (!r.ok) { p.fav = !p.fav; draw(); OS.toast(ctx.why(r), 'error'); } changed(); }
    async function go(d, v = 0) {
      if (busyMove) return;
      if (!list[at + d]) return OS.move(track, { transform: 'translate(0,0)' }, { ms: 300 });
      busyMove = true;
      await OS.move(track, { transform: `translateX(${-d * 103}%)` }, { ms: Math.max(200, 340 - Math.abs(v) * 80), ease: OS.EASE.out });
      busyMove = false; at += d;
      if (box.isConnected) draw();
    }
    const quiet = () => box.classList.toggle('calm');
    const focused = () => document.querySelector('.focus') === stage;
    ctx.push({ title: W('app'), bare: true, ink: 'light', ...more, body(el) {
      track = h('div', { class: 'vw-track' }); stage = h('button', { class: 'vw-stage', 'data-k': 'vw-stage', 'data-first': '', 'aria-label': W('photo') }, track); top = h('header', { class: 'vw-top' }); bars = h('footer', { class: 'vw-bar' });
      box = h('div', { class: 'vw', ...dark }, stage, top, bars); el.append(box);
      let bx = 0, by = 0;
      OS.drag(stage, {
        start: (e) => { bx = x; by = y; return !busyMove; },
        move: (dx, dy) => { if (zoom > 1) { x = bx + dx; y = by + dy; limit(); place(); } else if (Math.abs(dx) > Math.abs(dy) || !dy) { track._move?.cancel(); track.style.transform = `translateX(${list[at + (dx < 0 ? 1 : -1)] ? dx : dx * 0.3}px)`; } else if (dy > 0) { track._move?.cancel(); track.style.transform = `translateY(${dy}px) scale(${Math.max(0.7, 1 - dy / 1400)})`; } },
        end: (dx, dy, vx, vy, went) => { if (!went || zoom > 1) return; if (dy > 130 && dy > Math.abs(dx)) return ctx.pop(); if (Math.abs(dx) > 150 || Math.abs(vx) > 0.45) go(dx < 0 ? 1 : -1, vx); else OS.move(track, { transform: 'translate(0,0)' }, { ms: 300 }); },
      });
      stage.addEventListener('click', (e) => { if (!e.detail) return setZoom(zoom > 1 ? 1 : 2.2); const r = stage.getBoundingClientRect(), k = OS.scale(), px = (e.clientX - r.left - r.width / 2) / k, py = (e.clientY - r.top - r.height / 2) / k; if (Date.now() - tap < 300) { tap = 0; box.classList.remove('calm'); return setZoom(zoom > 1 ? 1 : 2.4, px, py); } tap = Date.now(); const t = tap; setTimeout(() => { if (t === tap) quiet(); }, 310); });
      stage.addEventListener('wheel', (e) => { const r = stage.getBoundingClientRect(), k = OS.scale(); setZoom(zoom * (e.deltaY < 0 ? 1.18 : 0.85), (e.clientX - r.left - r.width / 2) / k, (e.clientY - r.top - r.height / 2) / k); }, { passive: true });
      draw();
    }, onNav(d) {
      const on = OS.focus.current(), inBar = bars.contains(on), inTop = top.contains(on);
      if (d === 'up' && inBar || d === 'down' && inTop) { OS.focus.mark(stage); return true; }
      if (!focused()) return false;
      if (zoom > 1 && d !== 'enter') { x += d === 'left' ? 90 : d === 'right' ? -90 : 0; y += d === 'up' ? 90 : d === 'down' ? -90 : 0; limit(); place(); return true; }
      if (d === 'left' || d === 'right') { go(d === 'right' ? 1 : -1); return true; }
      if (d === 'up' || d === 'down') { box.classList.remove('calm'); OS.focus.mark((d === 'up' ? top : bars).querySelector('button')); return true; }
      return false;
    } });
  }
  function share(p) {
    const rows = [OS.apps.has('messages') && { icon: 'message', label: W('toMessages'), sub: W('toMessagesSub'), run: () => OS.go('messages', { photo: p.id }) }, OS.apps.has('chirps') && { icon: 'bird', label: W('toChirps'), sub: W('toChirpsSub'), run: () => OS.go('chirps', { photo: p.id }) }].filter(Boolean);
    OS.menu(rows, W('share'));
  }
  function wallpaper(p) {
    OS.sheet({ title: W('wall'), body: (el, api) => { el.append(h('div', { class: 'wall-try' }, image(p.id, 'full'), h('b', {}, OS.shell?.clock?.().text ?? OS.time(OS.now()))), h('p', { class: 'note mid' }, W('wallNote')), K.button(W('wallSet'), () => { OS.setPref('wall', `photo:${p.id}`); api.close(); OS.toast(W('wallDone'), 'ok'); }, { kind: 'main', wide: true })); } });
  }
  async function remove(ctx, ids) {
    if (!(await OS.confirm({ title: W(ids.length > 1 ? 'deleteMany' : 'deleteOne', { n: ids.length }), text: W('deleteText'), yes: OS.say('delete'), danger: true }))) return false;
    if (!(await ctx.get('delete', { ids }))) return false;
    const set = new Set(ids);
    if (lib.list) lib.list = lib.list.filter((p) => !set.has(p.id));
    for (const id of ids) { have.delete(`thumb:${id}`); have.delete(`full:${id}`); OS.forgetPicture(id); if (OS.pref('wall') === `photo:${id}`) OS.setPref('wall', null); }
    (OS.state.photos ??= {}).last = lib.list?.[0]?.id;
    changed(); OS.fire('photo');
    return true;
  }
  const albums = () => { const m = new Map(); for (const p of lib.list ?? []) if (p.album) m.set(p.album, [...(m.get(p.album) ?? []), p]); return [...m].sort((a, b) => a[0].localeCompare(b[0])); };
  async function toAlbum(ctx, ids) {
    const put = async (name) => { const r = await ctx.get('album', { ids, album: name }); if (!r) return; for (const p of lib.list ?? []) if (ids.includes(p.id)) p.album = r.album; changed(); OS.toast(name ? W('inAlbum', { name }) : W('outAlbum'), 'ok'); };
    const inOne = (lib.list ?? []).some((p) => ids.includes(p.id) && p.album);
    OS.menu([{ icon: 'plus', label: W('newAlbum'), run: async () => { const n = await OS.prompt({ title: W('newAlbum'), placeholder: W('albumName'), max: 24 }); if (n) put(n); } }, ...albums().map(([name, ps]) => ({ icon: 'folder', label: name, right: String(ps.length), run: () => put(name) })), inOne && { icon: 'minus', label: W('noAlbum'), danger: true, run: () => put('') }], W('album'));
  }

  const PHOTOS = {
    en: { app: 'Photos', before: 'Photos from your old phone', beforeSub: 'Kept on this PC, from before LeonidaOS', library: 'Library', favs: 'Favourites', albums: 'Albums', today: 'Today', yesterday: 'Yesterday', none: 'No photos yet', noneSub: 'What you take with the camera is kept here, on your number.', pickNone: 'Take one with the camera first.', toCamera: 'Open camera', noFavs: 'No favourites yet', noFavsSub: 'Press the heart on a photo you love. Favourites are the last to go when the phone is full.', noAlbums: 'No albums yet', noAlbumsSub: 'Select photos in the library and put them together.', room: '{n} of {max} photos. When it is full, the oldest go first.', pick: 'Choose a photo', photo: 'Photo', of: '{n} of {all}', fav: 'Favourite', share: 'Share', wall: 'Wallpaper', album: 'Album', shared: 'Shared with you', keep: 'Save to Photos', kept: 'Saved to Photos', gone: 'This photo is gone.', select: 'Select', selected: 'Selected: {n}', selectNone: 'Select photos', edit: 'Edit', savedNew: 'Saved as a new photo',
      toMessages: 'Messages', toMessagesSub: 'Only who you send it to sees it', toChirps: 'Chirps', toChirpsSub: 'Everybody in the city sees it', wallNote: 'This is how it looks behind your apps.', wallSet: 'Set as wallpaper', wallDone: 'Your new wallpaper is set', deleteOne: 'Delete this photo?', deleteMany: 'Delete {n} photos?', deleteText: 'It goes for good. Who already got it in a message keeps it there.', newAlbum: 'New album', albumName: 'Name of the album', inAlbum: 'Now in {name}', outAlbum: 'Taken out of the album', noAlbum: 'Take out of the album',
      'tab.look': 'Looks', 'tab.crop': 'Crop', 'tab.light': 'Light', 'look.none': 'Original', 'look.neon': 'Neon', 'look.dusk': 'Dusk', 'look.noon': 'Noon', 'look.glades': 'Glades', 'look.pier': 'Pier', 'look.silver': 'Silver', 'ratio.free': 'Whole', 'ratio.square': 'Square', 'ratio.portrait': 'Portrait', 'ratio.wide': 'Wide', turn: 'Turn', mirror: 'Mirror', cropHint: 'Drag the picture to choose what stays.', 'light.bright': 'Brightness', 'light.contrast': 'Contrast', 'light.colour': 'Colour' },
    fr: { app: 'Photos', before: 'Photos de votre ancien téléphone', beforeSub: 'Gardées sur ce PC, d’avant LeonidaOS', library: 'Photothèque', favs: 'Favoris', albums: 'Albums', today: 'Aujourd’hui', yesterday: 'Hier', none: 'Pas encore de photo', noneSub: 'Ce que vous prenez avec l’appareil photo est gardé ici, sur votre numéro.', pickNone: 'Prenez-en d’abord une avec l’appareil photo.', toCamera: 'Ouvrir l’appareil photo', noFavs: 'Pas encore de favori', noFavsSub: 'Touchez le cœur d’une photo que vous aimez. Les favoris partent en dernier quand le téléphone est plein.', noAlbums: 'Pas encore d’album', noAlbumsSub: 'Sélectionnez des photos dans la photothèque et réunissez-les.', room: '{n} photos sur {max}. Quand c’est plein, les plus anciennes partent d’abord.', pick: 'Choisir une photo', photo: 'Photo', of: '{n} sur {all}', fav: 'Favori', share: 'Partager', wall: 'Fond d’écran', album: 'Album', shared: 'Partagée avec vous', keep: 'Garder dans Photos', kept: 'Gardée dans Photos', gone: 'Cette photo n’existe plus.', select: 'Sélectionner', selected: 'Sélection : {n}', selectNone: 'Choisissez des photos', edit: 'Retoucher', savedNew: 'Enregistrée comme nouvelle photo',
      toMessages: 'Messages', toMessagesSub: 'Seul votre destinataire la voit', toChirps: 'Chirps', toChirpsSub: 'Toute la ville la voit', wallNote: 'Voilà ce que ça donne derrière vos apps.', wallSet: 'Mettre en fond d’écran', wallDone: 'Votre nouveau fond d’écran est en place', deleteOne: 'Supprimer cette photo ?', deleteMany: 'Supprimer {n} photos ?', deleteText: 'C’est définitif. Ceux qui l’ont reçue dans un message l’y gardent.', newAlbum: 'Nouvel album', albumName: 'Nom de l’album', inAlbum: 'Maintenant dans {name}', outAlbum: 'Retirée de l’album', noAlbum: 'Retirer de l’album',
      'tab.look': 'Filtres', 'tab.crop': 'Cadre', 'tab.light': 'Lumière', 'look.none': 'Original', 'look.neon': 'Néon', 'look.dusk': 'Crépuscule', 'look.noon': 'Midi', 'look.glades': 'Marais', 'look.pier': 'Jetée', 'look.silver': 'Argent', 'ratio.free': 'Entier', 'ratio.square': 'Carré', 'ratio.portrait': 'Portrait', 'ratio.wide': 'Large', turn: 'Tourner', mirror: 'Miroir', cropHint: 'Faites glisser l’image pour choisir ce qui reste.', 'light.bright': 'Luminosité', 'light.contrast': 'Contraste', 'light.colour': 'Couleur' },
  };
  // Who asked for a photo: the app in front as last told. The news that Photos is in front comes after its `open`.
  // `returns`: where the back of a single photo leads, as long as nothing else was in front since.
  let asker = null, returns = null;
  OS.on('front', (id) => { asker = id; if (id !== 'photos') returns = null; });
  OS.app({
    id: 'photos', icon: 'photo', split: false, group: 'play', words: PHOTOS,
    open(ctx, params, fresh) {
      if (fresh) {
        const root = (make, more) => () => {
          let api, marks = null;
          const draw = () => { if (api?.el.isConnected) api.update(); };
          const setSelect = (on) => { marks = on ? new Set() : null; api.el.classList.toggle('selecting', on); api.setRight(right()); bar(); api.update(); };
          const right = () => [more?.select && lib.list?.length && { icon: marks ? 'close' : 'checklist', label: marks ? OS.say('cancel') : W('select'), run: () => setSelect(!marks) }, !marks && OS.apps.has('camera') && { icon: 'camera', label: W('toCamera'), run: () => OS.go('camera') }];
          const bar = () => {
            api.el.querySelector('.ph-tools')?.remove();
            if (!marks) return;
            const ids = () => [...marks], n = marks.size;
            api.el.append(h('div', { class: 'ph-tools' }, h('b', {}, n ? W('selected', { n }) : W('selectNone')), h('span', {}, h('button', { class: 'icb', disabled: !n, 'aria-label': W('album'), 'data-k': 'sel-album', onclick: () => toAlbum(ctx, ids()) }, K.icon('folder')), h('button', { class: 'icb', disabled: !n, 'aria-label': OS.say('delete'), 'data-k': 'sel-del', onclick: async () => { if (await remove(ctx, ids())) setSelect(false); } }, K.icon('trash')))));
          };
          return { title: W(more.title), right: [], body(el, a) { api = a; const box = h('div', { class: 'ph-box' }); el.append(box); const fill = () => { api.setRight(right()); box.replaceChildren(...make(ctx, (p, list) => { if (!marks) return viewer(ctx, list, p.id); if (marks.has(p.id)) marks.delete(p.id); else marks.add(p.id); const b = box.querySelector(`[data-k="ph-${CSS.escape(p.id)}"]`); b?.replaceWith(cell(p, b._run, marks.has(p.id), b._wide)); bar(); }, marks)); }; if (lib.list) fill(); else K.load(box, () => library(), fill); },
            onShow() { if (!lib.hears.has(draw)) lib.hears.add(draw); api?.setRight(right()); }, onClose() { lib.hears.delete(draw); } };
        };
        const all = () => lib.list ?? [], favs = () => all().filter((p) => p.fav);
        ctx.tabs([
          { id: 'library', icon: 'photo', label: W('library'), screen: root((c, run, marks) => (all().length ? [...byDay(all(), (p) => run(p, all), marks), h('p', { class: 'note mid' }, W('room', { n: all().length, max: lib.max }))] : [nothing()]), { title: 'app', select: true }) },
          { id: 'favs', icon: 'heart', label: W('favs'), screen: root((c, run) => (favs().length ? [plain(favs(), (p) => run(p, favs))] : [K.empty('heart', W('noFavs'), W('noFavsSub'))]), { title: 'favs' }) },
          { id: 'albums', icon: 'folder', label: W('albums'), screen: root(() => { const l = albums(), before = K.list([{ icon: 'clock', title: W('before'), sub: W('beforeSub'), k: 'before', run: () => ctx.get('old') }]); return l.length ? [h('div', { class: 'al-grid' }, ...l.map(([name, ps]) => h('button', { class: 'al', 'data-k': `al-${name}`, onclick: () => album(ctx, name) }, h('span', { class: `al-pics n${Math.min(4, ps.length)}` }, ...ps.slice(0, ps.length > 3 ? 4 : 1).map((p) => image(p.id, 'thumb'))), h('b', { dir: 'auto' }, name), h('small', {}, String(ps.length))))), before] : [K.empty('folder', W('noAlbums'), W('noAlbumsSub')), before]; }, { title: 'albums' }) },
        ]);
      }
      if (typeof params?.pick === 'function') {
        const from = asker === 'photos' ? null : asker;
        let chosen = null;
        // Gone back or chosen: either way to the app that asked.
        ctx.push({ title: W('pick'), large: false, onClose() { if (from) OS.open(from); if (chosen) OS.safe(params.pick, chosen); }, body(el) { const box = h('div', { class: 'ph-box picking' }); el.append(box); K.load(box, () => library(), () => box.append(...(lib.list.length ? byDay(lib.list, (p) => { chosen = p.id; ctx.pop(); }) : [nothing()]))); } });
      } else if (typeof params?.view === 'string') {
        const id = params.view, from = (returns = asker === 'photos' ? null : asker), more = { onClose() { if (from && returns === from) { returns = null; OS.open(from); } } };
        library().then(() => { const own = lib.list?.some((p) => p.id === id); viewer(ctx, own ? () => lib.list : () => [{ id }], id, { own: !!own, more }); });
      }
    },
    widget: { sizes: ['s', 'm'], on: ['photo', 'state', 'reset'], draw(el, size) { const id = OS.state.photos?.last; el.append(h('div', { class: `wg-photo ${size}` }, id ? image(id, size === 'm' ? 'full' : 'thumb') : h('div', { class: 'wg-none' }, K.icon('photo'), h('span', {}, W('none'))), h('b', {}, id ? W('app') : ''))); } },
  });
  function album(ctx, name) {
    let api;
    const list = () => (lib.list ?? []).filter((p) => p.album === name), draw = () => { if (!api?.el.isConnected) return; if (list().length) api.update(); };
    ctx.push({ title: name, body(el, a) { api = a; el.append(list().length ? plain(list(), (p) => viewer(ctx, list, p.id)) : K.empty('folder', W('none'))); }, onShow() { lib.hears.add(draw); }, onClose() { lib.hears.delete(draw); } });
  }

  // ------------------------------------------------------------------ Camera
  const C = (k, f) => OS.sayIn('camera', k, f);
  const pads = () => (document.documentElement.dataset.device === 'pad' ? { a: 'A', b: 'B' } : { a: C('enter'), b: C('backspace') });
  const FORMATS = [{ id: 'full', ratio: 0 }, { id: 'square', ratio: 1 }, { id: 'portrait', ratio: 0.75 }], TIMERS = [0, 3, 10];
  const Cam = { ctx: null, api: null, can: null, hand: false, aim: null, format: 'full', timer: 0, saving: 0, counting: 0, n: 0, last: null };
  const format = () => FORMATS.find((f) => f.id === Cam.format) ?? FORMATS[0];
  const setFormat = (id) => { Cam.format = id; Cam.ctx?.keep('format', id); refreshCam(); };
  const setTimer = (n) => { Cam.timer = n; Cam.ctx?.keep('timer', n); refreshCam(); };
  const lastId = () => Cam.last ?? OS.state.photos?.last;
  const thumbOf = () => { const id = lastId(); return h('span', { class: `cam-last${Cam.saving ? ' saving' : ''}` }, id ? image(id, 'thumb') : K.icon('photo')); };
  function refreshCam() { if (Cam.api?.el.isConnected) Cam.api.update(); if (Cam.aim) strip(); }

  // The strip and the marks over the game while the phone is out of the way.
  function strip() {
    const a = Cam.aim, key = (k, t) => h('span', { class: 'cam-key' }, h('kbd', {}, k), t);
    a.marks.className = `cam-marks ${Cam.format}`;
    a.strip.replaceChildren(thumbOf(), h('div', { class: 'cam-set' }, h('b', {}, '\u2039 ', C(`format.${Cam.format}`), ' \u203a'), h('small', {}, C('arrows'))), h('span', { class: `cam-shut${Cam.counting ? ' wait' : ''}` }, h('i')), h('div', { class: 'cam-set' }, h('b', {}, K.icon('timer'), Cam.timer ? C('sec', { n: Cam.timer }) : C('off')), h('small', {}, C('down'))), h('div', { class: 'cam-keys' }, key(C('click'), C('take')), key(C('backspace'), C('toPhone'))));
  }
  async function startAim() {
    if (Cam.aim) return;
    const r = await OS.game('aim', { on: true });
    if (!r?.ok) return OS.toast(C('cannotNow'), 'error');
    const box = h('div', { class: 'cam-over' }), a = (Cam.aim = { box, marks: h('div', { class: 'cam-marks' }, h('i'), h('i'), h('i'), h('i')), strip: h('div', { class: 'cam-strip' }), count: h('div', { class: 'cam-count' }), flash: h('div', { class: 'cam-flash' }) });
    box.append(a.marks, a.count, a.strip, a.flash);
    document.body.append(box);
    strip();
    OS.move(OS.device, { transform: 'translateY(115%)' }, { ms: 460 });
    OS.move(a.marks, { opacity: '1', transform: 'scale(1)' }, { from: { opacity: '0', transform: 'scale(1.06)' }, ms: 420 });
    OS.move(a.strip, { opacity: '1', transform: 'translate(-50%,0)' }, { from: { opacity: '0', transform: 'translate(-50%,120%)' }, ms: 480, delay: 90 });
  }
  function endAim() {
    const a = Cam.aim;
    if (!a) return;
    Cam.aim = null; Cam.counting = 0;
    if (OS.state.open) OS.move(OS.device, { transform: 'translate(0,0)', opacity: '1' }, { ms: 480 });
    OS.move(a.box, { opacity: '0' }, { from: { opacity: '1' }, ms: 200 }).then(() => a.box.remove());
    refreshCam();
  }
  const flash = () => { const f = Cam.aim?.flash; OS.sound('shutter'); if (f) OS.move(f, { opacity: '0' }, { from: { opacity: OS.reduced() ? '.35' : '.9' }, ms: 420, ease: 'ease-out' }); };
  async function keepShot(png) {
    const i = png && (await picture(`data:image/png;base64,${png}`));
    Cam.saving++; refreshCam();
    const r = i ? await upload(crop(i, format().ratio, 960)) : { ok: false, why: 'shot' };
    Cam.saving--;
    if (r.ok) Cam.last = r.photo.id; else { const t = OS.why('camera', r); if (Cam.aim) say(t); else OS.toast(t, 'error'); }
    refreshCam();
    return r.ok;
  }
  // A word in the middle while the phone is away.
  function say(t) { const c = Cam.aim?.count; if (!c) return; c.replaceChildren(h('span', { class: 'word' }, t)); OS.move(c, { opacity: '0' }, { from: { opacity: '1' }, ms: 480, delay: 1500 }); }
  async function shoot() {
    if (!Cam.aim || Cam.saving || Cam.counting) return;
    const mine = (Cam.counting = ++Cam.n);
    strip();
    for (let s = Cam.timer; s > 0; s--) {
      const c = Cam.aim.count;
      c.replaceChildren(h('b', {}, String(s))); OS.sound('key');
      OS.move(c, { opacity: '1', transform: 'scale(1)' }, { from: { opacity: '0', transform: 'scale(1.5)' }, ms: 300 });
      await later(1000);
      if (!Cam.aim || Cam.counting !== mine) return;
    }
    Cam.aim.count.style.opacity = '0';
    const key = `shot-${Cam.n}`, png = big(key), asked_ = OS.game('photo', { key });
    flash();
    const r = await asked_;
    if (!r?.ok) { waits.delete(key); Cam.counting = 0; if (Cam.aim) { strip(); say(OS.why('camera', { why: 'shot' })); } return; }
    Cam.counting = 0;
    await keepShot(await png);
  }
  OS.on('push:camera:key', ({ k }) => {
    if (!Cam.aim) return;
    if (k === 'shoot') return shoot();
    if (Cam.counting) return;
    if (k === 'timer') return setTimer(TIMERS[(TIMERS.indexOf(Cam.timer) + 1) % TIMERS.length]);
    const n = FORMATS.length, i = FORMATS.findIndex((f) => f.id === Cam.format);
    setFormat(FORMATS[(i + (k === 'left' ? n - 1 : 1)) % n].id);
  });
  OS.on('push:camera:rest', () => { endAim(); Cam.armed = false; refreshCam(); });
  OS.on('push:camera:shot', async ({ key }) => { OS.sound('shutter'); if (await keepShot(await big(key))) OS.toast(C('saved'), 'ok'); });
  OS.on('push:camera:failed', () => OS.toast(OS.why('camera', { why: 'shot' }), 'error'));
  OS.on('shut', endAim); OS.on('reset', () => { endAim(); Cam.last = null; });
  const look = async () => { const r = await OS.game('camera'); Cam.can = r?.ok === true && r.data?.can === true; Cam.hand = r?.data?.hand === true; refreshCam(); OS.focus?.keep(); };
  // In the hand the next Enter is the game's: it opens its camera.
  const arm = async () => { const r = await OS.game('native', { on: true }); Cam.armed = !!r?.ok; if (!Cam.armed) OS.toast(C('cannotNow'), 'error'); refreshCam(); };
  OS.app({
    id: 'camera', icon: 'camera', split: false, group: 'play',
    words: {
      en: { app: 'Camera', ready: 'Point and shoot', hint: 'The phone moves aside. Walk, look around, click.', handHint: 'Your camera opens on this screen.', handArmed: 'Press {a} to open the camera', handArmedSub: '{a} takes a photo, {b} comes back here.', start: 'Look for a picture', 'format.full': 'Full', 'format.square': 'Square', 'format.portrait': 'Portrait', off: 'Off', sec: '{n} s', timer: 'Timer', formats: 'Format', toPhotos: 'Open Photos', click: 'Click', take: 'Photo', backspace: 'Backspace', toPhone: 'Phone', arrows: 'Left, right', down: 'Down', saved: 'Saved to Photos', enter: 'Enter', cannot: 'No camera here', cannotSub: 'This version of the game can’t take photos. Your photos are still in Photos.', cannotNow: 'The camera can’t open right now.', 'why.shot': 'The photo didn’t work. Try again.', 'why.slow': 'Not so fast. Try again.', 'why.invalid': 'This photo can’t be saved.' },
      fr: { app: 'Appareil photo', ready: 'Visez, déclenchez', hint: 'Le téléphone s’écarte. Marchez, regardez, cliquez.', handHint: 'Votre appareil photo s’ouvre sur cet écran.', handArmed: '{a} ouvre l’appareil photo', handArmedSub: '{a} prend une photo, {b} revient ici.', start: 'Chercher une image', 'format.full': 'Plein', 'format.square': 'Carré', 'format.portrait': 'Portrait', off: 'Non', sec: '{n} s', timer: 'Retardateur', formats: 'Format', toPhotos: 'Ouvrir Photos', click: 'Clic', take: 'Photo', backspace: 'Retour arr.', toPhone: 'Téléphone', arrows: 'Gauche, droite', down: 'Bas', saved: 'Gardée dans Photos', enter: 'Entrée', cannot: 'Pas d’appareil photo', cannotSub: 'Cette version du jeu ne peut pas prendre de photo. Vos photos restent dans Photos.', cannotNow: 'L’appareil photo ne peut pas s’ouvrir maintenant.', 'why.shot': 'La photo n’a pas marché. Réessayez.', 'why.slow': 'Pas si vite. Réessayez.', 'why.invalid': 'Cette photo ne peut pas être gardée.' },
    },
    open(ctx, params, fresh) {
      if (!fresh) return;
      Cam.ctx = ctx; Cam.format = FORMATS.some((f) => f.id === ctx.kept('format')) ? ctx.kept('format') : 'full'; Cam.timer = TIMERS.includes(ctx.kept('timer')) ? ctx.kept('timer') : 0; Cam.can = null;
      ctx.push({ title: C('app'), bare: true, ink: 'light', body(el, api) {
        Cam.api = api;
        const id = lastId(), hand = Cam.hand;
        const view = Cam.can === false ? h('div', { class: 'cam-view none' }, K.empty('camera', C('cannot'), C('cannotSub')))
          : h('div', { class: `cam-view ${Cam.format}` }, h('div', { class: 'cam-pic' }, id ? image(id, 'full') : null), h('div', { class: 'cam-marks in' }, h('i'), h('i'), h('i'), h('i')), h('div', { class: 'cam-word' }, h('b', {}, hand && Cam.armed ? C('handArmed', pads()) : C('ready')), h('span', {}, hand ? (Cam.armed ? C('handArmedSub', pads()) : C('handHint')) : C('hint'))));
        const chips = (list, now, set, name) => h('div', { class: 'cam-chips', role: 'group', 'aria-label': name }, ...list.map(([v, t]) => h('button', { 'aria-pressed': String(v === now), 'data-k': `cam-${v}`, onclick: () => set(v) }, t)));
        const off = !Cam.can;
        el.append(h('div', { class: 'cam', ...dark }, view, h('div', { class: 'cam-side' }, h('div', { class: 'cam-head' }, h('b', { class: 'large' }, C('app')), h('p', {}, hand ? C('handHint') : C('hint')), h('small', {}, C('formats'))), chips(FORMATS.map((f) => [f.id, C(`format.${f.id}`)]), Cam.format, setFormat, C('formats')),
          h('div', { class: 'cam-row' }, h('button', { class: 'cam-thumb', 'aria-label': C('toPhotos'), 'data-k': 'cam-photos', onclick: () => OS.go('photos', id ? { view: id } : undefined) }, thumbOf()), h('button', { class: 'cam-shut', 'data-first': '', 'data-k': 'cam-shut', disabled: off, 'aria-label': C('start'), onclick: () => (hand ? arm() : startAim()) }, h('i')),
            hand ? h('span', { class: 'cam-blank' }) : h('button', { class: 'cam-timer', 'data-k': 'cam-timer', disabled: off, 'aria-label': C('timer'), onclick: () => setTimer(TIMERS[(TIMERS.indexOf(Cam.timer) + 1) % TIMERS.length]) }, K.icon('timer'), h('span', {}, Cam.timer ? C('sec', { n: Cam.timer }) : C('off'))))))); } });
      look();
    },
    show: () => look(),
    hide() { endAim(); if (Cam.hand && Cam.armed) OS.game('native', { on: false }); Cam.armed = false; },
    close() { endAim(); Cam.api = null; },
  });

  // ------------------------------------------------------------------ Chirps
  const T = (k, f) => OS.sayIn('chirps', k, f);
  const at = (by) => `@${by?.handle ?? by?.number ?? '?'}`;
  const key = (by) => by?.number ?? (by?.handle ? `@${by.handle}` : ''); // how the server is asked about them
  const nameOf = (by) => by?.name || at(by);
  const face = (by, size) => K.avatar(by?.name || '', { size, photo: by?.photo, seed: by?.number ?? by?.handle });
  // Open, the right side always has something: what is pushed there goes back to a chirp, not home. True when it did.
  function settle(ctx, id) {
    const run = OS.running.get('chirps'), to = id ?? Chirps.first ?? OS.state.chirps?.latest?.id;
    if (!run?.panes || run.stack.length !== 2 || !id && run.stack[1].screen.thread) return false;
    ctx.replace(to ? threadScreen(ctx, to) : { title: T('app'), large: false, thread: true, body(el) { el.append(K.empty('bird', T('none'), T('noneSub'))); } });
    run.auto = true;
    return true;
  }
  const onward = (ctx, screen) => ctx.push({ onBack: () => settle(ctx), ...screen });
  let draft = null; // {text, photo}: what was being written when the page was left
  const seen = new Map(); // id -> the chirp as last known, so that a heart is the same everywhere
  const keepSeen = (c) => { const was = seen.get(c.id); if (was) Object.assign(was, c); else seen.set(c.id, c); return { ...c, live: seen.get(c.id) }; };
  const num = (n) => (n > 999 ? `${(n / 1000).toFixed(n > 9999 ? 0 : 1)}k` : n ? String(n) : '');

  // #words and @numbers inside the text. For the mouse; keys find them in Search.
  function rich(ctx, text) {
    const out = [];
    let i = 0;
    for (const m of String(text).matchAll(/#[\p{L}\p{N}_]+|@[A-Za-z0-9_][A-Za-z0-9_.-]*[A-Za-z0-9_]/gu)) {
      out.push(text.slice(i, m.index), h('span', { class: 'chp-link', onclick: (e) => { e.stopPropagation(); if (m[0][0] === '#') searchFor(ctx, m[0]); else profile(ctx, /^@\d{6}$/.test(m[0]) ? m[0].slice(1) : m[0].toLowerCase()); } }, m[0]));
      i = m.index + m[0].length;
    }
    out.push(text.slice(i));
    return out;
  }
  // One chirp. big: the one a thread is about. gone(): it was deleted.
  function post(ctx, c, { big: large, line: joined, flat } = {}) {
    const live = c.live ?? keepSeen(c).live, e = h('article', { class: `chp${large ? ' big' : ''}${joined ? ' joined' : ''}`, 'data-id': c.id });
    const open = () => (large ? null : thread(ctx, c.id));
    const count = (kind, icon, on, n, label, run) => h('button', { class: `chp-act ${kind}${on ? ' on' : ''}`, 'data-k': `${kind}-${c.key ?? c.id}`, 'aria-label': `${label} ${n}`, 'aria-pressed': String(!!on), onclick: run }, K.icon(icon), h('span', {}, num(n)));
    const flip = async (kind, field, sum) => {
      const on = !live[field];
      live[field] = on; live[sum] += on ? 1 : -1; again();
      const i = e.querySelector(`.chp-act.${kind} .ic`);
      if (on && i) { OS.move(i, { transform: 'scale(1) rotate(0deg)' }, { from: { transform: kind === 'like' ? 'scale(.4) rotate(0deg)' : 'scale(.7) rotate(-160deg)' }, ms: 460, ease: OS.EASE.pop }); OS.sound('tap'); }
      const r = await ctx.ask(kind, { id: c.id, on });
      if (!r.ok) { live[field] = !on; live[sum] += on ? -1 : 1; again(); OS.toast(ctx.why(r), 'error'); }
    };
    const acts = h('div', { class: 'chp-acts' });
    // The same chirp may be on the page twice (a re-chirp, a thread below): all follow.
    const drawActs = () => { const k = document.activeElement?.dataset?.k; acts.replaceChildren(count('reply', 'message', false, live.replies, T('reply'), () => compose(ctx, { parent: c })), count('again', 'repost', live.did, live.agains, T('again'), () => flip('again', 'did', 'agains')), count('like', 'heart', live.liked, live.likes, T('like'), () => flip('like', 'liked', 'likes')), h('button', { class: 'chp-act more', 'data-k': `more-${c.key ?? c.id}`, 'aria-label': T('more'), onclick: () => more(ctx, c) }, K.icon('more'))); if (k) acts.querySelector(`[data-k="${CSS.escape(k)}"]`)?.focus(); };
    const again = () => { for (const x of document.querySelectorAll(`.chp[data-id="${CSS.escape(c.id)}"]`)) x._acts?.(); OS.focus?.keep(); };
    e._acts = drawActs;
    drawActs();
    const who = h('span', { class: 'chp-who' }, h('b', { dir: 'auto' }, nameOf(c.by)), c.by.name && h('span', {}, at(c.by)), !large && h('time', {}, OS.ago(c.at)));
    const text = c.text && h('p', { dir: 'auto' }, ...rich(ctx, c.text));
    const pic = c.photo && h('button', { class: 'chp-pic', 'data-k': `pic-${c.key ?? c.id}`, 'aria-label': T('photo'), onclick: () => viewer(ctx, () => [{ id: c.photo }], c.photo, { own: false, more: { onBack: () => settle(ctx) } }) }, image(c.photo, 'full'));
    const av = h('button', { class: 'chp-face', 'data-k': `who-${c.key ?? c.id}`, 'aria-label': nameOf(c.by), onclick: () => profile(ctx, c.by.me ? null : key(c.by)) }, face(c.by, large ? 52 : 46));
    if (c.via) e.append(h('div', { class: 'chp-via' }, K.icon('repost'), h('span', { dir: 'auto' }, c.via.me ? T('youAgain') : T('whoAgain', { who: nameOf(c.via) }))));
    const main = h(large ? 'div' : 'button', { class: 'chp-main', 'data-k': large ? null : `post-${c.key ?? c.id}`, onclick: large ? null : open }, who, text);
    e.append(h('div', { class: 'chp-side' }, av, joined && h('i')), h('div', { class: 'chp-mid' }, main, pic, large && h('time', { class: 'chp-when' }, OS.time(c.at, { hour: '2-digit', minute: '2-digit', day: 'numeric', month: 'long' })), !flat && acts));
    return e;
  }
  function more(ctx, c) {
    OS.menu([{ icon: 'person', label: T('see', { who: nameOf(c.by) }), run: () => profile(ctx, c.by.me ? null : key(c.by)) },
      !c.by.me && c.by.number && OS.apps.has('messages') && { icon: 'message', label: T('message'), run: () => OS.go('messages', { number: c.by.number }) },
      c.by.me && { icon: 'trash', label: T('delete'), danger: true, run: async () => { if (await OS.confirm({ title: T('deleteAsk'), text: T('deleteText'), yes: OS.say('delete'), danger: true }) && (await ctx.get('delete', { id: c.id }))) { drop(c.id); OS.toast(T('deleted'), 'ok'); } } },
      !c.by.me && OS.state.chirps?.report && { icon: 'flag', label: T('report'), danger: true, run: async () => { if (await OS.confirm({ title: T('reportAsk'), text: T('reportText'), yes: T('reportYes'), danger: true }) && (await ctx.get('report', { id: c.id }))) OS.toast(T('reported'), 'ok'); } }], nameOf(c.by));
  }
  // A chirp that is gone folds away wherever it stands.
  function drop(id) { for (const e of document.querySelectorAll(`.chp[data-id="${CSS.escape(id)}"]`)) { if (e.classList.contains('big')) { const next = [...document.querySelectorAll('.scr[data-at="0"] .chp')].find((x) => x.dataset.id !== id)?.dataset.id; if (Chirps.first === id) Chirps.first = next; if (!Chirps.ctx) continue; if (next ? !settle(Chirps.ctx, next) : true) Chirps.ctx.pop(); continue; } OS.move(e, { opacity: '0', transform: 'scale(.96)' }, { ms: 240 }).then(() => { e.remove(); OS.focus?.keep(); }); } seen.delete(id); }

  // A list that goes on: `get(after)` answers {list, after}. Gives {el, reload}.
  function stream(ctx, get, { empty, first } = {}) {
    const el = h('div', { class: 'chps' }), box = h('div', { class: 'chps-list' }), foot = h('div', { class: 'chps-foot' });
    let after = null, busy2 = false, turn = 0;
    const add = (list) => box.append(...arr(list).map(keepSeen).map((c) => post(ctx, c)));
    const moreButton = () => { foot.replaceChildren(); if (!after) return; const b = K.button(T('older'), older, { k: 'older' }); b._load = older; foot.append(b); eye.observe(b); };
    async function older() { if (busy2 || !after) return; busy2 = true; const mine = turn, r = await get(after); busy2 = false; if (mine !== turn) return; if (!r.ok) { OS.toast(ctx.why(r), 'error'); return; } after = r.data.after ?? null; add(r.data.list); moreButton(); OS.focus?.keep(); }
    async function reload(quietly) {
      const mine = ++turn;
      if (quietly && box.childElementCount) { const r = await get(null); if (mine !== turn) return; if (!r.ok) return OS.toast(ctx.why(r), 'error'); fill(r.data); return; }
      foot.replaceChildren();
      await K.load(box, () => get(null), (d) => { if (mine === turn) fill(d); }, 6);
    }
    const fill = (d) => { box.replaceChildren(); after = d.after ?? null; first?.(d); if (arr(d.list).length) add(d.list); else box.append(empty()); moreButton(); OS.focus?.keep(); };
    el.append(box, foot);
    return { el, reload };
  }
  const pen = (ctx) => h('button', { class: 'chp-pen', 'data-k': 'pen', 'aria-label': T('new'), onclick: () => compose(ctx) }, K.icon('edit'));

  const Chirps = { ctx: null, tabs: null, fresh: 0, feed: null, first: null };
  // The row of what stands at the right, once the list is there.
  const markLeft = () => { const run = OS.running.get('chirps'), top_ = run?.stack.at(-1); if (run?.panes && run.stack.length > 1 && run.mark) { for (const b of run.stack[0].el.querySelectorAll('.here')) b.classList.remove('here'); run.stack[0].el.querySelector(`[data-k="${CSS.escape(run.mark)}"]`)?.classList.add('here'); } return top_; };
  function feedScreen(ctx) {
    let api, pill;
    const s = stream(ctx, (after) => ctx.ask('feed', after ? { after } : {}), { first: (d) => { Chirps.first = arr(d.list)[0]?.id ?? null; requestAnimationFrame(markLeft); }, empty: () => K.empty('bird', T('none'), T('noneSub'), K.button(T('first'), () => compose(ctx), { kind: 'main', icon: 'edit' })) });
    const news = () => { const n = Chirps.fresh; if (!n) { if (!pill.hidden) OS.move(pill, { opacity: '0', transform: 'translate(-50%,-20px)' }, { ms: 180 }).then(() => { if (!Chirps.fresh) pill.hidden = true; }); return; } pill.lastChild.textContent = T(n > 1 ? 'newMany' : 'newOne', { n }); if (pill.hidden) { pill.hidden = false; OS.move(pill, { opacity: '1', transform: 'translate(-50%,0)' }, { from: { opacity: '0', transform: 'translate(-50%,-30px)' }, ms: 420, ease: OS.EASE.pop }); } };
    const renew = async () => { Chirps.fresh = 0; news(); api.body.scrollTo({ top: 0, behavior: OS.reduced() ? 'auto' : 'smooth' }); await s.reload(true); };
    return { title: T('app'), right: [{ icon: 'refresh', label: T('refresh'), run: () => renew() }], body(el, a) { api = a; if (!pill) { pill = h('button', { class: 'chp-new', hidden: true, 'data-k': 'chp-new', onclick: renew }, K.icon('back'), h('span')); a.el.append(pill, pen(ctx)); s.reload(); Chirps.feed = { renew, news }; } el.append(s.el); }, onClose() { Chirps.feed = null; } };
  }
  const thread = (ctx, id) => ctx.push(threadScreen(ctx, id));
  function threadScreen(ctx, id) {
    let s, chain;
    const top = h('div', { class: 'chps-chain' });
    s = stream(ctx, (after) => ctx.ask('thread', after ? { id, after } : { id }), {
      empty: () => h('p', { class: 'note mid chps-quiet' }, T('noReplies')),
      first: (d) => { chain = arr(d.chain).map(keepSeen); top.replaceChildren(...(d.lost ? [h('p', { class: 'note' }, T('lost'))] : []), ...chain.map((c, i) => post(ctx, c, i === chain.length - 1 ? { big: true } : { line: true }))); },
    });
    const off = [OS.on('push:chirps:new', (d) => { if (d.parent === id) s.reload(true); }), OS.on('chirped', (c) => { if (c.parent === id) s.reload(true); })];
    s.reload();
    return { title: T('thread'), large: false, thread: true, body(el) { el.append(top, s.el); }, foot(el) { el.append(h('button', { class: 'chp-answer', 'data-k': 'answer', onclick: () => chain && compose(ctx, { parent: chain.at(-1) }) }, T('replyHint'), K.icon('send'))); }, onClose() { for (const f of off) f(); } };
  }
  function compose(ctx, { parent, photo } = {}) {
    const max = OS.state.config.message || 300, mine = parent ? { text: '', photo: null } : (draft ??= { text: '', photo: null });
    if (photo) mine.photo = photo;
    let area, pics, ring, send, grow = () => {}, sent = false;
    const size = () => [...mine.text.trim()].length;
    const tell = () => { const n = size(), left = max - n; send.disabled = n > max || (!n && !mine.photo); ring.style.setProperty('--v', Math.min(1, n / max)); ring.classList.toggle('near', left <= 20); ring.lastChild.textContent = left <= 20 ? String(left) : ''; };
    const showPhoto = () => { pics.replaceChildren(...(mine.photo ? [h('div', { class: 'chp-pic' }, image(mine.photo, 'full'), K.iconButton('close', T('noPhoto'), () => { mine.photo = null; showPhoto(); tell(); }, { kind: 'glass' }))] : [])); requestAnimationFrame(grow); };
    const go = K.once(async () => {
      if (send.disabled || sent) return;
      const r = await ctx.ask('post', { text: mine.text, photo: mine.photo ?? undefined, parent: parent?.id });
      if (!r.ok) return OS.toast(ctx.why(r), 'error');
      sent = true;
      if (!parent) draft = null; else if (seen.has(parent.id)) seen.get(parent.id).replies++;
      OS.sound('sent'); if (!settle(ctx, parent?.id ?? r.data.id)) ctx.pop();
      OS.fire('chirped', { ...r.data, parent: parent?.id });
      if (!parent) Chirps.feed?.renew();
      for (const x of document.querySelectorAll('.chp')) if (x.dataset.id === parent?.id) x._acts?.();
    });
    onward(ctx, { title: T(parent ? 'reply' : 'new'), large: false, body(el) {
      area = h('textarea', { class: 'chp-area', placeholder: T(parent ? 'replyHint' : 'what'), rows: 5, maxlength: max * 2, 'data-k': 'chp-text', 'data-first': '', 'aria-label': T('new'), dir: 'auto', spellcheck: 'false', value: mine.text });
      grow = () => { area.rows = mine.photo ? 1 : 5; area.style.height = 'auto'; area.style.height = `${Math.min(330, Math.max(mine.photo ? 44 : 130, area.scrollHeight))}px`; };
      area.addEventListener('input', () => { mine.text = area.value; grow(); tell(); });
      area.addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.ctrlKey) { e.preventDefault(); go(); } });
      pics = h('div', { class: 'chp-pics' });
      if (parent) el.append(post(ctx, parent, { flat: true, line: true }));
      el.append(h('div', { class: 'chp-write' }, face({ ...me.now, ...mineNow(), number: OS.state.me.number }, 46), h('div', {}, area, pics)));
      showPhoto(); requestAnimationFrame(grow);
    }, foot(el) {
      ring = h('span', { class: 'chp-ring' }, h('i'), h('small'));
      send = K.button(T(parent ? 'reply' : 'chirp'), go, { kind: 'main', k: 'chp-send' });
      el.append(h('div', { class: 'chp-foot' }, K.iconButton('photo', T('addPhoto'), async () => { const id = await pick(); if (id) { mine.photo = id; showPhoto(); tell(); } }), K.iconButton('hash', T('addTag'), () => put('#')), h('span', { class: 'gap' }), ring, send));
      const put = (t) => { const a = area.selectionStart ?? area.value.length, sp = a && !/\s/.test(area.value[a - 1]) ? ' ' : ''; area.setRangeText(sp + t, a, area.selectionEnd ?? a, 'end'); area.dispatchEvent(new Event('input')); area.focus(); };
      requestAnimationFrame(tell);
    }, onShow() { if (!OS.state.inHand) setTimeout(() => area?.isConnected && area.focus({ preventScroll: true }), 480); } });
  }

  // One's Leonida ID as others see it here: not when one doesn't want to be found by it.
  const shownId = () => (OS.state.account?.handle && OS.state.account.findable !== false ? OS.state.account : null);
  const mineNow = () => { const a = shownId(); return a ? { handle: a.handle, name: a.name || me.now?.name, photo: a.photo || me.now?.photo } : {}; };
  // Who one is here, once known: for the picture beside what one writes.
  const me = { now: null, get: async (ctx) => { const r = await ctx.ask('profile'); if (r.ok) me.now = r.data; return r; } };
  function profile(ctx, number, root) {
    const own = !number || number === OS.state.me.number || !!OS.state.account?.handle && number === `@${OS.state.account.handle}`, head = h('div', { class: 'chp-prof' }), below = h('div');
    let who = null, s = null, kind = 'posts';
    const list = () => { s = stream(ctx, (after) => ctx.ask('feed', { by: who.me ? OS.state.me.number : key(who), kind, after: after ?? undefined }), { empty: () => K.empty({ posts: 'bird', replies: 'message', photos: 'photo', likes: 'heart' }[kind], T(`empty.${kind}`)) }); below.replaceChildren(s.el); s.reload(); };
    const draw = (p) => {
      who = p; if (own) me.now = p;
      head.replaceChildren(h('div', { class: 'chp-band', 'aria-hidden': 'true' }), h('div', { class: 'chp-prow' }, face(p, 104), h('div', { class: 'chp-pbs' }, own ? K.button(T('editProfile'), () => edit(p), { k: 'prof-edit' }) : [p.number && OS.apps.has('messages') && K.iconButton('message', T('message'), () => OS.go('messages', { number: p.number })), p.number && OS.apps.has('phone') && K.iconButton('phone', T('call'), () => OS.go('phone', { call: p.number }))])),
        h('h2', { dir: 'auto' }, p.name || at(p)), p.name && h('span', { class: 'chp-at' }, at(p)), p.bio ? h('p', { dir: 'auto' }, ...rich(ctx, p.bio)) : own && h('p', { class: 'dim' }, T('noBio')),
        h('div', { class: 'chp-stats' }, h('span', {}, h('b', {}, String(p.posts)), ` ${T(p.posts === 1 ? 'statPost' : 'statPosts')}`), h('span', {}, h('b', {}, String(p.likes)), ` ${T(p.likes === 1 ? 'statLike' : 'statLikes')}`)),
        K.segment(['posts', 'replies', 'photos', own && 'likes'].filter(Boolean).map((k) => ({ id: k, label: T(`kind.${k}`) })), kind, (k) => { kind = k; list(); }));
      list();
    };
    const load = (el) => K.load(el, () => (own ? me.get(ctx) : ctx.ask('profile', { number })), (d) => { el.append(head, below); draw(d); });
    async function edit(p) {
      const v = { name: p.name ?? '', bio: p.bio ?? '', photo: p.photo ?? '' };
      const ok = await OS.sheet({ title: T('editProfile'), body: (el, api) => {
        const id_ = !!shownId(), pic_ = h('div', { class: 'chp-epic' }), show = () => pic_.replaceChildren(face({ ...v, number: p.number }, 104), id_ ? h('div', { class: 'chp-id' }, h('b', { dir: 'auto' }, nameOf(p)), h('span', {}, at(p)), OS.apps.has('account') && K.button(T('openId'), () => { api.close(); OS.go('account'); }, { icon: 'id' })) : h('div', {}, K.button(T('choosePhoto'), async () => { const id = await pick(); if (id) { v.photo = id; show(); } }, { icon: 'photo' }), v.photo && K.button(T('noPhoto'), () => { v.photo = ''; show(); }, { kind: 'plain' })));
        show();
        el.append(pic_, id_ ? '' : K.field({ label: T('name'), placeholder: at(p), max: 24, value: v.name, change: (t) => { v.name = t; } }), K.field({ label: T('bio'), type: 'long', rows: 3, max: 120, value: v.bio, change: (t) => { v.bio = t.replace(/\n/g, ' '); } }), h('p', { class: 'note' }, T(id_ ? 'editId' : 'editNote')),
          K.button(OS.say('save'), K.once(async () => { const r = await ctx.get('edit', id_ ? { bio: v.bio.trim() } : { name: v.name.trim(), bio: v.bio.trim(), photo: v.photo }); if (r) api.close(r); }), { kind: 'main', wide: true }));
      } });
      if (ok?.number) { OS.toast(T('saved'), 'ok'); draw(ok); }
    }
    const screen = { title: own ? T('you') : T('profile'), large: false, body(el) { const box = h('div', { class: 'chps' }); el.append(box); load(box); } };
    if (root) return screen;
    onward(ctx, screen);
  }
  function searchFor(ctx, q) {
    const s = stream(ctx, (after) => ctx.ask('search', { q, after: after ?? undefined }), { empty: () => K.empty('search', T('noFound'), T('noFoundSub', { q })) });
    onward(ctx, { title: q, body(el) { el.append(s.el); } });
    s.reload();
  }
  function searchScreen(ctx) {
    const box = h('div', { class: 'chps' });
    let last = '';
    const trends = () => K.load(box, () => ctx.ask('search'), (d) => { const l = arr(d.tags); box.append(l.length ? K.list(l.map((t, i) => ({ lead: h('span', { class: 'chp-rank' }, String(i + 1)), title: `#${t.tag}`, sub: T(t.n === 1 ? 'tagOne' : 'tagMany', { n: t.n }), run: () => searchFor(ctx, `#${t.tag}`), k: `tag-${t.tag}` })), { title: T('talked') }) : K.empty('hash', T('noTags'), T('noTagsSub'))); });
    const found = (q) => {
      const ppl = h('div'), s = stream(ctx, (after) => ctx.ask('search', { q, after: after ?? undefined }), { empty: () => (ppl.childElementCount ? h('span') : K.empty('search', T('noFound'), T('noFoundSub', { q }))), first: (d) => { const p = arr(d.people); ppl.replaceChildren(...(p.length ? [K.list(p.map((x) => ({ lead: face(x, 44), title: nameOf(x), sub: x.name ? at(x) : x.bio, run: () => profile(ctx, x.me ? null : key(x)), k: `ppl-${key(x)}` })), { title: T('people') })] : [])); } });
      box.replaceChildren(ppl, s.el); s.reload();
    };
    return { title: OS.say('search'), search(t) { if (t === last) return; last = t; if (t) found(t); else trends(); }, body(el) { el.append(box); if (last) found(last); else trends(); } };
  }
  function activityScreen(ctx) {
    const ICON = { like: 'heart', reply: 'message', again: 'repost', mention: 'person' };
    return { title: T('activity'), body(el) { const box = h('div', { class: 'chps' }); el.append(box); K.load(box, () => ctx.ask('activity'), (d) => { const l = arr(d.list); box.append(l.length ? K.list(l.map((a, i) => ({ lead: h('span', { class: `chp-did ${a.kind}` }, face(a.by, 44), h('i', {}, K.icon(ICON[a.kind]))), title: T(`did.${a.kind}`, { who: nameOf(a.by) }), sub: a.text || T('photo'), right: OS.ago(a.at), chevron: false, run: () => thread(ctx, a.id), k: `act-${i}-${a.id}` }))) : K.empty('bell', T('noActivity'), T('noActivitySub'))); ctx.keep('seen', OS.now()); OS.setBadge('chirps', 0); }); } };
  }
  OS.on('push:chirps:new', (d) => { if (d.parent) return; Chirps.fresh++; Chirps.feed?.news(); });
  OS.on('push:chirps:gone', ({ id }) => drop(id));
  OS.app({
    id: 'chirps', icon: 'bird', group: 'talk',
    words: {
      en: { app: 'Chirps', feed: 'City', activity: 'Activity', you: 'You', profile: 'Profile', new: 'New chirp', chirp: 'Chirp', reply: 'Reply', replyHint: 'Write a reply', what: 'What is going on in the city?', thread: 'Chirp', refresh: 'Refresh', like: 'Like', again: 'Re-chirp', more: 'More', photo: 'Photo', older: 'Show older', newOne: '{n} new chirp', newMany: '{n} new chirps', none: 'It is quiet', noneSub: 'Nobody has chirped of late. What everybody should know starts here.', first: 'Write the first', noReplies: 'No replies yet.', lost: 'What this answers is gone.', youAgain: 'You re-chirped', whoAgain: '{who} re-chirped', see: 'See {who}', message: 'Send a message', call: 'Call', delete: 'Delete', deleteAsk: 'Delete this chirp?', deleteText: 'It goes for everybody, with its likes.', deleted: 'Deleted', report: 'Report to staff', reportAsk: 'Report this chirp?', reportText: 'The staff of the server read it with who wrote it. It isn’t the police.', reportYes: 'Report', reported: 'The staff has it now', addPhoto: 'Add a photo', noPhoto: 'Remove photo', addTag: 'Add a #word', choosePhoto: 'Choose photo', editProfile: 'Edit profile', name: 'Name', bio: 'About you', editNote: 'Everybody can read this. Your number is always shown; your own name only if you write it here.', openId: 'Leonida ID', editId: 'Your name, @handle and picture come from your Leonida ID. What you write here stands only in Chirps.', noBio: 'Tell the city who you are, or don’t.', saved: 'Saved', statPost: 'chirp', statPosts: 'chirps', statLike: 'like', statLikes: 'likes', 'kind.posts': 'Chirps', 'kind.replies': 'Replies', 'kind.photos': 'Photos', 'kind.likes': 'Likes', 'empty.posts': 'No chirps', 'empty.replies': 'No replies', 'empty.photos': 'No photos', 'empty.likes': 'No likes yet', talked: 'Talked about now', tagOne: '{n} chirp', tagMany: '{n} chirps', noTags: 'Nothing stands out', noTagsSub: 'Words with a # in front come here.', people: 'People', noFound: 'Nothing found', noFoundSub: 'No chirp says “{q}”.', noActivity: 'Nothing yet', noActivitySub: 'Likes, replies and who names you come here.',
        'did.like': '{who} liked your chirp', 'did.reply': '{who} replied to you', 'did.again': '{who} re-chirped you', 'did.mention': '{who} named you', 'note.like': '{who} liked your chirp', 'note.reply': '{who} replied to you', 'note.again': '{who} re-chirped you', 'note.mention': '{who} named you', 'note.text': '{text}', 'note.photo': 'A photo', 'why.long': 'That is too long.', 'why.empty': 'Write something, or add a photo.', 'why.photo': 'This photo is no longer yours to share.', 'why.not_found': 'This isn’t there any more.', 'why.report': 'The staff has a report of yours already. Wait a minute.', 'why.slow': 'Not so fast.' },
      fr: { app: 'Chirps', feed: 'Ville', activity: 'Activité', you: 'Vous', profile: 'Profil', new: 'Nouveau chirp', chirp: 'Publier', reply: 'Répondre', replyHint: 'Écrire une réponse', what: 'Que se passe-t-il en ville ?', thread: 'Chirp', refresh: 'Actualiser', like: 'J’aime', again: 'Relayer', more: 'Plus', photo: 'Photo', older: 'Voir les plus anciens', newOne: '{n} nouveau chirp', newMany: '{n} nouveaux chirps', none: 'Tout est calme', noneSub: 'Personne n’a rien publié ces temps-ci. Ce que tout le monde doit savoir commence ici.', first: 'Écrire le premier', noReplies: 'Pas encore de réponse.', lost: 'Le chirp d’origine n’existe plus.', youAgain: 'Vous avez relayé', whoAgain: '{who} a relayé', see: 'Voir {who}', message: 'Envoyer un message', call: 'Appeler', delete: 'Supprimer', deleteAsk: 'Supprimer ce chirp ?', deleteText: 'Il disparaît pour tout le monde, avec ses j’aime.', deleted: 'Supprimé', report: 'Signaler à l’équipe', reportAsk: 'Signaler ce chirp ?', reportText: 'L’équipe du serveur le lit, avec son auteur. Ce n’est pas la police.', reportYes: 'Signaler', reported: 'L’équipe l’a reçu', addPhoto: 'Ajouter une photo', noPhoto: 'Retirer la photo', addTag: 'Ajouter un #mot', choosePhoto: 'Choisir', editProfile: 'Modifier le profil', name: 'Nom', bio: 'À propos de vous', editNote: 'Tout le monde peut lire ceci. Votre numéro est toujours visible ; votre vrai nom seulement si vous l’écrivez ici.', openId: 'Leonida ID', editId: 'Votre nom, votre @ et votre image viennent de votre Leonida ID. Ce que vous écrivez ici n’est que dans Chirps.', noBio: 'Dites à la ville qui vous êtes, ou pas.', saved: 'Enregistré', statPost: 'chirp', statPosts: 'chirps', statLike: 'j’aime', statLikes: 'j’aime', 'kind.posts': 'Chirps', 'kind.replies': 'Réponses', 'kind.photos': 'Photos', 'kind.likes': 'J’aime', 'empty.posts': 'Aucun chirp', 'empty.replies': 'Aucune réponse', 'empty.photos': 'Aucune photo', 'empty.likes': 'Aucun j’aime', talked: 'On en parle', tagOne: '{n} chirp', tagMany: '{n} chirps', noTags: 'Rien ne ressort', noTagsSub: 'Les mots précédés d’un # arrivent ici.', people: 'Personnes', noFound: 'Rien trouvé', noFoundSub: 'Aucun chirp ne dit « {q} ».', noActivity: 'Rien pour l’instant', noActivitySub: 'Les j’aime, les réponses et ceux qui vous citent arrivent ici.',
        'did.like': '{who} aime votre chirp', 'did.reply': '{who} vous a répondu', 'did.again': '{who} vous a relayé', 'did.mention': '{who} vous a cité', 'note.like': '{who} aime votre chirp', 'note.reply': '{who} vous a répondu', 'note.again': '{who} vous a relayé', 'note.mention': '{who} vous a cité', 'note.text': '{text}', 'note.photo': 'Une photo', 'why.long': 'C’est trop long.', 'why.empty': 'Écrivez quelque chose ou ajoutez une photo.', 'why.photo': 'Vous ne pouvez plus partager cette photo.', 'why.not_found': 'Ce n’est plus là.', 'why.report': 'L’équipe a déjà un signalement de vous. Attendez une minute.', 'why.slow': 'Pas si vite.' },
    },
    open(ctx, params, fresh) {
      if (fresh) {
        Chirps.ctx = ctx; Chirps.fresh = 0;
        Chirps.tabs = ctx.tabs([{ id: 'feed', icon: 'bird', label: T('feed'), screen: () => feedScreen(ctx) }, { id: 'search', icon: 'search', label: OS.say('search'), screen: () => searchScreen(ctx) }, { id: 'activity', icon: 'bell', label: T('activity'), screen: () => activityScreen(ctx) }, { id: 'you', icon: 'person', label: T('you'), screen: () => profile(ctx, null, true) }], params?.tab === 'activity' ? 'activity' : 'feed');
        ctx.watch('badge', (id, n) => { if (id === 'chirps') Chirps.tabs?.badge('activity', n); });
        Chirps.tabs.badge('activity', OS.badge('chirps'));
        me.get(ctx);
      }
      if (params?.id) thread(ctx, String(params.id));
      else if (params?.number) profile(ctx, String(params.number));
      else if (params?.tag) searchFor(ctx, `#${String(params.tag).replace(/^#/, '')}`);
      else if (params?.photo || params?.compose) compose(ctx, { photo: params.photo });
    },
    detail(ctx) { const id = Chirps.first ?? OS.state.chirps?.latest?.id; if (!id) return; OS.running.get('chirps').mark = `post-${id}`; thread(ctx, id); },
    close() { Chirps.first = null; Chirps.ctx = Chirps.tabs = Chirps.feed = null; seen.clear(); },
    widget: { sizes: ['m'], on: ['state', 'chirped'], draw(el) { const c = OS.state.chirps?.latest; el.append(h('div', { class: 'wg-chirp' }, h('header', {}, K.icon('bird'), h('b', {}, T('app')), c && h('time', {}, OS.ago(c.at))), c ? h('div', {}, h('b', { dir: 'auto' }, nameOf(c)), h('p', { dir: 'auto' }, c.text || T('photo'))) : h('p', {}, T('none')))); } },
  });
}
