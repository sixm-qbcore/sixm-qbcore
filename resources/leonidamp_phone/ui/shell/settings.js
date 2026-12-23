// Settings: how the phone looks, sounds and lies in the hand. Every choice is kept with the character by OS.setPref.
'use strict';
{
  const K = OS.kit, { h, icon, list, row } = K, { state, pref, setPref } = OS, S = OS.shell, arr = OS.arr;
  const t = (k, f) => OS.sayIn('settings', k, f);
  const all = () => [...OS.apps.values()].filter((a) => !a.hidden && (!a.when || OS.safe(a.when, state)) && !arr(state.config.off).includes(a.id)).sort((a, b) => OS.appName(a.id).localeCompare(OS.appName(b.id)));
  // A row with a switch: the whole row is pressed, the switch only shows.
  const line = (o) => { const r = K.switchRow(o); r.querySelector('.switch').dataset.small = '1'; return r; };
  const appRow = (a, more) => line({ lead: K.tile(a.id, 'sm'), title: OS.appName(a.id), ...more });
  const flag = (key, id, on) => { const o = { ...(pref(key) ?? {}) }; if (on) o[id] = true; else delete o[id]; setPref(key, o); };
  async function copy(text) {
    let ok = false;
    try { await navigator.clipboard.writeText(text); ok = true; } catch { const e = h('textarea', { value: text }); document.body.append(e); e.select(); try { ok = document.execCommand('copy'); } catch { /* the game's page may not */ } e.remove(); }
    OS.toast(ok ? t('copied') : text, ok ? 'ok' : '');
  }
  // Taken away in the middle of a drag (another window comes up) counts as let go.
  const letGo = (e) => { e.addEventListener('pointercancel', () => e.dispatchEvent(new PointerEvent('pointerup'))); return e; };
  const slide = (label, value, set, o, show) => { const v = h('i', { class: 'num' }, show(value)); return h('div', { class: 'card set-sl' }, h('span', {}, label, v), letGo(K.slider(value, (x) => { v.textContent = show(x); o.live?.(x); }, { ...o, label, end: (x) => set(+x.toFixed(2)) })), o.under); };
  const pct = (v) => `${Math.round(v * 100)}%`;

  // A photo from Photos: on a sheet over this page where Photos can do that.
  async function pickWall() {
    const take = (p) => { const id = typeof p === 'object' ? p?.id : p; if (id) setPref('wall', `photo:${id}`); return !!id; };
    if (!OS.photos?.pick) return OS.go('photos', { pick: (p) => { if (take(p)) open('wall'); } });
    if (take(await OS.photos.pick())) { const top = OS.running.get('settings')?.stack.at(-1); top?.update(); }
  }

  // ---- size and position: x and y are 0 to 1 of the free room, 0 at the left and the top, whichever way the words run
  OS.icons.place = { line: 'M3 8V4h4M17 4h4v4M21 16v4h-4M7 20H3v-4M9 7.5h6v9H9z' };
  const AT = [0, 0.5, 1], XS = ['left', 'middle', 'right'], YS = ['top', 'middle', 'bottom'], maps = new Set();
  const spot = () => ({ x: pref('x') ?? AT[XS.indexOf(pref('side'))] ?? 1, y: pref('y') ?? 1 });
  const placeName = (x, y) => { const a = AT.indexOf(x), b = AT.indexOf(y); return a < 0 || b < 0 ? t('own.place') : a === 1 && b === 1 ? t('centre') : `${t(YS[b])}, ${t(XS[a]).toLowerCase()}`; };
  const redraw = () => { for (const m of maps) if (m.el.isConnected) m.draw(); else maps.delete(m); };
  for (const e of ['look', 'form', 'folded']) OS.on(e, redraw);
  addEventListener('resize', () => requestAnimationFrame(redraw));
  // The game's screen, small, with the phone in it. Its nine places are buttons; draw(size) shows a size that isn't taken yet.
  function placeMap() {
    const now = h('i'), was = h('i', { class: 'was' }), name = h('i', { class: 'num' });
    const spots = AT.flatMap((y) => AT.map((x) => h('button', { 'data-k': `at-${x}-${y}`, 'aria-label': placeName(x, y), onclick: () => { OS.keep('os', 'x', x); setPref('y', y); } })));
    const el = h('div', { class: 'pl-map', role: 'group', 'aria-label': t('position') }, spots, was, now);
    const put = (e, k, at) => { const open_ = state.form === 'open', z = (parseFloat(OS.device.style.zoom) || 1) * k, w = Math.min(0.97, ((open_ ? 1080 : 536) * z) / innerWidth), ht = Math.min(0.96, (768 * z) / innerHeight); e.classList.toggle('wide', open_); for (const [p, v] of [['width', w], ['height', ht], ['left', 0.015 + at.x * (0.97 - w)], ['top', 0.02 + at.y * (0.96 - ht)]]) e.style[p] = `${(v * 100).toFixed(2)}%`; };
    const draw = (size) => {
      const at = spot(), from = pref('size');
      el.style.setProperty('--ar', (innerWidth / innerHeight).toFixed(3)); el.classList.toggle('trying', size !== undefined && size !== from);
      put(now, (size ?? from) / from, at); put(was, 1, at);
      name.textContent = placeName(at.x, at.y);
      spots.forEach((b, i) => b.setAttribute('aria-pressed', String(at.x === AT[i % 3] && at.y === AT[Math.floor(i / 3)])));
    };
    const m = { el, draw, card: h('div', { class: 'card set-sl' }, h('span', {}, t('position'), name), el) };
    draw(); maps.add(m);
    return m;
  }
  // The phone takes its new size when the slider is let go: under the pointer it would run away from it. The small screen shows it meanwhile.
  const sizing = () => { const m = placeMap(); return [slide(t('size'), pref('size'), (v) => setPref('size', v), { min: 0.75, max: 1.35, step: 0.05, icon: 'place', live: m.draw }, pct), m.card]; };
  OS.sizing = sizing; // for the first steps (shell.js)

  // ---- pages: also found by the search on the home screen
  const PAGES = {
    look: { icon: 'palette', words: 'theme dark light icons text motion thème sombre clair icônes', body(e) {
      e.append(S.themes(true), h('section', { class: 'group' }, h('h2', { class: 'group-t' }, OS.say('icons')), S.iconStyles()),
        list([{ icon: 'wallpaper', title: t('wall'), k: 'to-wall', run: () => open('wall') }, { icon: 'clock', title: t('clock'), right: t(`ck.${pref('clock')}`), k: 'to-clock', run: () => open('clock') }]));
      e.append(slide(OS.say('text.size'), pref('text'), (v) => setPref('text', v), { min: 0.9, max: 1.25, step: 0.05, icon: 'text-size', live: (v) => document.documentElement.style.setProperty('--type', v) }, pct),
        list([line({ icon: 'motion', title: t('motion'), sub: t('motion.sub'), on: document.documentElement.dataset.motion !== 'reduced', change: (v) => setPref('motion', v ? 'full' : 'reduced') })]));
    } },
    place: { icon: 'place', words: 'size position place move bigger smaller phone icons left right top bottom taille position place déplacer agrandir plus grand petit téléphone icônes gauche droite haut bas', body(e, api) {
      const some = ['phone', 'messages', 'camera', 'maps', 'wallet'], ids = [...new Set([...some.filter((id) => all().some((a) => a.id === id)), ...all().map((a) => a.id)])].slice(0, 5), prev = h('div', { class: 'pl-row', 'aria-hidden': 'true' }, ids.map((id) => K.tile(id)));
      S.paint(prev);
      if (!state.inHand) e.append(...sizing(), list([{ icon: 'place', title: t('move'), sub: t('move.sub'), chevron: false, k: 'move', run: () => OS.arrange?.() }]));
      e.append(slide(t('tile'), pref('tile') ?? 1, (v) => setPref('tile', v), { min: 0.8, max: 1.25, step: 0.05, icon: 'grid', live: (v) => OS.tryLook?.({ tile: v }), under: prev }, pct),
        list([{ icon: 'refresh', title: t('standard'), chevron: false, k: 'standard', run: () => { for (const k of state.inHand ? [] : ['size', 'x', 'y', 'side']) OS.keep('os', k, null); setPref('tile', null); api.update(); } }], { note: state.inHand ? t('place.hand') : null }));
    } },
    wall: { icon: 'wallpaper', words: 'wallpaper photo background fond', body(e, api) {
      const own = String(pref('wall')).startsWith('photo:'), prev = h('div', { class: 'set-prev' }); S.paint(prev); prev.append(h('div', { class: 'ck-prev' }));
      if (OS.apps.has('photos') && OS.shown(OS.apps.get('photos'))) e.append(list([{ icon: 'photo', title: t('own'), sub: own ? t('own.now') : t('own.sub'), k: 'own-photo', run: pickWall }]));
      if (own) e.append(prev);
      e.append(S.wallGrid(99, () => { if (own) api.update(); }));
    } },
    clock: { icon: 'clock', words: 'lock screen verrouillage horloge', body(e) {
      const box = h('div', { class: 'cks' });
      box.append(...S.CLOCKS.map((c) => { const b = h('button', { class: 'ckb', 'data-k': `ck-${c}`, 'aria-label': t(`ck.${c}`), 'aria-pressed': String(pref('clock') === c), onclick: () => { setPref('clock', c); for (const x of box.children) x.setAttribute('aria-pressed', String(x === b)); } }); S.paint(b); b.append(S.clockFace(c)); return b; }));
      e.append(box, list([line({ icon: 'lock', title: t('lock'), sub: t('lock.sub'), on: pref('lock') !== false, change: (v) => setPref('lock', v) })]));
    } },
    sound: { icon: 'bell', words: 'sounds notices notifications sons avis silence do not disturb', body(e) {
      e.append(list([line({ icon: 'bell-off', title: t('dnd'), sub: t('dnd.sub'), on: pref('dnd'), change: (v) => setPref('dnd', v) }), line({ icon: 'volume', title: OS.say('sounds'), sub: t('sounds.sub'), on: pref('sounds'), change: (v) => { setPref('sounds', v); if (v) OS.sound('note'); } })]),
        list(all().filter((a) => a.id !== 'settings').map((a) => appRow(a, { on: !pref('quiet')?.[a.id], change: (v) => flag('quiet', a.id, !v) })), { title: t('per.app'), note: t('per.app.note') }));
    } },
    screen: { icon: 'unfold', words: 'fold display brightness hand plier écran luminosité main', body(e) {
      if (!state.inHand) {
        const both = h('div', { class: 'set-form', role: 'group', 'aria-label': t('takeout') });
        for (const [id, on] of [['closed', false], ['opened', true]]) both.append(h('button', { class: `set-f${on ? ' wide' : ''}`, 'data-k': `form-${id}`, 'aria-pressed': String((pref('open') === true) === on), onclick: (ev) => { for (const b of both.children) b.setAttribute('aria-pressed', String(b === ev.currentTarget)); if ((state.form === 'open') !== on) OS.fold(on); else setPref('open', on); } }, h('i'), h('b', {}, t(id))));
        e.append(h('section', { class: 'group' }, h('h2', { class: 'group-t' }, t('takeout')), both, h('p', { class: 'note' }, t('takeout.note'))));
      }
      e.append(slide(OS.say('bright'), pref('bright'), (v) => setPref('bright', v), { min: 0.3, max: 1, step: 0.05, icon: 'brightness', live: (v) => document.documentElement.style.setProperty('--bright', v) }, pct));
      e.append(list([go('place')]));
      const where = h('section', { class: 'group' }); e.append(where);
      OS.game('mode').then((r) => { const d = r?.data; if (!d?.can || !where.isConnected) return; where.append(h('h2', { class: 'group-t' }, t('where')), K.segment([{ id: 'game', label: t('beside') }, { id: 'hand', label: t('hand') }], d.now, (v) => OS.game('mode', { set: v }).then((x) => { if (!x?.ok) OS.toast(OS.say('why.other'), 'error'); else if (v === 'hand') OS.toast(t('hand.how')); })), h('p', { class: 'note' }, t('where.note'))); });
    } },
    pairs: { icon: 'link', words: 'pairs two apps side by side paires deux côte à côte', body(e, api) {
      const now = Object.entries(pref('pairs') ?? {}).filter(([a, b]) => OS.apps.has(a) && OS.apps.has(b)), taken = new Set(now.flat());
      const put = (p) => { OS.keep('os', 'pairs', p); api.update(); };
      if (now.length) e.append(list(now.map(([a, b]) => ({ lead: h('span', { class: 'set-pair' }, K.tile(a, 'sm'), K.tile(b, 'sm')), title: `${OS.appName(a)} + ${OS.appName(b)}`, chevron: false, k: `pair-${a}`, right: t('pair.end'), run: async () => { if (!(await OS.confirm({ title: t('pair.q'), text: `${OS.appName(a)} + ${OS.appName(b)}`, yes: t('pair.end') }))) return; const p = { ...pref('pairs') }; delete p[a]; put(p); } })), { note: t('pairs.note') }));
      else e.append(K.empty('link', t('pairs.none'), t('pairs.none.sub')));
      const one = (title, not) => new Promise((done) => { let got = null; OS.menu(all().filter((a) => a.id !== not && !taken.has(a.id)).map((a) => ({ icon: a.icon, label: OS.appName(a.id), run: () => { got = a.id; } })), title).then(() => done(got)); });
      e.append(K.button(t('pair.new'), async () => { const a = await one(t('pair.left')); if (!a) return; const b = await one(t('pair.right'), a); if (b) put({ ...(pref('pairs') ?? {}), [a]: b }); }, { kind: 'main', wide: true, icon: 'plus' }));
    } },
    lang: { icon: 'globe', words: 'language langue english français', body(e) { e.append(S.languages(() => { const run = OS.running.get('settings'); run?.stack.forEach((x) => { if (x.screen.page) x.setTitle(t(`p.${x.screen.page}`)); }); })); } },
    apps: { icon: 'grid', words: 'apps off home applis accueil', body(e) {
      e.append(list([{ icon: 'edit', title: OS.say('edit.home'), sub: t('edit.sub'), run: () => S.edit() }]),
        list(all().filter((a) => a.id !== 'settings').map((a) => appRow(a, { on: !pref('off')?.[a.id], change: (v) => { flag('off', a.id, !v); if (!v) OS.quit(a.id); OS.fire('apps'); } })), { title: t('apps.on'), note: t('apps.note') }));
    } },
    storage: { icon: 'download', words: 'storage mémoire', body(e, api) {
      const size = (v) => new TextEncoder().encode(JSON.stringify(v ?? {})).length, FULL = 4000;
      const used = Object.entries(state.kept).map(([id, v]) => ({ id, n: size(v) })).filter((x) => x.n > 2).sort((a, b) => b.n - a.n), sum = used.reduce((a, x) => a + x.n, 0), kb = (n) => (n < 1000 ? `${n} B` : `${(n / 1000).toFixed(1)} KB`);
      e.append(h('div', { class: 'card set-stat' }, h('b', { class: 'num' }, kb(sum)), h('span', {}, t('kept', { n: used.length })), h('div', { class: 'meter' }, h('i', { style: { '--v': Math.max(0.01, Math.min(1, Math.max(0, ...used.map((x) => x.n)) / FULL)) } })), h('span', {}, t('kept.most', { n: kb(FULL) }))),
        used.length ? list(used.map((x) => ({ lead: x.id === 'os' ? undefined : K.tile(x.id, 'sm'), icon: 'settings', title: x.id === 'os' ? 'LeonidaOS' : OS.appName(x.id), right: kb(x.n), chevron: false, k: `kept-${x.id}`, run: x.id === 'os' ? null : async () => { if (!(await OS.confirm({ title: t('wipe', { app: OS.appName(x.id) }), text: t('wipe.text'), yes: OS.say('delete'), danger: true }))) return; OS.quit(x.id); for (const k of Object.keys(state.kept[x.id])) OS.keep(x.id, k, null); api.update(); } })), { title: t('by.app'), note: t('by.app.note') }) : null,
        list([{ icon: 'bell', title: t('notices.n', { n: state.notices.length }), sub: t('notices.sub'), right: state.notices.length ? OS.say('clear.all') : '', chevron: false, disabled: !state.notices.length, k: 'wipe-notices', run: () => { S.clear([...state.notices]); api.update(); } }, { icon: 'refresh', title: t('sync'), sub: t('sync.sub'), chevron: false, k: 'sync', run: K.once(async () => { const r = await OS.ask('os', 'refresh'); OS.toast(r.ok ? t('synced') : OS.why('os', r), r.ok ? 'ok' : 'error'); }) }]));
    } },
    about: { icon: 'info', words: 'about version credits leonidaos à propos crédits', body(e) {
      e.append(h('div', { class: 'card about' }, S.wordmark(60), h('b', {}, t('version', { v: '1.0' })), h('p', {}, t('about'))),
        list([{ title: t('model'), right: state.phone.label ?? '' }, { title: t('number'), right: state.me.number ?? '' }, { title: t('open.apps'), right: String(OS.running.size) }]),
        list([{ title: 'Barlow, Barlow Condensed', sub: t('cr.font'), lines: 2 }, { title: t('cr.art'), sub: t('cr.art.sub'), lines: 2 }], { title: t('credits') }));
    } },
  };
  const ORDER = ['look', 'place', 'wall', 'clock', 'sound', 'screen', 'pairs', 'lang', 'apps', 'storage', 'about'];
  OS.settingsPages = () => ORDER.map((id) => ({ id, title: t(`p.${id}`), icon: PAGES[id].icon, words: PAGES[id].words }));
  let ctx = null;
  const screen = (id) => ({ title: t(`p.${id}`), page: id, body: PAGES[id].body });
  const open = (id) => ctx.push(screen(id));
  const go = (id) => ({ icon: PAGES[id].icon, title: t(`p.${id}`), k: `p-${id}`, run: () => open(id) });

  const first = () => ({ title: () => OS.appName('settings'), page: null, body(e) {
    // Marked at the left is what lies open at the right, not what was pressed last.
    const run = OS.running.get('settings'), at = run?.stack.at(-1)?.screen.page; if (run) run.mark = at ? `p-${at}` : null;
    const own = OS.apps.has('account') && OS.shown(OS.apps.get('account')), a = state.account, near = OS.apps.get('contacts');
    const handle = a?.handle ? `@${String(a.handle).replace(/^@/, '')}` : null;
    e.append(h(own ? 'button' : 'div', { class: 'set-me', 'data-k': 'me', onclick: own ? () => OS.go('account') : null }, K.avatar(a?.name ?? state.me.name, { size: 66, photo: a?.photo ?? state.me.photo }), h('span', { class: 'isl-words' }, h('b', { dir: 'auto' }, a?.name ?? state.me.name ?? ''), h('span', {}, handle ?? state.me.number ?? ''), own && h('span', {}, t(a ? 'id.sub' : 'id.none'))), own && icon('next', 'go')));
    e.append(list([{ icon: 'copy' in OS.icons ? 'copy' : 'note', title: t('number'), right: state.me.number ?? '', chevron: false, k: 'copy', run: () => copy(state.me.number ?? '') }, near && OS.shown(near) && { icon: 'share', title: t('share'), k: 'share', run: () => OS.go('contacts', { share: true }) }]),
      list([line({ icon: 'bell-off', title: t('dnd'), on: pref('dnd'), change: (v) => setPref('dnd', v) }), go('sound')]), list([go('look'), go('place'), go('wall'), go('clock')]), list([go('screen'), go('pairs')]), list([go('lang'), go('apps'), go('storage'), go('about')]),
      list([{ icon: 'refresh', title: t('again'), sub: t('again.sub'), chevron: false, k: 'setup', run: () => S.setup() }, { icon: 'grid', title: t('reset'), danger: true, chevron: false, k: 'reset', run: async () => { if (await OS.confirm({ title: t('reset.q'), text: t('reset.text'), yes: t('reset.yes'), danger: true })) { S.reset(); OS.toast(t('reset.done'), 'ok'); } } }]));
  } });
  OS.app({
    id: 'settings', icon: 'settings', group: 'system',
    detail(c) { ctx = c; OS.running.get('settings').mark = 'p-look'; c.push(screen('look')); },
    open(c, params, fresh) {
      ctx = c;
      if (fresh) c.push(first());
      if (params?.page && PAGES[params.page]) { const run = OS.running.get('settings'); while (run.stack.length > 1) run.stack.pop().el.remove(); run.stack[0].el.classList.remove('under'); c.push(screen(params.page)); }
    },
    show() { OS.running.get('settings')?.stack[0]?.update(); },
    words: {
      en: { app: 'Settings', 'p.look': 'Appearance', 'p.wall': 'Wallpaper', 'p.clock': 'Lock screen', 'p.sound': 'Sounds & notices', 'p.screen': 'Fold & display', 'p.pairs': 'Pairs of apps', 'p.lang': 'Language', takeout: 'When you take it out', closed: 'Closed', opened: 'Open', 'takeout.note': 'Folding it with the button at its edge is remembered here too.', 'pairs.none': 'No pairs yet', 'pairs.none.sub': 'Two apps that open side by side whenever you open one of them on the unfolded phone.', 'pairs.note': 'Open one of the two on the unfolded phone and both come.', 'pair.new': 'New pair', 'pair.left': 'Left', 'pair.right': 'Right', 'pair.end': 'Part them', 'pair.q': 'Part these two?', 'id.sub': 'Leonida ID, Cloud and more', 'id.none': 'Set up your Leonida ID', again: 'Set up again', 'again.sub': 'The first steps once more. Nothing gets lost.', 'p.apps': 'Apps & home', 'p.storage': 'Storage', 'p.about': 'About', copy: 'Copy', share: 'Give it to somebody near', copied: 'Number copied', wall: 'Wallpaper', clock: 'Lock screen clock', 'ck.bold': 'Bold', 'ck.tall': 'Tall', 'ck.line': 'Outline', 'ck.calm': 'Calm',
        motion: 'Motion and effects', 'motion.sub': 'Off: everything just fades', own: 'Your own photo', 'own.sub': 'Pick one from Photos', 'own.now': 'In use now', lock: 'Lock screen', 'lock.sub': 'Shown when you take the phone out', dnd: 'Do not disturb', 'dnd.sub': 'No banners, no sounds. Calls still ring.', 'sounds.sub': 'Notices, keys and the shutter', 'per.app': 'Banners from', 'per.app.note': 'Off: no banner and no sound. It still waits in your notices.',
        'p.place': 'Size & position', size: 'Phone size', tile: 'Icon size', position: 'Position', left: 'Left', middle: 'Middle', right: 'Right', top: 'Top', bottom: 'Bottom', centre: 'Centre', 'own.place': 'Your own place', move: 'Move by hand', 'move.sub': 'Drag the phone to where you want it', standard: 'Back to standard', 'place.hand': 'The size and place of the phone are set while it is shown beside the game.', where: 'Show the phone', beside: 'Beside the game', hand: 'In the hand', 'where.note': 'In the hand, it is the screen of the phone your character holds.', 'hand.how': 'Take it out with the Up arrow.',
        'edit.sub': 'Move tiles, add widgets', 'apps.on': 'Apps on this phone', 'apps.note': 'Off: gone from home, library and search. What is in it stays.', kept: 'of settings, in {n} apps', 'kept.most': 'An app may keep {n}. The bar shows the fullest.', 'by.app': 'By app', 'by.app.note': 'Press one to clear its settings. Messages, photos and money are kept by the city, not here.', wipe: 'Clear {app}?', 'wipe.text': 'Its settings on this phone go back to how they were.', 'notices.n': 'Notices: {n}', 'notices.sub': 'The newest fifty are kept', sync: 'Fetch everything again', 'sync.sub': 'If something looks out of date', synced: 'All up to date',
        version: 'Version {v}', about: 'The phone of Leonida. Made for this city and nowhere else.', model: 'Phone', number: 'Number', 'open.apps': 'Open apps', credits: 'Thanks to', 'cr.font': 'By Jeremy Tribby. SIL Open Font License 1.1.', 'cr.art': 'Icons and wallpapers', 'cr.art.sub': 'Drawn for LeonidaOS.', reset: 'Reset home screen', 'reset.q': 'Reset the home screen?', 'reset.text': 'Tiles and widgets go back to where they were at first. Nothing in your apps changes.', 'reset.yes': 'Reset', 'reset.done': 'Home screen reset' },
      fr: { app: 'Réglages', 'p.look': 'Apparence', 'p.wall': 'Fond d’écran', 'p.clock': 'Écran verrouillé', 'p.sound': 'Sons et avis', 'p.screen': 'Pliage et écran', 'p.pairs': 'Applis en paire', 'p.lang': 'Langue', takeout: 'Quand vous le sortez', closed: 'Fermé', opened: 'Ouvert', 'takeout.note': 'Le plier avec le bouton du bord est retenu ici aussi.', 'pairs.none': 'Aucune paire', 'pairs.none.sub': 'Deux applis qui s’ouvrent côte à côte dès que vous ouvrez l’une d’elles sur le téléphone déplié.', 'pairs.note': 'Ouvrez l’une des deux sur le téléphone déplié et l’autre vient aussi.', 'pair.new': 'Nouvelle paire', 'pair.left': 'À gauche', 'pair.right': 'À droite', 'pair.end': 'Séparer', 'pair.q': 'Séparer ces deux applis ?', 'id.sub': 'Leonida ID, Cloud et plus', 'id.none': 'Créer votre Leonida ID', again: 'Refaire la configuration', 'again.sub': 'Les premiers pas encore une fois. Rien n’est perdu.', 'p.apps': 'Applis et accueil', 'p.storage': 'Stockage', 'p.about': 'À propos', copy: 'Copier', share: 'Le donner à quelqu’un tout près', copied: 'Numéro copié', wall: 'Fond d’écran', clock: 'Horloge verrouillée', 'ck.bold': 'Affirmée', 'ck.tall': 'Haute', 'ck.line': 'Contour', 'ck.calm': 'Calme',
        motion: 'Mouvements et effets', 'motion.sub': 'Sans : de simples fondus', own: 'Votre photo', 'own.sub': 'À choisir dans Photos', 'own.now': 'Utilisée en ce moment', lock: 'Écran verrouillé', 'lock.sub': 'Affiché quand vous sortez le téléphone', dnd: 'Ne pas déranger', 'dnd.sub': 'Ni bannière ni son. Les appels sonnent.', 'sounds.sub': 'Avis, touches et photo', 'per.app': 'Bannières de', 'per.app.note': 'Sans : ni bannière ni son. L’avis attend quand même dans la liste.',
        'p.place': 'Taille et position', size: 'Taille du téléphone', tile: 'Taille des icônes', position: 'Position', left: 'Gauche', middle: 'Milieu', right: 'Droite', top: 'Haut', bottom: 'Bas', centre: 'Centre', 'own.place': 'Votre propre place', move: 'Déplacer à la main', 'move.sub': 'Faites glisser le téléphone où vous voulez', standard: 'Revenir au réglage de base', 'place.hand': 'La taille et la place du téléphone se règlent quand il est affiché à côté du jeu.', where: 'Afficher le téléphone', beside: 'À côté du jeu', hand: 'En main', 'where.note': 'En main, c’est l’écran du téléphone que tient votre personnage.', 'hand.how': 'Sortez-le avec la flèche du haut.',
        'edit.sub': 'Déplacer les applis, ajouter des widgets', 'apps.on': 'Applis de ce téléphone', 'apps.note': 'Sans : plus sur l’accueil ni dans la recherche. Le contenu reste.', kept: 'de réglages, dans {n} applis', 'kept.most': 'Une appli peut garder {n}. La barre montre la plus pleine.', 'by.app': 'Par appli', 'by.app.note': 'Appuyez pour effacer ses réglages. Messages, photos et argent sont gardés par la ville, pas ici.', wipe: 'Effacer {app} ?', 'wipe.text': 'Ses réglages sur ce téléphone reviennent au début.', 'notices.n': 'Avis : {n}', 'notices.sub': 'Les cinquante derniers sont gardés', sync: 'Tout recharger', 'sync.sub': 'Si quelque chose semble périmé', synced: 'Tout est à jour',
        version: 'Version {v}', about: 'Le téléphone de Leonida. Fait pour cette ville et nulle autre.', model: 'Téléphone', number: 'Numéro', 'open.apps': 'Applis ouvertes', credits: 'Merci à', 'cr.font': 'Par Jeremy Tribby. SIL Open Font License 1.1.', 'cr.art': 'Icônes et fonds d’écran', 'cr.art.sub': 'Dessinés pour LeonidaOS.', reset: 'Réinitialiser l’accueil', 'reset.q': 'Réinitialiser l’accueil ?', 'reset.text': 'Applis et widgets reprennent leur place du début. Rien ne change dans vos applis.', 'reset.yes': 'Réinitialiser', 'reset.done': 'Accueil réinitialisé' },
    },
  });
}
