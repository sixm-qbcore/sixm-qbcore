// Leonida ID and Leonida Cloud: name and face, passcode, what is kept, phones, who sees where one is, the family.
// The server part is server/apps/account.luau. The first start of the phone borrows OS.accountSetup from here, the lock screen
// OS.accountForgot().
'use strict';
{
  const K = OS.kit, { h, icon, text } = K, arr = OS.arr, S = OS.state;
  const L = (key, f) => OS.sayIn('account', key, f), me = () => S.account || null;
  const ask = (op, data) => OS.ask('account', op, data), no = (r) => OS.toast(OS.why('account', r), 'error');
  const size = (b) => (b >= 1048576 ? `${(b / 1048576).toFixed(b < 10485760 ? 1 : 0)} MB` : b >= 1024 ? `${Math.round(b / 1024)} KB` : `${b} B`);
  const day = (t) => OS.time(t, { hour: undefined, minute: undefined, day: 'numeric', month: 'long', year: 'numeric' });
  // How long a share still goes, kept right by refresh() while it is on the screen.
  const lasts = (t) => { const m = Math.max(1, Math.ceil((t - OS.now()) / 60)); return L('till', { time: m > 90 ? L('n.hours', { n: Math.round(m / 60) }) : L('n.minutes', { n: m }) }); };
  const lasting = (e, t) => { if (t) { e.classList.add('ac-left'); e.dataset.till = t; e.textContent = lasts(t); } return e; };
  const refresh = (root) => { for (const e of root.querySelectorAll('.ac-left')) { const w = lasts(+e.dataset.till); if (e.textContent !== w) e.textContent = w; } };
  const TONES = [0, 72, 144, 216, 288, 359];
  const face = (a, px = 44) => { const e = K.avatar(a?.name, { size: px, photo: a?.photo, seed: a?.handle ?? a?.number }); if (a?.hue !== undefined && a?.hue !== null) e.style.setProperty('--h', a.hue); return e; };
  const plate = (t, cls = '') => h('span', { class: `plate ac-plate ${cls}`.trim(), dir: 'auto' }, text(t));
  const group = (t, ...kids) => h('section', { class: 'group' }, t && h('h2', { class: 'group-t' }, t), ...kids);
  const note = (t, cls = '') => h('p', { class: `note ${cls}`.trim() }, t);
  // What the server says of the account now; a page that already knows more isn't set back.
  const learn = (v) => { if (v === undefined || v === true) return; S.account = v || null; OS.fire('state'); };
  OS.on('push:account:changed', learn);

  // ------------------------------------------------------------------ the passcode, typed on a sheet
  // pad({title, text, digits, send(code) -> true | words}): true closes it. Resolves with the code, or null.
  function pad(o) {
    return OS.sheet({ title: o.title, body: (el, api) => {
      let code = '', busy = false, digits = o.digits;
      const hint = h('p', { class: 'note mid ac-hint', role: 'status' }, text(o.text)), cells = h('div', { class: 'ac-cells' });
      const draw = () => cells.replaceChildren(...Array.from({ length: digits }, (_, i) => h('i', { class: i < code.length ? 'on' : '' })));
      const type = async (k) => {
        if (busy) return;
        code = k === '' ? code.slice(0, -1) : (code + k).slice(0, digits); draw(); OS.sound('key');
        if (code.length < digits) return;
        busy = true;
        const r = await o.send(code);
        busy = false;
        if (r === true) return api.close(code);
        code = ''; draw(); hint.textContent = r || text(o.text); hint.classList.toggle('bad', !!r);
        if (r && !OS.reduced()) cells.animate([{ transform: 'translateX(-6px)' }, { transform: 'translateX(5px)' }, { transform: 'translateX(-2px)' }, { transform: 'none' }], { duration: 260 });
      };
      api.keys = (e) => { if (!/^(\d|Backspace)$/.test(e.key) || !el.isConnected) return; e.preventDefault(); e.stopImmediatePropagation(); type(e.key === 'Backspace' ? '' : e.key); };
      addEventListener('keydown', api.keys, true); pad.off = () => removeEventListener('keydown', api.keys, true);
      el.append(hint);
      if (o.choose) el.append(K.segment([{ id: 4, label: L('code.n', { n: 4 }) }, { id: 6, label: L('code.n', { n: 6 }) }], digits, (n) => { digits = n; code = ''; draw(); }));
      el.append(cells, K.keypad(type, { right: { icon: 'erase', label: OS.say('erase'), run: () => type('') } }));
      if (o.forgot) el.append(K.button(L('code.forgot'), () => { api.close(); forgot(); }, { kind: 'plain', wide: true }));
      draw();
    } }).then((v) => { pad.off?.(); return typeof v === 'string' ? v : null; });
  }
  const left = (t) => { const s = Math.max(1, t - OS.now()); return s > 5400 ? L('n.hours', { n: Math.ceil(s / 3600) }) : s > 90 ? L('n.minutes', { n: Math.ceil(s / 60) }) : L('n.seconds', { n: s }); };
  // Runs a deed that wants the passcode: asks for it only when there is one. deed(code) -> the server's answer. -> data or null
  async function withCode(title, deed) {
    if (!me()?.locked) { const r = await deed(undefined); if (r.ok) return r.data ?? true; no(r); return null; }
    let out = null;
    await pad({ title, text: L('code.now'), digits: me().locked, forgot: true, send: async (code) => { const r = await deed(code); if (r.ok) { out = r.data ?? true; return true; } return r.why === 'code_wait' && me()?.wait ? L('code.wait', { time: left(me().wait) }) : OS.why('account', r); } });
    return out;
  }
  // A new one, typed twice. -> the code or null
  async function fresh(first, title) {
    let digits = 4;
    const one = await pad({ title: title ?? L('code.new'), text: L('code.warn'), digits, choose: first, send: async (c) => { digits = c.length; return true; } });
    if (!one) return null;
    const two = await pad({ title: L('code.again'), text: L('code.again.text'), digits, send: async (c) => (c === one ? true : L('code.other')) });
    return two && one;
  }
  function forgot() {
    return OS.sheet({ title: L('code.forgot'), body: (el, api) => {
      const at = me()?.reset, due = at && at <= OS.now();
      const done = () => { api.close(); OS.toast(L('code.gone'), 'ok'); };
      const go = (way) => K.once(async () => { const r = await ask('reset', { way }); if (!r.ok) return no(r); if (r.data.done) return done(); if (S.account) S.account.reset = r.data.at; api.update(); });
      el.append(note(L('forgot.text')), K.list([
        S.has.id && { icon: 'id', title: L('forgot.card'), sub: L('forgot.card.sub'), lines: 2, run: go('card') },
        { icon: 'timer', title: due ? L('forgot.due') : at ? L('forgot.till', { time: OS.until(at) }) : L('forgot.wait'), sub: due ? null : L(at ? 'forgot.till.sub' : 'forgot.wait.sub'), lines: 2, disabled: at && !due, run: go('wait') }]));
    } });
  }
  OS.accountForgot = forgot;

  // ------------------------------------------------------------------ name, face and handle: the same parts at the first start and later
  // handleField({value, change(handle or null)}): looks while one types whether it can be had
  function handleField({ value = '', change, from = 0, k = 'handle' }) {
    const say = h('p', { class: 'ac-say', role: 'status' }), own = me()?.handle;
    let t = 0, turn = 0;
    const tell = (words, tone, i) => { say.className = `ac-say ${tone}`; say.replaceChildren(...[i && icon(i), h('span', {}, words)].filter(Boolean)); };
    const look = (v) => {
      clearTimeout(t); const mine = ++turn; change(null);
      v = v.trim().toLowerCase().replace(/^@/, '');
      if (!v) return tell(L('handle.rule'), '');
      if (v === own) { change(v); return tell(L(from > OS.now() ? 'handle.from' : 'handle.yours', { time: from ? day(from) : '' }), ''); }
      tell(L('handle.look'), '');
      t = setTimeout(async () => { const r = await ask('check', { handle: v }); if (mine !== turn || !say.isConnected) return; if (!r.ok) { if (r.why === 'slow') return look(v); return tell(OS.why('account', r), 'bad', 'alert'); } if (r.data.free) { change(r.data.handle); tell(L('handle.free', { handle: r.data.handle }), 'ok', 'check'); } else tell(L(`why.${r.data.reason ?? 'taken'}`), 'bad', 'close'); }, 260);
    };
    const f = K.field({ placeholder: L('handle'), value, max: 21, change: look, k });
    f.setAttribute('dir', 'ltr'); f.autocapitalize = 'off';
    const e = h('label', { class: 'labelled ac-handle' }, h('span', {}, L('handle')), h('div', {}, h('i', { 'aria-hidden': 'true' }, '@'), f), say);
    e.set = (v) => { f.value = v; look(v); }; e.input = f;
    queueMicrotask(() => look(value));
    return e;
  }
  function facePicker(v, change) {
    const box = h('div', { class: 'ac-face' });
    const draw = () => box.replaceChildren(face({ ...v, hue: v.hue ?? undefined }, 116), h('div', { class: 'ac-face-r' },
      h('div', { class: 'ac-face-b' }, K.button(L(v.photo ? 'photo.other' : 'photo.pick'), async () => { const id = await OS.photos?.pick?.(); if (id) { v.photo = id; draw(); change(); } }, { icon: 'photo', k: 'photo' }), v.photo && K.button(L('photo.none'), () => { v.photo = ''; draw(); change(); }, { kind: 'plain', k: 'nophoto' })),
      !v.photo && h('div', { class: 'ac-tones', role: 'radiogroup', 'aria-label': L('tone') }, ...TONES.map((t, i) => h('button', { role: 'radio', 'aria-checked': String(v.hue === t), 'aria-label': `${L('tone')} ${i + 1}`, 'data-k': `tone-${i}`, onclick: () => { v.hue = t; draw(); change(); box.querySelector(`[data-k="tone-${i}"]`)?.focus(); } }, face({ name: v.name, hue: t }, 38))))));
    draw(); box.redraw = draw;
    return box;
  }

  // For the first start (ui/shell) and for "Make a Leonida ID" here: [{id, title, text, skip, body(el, api), next(api)}]
  const draft = { name: '', handle: null, typed: null, list: null, photo: '', hue: null };
  OS.accountSetup = { steps: [
    { id: 'name', title: () => L('make.name'), text: () => L('make.name.text'),
      body(el) {
        const d = draft; d.name ||= S.account?.name ?? S.me.name ?? '';
        const ideas = h('div', { class: 'ac-ideas' }), field = handleField({ value: d.typed ?? S.account?.handle ?? '', change: (v) => { d.handle = v; if (v) d.typed = v; } });
        const draw = () => ideas.replaceChildren(...arr(d.list).map((x) => h('button', { 'data-k': `idea-${x}`, onclick: () => field.set(x) }, `@${x}`)));
        el.append(K.field({ label: L('name'), value: d.name, max: 32, k: 'name', change: (v) => { d.name = v; } }), field, ideas, note(L('make.reach')));
        if (d.list) draw(); else ask('suggest').then((r) => { if (!r.ok) return; d.list = arr(r.data.list); if (!el.isConnected) return; draw(); if (!field.input.value && d.list[0]) field.set(d.list[0]); });
      },
      async next() {
        const d = draft, name = d.name.trim();
        if (!name) { OS.toast(L('why.name'), 'error'); return false; }
        if (!d.handle) { OS.toast(L('make.handle'), 'error'); return false; }
        const r = await ask(S.account ? 'update' : 'create', { handle: d.handle, name });
        if (!r.ok) { no(r); return false; }
        learn(r.data); return true;
      } },
    { id: 'face', title: () => L('make.face'), text: () => L('make.face.text'),
      body(el) { draft.photo ||= S.account?.photo ?? ''; draft.hue ??= S.account?.hue ?? TONES[2]; const v = draft; el.append(facePicker(Object.defineProperty(v, 'name', { value: S.account?.name ?? v.name, writable: true, enumerable: true, configurable: true }), () => {})); },
      async next() { const r = await ask('update', { photo: draft.photo || '', hue: draft.hue ?? undefined }); if (!r.ok) { no(r); return false; } learn(r.data); return true; } },
    { id: 'code', skip: true, title: () => L('make.code'), text: () => L('make.code.text'),
      body(el, api) {
        const on = !!S.account?.locked;
        el.append(h('div', { class: 'ac-lockart', 'aria-hidden': 'true' }, icon('lock'), ...Array.from({ length: S.account?.locked ?? 4 }, () => h('i', { class: on ? 'on' : '' }))), K.button(L(on ? 'code.set' : 'code.make'), on ? null : async () => { const c = await fresh(true); if (!c) return; const r = await ask('setCode', { code: c }); if (!r.ok) return no(r); if (S.account) S.account.locked = c.length; OS.toast(L('code.done'), 'ok'); api.update(); }, { icon: on ? 'check' : 'lock', wide: true, disabled: on, k: 'make-code' }), note(L('code.warn')));
      },
      next: () => true },
  ] };
  function makeScreen(ctx) {
    let at = 0, api;
    const step = () => OS.accountSetup.steps[at];
    const go = K.once(async () => { if ((await step().next(api)) === false) return; at++; if (at >= OS.accountSetup.steps.length) { at = 0; OS.toast(L('make.done'), 'ok'); return ctx.pop(); } api.update(); api.body.scrollTop = 0; });
    return { title: L('make'), large: false, onBack() { if (!at) return false; at--; api.update(); return true; },
      body(el, a) { api = a; const box = h('div', { class: 'ac-step' }); el.append(h('div', { class: 'ac-steps', 'aria-hidden': 'true' }, ...OS.accountSetup.steps.map((_, i) => h('i', { class: i <= at ? 'on' : '' }))), h('h1', { class: 'ac-h' }, plate(step().title)), note(text(step().text)), box); step().body(box, { ...a, update: () => a.update() }); el.append(K.button(OS.say(at === OS.accountSetup.steps.length - 1 ? 'done' : 'next'), go, { kind: 'main', wide: true, k: 'make-next' })); } };
  }

  // ------------------------------------------------------------------ the first screen
  const seers = () => { const a = me(); if (!a) return { n: 0 }; const live = arr(a.seen).filter((t) => t === 0 || t > OS.now()), n = live.length + (a.familySees || 0); return { n, till: !a.familySees && live.length && live.every((t) => t > 0) ? Math.max(...live) : 0 }; };
  function homeScreen(ctx) {
    return { title: L('id'), large: false, body(el) {
      const a = me();
      if (!a) {
        el.append(h('div', { class: 'ac-hero none' }, h('span', { class: 'ac-mark' }, icon('id')), h('h1', {}, plate(L('none'))), h('p', {}, L('none.text')), K.button(L('make'), () => ctx.push(makeScreen(ctx)), { kind: 'main', wide: true, icon: 'plus', k: 'make' })),
          K.list(['one', 'two', 'three', 'four'].map((x, i) => ({ icon: ['chat', 'cloud', 'pin', 'people'][i], title: L(`none.${x}`), sub: L(`none.${x}.sub`), lines: 2 }))));
        return;
      }
      const see = seers();
      el.append(h('button', { class: 'ac-hero', 'data-k': 'hero', onclick: () => ctx.push(nameScreen(ctx)) }, h('span', { class: 'ac-brand' }, h('b', {}, L('id')), h('small', { class: 'num' }, L('since', { day: OS.time(a.made, { hour: undefined, minute: undefined, month: 'short', year: 'numeric' }) }))), face(a, 104), h('span', { class: 'ac-hero-t' }, plate(a.name), h('span', { class: 'ac-at' }, `@${a.handle}`), a.bio && h('span', { class: 'ac-bio', dir: 'auto' }, a.bio))));
      if (see.n) el.append(h('div', { class: 'ac-live' }, h('i'), h('span', {}, h('b', {}, L(see.n === 1 ? 'live.one' : 'live.many', { n: see.n })), lasting(h('small', {}, L('live.open')), see.till)), K.button(L('stop'), K.once(async () => { const r = await ask('stop', { all: true }); if (!r.ok) return no(r); OS.toast(L('live.gone'), 'ok'); }), { kind: 'danger', k: 'stop-all' })));
      el.append(K.list([
        { icon: 'person', title: L('me'), k: 'go-me', run: () => ctx.push(nameScreen(ctx)) },
        { icon: 'lock', title: L('code'), right: L(a.locked ? 'on' : 'off'), k: 'go-code', run: () => ctx.push(codeScreen(ctx)) },
        { icon: 'shield', title: L('privacy'), k: 'go-privacy', run: () => ctx.push(privacyScreen(ctx)) }]),
      K.list([
        { icon: 'cloud', title: L('cloud'), k: 'go-cloud', run: () => ctx.push(cloudScreen(ctx)) },
        { icon: OS.icons?.unfold ? 'unfold' : 'phone', title: L('phones'), k: 'go-phones', run: () => ctx.push(phonesScreen(ctx)) },
        { icon: 'pin', title: L('people'), k: 'go-people', run: () => ctx.push(peopleScreen(ctx)) },
        { icon: 'people', title: L('family'), badge: a.asks, k: 'go-family', run: () => ctx.push(familyScreen(ctx)) }]));
    } };
  }

  // ------------------------------------------------------------------ name and photo
  function nameScreen(ctx) {
    const a = me() ?? {}, v = { name: a.name, bio: a.bio ?? '', photo: a.photo ?? '', hue: a.hue ?? null, handle: a.handle };
    let from = 0, save, field;
    const changed = () => { const b = me() ?? {}; return v.name.trim() !== b.name || v.bio.trim() !== (b.bio ?? '') || (v.photo || '') !== (b.photo ?? '') || (v.hue ?? null) !== (b.hue ?? null) || (v.handle && v.handle !== b.handle); };
    const ready = () => { if (save) save.disabled = !v.handle || !v.name.trim() || !changed(); };
    return { title: L('me'),
      body(el) {
        const pick = facePicker(v, ready);
        field = handleField({ value: v.typed ?? v.handle, from, change: (x) => { v.handle = x; if (x) v.typed = x; ready(); } });
        el.append(h('div', { class: 'card pad' }, pick), K.field({ label: L('name'), value: v.name, max: 32, k: 'name', change: (x) => { v.name = x; ready(); } }), K.field({ label: L('bio'), placeholder: L('bio.hint'), value: v.bio, max: 80, k: 'bio', change: (x) => { v.bio = x; ready(); } }), field, note(L('handle.week')));
      },
      foot(el) { save = K.button(OS.say('save'), K.once(async () => { const b = me() ?? {}, d = { name: v.name, bio: v.bio, photo: v.photo || '', hue: v.hue ?? undefined }; if (v.handle !== b.handle) d.handle = v.handle; const r = await ask('update', d); if (!r.ok) return no(r); learn(r.data); v.name = r.data.name; v.bio = r.data.bio ?? ''; ready(); OS.toast(L('saved'), 'ok'); }), { kind: 'main', wide: true, k: 'save' }); el.append(save); ready(); },
      onShow(api) { ask('me').then((r) => { if (r.ok && r.data.handleFrom) { from = r.data.handleFrom; if (api?.el?.isConnected && !field.input.matches(':focus')) { const n = handleField({ value: v.handle ?? '', from, change: (x) => { v.handle = x; if (x) v.typed = x; ready(); } }); n.input.disabled = true; field.replaceWith(n); field = n; } } }); },
    };
  }

  // ------------------------------------------------------------------ passcode
  function codeScreen(ctx) {
    return { title: L('code'), body(el, api) {
      const n = me()?.locked;
      el.append(h('div', { class: `ac-lockart${n ? ' set' : ''}`, 'aria-hidden': 'true' }, icon(n ? 'lock' : 'unlock'), ...Array.from({ length: n ?? 4 }, () => h('i', { class: n ? 'on' : '' }))), note(L(n ? 'code.is' : 'code.isnt')));
      if (!n) el.append(K.button(L('code.make'), async () => { const c = await fresh(true); if (!c) return; const r = await ask('setCode', { code: c }); if (!r.ok) return no(r); OS.toast(L('code.done'), 'ok'); api.update(); }, { kind: 'main', wide: true, icon: 'lock', k: 'make-code' }));
      else el.append(K.list([
        { icon: 'edit', title: L('code.change'), run: async () => { let old; const ok = await withCode(L('code.old'), async (c) => { const r = await ask('unlock', { code: c }); if (!r.ok) return r; if (r.data.right) { old = c; return r; } return { ok: false, text: r.data.until ? L('code.wait', { time: left(r.data.until) }) : L('code.left', { n: r.data.left }) }; }); if (!ok || !old) return; const c = await fresh(true); if (!c) return; const r = await ask('setCode', { code: c, old }); if (!r.ok) return no(r); OS.toast(L('code.done'), 'ok'); api.update(); } },
        { icon: 'unlock', title: L('code.drop'), danger: true, run: async () => { if (await withCode(L('code.drop'), (old) => ask('dropCode', { old }))) { OS.toast(L('code.gone'), 'ok'); api.update(); } } },
        { icon: 'info', title: L('code.forgot'), run: forgot }]));
      el.append(note(L('code.warn')));
    }, onShow(api) { ctx.watch('state', () => { if (api.el.isConnected && api.n !== me()?.locked) { api.n = me()?.locked; api.update(); } }); api.n = me()?.locked; } };
  }

  // ------------------------------------------------------------------ Leonida Cloud
  const KINDS = { photos: 'photo', messages: 'message', mail: 'mail', notes: 'note', contacts: 'person', calls: 'phone', places: 'pin', scores: 'trophy', notices: 'bell', settings: 'settings' };
  const SWITCHES = { calls: 'phone', notices: 'bell', scores: 'trophy', payees: 'wallet', sums: 'calculator' };
  const GAMES = ['serpent', 'blocks', 'pairs', 'merge'];
  function cloudScreen(ctx) {
    return { title: L('cloud'), body(el, api) {
      const box = h('div', { class: 'ac-flow' }); el.append(box);
      K.load(box, () => ask('cloud'), (d) => {
        const list = Object.keys(KINDS).filter((k) => d.kinds[k]).map((k) => ({ k, ...d.kinds[k] })), total = list.reduce((s, x) => s + x.bytes, 0), big = [...list].sort((a, b) => b.bytes - a.bytes);
        const [num, unit] = size(total).split(' ');
        box.append(h('div', { class: 'card pad ac-room' }, h('div', { class: 'ac-total' }, h('b', { class: 'num' }, num), h('span', {}, unit), h('small', {}, L('kept.now'))),
          h('div', { class: 'ac-bar', 'aria-hidden': 'true' }, ...big.filter((x) => x.bytes > 0).slice(0, 5).map((x, i) => h('i', { style: { '--g': Math.max(x.bytes / total, 0.012), '--t': i } }))),
          h('div', { class: 'ac-key' }, ...big.filter((x) => x.bytes > 0).slice(0, 4).map((x, i) => h('span', { style: { '--t': i } }, h('i'), L(`k.${x.k}`))))),
        K.list(list.map((x) => ({ icon: KINDS[x.k], title: L(`k.${x.k}`), sub: x.most ? L('of', { n: x.n, most: x.most }) : x.k === 'settings' ? L('apps', { n: x.n }) : L('n', { n: x.n }), right: size(x.bytes) })), { title: L('room') }),
        K.list(Object.keys(SWITCHES).map((k) => K.switchRow({ icon: SWITCHES[k], title: L(`s.${k}`), sub: L(`s.${k}.sub`), lines: 2, on: !d.off?.[k], change: async (on, undo) => { const r = await ask('keep', { key: k, on }); if (!r.ok) { undo(); no(r); } } })), { title: L('keep'), note: L('keep.note') }),
        K.list([{ icon: 'info', title: L('what'), run: () => ctx.push(whatScreen(ctx, d)) }, { icon: 'refresh', title: L('afresh'), danger: true, run: () => ctx.push(afreshScreen(ctx, d, () => api.update())) }]));
      }, 6);
    } };
  }
  function whatScreen(ctx, d) {
    const days = d.days;
    return { title: L('what'), body(el) { el.append(note(L('what.text')), h('dl', { class: 'card ac-what' }, ...['id', ...Object.keys(KINDS), 'code', 'place'].flatMap((k) => [h('dt', {}, icon(KINDS[k] ?? { id: 'id', code: 'lock', place: 'pin' }[k]), L(`k.${k}`)), h('dd', {}, L(`w.${k}`, { n: days, most: d.kinds[k]?.most ?? '' }))]))); } };
  }
  function afreshScreen(ctx, d, then) {
    const on = new Set();
    return { title: L('afresh'), body(el, api) {
      const list = Object.keys(KINDS).filter((k) => d.kinds[k]);
      el.append(note(L('afresh.text')), h('div', { class: 'card rows' }, ...list.map((k) => h('button', { class: 'row ac-tick', role: 'checkbox', 'aria-checked': String(on.has(k)), 'data-k': `af-${k}`, onclick: (e) => { if (on.has(k)) on.delete(k); else on.add(k); e.currentTarget.setAttribute('aria-checked', String(on.has(k))); api.go.disabled = !on.size; } }, h('i', {}, icon('check')), h('span', { class: 'row-mid' }, h('span', { class: 'row-t' }, L(`k.${k}`)), h('span', { class: 'row-s two' }, L(`a.${k}`))), h('span', { class: 'row-r' }, k === 'settings' ? '' : String(d.kinds[k].n))))));
    }, foot(el, api) {
      api.go = K.button(L('afresh.go'), async () => {
        const kinds = [...on];
        if (!(await OS.confirm({ title: L('afresh.sure'), text: L('afresh.sure.text', { list: kinds.map((k) => L(`k.${k}`)).join(', ') }), yes: OS.say('delete'), danger: true }))) return;
        if (!(await withCode(L('afresh'), (code) => ask('clear', { kinds, code })))) return;
        forgetHere(kinds); OS.toast(L('afresh.done'), 'ok'); ctx.pop(); then();
      }, { kind: 'danger', wide: true, disabled: true, k: 'af-go' });
      el.append(api.go);
    } };
  }
  // What the page itself still knows of it goes, too.
  function forgetHere(kinds) {
    const of = { photos: ['photos', 'camera'], messages: ['messages'], mail: ['mail'], notes: ['notes', 'reminders', 'calendar', 'clock'], contacts: ['contacts', 'phone', 'messages'], calls: ['phone'], places: ['maps', 'compass'], scores: GAMES, notices: [], settings: [...OS.running.keys()] };
    for (const id of new Set(kinds.flatMap((k) => of[k]))) if (id !== 'account') OS.quit(id);
    if (kinds.includes('scores')) for (const g of GAMES) delete S.kept[g];
    if (kinds.includes('places') && S.kept.compass) delete S.kept.compass.places;
    if (kinds.includes('settings')) { S.kept = { os: { setup: true } }; OS.look(); OS.fire('kept', 'os'); }
  }

  // ------------------------------------------------------------------ phones
  const way = async (x) => { const ok = (await OS.game('waypoint', { x: x.x, y: x.y, z: x.z ?? 0 }))?.ok; OS.toast(L(ok ? 'way.set' : 'way.not'), ok ? 'ok' : 'error'); };
  const has = (x) => typeof x.x === 'number' && typeof x.y === 'number';
  function phonesScreen(ctx) {
    return { title: L('phones'), body(el, api) {
      const box = h('div', { class: 'ac-flow' }); el.append(box);
      K.load(box, () => ask('devices'), (d) => {
        const list = arr(d.list);
        if (!list.length) return box.append(K.empty('phone', L('phones.none'), L('phones.none.sub')));
        const open = (x) => OS.menu([
          { icon: 'edit', label: L('phone.name'), run: async () => { const name = await OS.prompt({ title: L('phone.name'), text: x.label, value: x.name ?? '', max: 24, empty: true, k: 'pn' }); if (name === null) return; const r = await ask('nameDevice', { id: x.id, name }); if (!r.ok) return no(r); api.update(); } },
          !x.here && has(x) && { icon: 'route', label: L('phone.way'), run: () => way(x) },
          !x.here && { icon: 'trash', label: L('phone.drop'), danger: true, run: async () => { const r = await ask('dropDevice', { id: x.id }); if (!r.ok) return no(r); api.update(); } }], x.name ?? x.label);
        const card = (x) => h('button', { class: `card ac-phone${x.here ? '' : ' away'}`, 'data-k': `ph-${x.id}`, onclick: () => open(x) }, h('span', { class: 'ac-body', 'aria-hidden': 'true' }, h('i')), h('span', { class: 'ac-phone-t' }, h('b', { dir: 'auto' }, x.name ?? x.label), x.name && h('small', {}, x.label), h('span', {}, x.using ? K.pill(L('phone.now'), 'ok') : x.here ? K.pill(L('phone.pocket')) : K.pill(L('phone.gone'), 'bad')), h('small', {}, x.here ? L('phone.first', { day: day(x.first) }) : `${L('phone.last', { time: OS.ago(x.last) })}${has(x) ? '' : ` \u00b7 ${L('phone.nowhere')}`}`)), !x.here && has(x) ? h('span', { class: 'ac-goto' }, icon('route')) : icon('next', 'go'));
        const lost = list.filter((x) => !x.here), here = list.filter((x) => x.here);
        if (here.length) box.append(group(L('phones.here'), h('div', { class: 'ac-phones' }, ...here.map(card))));
        if (lost.length) box.append(group(L('phones.lost'), h('div', { class: 'ac-phones' }, ...lost.map(card))));
        box.append(note(L('phones.note')));
      }, 3);
    } };
  }

  // ------------------------------------------------------------------ people: who sees whom
  const HOW = ['hour', 'four', 'open'];
  const howLong = (title) => OS.sheet({ title, body: (el, api) => el.append(K.list(HOW.map((k) => ({ icon: { hour: 'timer', four: 'clock', open: 'eye' }[k], title: L(`how.${k}`), sub: L(`how.${k}.sub`), k: `how-${k}`, run: () => api.close(k) }))), note(L('how.note'))) }).then((v) => (HOW.includes(v) ? v : null));
  // Somebody from the contacts, or by @handle or number. -> what `to` takes, or null
  function choose(title) {
    return OS.sheet({ title, tall: true, body: (el, api) => {
      let v = '';
      const found = h('div'), rows = h('div'), f = K.field({ placeholder: L('who.hint'), max: 24, k: 'who', change: (t) => { v = t.trim(); draw(); }, enter: () => look() });
      const look = K.once(async () => { if (v.length < 3) return; const r = await ask('find', { to: /^[\d\s-]+$/.test(v) ? v : `@${v.replace(/^@/, '')}` }); found.replaceChildren(r.ok ? h('div', { class: 'card ac-found' }, face(r.data, 58), h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, r.data.name), h('span', { class: 'row-s' }, `@${r.data.handle}`), r.data.bio && h('span', { class: 'row-s two', dir: 'auto' }, r.data.bio)), K.button(L('who.take'), () => api.close(`@${r.data.handle}`), { kind: 'main', k: 'who-take' })) : note(OS.why('account', r), 'ac-bad')); OS.focus?.keep(); });
      let all = [];
      const draw = () => { const q = v.toLowerCase().replace(/^@/, ''), hit = all.filter((c) => !q || c.name.toLowerCase().includes(q) || String(c.number).includes(q)).slice(0, 40); rows.replaceChildren(...(hit.length ? [K.list(hit.map((c) => ({ lead: face(c, 40), title: c.name, sub: c.number, k: `c-${c.number}`, run: () => api.close(String(c.number)) })), { title: L('contacts') })] : [])); };
      el.append(h('div', { class: 'ac-who' }, f, K.button(OS.say('search'), look, { k: 'who-look' })), found, rows, note(L('who.note')));
      OS.ask('contacts', 'list').then((r) => { if (r.ok) { all = arr(r.data.list); draw(); OS.focus?.keep(); } });
    } }).then((v) => (typeof v === 'string' ? v : null));
  }
  const POINTS = () => L('points').split(' ');
  const far = (a, b) => { const dx = b.x - a.x, dy = b.y - a.y, d = Math.hypot(dx, dy), p = POINTS()[Math.round(((Math.atan2(dx, dy) * 180) / Math.PI + 360) / 45) % 8]; return d < 15 ? L('near') : `${d < 995 ? `${Math.round(d / 10) * 10} m` : `${(d / 1000).toFixed(1)} km`} ${p}`; };
  // A plan from above: north is up, everybody on it by the server's word. Those who move glide to their new place.
  function plan() {
    const field = h('div', { class: 'ac-plan-f' }), scaleEl = h('span', { class: 'ac-scale num' }), e = h('div', { class: 'card ac-plan', role: 'img', 'aria-label': L('plan') }, h('div', { class: 'ac-grid' }), field, h('b', { class: 'ac-north', 'aria-hidden': 'true' }, POINTS()[0]), scaleEl), marks = new Map();
    e.show = (d) => {
      const list = arr(d.list).filter((x) => x.state === 'live' && has(x)), mine = d.here, mid = mine ?? (list[0] && { x: list[0].x, y: list[0].y });
      e.classList.toggle('blank', !mid || !list.length);
      if (!mid) return;
      const w = Math.max(200, e.offsetWidth) / 2 - 56, t = Math.max(160, e.offsetHeight) / 2 - 60, need = Math.max(60, ...list.map((x) => Math.max(Math.abs(x.x - mid.x) * (t / w), Math.abs(x.y - mid.y))));
      const k = t / need, cell = [10, 25, 50, 100, 250, 500, 1000, 2500, 5000].find((m) => m * k >= 38) ?? 10000;
      e.style.setProperty('--cell', `${(cell * k).toFixed(2)}px`); scaleEl.textContent = cell >= 1000 ? `${cell / 1000} km` : `${cell} m`; scaleEl.style.setProperty('--cell', `${(cell * k).toFixed(2)}px`);
      const seen = new Set();
      const put = (key, make, x, y) => { seen.add(key); let m = marks.get(key); if (!m) { m = make(); marks.set(key, m); field.append(m); } m.style.transform = `translate(${((x - mid.x) * k).toFixed(1)}px, ${(-(y - mid.y) * k).toFixed(1)}px)`; };
      if (mine) put('me', () => h('span', { class: 'ac-me' }), mine.x, mine.y);
      for (const x of list) put(x.handle, () => h('span', { class: 'ac-them' }, face(x, 38), h('small', { dir: 'auto' }, x.name)), x.x, x.y);
      for (const [key, m] of marks) if (!seen.has(key)) { m.remove(); marks.delete(key); }
    };
    return e;
  }
  const contactOf = (x) => [x.number && { icon: 'message', label: L('write'), run: () => OS.go('messages', { number: x.number }) }, x.number && { icon: 'phone', label: L('call'), run: () => OS.go('phone', { call: x.number }) }];
  function peopleScreen(ctx) {
    let shown = false, last = null, api, map, near, clock = 0;
    const stop = (x, words) => K.once(async () => { const r = await ask('stop', { id: x.id }); if (!r.ok) return no(r); OS.toast(L(words), 'ok'); });
    const rows = (d) => {
      const list = arr(d.list);
      near.replaceChildren(...(list.length ? [K.list(list.map((x) => ({ lead: face(x, 44), title: x.name, sub: x.state === 'live' ? (d.here && has(x) ? far(d.here, x) : L('live')) : L(`at.${x.state}`), right: x.family ? L('family') : x.till ? lasting(h('span'), x.till) : null, chevron: icon('next', 'go'), k: `see-${x.handle}`,
        run: () => OS.menu([has(x) && { icon: 'route', label: L('show.way'), run: () => way(x) }, ...contactOf(x), !x.family && { icon: 'eye', label: L('look.no'), danger: true, run: stop(x, 'look.done') }], x.name) })), { title: L('see') })] : []));
      OS.focus?.keep();
    };
    const look = async () => { if (!shown || !api?.el.isConnected || document.hidden) return; const r = await ask('where'); if (!r.ok || !shown) return; last = r.data; map.show(last); rows(last); };
    const share = async () => { const to = await choose(L('share')); if (!to) return; const how = await howLong(L('share.how')); if (!how) return; const r = await ask('share', { to, how }); if (!r.ok) return no(r); OS.toast(L(r.data.live ? 'share.live' : 'share.sent'), 'ok'); };
    const wish = async () => { const to = await choose(L('wish')); if (!to) return; const r = await ask('request', { to }); if (!r.ok) return no(r); OS.toast(L('wish.sent'), 'ok'); };
    const answer = (x, yes) => K.once(async () => { let how; if (yes && x.wants === 'show') { how = await howLong(L('share.how')); if (!how) return; } const r = await ask('answer', { id: x.id, yes, how }); if (!r.ok) return no(r); });
    return { title: L('people'),
      body(el, a) {
        api = a; map ??= plan(); near ??= h('div');
        const box = h('div', { class: 'ac-flow' });
        el.append(map, h('div', { class: 'ac-two' }, K.button(L('share.do'), share, { kind: 'main', icon: 'pin', k: 'share' }), K.button(L('wish.do'), wish, { icon: 'eye', k: 'wish' })), box, near);
        if (last) { map.show(last); rows(last); }
        ask('people').then((r) => {
          if (!r.ok || !box.isConnected) return;
          const d = r.data, parts = [];
          if (arr(d.asks).length) parts.push(group(L('asks'), h('div', { class: 'ac-asks' }, ...arr(d.asks).map((x) => h('div', { class: 'card pad ac-ask' }, face(x, 48), h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, x.name), h('span', { class: 'row-s two' }, L(x.wants === 'look' ? 'ask.look' : 'ask.show', { how: x.how ? L(`how.${x.how}`) : '' }))), h('div', { class: 'ac-two' }, K.button(L('no'), answer(x, false), { k: `no-${x.id}` }), K.button(L(x.wants === 'look' ? 'yes.look' : 'yes.show'), answer(x, true), { kind: 'main', k: `yes-${x.id}` })))))));
          if (arr(d.seen).length) parts.push(K.list(arr(d.seen).map((x) => { const r = K.row({ lead: face(x, 44), title: x.name, sub: L('till.open'), right: K.button(L('stop'), stop(x, 'live.gone'), { kind: 'danger', k: `st-${x.id}` }) }); lasting(r.querySelector('.row-s'), x.till); return r; }), { title: L('seen'), note: L('seen.note') }));
          if (arr(d.sent).length) parts.push(K.list(arr(d.sent).map((x) => ({ lead: face(x, 44), title: x.name, sub: L('sent.wait'), right: K.button(L('undo'), stop(x, 'undone'), { k: `un-${x.id}` }) })), { title: L('sent') }));
          if (!parts.length && !arr(d.see).length && !me()?.familySees) parts.push(h('div', { class: 'ac-empty' }, h('b', {}, L('people.none')), h('p', {}, L('people.none.sub'))));
          box.replaceChildren(...parts); OS.focus?.keep();
        });
      },
      onShow(a) { api = a; shown = true; clearInterval(clock); clock = setInterval(() => { if (S.open && !S.locked && (OS.front() === 'account' || OS.pair()?.includes('account'))) look(); }, 5200); requestAnimationFrame(look); if (!a.wired) { a.wired = true; ctx.on('people', () => { if (a.el.isConnected) { a.update(); look(); } }); ctx.watch('form', () => last && requestAnimationFrame(() => map.show(last))); } },
      onHide() { shown = false; clearInterval(clock); }, onClose() { shown = false; clearInterval(clock); },
    };
  }

  // ------------------------------------------------------------------ family
  function familyScreen(ctx) {
    const invite = async (api) => { const to = await choose(L('invite')); if (!to) return; const r = await ask('invite', { to }); if (!r.ok) return no(r); OS.toast(L('invite.sent'), 'ok'); api.update(); };
    return { title: L('family'), body(el, api) {
      const box = h('div', { class: 'ac-flow' }); el.append(box);
      K.load(box, () => ask('family'), (d) => {
        const all = arr(d.members), asks = arr(d.asks);
        for (const x of asks) box.append(h('div', { class: 'card pad ac-ask' }, face(x, 48), h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, x.name), h('span', { class: 'row-s two' }, L('invite.got'), all.length ? ` ${L('why.in_family')}` : '')), h('div', { class: 'ac-two' }, K.button(L('no'), K.once(async () => { const r = await ask('join', { id: x.id, yes: false }); if (!r.ok) return no(r); api.update(); }), { k: `fno-${x.id}` }), K.button(L('join'), K.once(async () => { const r = await ask('join', { id: x.id, yes: true }); if (!r.ok) return no(r); api.update(); }), { kind: 'main', k: `fyes-${x.id}`, disabled: all.length > 0 }))));
        if (!all.length) return box.append(K.empty('people', L('family.none'), L('family.none.sub', { n: d.most }), K.button(L('invite'), () => invite(api), { kind: 'main', icon: 'person-add', k: 'invite' })));
        const room = d.most - all.length - arr(d.invited).length;
        const out = (x, words) => async () => { if (!(await OS.confirm({ title: L(words, { name: x.name }), text: L('family.out.text'), yes: L('family.out.yes'), danger: true }))) return; const r = await ask('leave', { handle: x.handle }); if (!r.ok) return no(r); api.update(); };
        box.append(h('div', { class: 'ac-members' }, ...all.map((x) => h('button', { 'data-k': `m-${x.handle}`, onclick: () => (x.me ? ctx.push(nameScreen(ctx)) : OS.menu([...contactOf(x), d.first && { icon: 'trash', label: L('family.out'), danger: true, run: out(x, 'family.out.sure') }], x.name)) }, face(x, 72), h('b', { dir: 'auto' }, x.me ? L('you') : x.name.split(' ')[0]), h('small', {}, L(x.first ? 'family.first' : x.places ? 'family.seen' : 'family.in')))), ...arr(d.invited).map((x) => h('button', { class: 'wait', 'data-k': `i-${x.handle}`, disabled: !d.first, onclick: out(x, 'family.back.sure') }, face(x, 72), h('b', { dir: 'auto' }, x.name.split(' ')[0]), h('small', {}, L('invited')))), room > 0 && h('button', { class: 'add', 'data-k': 'invite', onclick: () => invite(api) }, h('span', {}, icon('plus')), h('b', {}, L('invite')), h('small', {}, L('family.room', { n: room }))), ...Array.from({ length: (3 - ((all.length + arr(d.invited).length + (room > 0)) % 3)) % 3 }, () => h('span'))),
          K.list([K.switchRow({ icon: 'pin', title: L('family.places'), sub: L('family.places.sub'), lines: 2, on: d.places, change: async (on, undo) => { const r = await ask('places', { on }); if (!r.ok) { undo(); no(r); } } })]));
        const shared = h('div', { class: 'ac-flow' }); box.append(shared);
        K.load(shared, () => ask('shared'), (v) => drawShared(shared, v, d, () => api.update()), 3);
        box.append(K.list([{ icon: 'close', title: L('family.leave'), danger: true, run: async () => { if (!(await OS.confirm({ title: L('family.leave.sure'), text: L('family.leave.text'), yes: L('family.leave.yes'), danger: true }))) return; const r = await ask('leave', {}); if (!r.ok) return no(r); api.update(); } }]));
      }, 4);
    }, onShow(a) { if (!a.wired) { a.wired = true; ctx.on('family', () => { if (a.el.isConnected && !OS.overOpen()) a.update(); }); } } };
  }
  function drawShared(el, v, d, again) {
    const put = async (data) => { const r = await ask('put', data); if (!r.ok) { no(r); return false; } again(); return true; };
    const drop = async (id) => { const r = await ask('drop', { id }); if (!r.ok) return no(r); again(); };
    const photos = arr(v.photos), dates = arr(v.dates).filter((x) => x.start > OS.now() - 86400), list = arr(v.list).sort((a, b) => a.done - b.done);
    const pic = (x) => { const e = h('button', { 'data-k': `p-${x.id}`, 'aria-label': L('photo.by', { name: x.by }), onclick: () => OS.menu([{ icon: 'photo', label: L('photo.open'), run: () => OS.go('photos', { view: x.photo }) }, (x.mine || d.first) && { icon: 'trash', label: L('photo.drop'), danger: true, run: () => drop(x.id) }], L('photo.by', { name: x.by })) }); OS.picture(x.photo, 'thumb').then((src) => src && e.append(h('img', { src, alt: '' }))); return e; };
    const add = (label, run, k) => K.button(label, run, { icon: 'plus', k });
    const head = (t, b) => h('div', { class: 'ac-head' }, h('h2', { class: 'group-t' }, t), b);
    el.append(
      h('section', { class: 'group' }, head(L('album'), add(OS.say('add'), async () => { const id = await OS.photos?.pick?.(); if (id) put({ kind: 'photo', photo: id }); }, 'add-photo')), photos.length ? h('div', { class: 'ac-album' }, ...photos.map(pic)) : note(L('album.none'))),
      h('section', { class: 'group' }, head(`${L('dates')} \u00b7 ${OS.say('realTime')}`, add(OS.say('add'), () => newDate(put), 'add-date')), dates.length ? h('div', { class: 'card rows' }, ...dates.map((x) => K.row({ lead: h('span', { class: 'ac-date' }, h('b', { class: 'num' }, OS.time(x.start, { hour: undefined, minute: undefined, day: 'numeric' })), h('small', {}, OS.time(x.start, { hour: undefined, minute: undefined, month: 'short' }))), title: x.title, sub: `${x.all ? OS.time(x.start, { hour: undefined, minute: undefined, weekday: 'long', real: true }) : OS.time(x.start, { weekday: 'long', hour: '2-digit', minute: '2-digit', real: true })} \u00b7 ${x.by}`, chevron: false, k: `d-${x.id}`, run: () => OS.menu([{ icon: 'trash', label: OS.say('delete'), danger: true, run: () => drop(x.id) }], x.title) }))) : note(L('dates.none'))),
      h('section', { class: 'group' }, head(L('todo'), add(OS.say('add'), async () => { const t = await OS.prompt({ title: L('todo.new'), max: 80, k: 'td' }); if (t) put({ kind: 'todo', text: t }); }, 'add-todo')), list.length ? h('div', { class: 'card rows' }, ...list.map((x) => h('div', { class: 'ac-line' }, h('button', { class: 'row ac-tick', role: 'checkbox', 'aria-checked': String(!!x.done), 'data-k': `t-${x.id}`, onclick: async (e) => { const b = e.currentTarget, on = b.getAttribute('aria-checked') !== 'true'; b.setAttribute('aria-checked', String(on)); const r = await ask('tick', { id: x.id, done: on }); if (!r.ok) { b.setAttribute('aria-checked', String(!on)); no(r); } } }, h('i', {}, icon('check')), h('span', { class: 'row-mid' }, h('span', { class: 'row-t', dir: 'auto' }, x.text), h('span', { class: 'row-s' }, x.by))), K.iconButton('close', OS.say('delete'), () => drop(x.id), { kind: 'round' })))) : note(L('todo.none'))));
  }
  function newDate(put) {
    const at = new Date((OS.now() + 86400) * 1000); at.setHours(18, 0, 0, 0);
    let title = '', all = false;
    return OS.sheet({ title: L('date.new'), body: (el, api) => {
      const line = (label, words, by) => { const b = h('b', { class: 'num', 'aria-live': 'polite' }, words()); const go = (n) => () => { by(n); b.textContent = words(); }; return h('div', { class: 'ac-stepper' }, h('span', {}, label), K.iconButton('minus', `${label} −`, go(-1)), b, K.iconButton('plus', `${label} +`, go(1))); };
      const time = line(`${L('date.time')} (${OS.say('realTime')})`, () => OS.time(at / 1000, { hour: '2-digit', minute: '2-digit', real: true }), (n) => at.setMinutes(at.getMinutes() + n * 30)), save = K.button(OS.say('add'), K.once(async () => { const d = new Date(at); if (all) d.setHours(0, 0, 0, 0); if (await put({ kind: 'date', title, all, start: Math.floor(d / 1000) })) api.close(); }), { kind: 'main', wide: true, disabled: true, k: 'date-save' });
      el.append(K.field({ placeholder: L('date.title'), max: 60, k: 'date-title', change: (v) => { title = v; save.disabled = !v.trim(); } }), line(L('date.day'), () => OS.time(at / 1000, { hour: undefined, minute: undefined, weekday: 'short', day: 'numeric', month: 'short' }), (n) => at.setDate(at.getDate() + n)), time, K.list([K.switchRow({ icon: 'sun', title: L('date.all'), on: all, change: (v) => { all = v; time.hidden = v; } })]), save);
    } });
  }

  // ------------------------------------------------------------------ privacy, and the end of it
  function privacyScreen(ctx) {
    return { title: L('privacy'), body(el) {
      const a = me() ?? {}, set = (key) => async (on, undo) => { const r = await ask('update', { [key]: on }); if (!r.ok) { undo(); return no(r); } learn(r.data); };
      el.append(K.list([
        K.switchRow({ icon: 'search', title: L('findable'), sub: L('findable.sub', { handle: a.handle }), lines: 2, on: a.findable, change: set('findable') }),
        K.switchRow({ icon: 'keypad', title: L('shows'), sub: L('shows.sub', { handle: a.handle }), lines: 2, on: a.shows, change: set('shows') })], { note: L('privacy.note') }),
      K.list([{ icon: 'pin', title: L('people'), sub: L('privacy.places'), run: () => ctx.push(peopleScreen(ctx)) }, { icon: 'info', title: L('what'), run: async () => { const d = await ctx.get('cloud'); if (d) ctx.push(whatScreen(ctx, d)); } }]),
      K.list([{ icon: 'trash', title: L('delete'), danger: true, run: () => ctx.push(deleteScreen(ctx)) }]));
    } };
  }
  function deleteScreen(ctx) {
    const lines = (key, i) => h('ul', { class: `ac-fate ${i}` }, ...L(key).split('|').map((t) => h('li', {}, icon(i === 'go' ? 'close' : 'check'), h('span', {}, t))));
    return { title: L('delete'), body(el) { el.append(group(L('delete.goes'), h('div', { class: 'card' }, lines('delete.go', 'go'))), group(L('delete.stays'), h('div', { class: 'card' }, lines('delete.stay', 'stay'))), note(L('delete.week'))); },
      foot(el) { el.append(K.button(L('delete'), async () => {
        const a = me(); if (!a) return;
        if (!(await OS.confirm({ title: L('delete.sure', { handle: a.handle }), text: L('delete.sure.text'), yes: OS.say('delete'), danger: true }))) return;
        if (!(await withCode(L('delete'), (code) => ask('delete', { handle: a.handle, code })))) return;
        Object.assign(draft, { name: '', handle: null, typed: null, list: null, photo: '', hue: null });
        OS.toast(L('delete.done'), 'ok'); learn(null); OS.quit('account');
      }, { kind: 'danger', wide: true, k: 'delete-go' })); } };
  }

  // ------------------------------------------------------------------ a sign as long as somebody can see where one is
  let again = 0, signed = '';
  function sign() {
    clearTimeout(again);
    const { n, till } = seers(), next = arr(me()?.seen).filter((t) => t > OS.now()).sort((a, b) => a - b)[0];
    if (next) again = setTimeout(sign, Math.min(2e9, (next - OS.now() + 1) * 1000));
    const is = `${n}:${till}:${S.lang}`;
    if (is === signed) return;
    signed = is;
    if (!n) return OS.island?.hide('share');
    OS.island?.show({ id: 'share', kind: 'share', icon: 'pin', left: L('sign'), right: till ? null : String(n), until: till || undefined, title: L(n === 1 ? 'live.one' : 'live.many', { n }), text: L(till ? 'live.ends' : 'live.open'), app: 'account', open: { app: 'account', params: { tab: 'people' } }, actions: [{ icon: 'close', label: L('stop'), kind: 'danger', ask: ['account', 'stop', { all: true }] }] });
  }
  OS.on('state', sign); OS.on('reset', () => { signed = ''; clearTimeout(again); OS.island?.hide('share'); Object.assign(draft, { name: '', handle: null, typed: null, list: null, photo: '', hue: null }); });

  OS.app({
    id: 'account', icon: 'person', group: 'system',
    open(ctx, params, first) {
      if (first) {
        const home = ctx.push(homeScreen(ctx));
        let was = '';
        const draw = () => { const is = JSON.stringify([S.account, seers()]); if (is === was) return; was = is; home.update(); };
        was = JSON.stringify([S.account, seers()]); ctx.watch('state', draw); ctx.every(5000, () => { draw(); refresh(ctx.root); });
      }
      const go = params?.tab && me() && { people: peopleScreen, family: familyScreen, cloud: cloudScreen, phones: phonesScreen, code: codeScreen, me: nameScreen, privacy: privacyScreen }[params.tab];
      if (go) ctx.push(go(ctx)); else if (params?.make && !me()) ctx.push(makeScreen(ctx));
    },
    detail(ctx) { ctx.push(me() ? (seers().n ? peopleScreen(ctx) : cloudScreen(ctx)) : makeScreen(ctx)); },
    words: {
      en: {
        app: 'Leonida ID', id: 'Leonida ID', since: 'Since {day}', on: 'On', off: 'Off', you: 'You', no: 'No', stop: 'Stop', undo: 'Take back', undone: 'Taken back', saved: 'Saved', contacts: 'Contacts', write: 'Message', call: 'Call',
        none: 'One name for the city', 'none.text': 'With a Leonida ID people find you by your @name, whatever phone you carry.', 'none.one': 'Found by your @name', 'none.one.sub': 'For messages, calls, payments, mail and Chirps.', 'none.two': 'Leonida Cloud', 'none.two.sub': 'See what is kept of you, and throw it away.', 'none.three': 'Where are you?', 'none.three.sub': 'Show it to somebody for an hour, four or as long as you like.', 'none.four': 'Family', 'none.four.sub': 'Six people, one album, one list.',
        make: 'Make a Leonida ID', 'make.name': 'Your Leonida ID', 'make.name.text': 'The name the city finds you by. It belongs to your character, not to the phone.', 'make.reach': 'Whoever knows your @name can write to you and call you. You can change that under Privacy.', 'make.handle': 'Choose a @name that is free.', 'make.face': 'Your face', 'make.face.text': 'A photo of yours, or a tone behind your letters. Everybody who finds you sees it.', 'make.code': 'A passcode', 'make.code.text': 'Asked for when your phone comes out. You can do this later.', 'make.done': 'Your Leonida ID is ready',
        me: 'Name and photo', name: 'Name', bio: 'About you', 'bio.hint': 'One line, if you like', handle: 'Your @name', 'handle.rule': '3 to 20 of a–z, 0–9, dot and underscore.', 'handle.look': 'Looking …', 'handle.free': '@{handle} is free.', 'handle.yours': 'This is yours.', 'handle.from': 'Yours. You can change it again on {time}.', 'handle.week': 'You can change your @name once in 7 days. Nobody else can take the old one in that time.',
        'photo.pick': 'Choose a photo', 'photo.other': 'Another photo', 'photo.none': 'No photo', tone: 'Tone',
        code: 'Passcode', 'code.n': '{n} digits', 'code.new': 'New passcode', 'code.again': 'Once more', 'code.again.text': 'Type the same digits again.', 'code.other': 'That was another one. Try again.', 'code.now': 'Enter your passcode.', 'code.old': 'Your passcode now', 'code.make': 'Set a passcode', 'code.set': 'Your passcode is set', 'code.change': 'Change it', 'code.drop': 'Turn it off', 'code.forgot': 'Forgot it?', 'code.done': 'Passcode set', 'code.gone': 'The passcode is off', 'code.is': 'Your phone asks for it when it comes out, and before anything is deleted for good.', 'code.isnt': 'Without one, whoever sits at your screen can look into your phone.', 'code.warn': 'Digits for this game only. Never use a real password, a bank PIN or the code of your own phone.', 'code.left': 'Wrong. {n} more tries.', 'code.wait': 'Too many tries. Wait {time}.',
        'forgot.text': 'Your things stay. Only the passcode goes.', 'forgot.card': 'Show your ID card', 'forgot.card.sub': 'It must be in your pockets. Works at once.', 'forgot.wait': 'Wait a day', 'forgot.wait.sub': 'Ask now, and turn it off here in 24 hours.', 'forgot.till': 'Possible {time}', 'forgot.till.sub': 'The right passcode ends this.', 'forgot.due': 'Turn it off now', 'n.hours': '{n} h', 'n.minutes': '{n} min', 'n.seconds': '{n} s',
        cloud: 'Leonida Cloud', 'kept.now': 'kept of you', room: 'Room by kind', of: '{n} of {most}', n: '{n} kept', apps: 'Of {n} apps', keep: 'Keep in the cloud', 'keep.note': 'Off: it is there while you play and is deleted when you leave the city.',
        'k.id': 'Leonida ID', 'k.photos': 'Photos', 'k.messages': 'Messages', 'k.mail': 'Mail', 'k.notes': 'Notes, dates and alarms', 'k.contacts': 'Contacts', 'k.calls': 'Calls', 'k.places': 'Saved places', 'k.scores': 'High scores', 'k.notices': 'Notices', 'k.settings': 'Settings', 'k.code': 'Passcode', 'k.place': 'Where you are',
        's.calls': 'Call list', 's.calls.sub': 'Who called and whom you called. A call you miss while away stays.', 's.notices': 'Notices', 's.notices.sub': 'The ones you haven’t cleared.', 's.scores': 'High scores', 's.scores.sub': 'Off also takes you out of the city’s tables.', 's.payees': 'People you paid', 's.payees.sub': 'The quick list in Wallet.', 's.sums': 'Sums', 's.sums.sub': 'What the calculator remembers.',
        what: 'What is kept', 'what.text': 'All of it is kept on this server, for your character, in every phone you hold.', 'w.id': 'Your name, @name, photo, line and the day you made it. Until you delete your ID. People who find you see it.', 'w.photos': 'At most {most}; the oldest go first. Only you see them, and those you sent one to.', 'w.messages': '{n} days. You and those you write with.', 'w.mail': '{n} days. Only you, and who wrote it.', 'w.notes': 'Until you delete them. Only you.', 'w.contacts': 'At most {most}, until you delete them. Only you.', 'w.calls': '{n} days, the last {most}. Only you.', 'w.places': 'At most {most}, until you delete them. Only you.', 'w.scores': 'Your best of each game. Everybody sees the tables.', 'w.notices': 'The last {most}, until you clear them. Only you.', 'w.settings': 'Until you change them. Only you.', 'w.code': 'Never the digits themselves, only a sum made from them that can’t be turned back.', 'w.place': 'Not kept while you share it: whoever may see you asks anew each time. Of each phone the place where it was last.',
        afresh: 'Start afresh', 'afresh.text': 'Choose what goes. It can’t be brought back.', 'afresh.go': 'Delete what I chose', 'afresh.sure': 'Delete it for good?', 'afresh.sure.text': '{list}. Nobody can bring this back.', 'afresh.done': 'Deleted', 'a.photos': 'What you sent stays with those who got it, and the face of your ID stays.', 'a.messages': 'On your side. The others keep theirs.', 'a.mail': 'Everything you got and sent.', 'a.notes': 'Reminders, too.', 'a.contacts': 'With your notes about them.', 'a.calls': 'The whole list.', 'a.places': 'In Maps and Compass.', 'a.scores': 'You leave the city’s tables.', 'a.notices': 'All that you haven’t cleared.', 'a.settings': 'Looks, home screen and what every app remembers.',
        phones: 'My phones', 'phones.here': 'With you', 'phones.lost': 'Not with you', 'phones.none': 'No phone yet', 'phones.none.sub': 'A phone you carry shows up here.', 'phones.note': 'Your number and everything on it belong to you, not to the phone. Somebody else’s hands can’t open them.', 'phone.now': 'In your hand', 'phone.pocket': 'In your pocket', 'phone.gone': 'Gone', 'phone.first': 'Yours since {day}', 'phone.last': 'Last seen: {time}', 'phone.nowhere': 'place unknown', 'phone.name': 'Name this phone', 'phone.way': 'Go where it was last', 'phone.drop': 'Take it off the list', 'way.set': 'It is on your map', 'way.not': 'The map doesn’t answer.',
        people: 'Find people', plan: 'Where the people are that you may see', share: 'Who may see you?', 'share.do': 'Show my place', 'share.how': 'For how long?', 'share.live': 'They can see where you are', 'share.sent': 'They have to say yes first', wish: 'Whose place?', 'wish.do': 'Ask for a place', 'wish.sent': 'Asked. They decide.', 'how.hour': 'One hour', 'how.hour.sub': 'From the moment they say yes', 'how.four': 'Four hours', 'how.four.sub': 'From the moment they say yes', 'how.open': 'Until I stop it', 'how.open.sub': 'It can end at any time', 'how.note': 'While somebody can see you, there is a sign on the island at the top of your phone.', 'who.hint': '@name or number', 'who.take': 'Choose', 'who.note': 'Only people with a Leonida ID can be chosen.',
        see: 'You can see', seen: 'Can see you', 'seen.note': 'They see it only while your phone is with you.', sent: 'Waiting for a yes', 'sent.wait': 'No answer yet', asks: 'They ask you', 'ask.look': 'wants to show you their place. {how}.', 'ask.show': 'would like to see where you are.', 'yes.look': 'Look', 'yes.show': 'Show it', 'people.none': 'Nobody sees anybody', 'people.none.sub': 'A place is shown only when both of you say yes.', near: 'Right here', live: 'Seen just now', 'at.off': 'No signal from their phone', 'at.inside': 'Inside a building', till: '{time} left', 'till.open': 'Until you stop it', 'show.way': 'Show me the way', 'look.no': 'Don’t look any more', 'look.done': 'You don’t see each other’s place any more', points: 'N NE E SE S SW W NW',
        sign: 'Seen', 'live.one': 'One person can see where you are', 'live.many': '{n} people can see where you are', 'live.ends': 'It ends by itself', 'live.open': 'Until you stop it', 'live.gone': 'Nobody sees your place now',
        family: 'Family', 'family.none': 'Your people', 'family.none.sub': 'Up to {n} people with an album, dates and a list of their own.', invite: 'Invite', 'invite.sent': 'Invited. They have to say yes.', 'invite.got': 'invites you into their family.', invited: 'Invited', join: 'Join', 'family.first': 'Founder', 'family.in': 'Member', 'family.seen': 'Shows place', 'family.room': '{n} free', 'family.places': 'See each other’s place', 'family.places.sub': 'Between those of you who have this on.', 'family.out': 'Send away', 'family.out.sure': 'Send {name} away?', 'family.back.sure': 'Take back the invitation of {name}?', 'family.out.text': 'What they put into the album goes with them.', 'family.out.yes': 'Yes', 'family.leave': 'Leave the family', 'family.leave.sure': 'Leave the family?', 'family.leave.text': 'Your photos leave the album, and you don’t see theirs any more.', 'family.leave.yes': 'Leave',
        album: 'Album', 'album.none': 'No photos yet. Yours stay yours: take them out whenever you like.', 'photo.by': 'By {name}', 'photo.open': 'Look at it', 'photo.drop': 'Take it out of the album', dates: 'Dates', 'dates.none': 'Nothing planned.', 'date.new': 'New date', 'date.title': 'What is it?', 'date.day': 'Day', 'date.time': 'Time', 'date.all': 'The whole day', todo: 'List', 'todo.none': 'Nothing to get or to do.', 'todo.new': 'What is needed?',
        privacy: 'Privacy', findable: 'People may find me', 'findable.sub': 'By typing @{handle} in full. There is no list of names.', shows: 'Show my number', 'shows.sub': 'Whoever knows @{handle} can write, call and pay.', 'privacy.note': 'People who have your number already keep it. Who you block finds nothing.', 'privacy.places': 'Who sees where I am',
        delete: 'Delete my Leonida ID', 'delete.goes': 'This goes', 'delete.stays': 'This stays', 'delete.go': 'Your @name, name, photo and line|Your passcode|Every place you share, and those you see|Your place in the family, and your photos in its album|The list of your phones', 'delete.stay': 'Your number|Messages, calls, contacts and mail|Photos, notes and dates|Your settings', 'delete.week': 'For 7 days only you can take the same @name again.', 'delete.sure': 'Delete @{handle}?', 'delete.sure.text': 'This can’t be undone.', 'delete.done': 'Your Leonida ID is gone',
        'n.offer': '{who} shows you where they are', 'n.offerText': 'Say yes to see it.', 'n.asks': '{who} asks where you are', 'n.asksText': 'You decide, and for how long.', 'n.shows': '{who} shows you where they are', 'n.showsText': 'You can look now.', 'n.looks': '{who} can see where you are', 'n.looksText': 'They said yes. Stop it whenever you like.', 'n.family': '{who} invites you', 'n.familyText': 'Into their family.', 'n.joined': '{who} is in your family now', 'n.joinedText': 'Say hello.',
        'why.none': 'You need a Leonida ID first.', 'why.have': 'You have a Leonida ID already.', 'why.handle': '3 to 20 of a–z, 0–9, dot and underscore, with a letter in it.', 'why.reserved': 'This one belongs to the city.', 'why.taken': 'This one is taken.', 'why.handle_week': 'Once in 7 days. Until then you can only go back to the one before.', 'why.name': 'Enter a name of up to 32 letters.', 'why.photo': 'That photo isn’t there.', 'why.nobody': 'Nobody to be found by that.', 'why.self': 'That is you.', 'why.no_account': 'They have no Leonida ID yet.', 'why.code': 'Four or six digits.', 'why.code_needed': 'Enter your passcode.', 'why.code_wrong': 'That isn’t it.', 'why.code_wait': 'Too many tries. Wait a little.', 'why.no_card': 'You don’t have your ID card with you.', 'why.blocked': 'You have blocked them.', 'why.already': 'That is so already.', 'why.gone': 'That isn’t open any more.', 'why.no_family': 'You are in no family.', 'why.in_family': 'You are in a family already. Leave it first.', 'why.has_family': 'They are in a family already.', 'why.family_full': 'Six people are the most.', 'why.title': 'Write a few words.',
      },
      fr: {
        app: 'Leonida ID', id: 'Leonida ID', since: 'Depuis {day}', on: 'Activé', off: 'Désactivé', you: 'Vous', no: 'Non', stop: 'Arrêter', undo: 'Retirer', undone: 'Retiré', saved: 'Enregistré', contacts: 'Contacts', write: 'Message', call: 'Appeler',
        none: 'Un nom pour la ville', 'none.text': 'Avec un Leonida ID, on vous trouve par votre @nom, quel que soit votre téléphone.', 'none.one': 'Trouvé par votre @nom', 'none.one.sub': 'Pour les messages, appels, paiements, courrier et Chirps.', 'none.two': 'Leonida Cloud', 'none.two.sub': 'Voir ce qui est gardé de vous, et le jeter.', 'none.three': 'Où êtes-vous ?', 'none.three.sub': 'Montrez-le une heure, quatre ou aussi longtemps que vous voulez.', 'none.four': 'Famille', 'none.four.sub': 'Six personnes, un album, une liste.',
        make: 'Créer un Leonida ID', 'make.name': 'Votre Leonida ID', 'make.name.text': 'Le nom par lequel la ville vous trouve. Il appartient à votre personnage, pas au téléphone.', 'make.reach': 'Qui connaît votre @nom peut vous écrire et vous appeler. Cela se change dans Confidentialité.', 'make.handle': 'Choisissez un @nom libre.', 'make.face': 'Votre visage', 'make.face.text': 'Une photo à vous, ou un ton derrière vos initiales. Ceux qui vous trouvent le voient.', 'make.code': 'Un code', 'make.code.text': 'Demandé quand le téléphone sort. Vous pouvez le faire plus tard.', 'make.done': 'Votre Leonida ID est prêt',
        me: 'Nom et photo', name: 'Nom', bio: 'À propos de vous', 'bio.hint': 'Une ligne, si vous voulez', handle: 'Votre @nom', 'handle.rule': '3 à 20 signes : a–z, 0–9, point et tiret bas.', 'handle.look': 'Recherche …', 'handle.free': '@{handle} est libre.', 'handle.yours': 'C’est le vôtre.', 'handle.from': 'Le vôtre. Vous pourrez en changer le {time}.', 'handle.week': 'Vous pouvez changer de @nom une fois tous les 7 jours. Personne d’autre ne peut prendre l’ancien pendant ce temps.',
        'photo.pick': 'Choisir une photo', 'photo.other': 'Une autre photo', 'photo.none': 'Sans photo', tone: 'Ton',
        code: 'Code', 'code.n': '{n} chiffres', 'code.new': 'Nouveau code', 'code.again': 'Encore une fois', 'code.again.text': 'Tapez les mêmes chiffres.', 'code.other': 'Ce n’était pas le même. Réessayez.', 'code.now': 'Entrez votre code.', 'code.old': 'Votre code actuel', 'code.make': 'Mettre un code', 'code.set': 'Votre code est en place', 'code.change': 'Le changer', 'code.drop': 'Le désactiver', 'code.forgot': 'Code oublié ?', 'code.done': 'Code en place', 'code.gone': 'Le code est désactivé', 'code.is': 'Le téléphone le demande quand il sort, et avant toute suppression définitive.', 'code.isnt': 'Sans code, quiconque est devant votre écran peut regarder dans votre téléphone.', 'code.warn': 'Des chiffres pour ce jeu seulement. Jamais un vrai mot de passe, un code bancaire ou celui de votre propre téléphone.', 'code.left': 'Faux. Encore {n} essais.', 'code.wait': 'Trop d’essais. Attendez {time}.',
        'forgot.text': 'Vos affaires restent. Seul le code s’en va.', 'forgot.card': 'Montrer votre carte d’identité', 'forgot.card.sub': 'Elle doit être dans vos poches. Immédiat.', 'forgot.wait': 'Attendre un jour', 'forgot.wait.sub': 'Demandez maintenant, désactivez-le ici dans 24 heures.', 'forgot.till': 'Possible {time}', 'forgot.till.sub': 'Le bon code y met fin.', 'forgot.due': 'Le désactiver maintenant', 'n.hours': '{n} h', 'n.minutes': '{n} min', 'n.seconds': '{n} s',
        cloud: 'Leonida Cloud', 'kept.now': 'gardés de vous', room: 'Place par genre', of: '{n} sur {most}', n: '{n} gardés', apps: 'De {n} apps', keep: 'Garder dans le cloud', 'keep.note': 'Désactivé : c’est là tant que vous jouez, et supprimé quand vous quittez la ville.',
        'k.id': 'Leonida ID', 'k.photos': 'Photos', 'k.messages': 'Messages', 'k.mail': 'Courrier', 'k.notes': 'Notes, dates et réveils', 'k.contacts': 'Contacts', 'k.calls': 'Appels', 'k.places': 'Lieux enregistrés', 'k.scores': 'Meilleurs scores', 'k.notices': 'Notifications', 'k.settings': 'Réglages', 'k.code': 'Code', 'k.place': 'Où vous êtes',
        's.calls': 'Liste d’appels', 's.calls.sub': 'Qui a appelé et qui vous avez appelé. Un appel manqué en votre absence reste.', 's.notices': 'Notifications', 's.notices.sub': 'Celles que vous n’avez pas effacées.', 's.scores': 'Meilleurs scores', 's.scores.sub': 'Désactivé, vous quittez aussi les classements.', 's.payees': 'Personnes payées', 's.payees.sub': 'La liste rapide du Portefeuille.', 's.sums': 'Calculs', 's.sums.sub': 'Ce que la calculatrice retient.',
        what: 'Ce qui est gardé', 'what.text': 'Tout est gardé sur ce serveur, pour votre personnage, dans chaque téléphone que vous tenez.', 'w.id': 'Votre nom, @nom, photo, ligne et le jour de création. Jusqu’à la suppression de votre ID. Ceux qui vous trouvent le voient.', 'w.photos': 'Au plus {most} ; les plus anciennes partent d’abord. Vous seul les voyez, et ceux à qui vous en avez envoyé une.', 'w.messages': '{n} jours. Vous et ceux avec qui vous écrivez.', 'w.mail': '{n} jours. Vous seul, et qui l’a écrit.', 'w.notes': 'Jusqu’à ce que vous les supprimiez. Vous seul.', 'w.contacts': 'Au plus {most}, jusqu’à ce que vous les supprimiez. Vous seul.', 'w.calls': '{n} jours, les {most} derniers. Vous seul.', 'w.places': 'Au plus {most}, jusqu’à ce que vous les supprimiez. Vous seul.', 'w.scores': 'Votre meilleur de chaque jeu. Tout le monde voit les classements.', 'w.notices': 'Les {most} dernières, jusqu’à ce que vous les effaciez. Vous seul.', 'w.settings': 'Jusqu’à ce que vous les changiez. Vous seul.', 'w.code': 'Jamais les chiffres eux-mêmes, seulement une somme qu’on ne peut pas inverser.', 'w.place': 'Pas gardé pendant le partage : qui peut vous voir demande à chaque fois. De chaque téléphone, le dernier endroit.',
        afresh: 'Repartir à neuf', 'afresh.text': 'Choisissez ce qui part. On ne peut pas le ramener.', 'afresh.go': 'Supprimer mon choix', 'afresh.sure': 'Supprimer pour de bon ?', 'afresh.sure.text': '{list}. Personne ne peut le ramener.', 'afresh.done': 'Supprimé', 'a.photos': 'Ce que vous avez envoyé reste chez les autres, et la photo de votre ID reste.', 'a.messages': 'De votre côté. Les autres gardent les leurs.', 'a.mail': 'Tout ce que vous avez reçu et envoyé.', 'a.notes': 'Les rappels aussi.', 'a.contacts': 'Avec vos notes sur eux.', 'a.calls': 'Toute la liste.', 'a.places': 'Dans Plans et Boussole.', 'a.scores': 'Vous quittez les classements.', 'a.notices': 'Tout ce que vous n’avez pas effacé.', 'a.settings': 'Apparence, écran d’accueil et ce que chaque app retient.',
        phones: 'Mes téléphones', 'phones.here': 'Avec vous', 'phones.lost': 'Pas avec vous', 'phones.none': 'Pas encore de téléphone', 'phones.none.sub': 'Un téléphone que vous portez apparaît ici.', 'phones.note': 'Votre numéro et tout le reste vous appartiennent, pas au téléphone. D’autres mains ne peuvent pas les ouvrir.', 'phone.now': 'Dans votre main', 'phone.pocket': 'Dans votre poche', 'phone.gone': 'Parti', 'phone.first': 'À vous depuis le {day}', 'phone.last': 'Vu : {time}', 'phone.nowhere': 'endroit inconnu', 'phone.name': 'Nommer ce téléphone', 'phone.way': 'Aller au dernier endroit', 'phone.drop': 'Retirer de la liste', 'way.set': 'C’est sur votre carte', 'way.not': 'La carte ne répond pas.',
        people: 'Trouver des gens', plan: 'Où sont les gens que vous pouvez voir', share: 'Qui peut vous voir ?', 'share.do': 'Montrer ma place', 'share.how': 'Pour combien de temps ?', 'share.live': 'On voit où vous êtes', 'share.sent': 'Il faut d’abord un oui', wish: 'La place de qui ?', 'wish.do': 'Demander', 'wish.sent': 'Demandé. À eux de décider.', 'how.hour': 'Une heure', 'how.hour.sub': 'À partir de leur oui', 'how.four': 'Quatre heures', 'how.four.sub': 'À partir de leur oui', 'how.open': 'Jusqu’à ce que j’arrête', 'how.open.sub': 'Peut finir à tout moment', 'how.note': 'Tant que quelqu’un peut vous voir, un signe est sur l’îlot en haut du téléphone.', 'who.hint': '@nom ou numéro', 'who.take': 'Choisir', 'who.note': 'Seuls les gens avec un Leonida ID peuvent être choisis.',
        see: 'Vous voyez', seen: 'Vous voient', 'seen.note': 'Seulement tant que votre téléphone est sur vous.', sent: 'En attente d’un oui', 'sent.wait': 'Pas encore de réponse', asks: 'On vous demande', 'ask.look': 'veut vous montrer sa place. {how}.', 'ask.show': 'aimerait voir où vous êtes.', 'yes.look': 'Regarder', 'yes.show': 'Montrer', 'people.none': 'Personne ne voit personne', 'people.none.sub': 'Une place n’est montrée que si vous dites oui tous les deux.', near: 'Juste ici', live: 'Vu à l’instant', 'at.off': 'Pas de signal de son téléphone', 'at.inside': 'Dans un bâtiment', till: 'Encore {time}', 'till.open': 'Jusqu’à ce que vous arrêtiez', 'show.way': 'Montrer le chemin', 'look.no': 'Ne plus regarder', 'look.done': 'Vous ne voyez plus sa place', points: 'N NE E SE S SO O NO',
        sign: 'Vu', 'live.one': 'Une personne voit où vous êtes', 'live.many': '{n} personnes voient où vous êtes', 'live.ends': 'Cela finit tout seul', 'live.open': 'Jusqu’à ce que vous arrêtiez', 'live.gone': 'Personne ne voit plus votre place',
        family: 'Famille', 'family.none': 'Les vôtres', 'family.none.sub': 'Jusqu’à {n} personnes avec un album, des dates et une liste à elles.', invite: 'Inviter', 'invite.sent': 'Invité. Il faut un oui.', 'invite.got': 'vous invite dans sa famille.', invited: 'Invité', join: 'Rejoindre', 'family.first': 'Fondateur', 'family.in': 'Membre', 'family.seen': 'Montre sa place', 'family.room': '{n} libres', 'family.places': 'Voir la place des autres', 'family.places.sub': 'Entre ceux d’entre vous qui l’ont activé.', 'family.out': 'Renvoyer', 'family.out.sure': 'Renvoyer {name} ?', 'family.back.sure': 'Retirer l’invitation de {name} ?', 'family.out.text': 'Ses photos de l’album partent avec.', 'family.out.yes': 'Oui', 'family.leave': 'Quitter la famille', 'family.leave.sure': 'Quitter la famille ?', 'family.leave.text': 'Vos photos quittent l’album, et vous ne voyez plus les leurs.', 'family.leave.yes': 'Quitter',
        album: 'Album', 'album.none': 'Pas encore de photos. Les vôtres restent à vous : retirez-les quand vous voulez.', 'photo.by': 'De {name}', 'photo.open': 'La regarder', 'photo.drop': 'La retirer de l’album', dates: 'Dates', 'dates.none': 'Rien de prévu.', 'date.new': 'Nouvelle date', 'date.title': 'Qu’est-ce que c’est ?', 'date.day': 'Jour', 'date.time': 'Heure', 'date.all': 'Toute la journée', todo: 'Liste', 'todo.none': 'Rien à prendre ni à faire.', 'todo.new': 'Que faut-il ?',
        privacy: 'Confidentialité', findable: 'On peut me trouver', 'findable.sub': 'En tapant @{handle} en entier. Il n’y a pas de liste de noms.', shows: 'Montrer mon numéro', 'shows.sub': 'Qui connaît @{handle} peut écrire, appeler et payer.', 'privacy.note': 'Ceux qui ont déjà votre numéro le gardent. Qui vous bloquez ne trouve rien.', 'privacy.places': 'Qui voit où je suis',
        delete: 'Supprimer mon Leonida ID', 'delete.goes': 'Ceci part', 'delete.stays': 'Ceci reste', 'delete.go': 'Vos @nom, nom, photo et ligne|Votre code|Chaque place partagée, et celles que vous voyez|Votre place dans la famille, et vos photos dans son album|La liste de vos téléphones', 'delete.stay': 'Votre numéro|Messages, appels, contacts et courrier|Photos, notes et dates|Vos réglages', 'delete.week': 'Pendant 7 jours, vous seul pouvez reprendre le même @nom.', 'delete.sure': 'Supprimer @{handle} ?', 'delete.sure.text': 'C’est sans retour.', 'delete.done': 'Votre Leonida ID n’est plus',
        'n.offer': '{who} vous montre où il ou elle est', 'n.offerText': 'Dites oui pour voir.', 'n.asks': '{who} demande où vous êtes', 'n.asksText': 'À vous de décider, et pour combien de temps.', 'n.shows': '{who} vous montre où il ou elle est', 'n.showsText': 'Vous pouvez regarder.', 'n.looks': '{who} voit où vous êtes', 'n.looksText': 'C’est un oui. Arrêtez quand vous voulez.', 'n.family': '{who} vous invite', 'n.familyText': 'Dans sa famille.', 'n.joined': '{who} est dans votre famille', 'n.joinedText': 'Dites bonjour.',
        'why.none': 'Il vous faut d’abord un Leonida ID.', 'why.have': 'Vous avez déjà un Leonida ID.', 'why.handle': '3 à 20 signes : a–z, 0–9, point et tiret bas, avec une lettre.', 'why.reserved': 'Celui-ci appartient à la ville.', 'why.taken': 'Celui-ci est pris.', 'why.handle_week': 'Une fois tous les 7 jours. D’ici là, seulement revenir au précédent.', 'why.name': 'Entrez un nom de 32 lettres au plus.', 'why.photo': 'Cette photo n’est pas là.', 'why.nobody': 'Personne à trouver ainsi.', 'why.self': 'C’est vous.', 'why.no_account': 'Pas encore de Leonida ID chez cette personne.', 'why.code': 'Quatre ou six chiffres.', 'why.code_needed': 'Entrez votre code.', 'why.code_wrong': 'Ce n’est pas ça.', 'why.code_wait': 'Trop d’essais. Attendez un peu.', 'why.no_card': 'Vous n’avez pas votre carte d’identité sur vous.', 'why.blocked': 'Vous avez bloqué cette personne.', 'why.already': 'C’est déjà le cas.', 'why.gone': 'Ce n’est plus ouvert.', 'why.no_family': 'Vous n’êtes dans aucune famille.', 'why.in_family': 'Vous êtes déjà dans une famille. Quittez-la d’abord.', 'why.has_family': 'Cette personne est déjà dans une famille.', 'why.family_full': 'Six personnes au plus.', 'why.title': 'Écrivez quelques mots.',
      },
    },
  });
}
