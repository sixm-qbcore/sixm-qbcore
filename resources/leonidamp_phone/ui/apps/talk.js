// Phone, Messages, Contacts and Mail. What they share comes first: the contacts of this character (every name on the phone is
// theirs, the server only says numbers), the sheets about a person, and the call, which lives on while no app is open.
// For the other apps: OS.people {name(number), face(number, size), number(n), pick({title}) -> number or null, list()}.
// OS.go('messages', {number | group}) opens a chat. With {text}, {photo: id} or {place: {x, y, z, name}} that is ready to be
// sent there; without a number the phone asks to whom.
'use strict';
{
  const K = OS.kit, { h, icon } = K, S = OS.state, arr = OS.arr;
  const t = (key, fields) => OS.sayIn('messages', key, fields);
  const get = async (app, op, data) => { const r = await OS.ask(app, op, data); if (!r.ok) { OS.toast(OS.why('messages', r), 'error'); return null; } return r.data ?? true; };
  // The display face has Latin letters only: another script gets the plain one, upright.
  const headline = (text) => h('h1', { dir: 'auto', class: /^[\p{Script=Latin}\p{Script=Common}\p{M}]*$/u.test(text ?? '') ? null : 't-other' }, text ?? '');
  const pretty = (n) => (n ? `${String(n).slice(0, 3)}\u00a0${String(n).slice(3)}` : '\u2013');
  const digits = (v) => String(v ?? '').replace(/[^\d]/g, '').slice(0, 6);
  const span = (s) => { s = Math.max(0, Math.floor(s)); const m = Math.floor(s / 60), p = (n) => String(n).padStart(2, '0'); return m > 59 ? `${Math.floor(m / 60)}:${p(m % 60)}:${p(s % 60)}` : `${m}:${p(s % 60)}`; };
  const runOf = (id) => OS.running.get(id), seen = (id) => S.open && !S.locked && (OS.front() === id || !!OS.pair()?.includes(id));
  const plain = (s) => String(s ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const wallet = () => OS.apps.has('wallet') && OS.shown(OS.apps.get('wallet'));
  // An app that ends takes the ears of its screens along.
  const ended = (id) => { for (const s of runOf(id)?.stack ?? []) { OS.safe(s.screen.onHide, s); OS.safe(s.screen.onClose, s); } };
  // While a screen is seen it draws again on these events: {onShow, onHide}.
  // The list at the left of two panes is told that it is hidden, but it is seen: it goes on until it is closed.
  const live = (events, draw) => { let offs = []; const off = () => { for (const f of offs.splice(0)) f(); }; return { onShow(t) { off(); offs = events.map((e) => OS.on(e, draw)); draw(); refill(t); }, onHide(t) { if (!(t?.el?.dataset.at === '0' && t.el.closest('.panes'))) off(); }, onClose: off }; };
  // The list is shown again and nothing is open beside it (its own tab was pressed): what belongs there comes back.
  const refill = (t) => { const id = t?.el?.dataset.at === '0' && t.el.closest('.app')?.dataset.id; if (id) setTimeout(() => { const run = runOf(id); if (run?.panes && run.stack.length === 1 && run.stack[0] === t) detail(id); }, 0); };
  // The row whose person, chat or letter is open at the right: rows carry data-key, screens `key`.
  const mark = (id, box) => { const run = runOf(id), key = run?.panes ? run.stack[1]?.screen.key : null; for (const b of box?.querySelectorAll('[data-key]') ?? []) b.classList.toggle('here', !!key && b.dataset.key === key); };
  const keyed = (row, key) => { row.dataset.key = key; return row; };
  // Takes the top screen away. Unlike "back" it never leaves the app, and in two panes what belongs there comes again.
  function leave(id) {
    const run = runOf(id);
    if (!run || run.stack.length < 2) return;
    OS.closeOver?.();
    if (!run.panes && OS.front() === id) return void run.ctx.pop();
    const top = run.stack.pop(), under = run.stack.at(-1);
    OS.safe(top.screen.onHide, top); OS.safe(top.screen.onClose, top); top.el.remove();
    under.el.classList.remove('under'); under.el.dataset.layer = '10'; under.el._move?.cancel(); under.el.style.transform = '';
    run.el.classList.toggle('deep', run.stack.length > 1);
    OS.safe(under.screen.onShow, under);
    if (run.panes && run.stack.length === 1) detail(id);
    OS.focus?.last();
  }
  function detail(id) { const run = runOf(id); run.from = null; run.mark = null; OS.safe(OS.apps.get(id).detail, run.ctx); run.auto = run.stack.length > 1; }
  // For what isn't known yet when the phone opens wide: once it is there, if the place is still empty.
  const later = (id, ready) => { const run = runOf(id); ready.then(() => { if (runOf(id) === run && run?.panes && run.stack.length === 1) detail(id); }); };
  // What came at the right by itself goes when the phone is closed; once it is used, folding keeps it.
  const taken = (id) => { const run = runOf(id); if (run) run.auto = false; };
  const begin = (ctx) => { for (const e of ['pointerdown', 'click']) ctx.root.addEventListener(e, (ev) => { const at = ev.target.closest?.('.scr')?.dataset.at; if (at && at !== '0') taken(ctx.id); }, true); };
  // Pressed long, or with the right button.
  function held(el, run) {
    let wait = 0, did = false;
    el.addEventListener('pointerdown', (e) => { if (e.button) return; did = false; clearTimeout(wait); wait = setTimeout(() => { did = true; run(); }, 430); });
    for (const n of ['pointerup', 'pointerleave', 'pointercancel']) el.addEventListener(n, () => clearTimeout(wait));
    el.addEventListener('click', (e) => { if (did) { did = false; e.stopImmediatePropagation(); e.preventDefault(); } }, true);
    el.addEventListener('contextmenu', (e) => { e.preventDefault(); clearTimeout(wait); if (!did) run(); });
    return el;
  }

  // ------------------------------------------------------------------ the contacts
  const book = { by: new Map(), blocked: new Set(), who: null, most: 100, ready: false };
  const told = () => OS.fire('people');
  async function loadBook() {
    const who = S.me.citizenid;
    book.who = who;
    const r = await OS.ask('contacts', 'list');
    if (S.me.citizenid !== who) return;
    if (!r.ok) { book.who = null; return; }
    book.by = new Map(arr(r.data.list).map((c) => [c.number, c])); book.blocked = new Set(arr(r.data.blocked)); book.most = r.data.most ?? 100; book.ready = true;
    told();
  }
  OS.on('state', () => { if (S.me.citizenid && book.who !== S.me.citizenid) loadBook(); });
  OS.on('reset', () => { book.by.clear(); book.blocked.clear(); book.who = null; book.ready = false; });
  const contact = (n) => book.by.get(n), sorter = new Intl.Collator(undefined, { sensitivity: 'base', numeric: true });
  const people = () => [...book.by.values()].sort((a, b) => sorter.compare(a.name, b.name));
  // Who isn't a contact may show a name, a handle and a picture with their Leonida ID. Asked for once, many together.
  const known = new Map(), wanted = new Set();
  let asking = 0;
  const cards = async () => {
    const list = [...wanted].slice(0, 40), who = S.me.citizenid;
    for (const n of list) wanted.delete(n);
    const r = await OS.ask('contacts', 'cards', { numbers: list });
    if (!r.ok || S.me.citizenid !== who) { for (const n of list) { if (r.why === 'slow') wanted.add(n); else known.delete(n); } } else { const got = new Map(arr(r.data.list).map((c) => [c.number, c])), was = JSON.stringify(list.map((n) => known.get(n) ?? null)); for (const n of list) known.set(n, got.get(n) ?? null); if (JSON.stringify(list.map((n) => known.get(n))) !== was) told(); }
    if (wanted.size) { clearTimeout(asking); asking = setTimeout(cards, 450); }
  };
  function stranger(n) {
    if (!n || n === S.me.number || !/^\d{6}$/.test(n)) return null;
    if (!known.has(n)) { known.set(n, null); wanted.add(n); clearTimeout(asking); asking = setTimeout(cards, 90); }
    return known.get(n);
  }
  OS.on('reset', () => { known.clear(); wanted.clear(); });
  // Names and pictures change: looked at again, ten minutes apart.
  let looked = 0;
  OS.on('open', () => { if (OS.now() - looked < 600) return; looked = OS.now(); for (const n of known.keys()) wanted.add(n); if (wanted.size) { clearTimeout(asking); asking = setTimeout(cards, 1500); } });
  const shownAs = (c) => c && (c.name || (c.handle && `@${c.handle}`)) || null;
  const nameOf = (n) => (n && n === S.me.number ? t('you') : contact(n)?.name ?? shownAs(stranger(n)) ?? pretty(n));
  const numberLine = (n) => { const x = stranger(n); return x?.handle && (contact(n) || x.name) ? `${pretty(n)} \u00b7 @${x.handle}` : pretty(n); };
  const handleIn = (q) => (/^@[\w.-]{2,24}$/.test(q.trim()) ? q.trim().toLowerCase() : null);
  // A number or @handle that was typed and is nobody's of the list: a row to use it. run(number)
  function typedRow(q, run, sub) {
    const at = handleIn(q), d = q.includes('@') ? '' : digits(q);
    if (at) return K.list([{ icon: 'id', title: at, sub: t('use.handle'), k: 'typed', run: K.once(async () => { const r = await get('contacts', 'find', { number: at }); if (r) { known.set(r.number, r.name || r.handle ? r : null); run(r.number); } }) }]);
    if (d.length === 6 && !contact(d) && d !== S.me.number) return K.list([{ lead: face(d, 42), title: nameOf(d), sub: shownAs(stranger(d)) ? pretty(d) : sub, k: 'typed', run: () => run(d) }]);
    return null;
  }
  const initials = (name) => String(name ?? '').replace(/[^\p{L}\p{M}\p{N}\s]/gu, ' ');
  function face(n, size = 46, own) {
    const me = n === S.me.number, c = own ?? contact(n) ?? (me ? { name: S.me.name, photo: S.account?.photo } : stranger(n));
    return K.avatar(initials(c?.name ?? c?.handle), { size, photo: c?.photo ?? (own ? undefined : stranger(n)?.photo) ?? undefined, seed: n });
  }
  const groupFace = (id, size = 46) => K.avatar('', { size, seed: id, icon: 'people' });
  const faceOf = (x, size) => (x.group ? groupFace(x.group, size) : face(x.number, size));
  const titleOf = (x) => (x.group ? x.title ?? t('group') : nameOf(x.number));
  const find = (q) => { const p = plain(q), d = q.includes('@') ? '' : digits(q); return people().filter((c) => !q || plain(c.name).includes(p) || (d && c.number.includes(d))); };

  // One of the contacts, or a number typed in. -> number or null. `chats`: also where they write already -> {number | group, title}
  function choose({ title, not = [], chats } = {}) {
    let q = '';
    return OS.sheet({ title: title ?? t('who'), tall: true, body(el, api) {
      const box = h('div', { class: 't-box' }), done = (x) => api.close(x);
      const draw = () => {
        const typed = typedRow(q, (n) => done({ number: n }), t('use.number')), p = plain(q), last = chats ? (threads ?? []).filter((x) => !x.invite && (!q || plain(titleOf(x)).includes(p))).slice(0, q ? 20 : 6) : [], had = new Set(last.map((x) => x.number));
        const list = find(q).filter((c) => !not.includes(c.number) && !had.has(c.number) && c.number !== S.me.number);
        box.replaceChildren(...[typed,
          last.length && K.list(last.map((x) => ({ lead: faceOf(x, 42), title: titleOf(x), k: `l-${keyOf(x)}`, chevron: false, run: () => done({ number: x.number, group: x.group, title: x.title }) })), { title: t('last.chats') }),
          list.length ? K.list(list.map((c) => ({ lead: face(c.number, 42), title: c.name, sub: pretty(c.number), k: `p-${c.number}`, chevron: false, run: () => done({ number: c.number }) })), { title: last.length ? t('contacts') : undefined }) : !last.length && !typed && K.empty('person', q ? t('nobody') : t('no.contacts'), t('type.number'))].filter(Boolean));
      };
      el.append(K.search((v) => { q = v; draw(); }, t('name.number')), box); draw();
      if (chats && !threads) loadThreads().then(draw);
    } }).then((v) => (v && typeof v === 'object' ? v : null));
  }
  const pick = (o) => choose(o).then((v) => v?.number ?? null);
  OS.people = { name: nameOf, face, number: pretty, pick, list: people };

  // New (number: null or a stranger's) or changed. -> the number, or null
  async function edit(number, more = {}) {
    const c = contact(number), fresh = !c;
    let note = '';
    if (c) { const r = await OS.ask('contacts', 'card', { number }); if (!r.ok) return void OS.toast(OS.why('messages', r), 'error'); note = r.data.note ?? ''; }
    const d = { number: number ?? '', name: c?.name ?? '', note, photo: c?.photo ?? null, ...more };
    return OS.sheet({ title: fresh ? t('contact.new') : t('contact.edit'), tall: true, body(el, api) {
      const look = h('div', { class: 't-look' }), show = () => look.replaceChildren(face(d.number || 'new', 96, { name: d.name, photo: d.photo }));
      const save = K.button(OS.say('save'), K.once(async () => {
        const r = await get('contacts', 'save', { number: handleIn(d.number) ?? digits(d.number), name: d.name, note: d.note, photo: d.photo ?? undefined });
        if (!r) return;
        book.by.set(r.number, { ...contact(r.number), number: r.number, name: r.name, photo: d.photo ?? undefined });
        told(); api.close(r.number); OS.toast(t('saved'), 'ok');
      }), { kind: 'main', wide: true, k: 'save' });
      const ready = () => { save.disabled = !d.name.trim() || !handleIn(d.number) && digits(d.number).length !== 6; };
      const pics = h('div', { class: 't-pics' }), drawPics = () => { show(); pics.replaceChildren(...[number && h('p', { class: 't-numline num' }, numberLine(number)), OS.photos?.pick && K.button(t('photo.pick'), async () => { const id = await OS.photos.pick(); if (id) { d.photo = id; drawPics(); } }, { icon: 'photo', k: 'pick' }), d.photo && K.button(t('photo.drop'), () => { d.photo = null; drawPics(); }, { kind: 'plain', k: 'unpick' })].filter(Boolean)); };
      el.append(h('div', { class: 't-look' }, look, pics),
        number ? '' : K.field({ label: t('number.handle'), max: 25, value: d.number, placeholder: '000000 / @name', k: 'number', change: (v) => { d.number = v; ready(); } }),
        K.field({ label: t('name'), max: 24, value: d.name, k: 'name', change: (v) => { d.name = v; show(); ready(); } }),
        K.field({ label: t('note'), type: 'long', rows: 3, max: 200, value: d.note, placeholder: t('note.hint'), k: 'note', change: (v) => { d.note = v; } }), save);
      drawPics(); ready();
    } }).then((v) => (typeof v === 'string' ? v : null));
  }
  async function forget(n) {
    if (!(await OS.confirm({ title: t('remove.ask', { name: nameOf(n) }), text: t('remove.text'), yes: OS.say('delete'), danger: true })) || !(await get('contacts', 'remove', { number: n }))) return false;
    book.by.delete(n); told(); return true;
  }
  async function block(n, on) {
    if (on && !(await OS.confirm({ title: t('block.ask', { name: nameOf(n) }), text: t('block.text'), yes: t('block'), danger: true }))) return false;
    if (!(await get('contacts', 'block', { number: n, on }))) return false;
    if (on) book.blocked.add(n); else book.blocked.delete(n);
    told(); return true;
  }
  async function favour(n, on) {
    const c = contact(n);
    if (!c) return;
    c.favourite = on; told();
    if (!(await get('contacts', 'favourite', { number: n, on }))) { c.favourite = !on; told(); }
  }
  // My number for somebody who stands here.
  const shareMine = () => OS.sheet({ title: t('share.mine'), body(el, api) {
    const box = h('div', { class: 't-box' });
    el.append(h('p', { class: 'note mid' }, t('share.near')), box);
    K.load(box, () => OS.ask('contacts', 'near'), (d) => {
      const list = arr(d.list);
      box.append(list.length ? K.list(list.map((p) => ({ lead: K.avatar(p.name, { size: 44 }), title: p.name, k: `n-${p.source}`, right: K.pill(t('share')), run: K.once(async () => { if (await get('contacts', 'share', { source: p.source })) { api.close(); OS.toast(t('share.asked', { name: p.name }), 'ok'); } }) })))
        : K.empty('people', t('near.none'), t('near.hint'), K.button(OS.say('again'), () => api.update(), { icon: 'refresh' })));
    }, 2);
  } });
  async function sendCard(n) {
    const to = await choose({ title: t('send.to'), not: [n], chats: true });
    if (!to || !(await get('messages', 'attach', { ...spaceFor(to), kind: 'contact', contact: n }))) return;
    OS.sound('sent'); OS.toast(t('sent.to', { name: titleOf(to) }), 'ok');
  }
  // Somebody beside them offers their number.
  async function offered(o) {
    const yes = await OS.confirm({ title: t('offer', { name: o.name }), text: t('offer.text', { number: pretty(o.number) }), yes: t('save.it'), no: t('no.thanks') });
    const r = await get('contacts', 'take', { id: o.id, yes });
    if (r?.number) { book.by.set(r.number, { ...contact(r.number), number: r.number, name: r.name }); told(); OS.toast(t('saved'), 'ok'); }
  }
  OS.on('push:contacts:offer', (o) => { if (S.open && !S.locked) offered(o); else OS.notify?.({ app: 'contacts', title: o.name, text: t('offer.short'), params: { offer: o } }); });
  OS.on('push:contacts:taken', (o) => { if (S.open) OS.toast(t('taken', { name: o.name }), 'ok'); });

  // The list of contacts, the same in Phone and Contacts.
  const contactsScreen = (ctx) => {
    let q = '', box = null;
    const draw = () => {
      if (!box) return;
      const list = find(q), out = [], typed = typedRow(q, (n) => ctx.push(personScreen(ctx, n)), t('not.saved'));
      if (!q) out.push(h('button', { class: 'card t-me', 'data-k': 'me', 'data-key': 'me', onclick: () => ctx.push(mineScreen()) }, face(S.me.number, 58), h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, S.me.name ?? ''), h('span', { class: 'num' }, S.account?.handle ? `${pretty(S.me.number)} \u00b7 @${S.account.handle}` : pretty(S.me.number))), icon('next', 'go')));
      if (typed) out.push(typed);
      if (!list.length) out.push(q ? (typed ? '' : K.empty('search', t('nobody'), t('nobody.sub'))) : book.ready ? K.empty('person-add', t('no.contacts'), t('no.contacts.sub'), K.button(t('contact.new'), () => edit(null), { icon: 'plus', kind: 'main' })) : K.skeleton(6));
      const letters = new Map();
      for (const c of list) { const l = [...plain(c.name).toUpperCase()][0] ?? '#', k = /\p{L}/u.test(l) ? l : '#'; if (!letters.has(k)) letters.set(k, []); letters.get(k).push(c); }
      for (const [l, cs] of letters) out.push(K.list(cs.map((c) => keyed(K.row({ lead: face(c.number, 44), title: c.name, sub: pretty(c.number), right: c.favourite ? icon('star', 't-star') : book.blocked.has(c.number) ? K.pill(t('blocked')) : null, k: `c-${c.number}`, chevron: false, run: () => ctx.push(personScreen(ctx, c.number)) }), `p-${c.number}`)), { title: l }));
      if (list.length > 8 && !q) out.push(h('p', { class: 'note mid' }, t('contacts.of', { n: list.length, most: book.most })));
      box.replaceChildren(...out.filter(Boolean)); mark(ctx.id, box);
      OS.focus?.keep();
    };
    return { title: t('contacts'), right: [{ icon: 'plus', label: t('contact.new'), run: () => edit(null) }], search: (v) => { q = v; draw(); }, body(el) { box = h('div', { class: 't-box' }); el.append(box); draw(); }, ...live(['people', 'look', 'detail'], draw) };
  };
  // Everything about one person.
  function personScreen(ctx, n) {
    let off, note = null, api = null;
    const load = () => OS.ask('contacts', 'card', { number: n }).then((r) => { if (r.ok && (note ?? '') !== r.data.note) { note = r.data.note; api.update(); } });
    const deed = (i, label, run) => h('button', { class: 't-deed', onclick: run, 'data-k': `do-${i}` }, h('i', {}, icon(i)), h('span', {}, label));
    const pen = () => (contact(n) ? [{ icon: 'edit', label: OS.say('edit'), run: () => edit(n) }] : []);
    return { key: `p-${n}`, title: nameOf(n), large: false, right: pen(),
      body(el, a) {
        api = a;
        const c = contact(n), shut = book.blocked.has(n);
        el.classList.add('t-person');
        el.append(h('div', { class: 't-hero' }, face(n, 112), h('div', {}, headline(nameOf(n)), h('p', { class: 'num' }, numberLine(n)), c ? null : h('p', {}, t('not.saved')))),
          h('div', { class: 't-deeds' }, deed('phone', t('call'), () => dial(n)), deed('message', t('message'), () => OS.go('messages', { number: n })), wallet() && deed('cash', t('pay'), () => payTo(n)), stranger(n)?.handle ? deed('mail', t('mail'), () => OS.go('mail', { to: `@${stranger(n).handle}` })) : deed('pin', t('my.place'), () => sendPlace({ number: n }))));
        if (note) el.append(K.card(h('small', { class: 't-cap' }, t('note')), h('p', { class: 't-note', dir: 'auto' }, note)));
        el.append(c ? K.list([K.switchRow({ icon: 'star', title: t('favourite'), on: c.favourite, change: (v) => favour(n, v) }), { icon: 'share', title: t('share.contact'), run: () => sendCard(n) }])
          : K.list([{ icon: 'person-add', title: t('contact.add'), run: () => edit(n) }]),
        K.list([{ icon: shut ? 'unlock' : 'lock', title: shut ? t('unblock') : t('block'), sub: shut ? t('blocked.sub') : null, chevron: false, run: () => block(n, !shut) }, c && { icon: 'trash', title: t('contact.remove'), danger: true, run: async () => { if (await forget(n)) leave(ctx.id); } }]));
        if (note === null) { note = ''; if (c) load(); }
      },
      onShow() { OS.fire('detail'); off?.(); off = OS.on('people', () => { api.setTitle(nameOf(n)); api.setRight(pen()); if (contact(n)) load(); else note = ''; api.update(); }); }, onHide() { off?.(); off = null; } };
  }
  const mineScreen = () => ({ key: 'me', title: t('my.card'), large: false, onShow() { OS.fire('detail'); }, body(el) {
    el.classList.add('t-person');
    el.append(h('div', { class: 't-hero mine' }, face(S.me.number, 112), h('div', {}, headline(S.me.name), h('p', { class: 't-big num' }, pretty(S.me.number)), h('p', {}, [S.account?.handle && `@${S.account.handle}`, S.job?.label].filter(Boolean).join(' \u00b7 ')))),
      K.list([{ icon: 'people', title: t('share.mine'), sub: t('share.sub'), run: shareMine }, { icon: 'send', title: t('send.mine'), run: () => sendCard(S.me.number) }, OS.apps.has('account') && { icon: 'id', title: S.account ? t('account') : t('account.make'), sub: S.account ? null : t('account.sub'), run: () => OS.go('account') }], { note: t('number.note') }));
  } });

  // ------------------------------------------------------------------ calls
  const line = { local: null, over: null, ringing: false, screen: null, draw: null }; // S.call: as the server tells it, or null
  const now_ = () => S.call || line.local || line.over;
  function ring(on) { on = on && OS.pref('sounds') !== false && !OS.pref('dnd'); if (line.ringing !== on) { line.ringing = on; OS.game('ring', { on }); } }
  // Out of a chat on the open phone the call comes beside it, and goes from there by itself.
  const toCall = () => { if (S.form === 'open' && OS.front() === 'messages' && !OS.pair()) { line.beside = true; return OS.beside('phone', { screen: true }); } return OS.go('phone', { screen: true }); };
  const answer = async () => { if (await get('phone', 'answer')) toCall(); };
  const hang = async () => { ring(false); if (S.call) await get('phone', 'hang'); else { line.local = line.over = null; dropCall(); } };
  const isTop = () => !!line.screen && runOf('phone')?.stack.at(-1)?.screen === line.screen;
  // The island, the ring and the screen of the call say what is true now.
  function calls() {
    const c = S.call || null, here = seen('phone') && isTop();
    ring(!!c && !c.active && !c.out);
    if (!c) OS.island?.hide('call');
    else {
      const incoming = !c.active && !c.out, who = contact(c.number), no = { icon: 'hangup', label: incoming ? t('decline') : t('hang'), kind: 'danger', ask: ['phone', 'hang'] };
      OS.island?.show({ id: 'call', kind: 'call', app: 'phone', open: toCall, icon: 'phone', name: initials(who?.name ?? stranger(c.number)?.name) || undefined, photo: who?.photo ?? stranger(c.number)?.photo, title: nameOf(c.number), text: c.active ? t('call.on') : c.out ? t('call.out') : t('call.in'), since: c.active ? c.since : undefined, ring: incoming && !here,
        actions: incoming ? [no, { icon: 'phone', label: t('answer'), kind: 'ok', run: answer }] : [no] });
    }
    line.draw?.();
  }
  let told_ = '';
  const sync = () => { const c = S.call || null, k = c ? `${c.id}${c.active}${c.muted}` : ''; if (k !== told_) { told_ = k; if (c) line.local = line.over = null; calls(); } };
  OS.on('state', sync); OS.on('people', () => S.call && calls()); OS.on('front', () => S.call && setTimeout(calls, 0)); OS.on('shut', () => S.call && calls());
  OS.on('push:phone:call', (c) => { S.call = c; sync(); });
  OS.on('push:phone:over', (d) => {
    const c = S.call;
    if (!c || c.id !== d.id) return;
    S.call = null; told_ = '';
    const mine = line.over = { ...c, over: true, why: d.why, seconds: c.active ? OS.now() - c.since : 0 };
    calls(); OS.sound('end');
    if (!S.open && c.out && d.why !== 'canceled' && d.why !== 'ended') OS.notify?.({ app: 'phone', brief: true, title: nameOf(d.number), text: t(`over.${d.why}`) });
    setTimeout(() => { if (line.over === mine) { line.over = null; if (!now_()) dropCall(); } }, 1500);
  });
  OS.on('reset', () => { S.call = null; told_ = ''; line.local = line.over = null; ring(false); OS.island?.hide('call'); });
  OS.on('look', () => { if (S.call) ring(!S.call.active && !S.call.out); });
  // Taken out while it rings, or while they talk: the call is what they want to see.
  OS.on('open', (d) => { if (S.call && !d?.app) setTimeout(() => { if (S.open && S.call) toCall(); }, 0); });
  async function dial(n) {
    if (S.call || line.local && !line.local.failed) return toCall();
    const mine = line.local = { number: n, out: true };
    line.over = null; toCall();
    const r = await OS.ask('phone', 'call', { number: n });
    if (r.ok) { if (!S.call) { S.call = r.data; sync(); } if (line.local !== mine && !line.over && S.call?.id === r.data.id && !isTop()) OS.ask('phone', 'hang'); return; }
    if (line.local === mine) { mine.failed = r.why; mine.words = OS.why('phone', r); line.draw?.(); }
  }
  // Takes the call's screen away, also when Phone isn't in front.
  function dropCall() {
    if (isTop()) leave('phone');
    if (line.beside && OS.pair()?.includes('phone')) OS.alone('phone');
    line.beside = false;
  }
  function callScreen(ctx) {
    let pad = false, typed = '', root, clock, last = '', beat = 0;
    const ctl = (i, label, run, { on, off } = {}) => h('button', { class: `t-ctl${on ? ' on' : ''}`, onclick: run, disabled: off, 'data-k': `ctl-${i}`, 'aria-pressed': on === undefined ? null : String(on) }, h('i', {}, icon(i)), h('span', {}, label));
    const big = (cls, i, label, run, first) => h('button', { class: `t-end ${cls}`, onclick: K.once(run), 'data-k': `r-${i}`, 'data-first': first ? '' : null }, icon(i), h('span', {}, label));
    const later = async () => {
      const v = await OS.sheet({ title: t('decline.text'), body: (el, api) => el.append(K.list([...['later.1', 'later.2', 'later.3'].map((k) => ({ icon: 'message', title: t(k), chevron: false, run: () => api.close(t(k)) })), { icon: 'edit', title: t('own.words'), run: () => api.close('*') }])) });
      const text = v === '*' ? await OS.prompt({ title: t('decline.text'), max: 160, yes: OS.say('send') }) : v;
      if (typeof text === 'string' && text) await get('phone', 'decline', { text });
    };
    const padOn = (on) => { pad = on; draw(); OS.focus.first(); };
    function draw() {
      const c = now_();
      if (!c || !root) return;
      const incoming = !c.active && !c.out && !c.over, waiting = !c.active && !c.over && !c.failed, saved = contact(c.number), pads = pad && c.active && !c.over;
      const status = c.over ? (c.seconds > 0 ? t('call.lasted', { time: span(c.seconds) }) : t(`over.${c.why}`)) : c.failed ? c.words : c.active ? span(OS.now() - c.since) : c.out ? t('call.out') : t('call.in');
      const name = nameOf(c.number), photo = saved?.photo ?? stranger(c.number)?.photo;
      const key = JSON.stringify([c.number, c.active, c.muted, c.over, c.failed, pads, name, photo, !!saved, incoming, !!wallet()]);
      if (key === last) return;
      last = key;
      const back = h('div', { class: 't-call-bg', 'aria-hidden': 'true' }, h('b', {}, [...initials(name).trim()][0] ?? ''));
      if (photo) OS.picture(photo, 'full').then((src) => { if (src) back.replaceChildren(h('img', { src, alt: '' })); });
      clock = h('p', { class: `t-status num${c.failed ? ' bad' : c.active && !c.over ? ' on' : ''}`, role: 'status' }, status);
      const message = () => { const n = c.number; hang(); OS.go('messages', { number: n }); };
      const ends = c.over ? [] : incoming ? [big('no', 'hangup', t('decline'), () => get('phone', 'hang')), big('yes', 'phone', t('answer'), () => get('phone', 'answer'), true)]
        : c.failed ? [big('soft', 'close', OS.say('close'), hang), big('soft', 'message', t('message'), message), big('main', 'phone', t('call.again'), () => dial(c.number), true)]
          : [pads && big('soft', 'keypad', t('hide'), () => padOn(false)), big('no', 'hangup', c.active ? t('hang') : OS.say('cancel'), hang, true)].filter(Boolean);
      const grid = () => h('div', { class: 't-ctls' }, ctl('mute', t('mute'), K.once(() => get('phone', 'mute', { on: !c.muted })), { on: !!c.muted }), ctl('keypad', t('keypad'), () => padOn(true)), ctl('message', t('message'), () => OS.beside('messages', { number: c.number })),
        saved ? ctl('person', t('contact'), () => OS.beside('contacts', { number: c.number })) : ctl('person-add', t('contact.add'), () => edit(c.number)), ctl('pin', t('my.place'), () => sendPlace({ number: c.number })), ctl('cash', t('pay'), () => payTo(c.number), { off: !wallet() }));
      root.classList.toggle('pads', !!pads);
      root.replaceChildren(h('section', { class: `t-who${waiting ? ' waits' : ''}` }, back, h('button', { class: 'icb t-hide', 'aria-label': t('hide'), 'data-k': 'hide', onclick: () => leave('phone') }, icon('back')),
        h('div', { class: 't-halo' }, h('i'), h('i'), face(c.number, 112)), headline(name), name !== pretty(c.number) ? h('p', { class: 'num t-sub' }, numberLine(c.number)) : null, clock),
      h('section', { class: 't-side' },
        ...(pads ? [h('output', { class: 'num' }, typed || '\u00a0'), K.keypad((k) => { typed = (typed + k).slice(-14); root.querySelector('output').textContent = typed; OS.sound('key'); }, { letters: true })] : []),
        c.active && !pads && !c.over ? [grid(), h('p', { class: 't-hint' }, icon('mic'), h('span', {}, t('talk.hint')))] : null,
        incoming ? h('button', { class: 'btn t-later', 'data-k': 'later', onclick: later }, icon('message'), h('span', {}, t('decline.text'))) : null,
        h('div', { class: `t-ends n${ends.length}` }, ...ends)));
      if (seen('phone')) OS.focus?.keep();
    }
    const screen = { title: t('app.call'), bare: true, ink: 'light', body(el) { root = el; el.classList.add('t-call'); last = ''; draw(); },
      onShow(a) { a?.el.classList.add('t-callscr'); ctx.root.classList.add('calling'); line.draw = draw; last = ''; draw(); clearInterval(beat); beat = setInterval(() => { const c = S.call; if (c?.active && S.open && clock?.isConnected) clock.textContent = span(OS.now() - c.since); }, 500); if (S.call) setTimeout(calls, 0); },
      onHide() { ctx.root.classList.remove('calling'); clearInterval(beat); if (S.call) setTimeout(calls, 0); },
      onClose() { line.draw = null; if (line.screen === screen) line.screen = null; if (line.local?.failed) line.local = null; } };
    return screen;
  }
  function showCall(ctx) {
    if (!now_()) return;
    if (isTop()) return line.draw?.();
    ctx.push(line.screen = callScreen(ctx));
  }

  // ------------------------------------------------------------------ Phone
  let recents = null, missed = 0, tabs = null, typedNumber = '';
  // How many were missed comes in the state of "talk": "phone" there is the item in their hand.
  OS.on('state', () => { if (S.talk && (S.talk.missed ?? 0) !== S.badges.phone) OS.setBadge('phone', S.talk.missed ?? 0); });
  OS.on('badge', (id, n) => { if (id !== 'phone') return; missed = n; if (S.talk) S.talk.missed = n; tabs?.badge('recents', n); });
  OS.on('push:phone:recent', (r) => { if (recents) { recents = [r, ...recents].slice(0, 100); OS.fire('recents'); } });
  OS.on('reset', () => { recents = null; });
  function recentsScreen(ctx) {
    let only = 'all', editing = false, box, at = null;
    const wayWord = (r) => (r.state === 'missed' ? t('missed') : r.state === 'declined' ? t('declined') : r.state === 'none' ? t('unanswered') : r.way ? t('way.in') : t('way.out'));
    const buttons = () => at.setRight(!recents.length ? [] : !editing ? [{ icon: 'edit', label: OS.say('edit'), run: () => { editing = true; draw(); } }]
      : [{ icon: 'trash', label: t('erase.all'), run: async () => { if (await OS.confirm({ title: t('erase.ask'), yes: OS.say('delete'), danger: true }) && (await get('phone', 'erase', { all: true }))) { recents = []; editing = false; draw(); } } }, { icon: 'check', label: OS.say('done'), run: () => { editing = false; draw(); } }]);
    function draw() {
      if (!recents || !box) return;
      const rows = [];
      for (const r of recents) {
        if (only === 'missed' && r.state !== 'missed') continue;
        const p = rows.at(-1), day = new Date(r.at * 1000).toDateString();
        if (p && p.number === r.number && p.way === r.way && (p.state === 'missed') === (r.state === 'missed') && p.day === day) { p.ids.push(r.id); p.seconds += r.seconds; continue; }
        rows.push({ ...r, day, ids: [r.id] });
      }
      buttons();
      box.replaceChildren(rows.length ? h('div', { class: 'card rows' }, ...rows.map((r) => { const about = K.iconButton('info', t('contact'), () => ctx.push(personScreen(ctx, r.number)), { kind: 'bare' }); about.dataset.k = `i-${r.id}`; return keyed(h('div', { class: 'row t-row' },
        editing ? h('button', { class: 't-minus', 'aria-label': OS.say('delete'), 'data-k': `del-${r.id}`, onclick: K.once(async () => { if (await get('phone', 'erase', { ids: r.ids })) { recents = recents.filter((x) => !r.ids.includes(x.id)); draw(); } }) }, icon('minus')) : null,
        h('button', { class: 't-main', 'data-k': `r-${r.id}`, onclick: () => dial(r.number) }, face(r.number, 46), h('span', { class: 'row-mid' }, h('span', { class: `row-t${r.state === 'missed' ? ' miss' : ''}`, dir: 'auto' }, nameOf(r.number), r.ids.length > 1 ? h('small', {}, ` (${r.ids.length})`) : null), h('span', { class: 'row-s' }, icon(r.state === 'missed' ? 'call-missed' : r.way ? 'call-in' : 'call-out'), `${wayWord(r)}${r.seconds ? ` \u00b7 ${span(r.seconds)}` : ''}`)), h('span', { class: 'row-r num' }, OS.ago(r.at))), about), `p-${r.number}`); }))
        : only === 'missed' ? K.empty('call-missed', t('no.missed')) : K.empty('clock', t('no.recents'), t('no.recents.sub'), K.button(t('keypad'), () => tabs.show('pad'), { icon: 'keypad' })));
      mark('phone', box);
      if (missed && seen('phone')) { OS.setBadge('phone', 0); OS.ask('phone', 'seen'); }
      OS.focus?.keep();
    }
    return { title: t('recents'), body(el, api) {
      at = api; box = h('div', { class: 't-box' });
      el.append(K.segment([{ id: 'all', label: t('all') }, { id: 'missed', label: t('missed.many') }], only, (v) => { only = v; draw(); }), box);
      if (recents) draw(); else K.load(box, () => OS.ask('phone', 'list'), (d) => { recents = arr(d.list); draw(); OS.fire('recents'); });
    }, ...live(['recents', 'people', 'detail'], draw) };
  }
  const favouritesScreen = (ctx) => {
    let box;
    const draw = () => {
      if (!box) return;
      const list = people().filter((c) => c.favourite);
      box.replaceChildren(list.length ? h('div', { class: 't-favs' }, ...list.map((c) => held(h('button', { class: 't-fav', 'data-k': `f-${c.number}`, 'data-key': `p-${c.number}`, onclick: () => dial(c.number) }, face(c.number, 72), h('b', { dir: 'auto' }, c.name), h('span', { class: 'num' }, pretty(c.number)), h('i', {}, icon('phone'))), () => ctx.push(personScreen(ctx, c.number)))))
        : book.ready ? K.empty('star', t('no.favs'), t('no.favs.sub'), K.button(t('contacts'), () => tabs.show('people'), { icon: 'people' })) : K.skeleton(3));
      mark('phone', box); OS.focus?.keep();
    };
    return { title: t('favourites'), body(el) { box = h('div', { class: 't-box' }); el.append(box); draw(); }, ...live(['people', 'detail'], draw) };
  };
  const T9 = { 2: 'abc', 3: 'def', 4: 'ghi', 5: 'jkl', 6: 'mno', 7: 'pqrs', 8: 'tuv', 9: 'wxyz' };
  const keysOf = (name) => plain(name).split(/\s+/).map((w) => [...w].map((c) => Object.keys(T9).find((k) => T9[k].includes(c)) ?? c).join(''));
  const keypadScreen = () => {
    let show, who, go;
    const draw = () => {
      if (!show) return;
      const n = typedNumber, c = contact(n);
      show.textContent = n.length > 3 ? pretty(n) : n || '\u00a0';
      go.disabled = n.length !== 6 || n === S.me.number;
      const hits = c ? [c] : n.length > 1 ? people().filter((p) => p.number.startsWith(n) || keysOf(p.name).some((k) => k.startsWith(n))).slice(0, 1) : [];
      who.replaceChildren(...(n === S.me.number ? [h('p', { class: 'note mid' }, t('own.number'))] : hits.length ? hits.map((p) => h('button', { class: 't-hit', 'data-k': 'hit', onclick: () => { typedNumber = p.number; draw(); } }, face(p.number, 36), h('b', { dir: 'auto' }, p.name), h('span', { class: 'num' }, pretty(p.number)))) : n.length === 6 ? [h('button', { class: 't-hit', 'data-k': 'hit', onclick: () => edit(n) }, shownAs(stranger(n)) ? face(n, 34) : icon('person-add'), h('b', { dir: 'auto' }, shownAs(stranger(n)) ?? t('contact.add')), shownAs(stranger(n)) ? icon('person-add') : null)] : n ? [] : [h('p', { class: 'note mid num' }, S.has.voice ? t('my.number', { number: pretty(S.me.number) }) : t('why.no_voice'))]));
    };
    const press = (k) => { if (typedNumber.length < 6) { typedNumber += k; OS.sound('key'); draw(); } }, erase = () => { typedNumber = typedNumber.slice(0, -1); draw(); };
    const keys = (e) => { if (!seen('phone') || OS.overOpen() || S.inHand) return; if (/^\d$/.test(e.key)) press(e.key); else if (e.key === 'Backspace' && typedNumber) { e.preventDefault(); e.stopImmediatePropagation(); erase(); } };
    const l = live(['people'], draw);
    return { title: t('keypad'), large: false, body(el) {
      el.classList.add('t-dial');
      show = h('output', { class: 't-digits num', 'aria-live': 'polite' }); who = h('div', { class: 't-hits' });
      go = K.button(t('call'), () => { const n = typedNumber; typedNumber = ''; draw(); dial(n); }, { icon: 'phone', kind: 'main', k: 'dial' }); go.classList.add('t-go');
      el.append(show, who, K.keypad(press, { letters: true, right: { icon: 'erase', label: OS.say('erase'), run: erase } }), go); draw();
    }, onShow(a) { removeEventListener('keydown', keys, true); addEventListener('keydown', keys, true); l.onShow(a); }, onHide(a) { l.onHide(a); if (!a?.el.closest('.panes')) removeEventListener('keydown', keys, true); }, onClose() { l.onClose(); removeEventListener('keydown', keys, true); } };
  };

  // ------------------------------------------------------------------ what several apps do for a person
  const spaceFor = (d) => (d.group ? { group: d.group } : { number: d.number });
  const arrived = (d, m) => { OS.sound('sent'); if (chat?.has(d) && m.id) chat.add(m); else OS.toast(t('sent.to', { name: titleOf(d) }), 'ok'); };
  async function sendPlace(d) {
    if (!(await OS.confirm({ title: t('place.ask', { name: titleOf(d) }), text: t('place.text'), yes: OS.say('send') }))) return;
    const m = await get('messages', 'attach', { ...spaceFor(d), kind: 'place' });
    if (m) arrived(d, m);
  }
  // Money out of the bank, with the name and the sum said once more.
  async function payTo(n) {
    const bank = S.money?.bank ?? 0, amount = await OS.amount({ title: t('pay.to', { name: nameOf(n) }), text: t('in.bank', { sum: OS.money(bank) }), max: Math.min(S.config?.transfer ?? 250000, Math.max(bank, 0)) });
    if (!amount) return;
    const note = await OS.prompt({ title: t('pay.sure', { sum: OS.money(amount), name: nameOf(n) }), placeholder: t('what.for'), max: 40, empty: true, yes: t('pay') });
    if (note === null) return;
    const m = await get('messages', 'pay', { number: n, amount, note: note || undefined });
    if (!m) return;
    OS.sound('paid'); OS.toast(t('paid.ok', { sum: OS.money(amount) }), 'ok');
    if (m.id && chat?.has({ number: n })) chat.add(m);
  }
  async function askFor(n) {
    const amount = await OS.amount({ title: t('ask.from', { name: nameOf(n) }), text: t('ask.text'), max: S.config?.transfer ?? 250000 });
    if (!amount) return;
    const note = await OS.prompt({ title: t('ask.sure', { sum: OS.money(amount) }), placeholder: t('what.for'), max: 40, empty: true, yes: t('ask') });
    if (note === null) return;
    const m = await get('messages', 'attach', { number: n, kind: 'ask', amount, note: note || undefined });
    if (m) arrived({ number: n }, m);
  }

  // ------------------------------------------------------------------ Messages
  const MARKS = { heart: '\u2764\ufe0f', up: '\ud83d\udc4d', laugh: '\ud83d\ude02', wow: '\ud83d\ude2e', sad: '\ud83d\ude22', fire: '\ud83d\udd25' };
  const KIND = { photo: 'photo', place: 'pin', contact: 'person', paid: 'cash', ask: 'bill', sys: 'info' };
  const keyOf = (x) => (x.group ? `chat:${x.group}` : `sms:${x.number}`), sameChat = (a, b) => keyOf(a) === keyOf(b);
  let threads = null, chat = null, again = 0; // chat: the one that is built now {has(d), add(m), ...}
  const order = (a, b) => (!!b.invite - !!a.invite) || (!!b.pinned - !!a.pinned) || b.at - a.at;
  async function loadThreads() { const r = await OS.ask('messages', 'list'); if (r.ok) { threads = arr(r.data.list); OS.fire('threads'); } else if (r.why === 'slow') soon(); return r; }
  const soon = () => { clearTimeout(again); again = setTimeout(loadThreads, 400); };
  const badgeBy = (n) => OS.setBadge('messages', Math.max(0, (S.badges.messages ?? 0) + n));
  OS.on('reset', () => { threads = null; drafts.clear(); });
  OS.on('push:messages:new', (d) => {
    const at = threads?.find((x) => sameChat(x, d)), here = chat?.has(d) && chat.shown();
    if (at) { Object.assign(at, { at: d.item.at, out: false, text: d.item.text, kind: d.item.kind, what: d.item.data?.w, from: d.item.number }); if (!here) at.unread = (at.unread ?? 0) + 1; threads.sort(order); OS.fire('threads'); } else if (threads) soon();
    if (chat?.has(d)) chat.add(d.item);
    if (!here && !d.muted) badgeBy(1);
  });
  OS.on('push:messages:read', (d) => { if (chat?.has(d)) chat.read(d.at); });
  OS.on('push:messages:mark', (d) => { if (chat?.has(d)) chat.marks(d.id, d.marks); });
  OS.on('push:messages:ask', (d) => { if (chat?.has(d)) chat.settled(d.id, d.state); });
  OS.on('push:messages:invite', () => { badgeBy(1); if (threads) soon(); });
  OS.on('push:messages:group', (d) => { if (threads) soon(); if (chat?.has(d)) chat.group(d); });
  // Its notices go as well.
  function unnotice(group) {
    const gone = S.notices.filter((n) => n.group === group);
    if (!gone.length) return;
    S.notices = S.notices.filter((n) => !gone.includes(n)); OS.fire('notices');
    const ids = gone.filter((n) => !n.own).map((n) => n.id);
    if (ids.length) OS.ask('os', 'seen', { ids });
  }
  function readUp(d, at) {
    const x = threads?.find((y) => sameChat(y, d));
    if (x?.unread) { x.unread = 0; OS.fire('threads'); }
    unnotice(keyOf(d));
    OS.ask('messages', 'read', { ...spaceFor(d), at }).then((r) => { if (r.ok) OS.setBadge('messages', r.data.unread ?? 0); });
  }
  const sysWord = (what, who, about) => t(`sys.${what}`, { name: who, about: what === 'renamed' ? about : nameOf(about) });
  function previewOf(x) {
    if (x.invite) return t('invited.by', { name: nameOf(x.from) });
    if (x.kind === 'sys') return sysWord(`${x.what}.short`, x.out ? t('you') : nameOf(x.from));
    const words = x.text || (x.kind ? t(`p.${x.kind}`) : x.group ? t('group.empty') : '');
    return x.out ? t('you.said', { text: words }) : x.group && x.from ? `${nameOf(x.from)}: ${words}` : words;
  }
  async function dropThread(x) {
    if (!(await OS.confirm({ title: t('clear.ask'), text: x.group ? t('clear.group') : t('clear.text'), yes: OS.say('delete'), danger: true })) || !(await get('messages', 'clear', { ...spaceFor(x), at: x.at || 1 }))) return;
    if (x.group) Object.assign(x, { text: '', kind: null, at: 0, unread: 0 }); else threads = threads.filter((y) => y !== x);
    OS.fire('threads');
  }
  async function flagIt(x, field, op) { const set = (v) => { x[field] = v; threads.sort(order); OS.fire('threads'); }; const v = !x[field]; set(v); if (!(await get('messages', op, { ...spaceFor(x), on: v }))) set(!v); }
  const threadMenu = (ctx, x) => OS.menu([{ icon: 'pin', label: x.pinned ? t('unpin') : t('pin'), run: () => flagIt(x, 'pinned', 'pin') }, { icon: x.muted ? 'bell' : 'bell-off', label: x.muted ? t('unmute') : t('mute.it'), run: () => flagIt(x, 'muted', 'mute') }, x.unread && { icon: 'check', label: t('mark.read'), run: () => readUp(x, x.at) }, { icon: 'info', label: t('info'), run: () => ctx.push(x.group ? groupScreen(ctx, x.group) : personScreen(ctx, x.number)) }, { icon: 'trash', label: t('clear.it'), danger: true, run: () => dropThread(x) }], titleOf(x));
  async function joinIt(ctx, g) { const r = await get('messages', 'join', { group: g }); if (r) { badgeBy(-1); await loadThreads(); openChat(ctx, { group: r.group, title: r.title }); } }
  async function refuseIt(g) { if (await get('messages', 'refuse', { group: g })) { badgeBy(-1); threads = threads.filter((x) => x.group !== g); OS.fire('threads'); } }
  function threadRow(ctx, x) {
    if (x.invite) return h('div', { class: 'row t-invite' }, groupFace(x.group, 50), h('span', { class: 'row-mid' }, h('span', { class: 'row-t', dir: 'auto' }, x.title), h('span', { class: 'row-s', dir: 'auto' }, previewOf(x))), h('div', { class: 't-yesno' }, K.button(t('refuse'), K.once(() => refuseIt(x.group)), { k: `no-${x.group}` }), K.button(t('join'), K.once(() => joinIt(ctx, x.group)), { kind: 'main', k: `yes-${x.group}` })));
    const e = h('button', { class: `row t-thread${x.unread ? ' unread' : ''}`, 'data-k': keyOf(x), 'data-key': keyOf(x), onclick: () => openChat(ctx, x) }, faceOf(x, 50), h('span', { class: 'row-mid' }, h('span', { class: 't-top' }, h('span', { class: 'row-t', dir: 'auto' }, titleOf(x)), x.pinned && icon('pin', 't-tiny'), x.muted && icon('bell-off', 't-tiny'), h('time', { class: 'num' }, x.at ? OS.ago(x.at) : '')), h('span', { class: 't-under' }, x.kind && !x.text && icon(KIND[x.kind] ?? 'attach', 't-tiny'), h('span', { class: 'row-s', dir: 'auto' }, previewOf(x)), x.unread ? h('b', { class: `count${x.muted ? ' dull' : ''}` }, x.unread > 99 ? '99+' : String(x.unread)) : null)));
    return held(e, () => threadMenu(ctx, x));
  }
  const inboxScreen = (ctx, first) => {
    let q = '', show = first ?? 'all', box, seg, hits = null, asked = 0;
    const write = (label, i) => K.button(label, () => ctx.push(composeScreen(ctx)), { icon: i, kind: 'main', k: 'write' });
    const draw = () => {
      if (!box) return;
      seg.hidden = !!q;
      if (!threads) { if (!box.childElementCount) box.append(K.skeleton(7)); return; }
      const p = plain(q), d = q.includes('@') ? '' : digits(q), out = [], typed = q && typedRow(q, (n) => openChat(ctx, { number: n }), t('use.number'));
      if (typed && !threads.some((x) => x.number && x.number === d)) out.push(typed);
      const list = threads.filter((x) => (q ? plain(titleOf(x)).includes(p) || (d.length > 2 && x.number?.includes(d)) : show === 'all' || (show === 'unread' ? x.unread || x.invite : x.group)));
      if (list.length) out.push(h('div', { class: 'card rows' }, ...list.map((x) => threadRow(ctx, x))));
      if (q && hits?.length) out.push(K.list(hits.map((x, i) => ({ lead: faceOf(x, 46), title: titleOf(x), sub: x.out ? t('you.said', { text: x.text }) : x.text, right: OS.ago(x.at), chevron: false, k: `hit-${i}`, run: () => openChat(ctx, x) })), { title: t('in.messages') }));
      if (!out.length) out.push(q ? K.empty('search', t('nothing'), t('nothing.sub')) : show === 'unread' ? K.empty('check', t('all.read')) : show === 'groups' ? K.empty('people', t('no.groups'), t('no.groups.sub'), write(t('group.new'), 'plus')) : K.empty('message', t('no.messages'), t('no.messages.sub'), write(t('message.new'), 'edit')));
      box.replaceChildren(...out); mark('messages', box); OS.focus?.keep();
    };
    const l = live(['threads', 'people', 'detail'], draw);
    return { title: t('messages'), right: [{ icon: 'edit', label: t('message.new'), run: () => ctx.push(composeScreen(ctx)) }],
      show(v) { seg.querySelector(`[data-k="seg-${v}"]`)?.click(); },
      search: (v) => { q = v; hits = null; draw(); const mine = ++asked; if ([...v].length > 1) OS.ask('messages', 'search', { text: v }).then((r) => { if (mine === asked && r.ok) { hits = arr(r.data.list); draw(); } }); },
      body(el, api) { box = h('div', { class: 't-box' }); seg = K.segment([{ id: 'all', label: t('all') }, { id: 'unread', label: t('unread') }, { id: 'groups', label: t('groups') }], show, (v) => { show = v; draw(); }); el.append(seg, box); draw(); if (!threads) loadThreads().then((r) => { if (!r.ok && !threads) box.replaceChildren(K.empty('alert', OS.why('messages', r), null, K.button(OS.say('again'), () => api.update(), { icon: 'refresh' }))); }); },
      onShow(a) { l.onShow(a); if (threads) loadThreads(); }, onHide: l.onHide, onClose: l.onClose };
  };
  // To one: their chat. To several: a group with a name.
  function composeScreen(ctx, start = []) {
    let q = '', to = [...start], box, chips, foot, title = '', el_;
    const add = (n) => { to = to.includes(n) ? to.filter((x) => x !== n) : [...to, n]; q = ''; const f = el_.querySelector('.find'); if (f) f.value = ''; draw(); };
    const check = async (n) => { if (n !== S.me.number && !to.includes(n) && (await get('contacts', 'find', { number: n }))) add(n); };
    const go = K.once(async () => {
      if (to.length === 1) return ctx.replace(chatScreen(ctx, { number: to[0] }));
      const r = await get('messages', 'make', { title, numbers: to });
      if (!r) return;
      if (r.missing) OS.toast(t('missing', { n: r.missing }), 'error');
      loadThreads(); ctx.replace(chatScreen(ctx, { group: r.group, title: r.title }));
    });
    const drawFoot = () => {
      if (!foot) return;
      const many = to.length > 1, b = K.button(many ? t('group.make', { n: to.length + 1 }) : to.length ? t('write.to', { name: nameOf(to[0]) }) : t('pick.one'), go, { kind: 'main', wide: true, disabled: !to.length || many && !title.trim(), k: 'go' });
      foot.replaceChildren(...[many && K.field({ placeholder: t('group.name'), max: 28, value: title, k: 'group', change: (v) => { title = v; b.disabled = !v.trim(); } }), b].filter(Boolean));
    };
    const draw = () => {
      const typed = typedRow(q, check, t('use.number')), list = find(q).filter((c) => c.number !== S.me.number);
      chips.replaceChildren(...to.map((n) => h('button', { class: 't-chip', 'data-k': `chip-${n}`, onclick: () => add(n) }, face(n, 28), h('span', { dir: 'auto' }, nameOf(n)), icon('close'))));
      chips.hidden = !to.length;
      box.replaceChildren(...[typed,
        list.length ? h('div', { class: 'card rows' }, ...list.map((c) => { const on = to.includes(c.number); return K.row({ lead: face(c.number, 46), title: c.name, sub: pretty(c.number), k: `to-${c.number}`, right: h('i', { class: `t-check${on ? ' on' : ''}` }, on && icon('check')), run: () => add(c.number) }); })) : typed ? null : K.empty('person', q ? t('nobody') : t('no.contacts'), t('type.number'))].filter(Boolean));
      drawFoot(); OS.focus?.keep();
    };
    return { key: 'new', title: t('message.new'), large: false, onShow() { OS.fire('detail'); }, search: (v) => { q = v; draw(); }, body(el) { el_ = el; el.classList.add('t-whom'); chips = h('div', { class: 't-chips' }); box = h('div', { class: 't-box' }); el.append(chips, box); draw(); }, foot(el) { foot = el; el.classList.add('t-foot2'); } };
  }

  // d: {number | group, title}. ready: something that waits there to be sent: {kind, data, text}
  function openChat(ctx, d, ready) {
    if (d.invite) return;
    const top = runOf('messages')?.stack.at(-1)?.screen;
    if (chat?.has(d) && top === chat.screen) { taken('messages'); return void chat.offer(ready); }
    const s = chatScreen(ctx, { number: d.number, group: d.group, title: d.title }, ready);
    if (chat && top === chat.screen) ctx.replace(s); else ctx.push(s);
  }
  // Something from another app: to whom, and then it waits there for "send".
  async function sendTo(ctx, ready, to) {
    to = to ?? (await choose({ title: t('send.to'), chats: true }));
    if (to) openChat(ctx, to, ready);
  }
  const drafts = new Map(); // what they had begun to write, until the phone is put on again
  const jumbo = (s) => /^[\p{Extended_Pictographic}\p{Emoji_Component}\s]+$/u.test(s) && /\p{Extended_Pictographic}/u.test(s) && [...new Intl.Segmenter().segment(s.replace(/\s/g, ''))].length <= 3;
  const dayWord = (at) => { const a = new Date(at * 1000), b = new Date(OS.now() * 1000), y = new Date(b); y.setDate(b.getDate() - 1); return a.toDateString() === b.toDateString() ? t('today') : a.toDateString() === y.toDateString() ? t('yesterday') : OS.time(at, { weekday: 'long', day: 'numeric', month: 'long' }); };
  // A little map for a place: streets drawn from its own coordinates, not the real ones.
  function streets(d) {
    const seed = Math.abs(Math.round((d.x ?? 0) * 3 + (d.y ?? 0) * 7)), a = (seed % 38) - 19, dx = seed % 46, dy = (seed >> 3) % 40, lines = [];
    for (let i = -2; i < 8; i++) lines.push(`M${i * 52 + dx} -120V320`, `M-120 ${i * 44 + dy}H420`);
    return K.s('svg', { viewBox: '0 0 280 132', class: 't-map', preserveAspectRatio: 'xMidYMid slice', 'aria-hidden': 'true' }, K.s('g', { transform: `rotate(${a} 140 66)` }, K.s('path', { d: lines.join(''), class: 'st' }), K.s('path', { d: `M-120 ${88 + dy}H420`, class: 'big' })), K.s('circle', { cx: 140, cy: 74, r: 30, class: 'near' }), K.s('path', { d: 'M140 78c-9-9-14-16-14-23a14 14 0 0 1 28 0c0 7-5 14-14 23z', class: 'pn' }), K.s('circle', { cx: 140, cy: 55, r: 5, class: 'hole' }));
  }
  const mapsIt = async (d) => { const r = await OS.game('waypoint', { x: d.x, y: d.y, z: d.z ?? 0 }); if (r?.ok) OS.toast(t('way.set'), 'ok'); else OS.toast(t('way.no'), 'error'); };

  function chatScreen(ctx, d, ready) {
    const own = spaceFor(d), KEY = keyOf(d);
    let api, box, list = [], info = null, more = false, busy = false, foot, input, bar, down, here = null, re = null, unseen = 0, over = false, readAt = 0, sending = false, count = 0, stuck = true;
    const nodes = new Map(), queue = [];
    const top = () => runOf('messages')?.stack.at(-1)?.screen === screen, shown = () => top() && seen('messages');
    const title = () => (d.group ? info?.title ?? d.title ?? '' : nameOf(d.number)), name = (m) => (m.out ? t('you') : nameOf(m.number ?? d.number));
    const say = () => { if (shown() && !info?.gone) OS.ask('messages', 'at', own); };
    const readNow = () => { const m = list.findLast((x) => !x.out && x.at); if (!shown() || !m || m.at <= readAt) return; readAt = m.at; readUp(d, m.at); };
    const placeName = (m) => m.data.name ?? (m.data.spot ? t('p.place') : m.out ? t('place.mine') : t('place.of', { name: name(m) }));

    // -------------------------------------------------- one message
    function body(m) {
      const x = m.data ?? {}, act = (label, run, { i, k = 'm', main } = {}) => h('button', { class: `t-act${main ? ' main' : ''}`, 'data-k': `${k}-${m.id}`, onclick: K.once(run) }, i && icon(i), h('span', {}, label));
      if (m.kind === 'photo') {
        const e = h('button', { class: 't-b photo', 'data-k': `m-${m.id}`, 'aria-label': t('p.photo'), onclick: () => ctx.push(photoScreen(x.id)) }, icon('photo'));
        OS.picture(x.id, 'full').then((src) => e.replaceChildren(src ? h('img', { src, alt: '' }) : h('span', { class: 't-gone' }, icon('photo'), t('photo.gone'))));
        return e;
      }
      if (m.kind === 'place') {
        const far = here && Math.round(Math.hypot(here.x - x.x, here.y - x.y));
        return h('div', { class: 't-b box place' }, streets(x), h('div', { class: 't-in' }, h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, placeName(m)), far !== null && h('small', { class: 'num' }, far > 999 ? `${(far / 1000).toFixed(1)} km` : `${far} m`))), h('div', { class: 't-acts' }, act(t('way'), () => mapsIt(x), { i: 'route' })));
      }
      if (m.kind === 'contact') {
        const saved = contact(x.n), me = x.n === S.me.number;
        return h('div', { class: 't-b box' }, h('div', { class: 't-in' }, face(x.n, 48, saved ?? { name: x.a }), h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, saved?.name ?? x.a), h('small', { class: 'num' }, pretty(x.n)))),
          me ? null : h('div', { class: 't-acts' }, saved ? act(t('open'), () => ctx.push(personScreen(ctx, x.n)), { i: 'person' }) : act(OS.say('add'), () => edit(x.n, { name: String(x.a).slice(0, 24) }), { i: 'person-add' }), act(t('call'), () => dial(x.n), { i: 'phone', k: 'c' })));
      }
      if (m.kind === 'paid' || m.kind === 'ask') {
        const asks = m.kind === 'ask', st = x.state ?? 0;
        return h('div', { class: `t-b box cash${asks && st === 2 ? ' off' : ''}` }, h('div', { class: 't-in' }, h('i', { class: 't-coin' }, icon(asks ? 'bill' : 'cash')), h('span', { class: 'row-mid' }, h('small', {}, t(`${m.kind}.${m.out ? 'mine' : 'theirs'}`)), h('strong', { class: 'num' }, OS.money(x.amount)), x.note ? h('span', { dir: 'auto', class: 't-for' }, x.note) : null)),
          !asks ? null : st ? h('p', { class: `t-state${st === 1 ? ' ok' : ''}` }, icon(st === 1 ? 'check' : 'close'), st === 1 ? t('ask.paid') : t('ask.refused')) : h('div', { class: 't-acts' }, m.out ? act(t('ask.back'), () => settle(m, false)) : [act(t('refuse'), () => settle(m, false), { k: 'n' }), act(t('pay'), () => settle(m, true), { main: true })]));
      }
      if (!m.re && jumbo(m.text)) return h('button', { class: 't-b jumbo', 'data-k': `m-${m.id}`, onclick: () => about(m) }, m.text);
      return h('button', { class: 't-b', 'data-k': `m-${m.id}`, onclick: () => about(m) }, m.re && h('span', { class: 't-re' }, h('b', { dir: 'auto' }, m.re.out ? t('you') : nameOf(m.re.number)), h('span', { dir: 'auto' }, m.re.text || (m.re.kind ? t(`p.${m.re.kind}`) : ''))), h('span', { class: 't-text', dir: 'auto' }, m.text));
    }
    async function settle(m, yes) {
      const x = m.data;
      if (yes && !(await OS.confirm({ title: t('pay.sure', { sum: OS.money(x.amount), name: nameOf(d.number) }), text: t('in.bank', { sum: OS.money(S.money?.bank) }), yes: t('pay') }))) return;
      const r = await get('messages', 'settle', { id: x.id, yes, expected: x.amount });
      if (r) { x.state = r.state; if (r.state === 1) OS.sound('paid'); render(); }
    }
    // Under the newest one, if it is theirs: how far it has come.
    function status() {
      const m = list.findLast((x) => x.kind !== 'sys');
      if (!m?.out || m.pending || m.failed) return null;
      if (d.group) { const n = arr(info?.members).filter((x) => !x.me && x.read >= m.at).length; return [m, n ? t('read.by', { n }) : t('st.sent')]; }
      return [m, (info?.read ?? 0) >= m.at ? t('st.read') : m.got || (info?.reached ?? 0) >= m.at ? t('st.got') : t('st.sent')];
    }
    const newDay = (a, b) => new Date(a.at * 1000).toDateString() !== new Date(b.at * 1000).toDateString();
    const near = (a, b) => a && b && a.kind !== 'sys' && b.kind !== 'sys' && a.out === b.out && a.number === b.number && Math.abs(a.at - b.at) < 300 && !newDay(a, b);
    function node(m, prev, next, st) {
      const first = !near(prev, m), last = !near(m, next), under = m.failed ? t('st.failed') : st?.[0] === m ? st[1] : null;
      const sig = JSON.stringify([m, first, last, under, !m.out && d.group ? [nameOf(m.number), contact(m.number)] : 0, m.kind === 'contact' ? contact(m.data.n) : 0, m.kind === 'place' ? here : 0, m.re ? nameOf(m.re.number) : 0]);
      const had = nodes.get(m.id);
      if (had?.sig === sig) return had.el;
      let e;
      if (m.kind === 'sys') e = h('p', { class: 't-sys', dir: 'auto' }, sysWord(m.data?.w, name(m), m.data?.n));
      else {
        const b = held(body(m), () => about(m)), marks = arr(m.marks), card = b.classList.contains('box') || b.classList.contains('photo');
        e = h('div', { class: `t-m${m.out ? ' out' : ''}${first ? ' first' : ''}${last ? ' last' : ''}${m.pending ? ' pending' : ''}${marks.length ? ' marked' : ''}` },
          d.group && !m.out && first ? h('small', { class: 't-name', dir: 'auto' }, nameOf(m.number)) : null,
          h('div', { class: 't-line' }, d.group && !m.out ? (last ? face(m.number, 30) : h('i', { class: 't-pad' })) : null,
            h('div', { class: 't-hold' }, b, marks.length ? h('div', { class: 't-marks' }, ...marks.map((k) => h('button', { class: k.mine ? 'mine' : '', 'data-k': `k-${m.id}-${k.m}`, 'aria-label': t(`mk.${k.m}`), onclick: () => react(m, k.m) }, MARKS[k.m] ?? '', k.n > 1 ? h('span', { class: 'num' }, String(k.n)) : null))) : null),
            card ? h('button', { class: 't-dots', 'aria-label': t('more'), 'data-k': `o-${m.id}`, onclick: () => about(m) }, icon('more')) : null),
          last || under ? h('small', { class: `t-time num${m.failed ? ' bad' : ''}` }, under ? `${under} \u00b7 ${OS.time(m.at)}` : OS.time(m.at)) : null);
      }
      nodes.set(m.id, { sig, el: e });
      return e;
    }
    function render() {
      if (!box) return;
      const st = status(), out = [], stay = atEnd();
      list.forEach((m, i) => { if (!i || newDay(list[i - 1], m)) out.push(h('p', { class: 't-day' }, dayWord(m.at))); out.push(node(m, list[i - 1], list[i + 1], st)); });
      if (!list.length) out.push(K.empty(d.group ? 'people' : 'message', d.group ? t('group.empty') : t('chat.empty', { name: title() }), t('chat.empty.sub')));
      if (more) out.unshift(h('div', { class: 't-more' }, h('span', { class: 'sk short' })));
      box.replaceChildren(...out);
      const ids = new Set(list.map((m) => m.id));
      for (const id of nodes.keys()) if (!ids.has(id)) nodes.delete(id);
      if (stay) toEnd();
      OS.focus?.keep();
    }
    const atEnd = () => api.body.scrollHeight - api.body.scrollTop - api.body.clientHeight < 90;
    const toEnd = (soft) => { const b = api.body; if (soft && !OS.reduced()) b.scrollTo({ top: b.scrollHeight, behavior: 'smooth' }); else b.scrollTop = b.scrollHeight; unseen = 0; jump(); };
    function jump() { const on = list.length > 0 && !atEnd(); down.classList.toggle('on', on); down.toggleAttribute('data-skip', !on); down.querySelector('b').textContent = unseen ? (unseen > 9 ? '9+' : unseen) : ''; }
    async function older() {
      if (!more || busy || over) return;
      const o = list.find((m) => !m.pending && !m.failed);
      if (!o) return;
      busy = true;
      const r = await OS.ask('messages', 'thread', { ...own, before: o.at, id: d.group ? o.id : undefined });
      busy = false;
      if (over) return;
      if (!r.ok) { if (r.why === 'slow') setTimeout(older, 400); return; }
      const b = api.body, was = b.scrollHeight, y = b.scrollTop, have = new Set(list.map((m) => m.id));
      list = [...arr(r.data.list).reverse().filter((m) => !have.has(m.id)), ...list]; more = r.data.more === true;
      render(); b.scrollTop = y + b.scrollHeight - was;
      if (b.scrollTop < 200) older();
    }

    // -------------------------------------------------- what is done with a message
    async function react(m, mark) { const r = await get('messages', 'mark', { ...own, id: m.id, mark }); if (r) { m.marks = arr(r.marks); render(); } }
    const without = (m) => { list = list.filter((x) => x !== m); render(); };
    function about(m) {
      if (m.pending) return;
      if (m.failed) return OS.menu([{ icon: 'refresh', label: OS.say('again'), run: () => { m.failed = false; m.pending = true; queue.push(m); render(); pump(); } }, { icon: 'trash', label: OS.say('delete'), danger: true, run: () => without(m) }], t('st.failed'));
      OS.sheet({ title: OS.time(m.at, { weekday: 'short', hour: '2-digit', minute: '2-digit' }), body(el, a) {
        const go = (fn) => () => { a.close(); fn(); };
        el.append(h('div', { class: 't-react' }, ...Object.entries(MARKS).map(([k, e]) => h('button', { class: arr(m.marks).some((x) => x.mine && x.m === k) ? 'on' : '', 'aria-label': t(`mk.${k}`), 'data-k': `mk-${k}`, onclick: go(() => react(m, k)) }, e))),
          K.list([{ icon: 'reply', title: t('reply'), chevron: false, run: go(() => { re = m; ready = null; strip(); if (!S.inHand) input?.focus(); }) }, m.kind === 'photo' && { icon: 'photo', title: t('photo.open'), run: go(() => ctx.push(photoScreen(m.data.id))) }, m.kind === 'place' && OS.apps.has('maps') && { icon: 'map', title: t('maps.open'), run: go(() => OS.go('maps', { x: m.data.x, y: m.data.y, z: m.data.z, name: placeName(m) })) }, d.group && !m.out && { icon: 'message', title: t('write.to', { name: nameOf(m.number) }), run: go(() => openChat(ctx, { number: m.number })) },
            { icon: 'trash', title: t('hide.it'), danger: true, run: go(async () => { if (await get('messages', 'hide', { ...own, id: m.id })) { without(m); loadThreads(); } }) }]));
      } });
    }
    // Sent one after the other; each is shown at once.
    async function pump() {
      if (sending) return;
      sending = true;
      while (queue.length) {
        const m = queue[0], r = m.data ? await OS.ask('messages', 'attach', { ...own, ...m.send }) : await OS.ask('messages', 'send', { ...own, text: m.text, re: m.re?.id });
        if (!r.ok && r.why === 'slow') { await new Promise((ok) => setTimeout(ok, 350)); continue; }
        queue.shift();
        const i = list.indexOf(m);
        if (r.ok) { if (i >= 0) { if (list.some((x) => x.id === r.data.id)) list.splice(i, 1); else list[i] = r.data; } bump(r.data); } else { m.pending = false; m.failed = true; OS.toast(OS.why('messages', r), 'error'); }
        if (!over) render();
      }
      sending = false;
    }
    function bump(m) { const x = threads?.find((y) => sameChat(y, d)); if (x) { Object.assign(x, { at: m.at, out: true, text: m.text, kind: m.kind, unread: 0 }); threads.sort(order); OS.fire('threads'); } else if (threads) soon(); }
    const put = (m) => { const x = { id: `t${++count}`, out: true, at: OS.now(), pending: true, text: '', ...m }; list.push(x); queue.push(x); };
    const most = () => S.config?.message ?? 300;
    function send() {
      const text = input.value.trim();
      if (!text && !ready || [...text].length > most() || info?.blocked) return;
      if (ready) put({ kind: ready.kind, data: ready.data, send: ready.kind === 'photo' ? { kind: 'photo', id: ready.data.id } : { kind: 'spot', ...ready.data } });
      if (text) put({ text, re: re ? { id: re.id, out: re.out, number: re.out ? undefined : re.number ?? d.number, text: re.text?.slice(0, 60), kind: re.kind } : undefined });
      input.value = ''; drafts.delete(KEY); re = ready = null; strip(); render(); toEnd(true); OS.sound('sent'); pump();
    }
    function grow() {
      if (!input) return;
      const v = input.value, left = most() - [...v].length, c = bar.querySelector('.t-left');
      input.style.height = 'auto'; input.style.height = `${Math.min(138, input.scrollHeight)}px`;
      c.hidden = left > 40; c.textContent = left; c.classList.toggle('bad', left < 0); bar.querySelector('.t-send').disabled = !v.trim() && !ready || left < 0;
    }
    // Above the field: what is answered, or what goes along.
    function strip() {
      const e = foot?.querySelector('.t-reply');
      if (!e) return;
      e.hidden = !re && !ready;
      if (re || ready) {
        const pic = ready?.kind === 'photo' ? h('span', { class: 't-thumb' }, icon('photo')) : ready ? h('span', { class: 't-thumb' }, icon('pin')) : null;
        if (ready?.kind === 'photo') OS.picture(ready.data.id, 'thumb').then((src) => src && pic.replaceChildren(h('img', { src, alt: '' })));
        e.replaceChildren(...[pic, h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, ready ? t(`p.${ready.kind}`) : name(re)), h('span', { dir: 'auto' }, ready ? ready.data.name ?? t('goes.along') : re.text || t(`p.${re.kind}`))), K.iconButton('close', OS.say('cancel'), () => { re = ready = null; strip(); }, { kind: 'round' })].filter(Boolean));
      }
      grow();
    }
    async function plus() {
      const add = async (data) => { const m = await get('messages', 'attach', { ...own, ...data }); if (m) arrived(d, m); };
      const go = await OS.sheet({ title: t('attach'), body(el, a) {
        const it = (i, label, fn) => h('button', { class: 't-plus', 'data-k': `plus-${i}`, onclick: () => a.close(fn) }, h('i', {}, icon(i)), h('span', {}, label));
        el.append(h('div', { class: 't-pluses' }, OS.photos?.pick && it('photo', t('p.photo'), async () => { const id = await OS.photos.pick(); if (id) { ready = { kind: 'photo', data: { id } }; re = null; strip(); } }), it('pin', t('my.place'), () => sendPlace({ ...own, title: title() })), it('person', t('contact'), async () => { const who = await pick({ title: t('share.contact'), not: [d.number] }); if (who) await add({ kind: 'contact', contact: who }); }), it('id', t('my.card'), () => add({ kind: 'contact', contact: S.me.number })), !d.group && wallet() && it('cash', t('pay'), () => payTo(d.number)), !d.group && wallet() && it('bill', t('ask'), () => askFor(d.number))));
      } });
      if (typeof go === 'function') await go();
    }
    function drawFoot() {
      if (info?.blocked) { input = null; return foot.replaceChildren(h('div', { class: 't-shut' }, h('span', {}, t('blocked.sub')), K.button(t('unblock'), () => block(d.number, false)))); }
      if (input?.isConnected) return;
      input = h('textarea', { class: 't-field', rows: 1, placeholder: t('message'), 'aria-label': t('message'), 'data-k': 'write', spellcheck: 'false', autocomplete: 'off', dir: 'auto', maxlength: 600 });
      input.value = drafts.get(KEY) ?? '';
      input.addEventListener('input', () => { taken('messages'); if (S.inHand && input.value.endsWith('\n')) { input.value = input.value.slice(0, -1); return send(); } if (input.value) drafts.set(KEY, input.value); else drafts.delete(KEY); grow(); });
      input.addEventListener('keydown', (e) => { if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); send(); } });
      const go = h('button', { class: 't-send', 'aria-label': OS.say('send'), 'data-k': 'send', onclick: send }, icon('send'));
      go.addEventListener('pointerdown', (e) => { if (document.activeElement === input) e.preventDefault(); }); // the field keeps the keys
      bar = h('div', { class: 't-bar' }, K.iconButton('plus', t('attach'), plus), h('div', { class: 't-wrap' }, input, h('small', { class: 't-left num', hidden: true })), go);
      foot.replaceChildren(h('div', { class: 't-reply', hidden: true }), bar);
      strip(); requestAnimationFrame(grow);
    }
    const headUp = () => { const e = api.el.querySelector('.scr-title'); e.classList.add('t-title'); e.dir = S.dir; e.replaceChildren(d.group ? groupFace(d.group, 28) : face(d.number, 28), h('span', { dir: 'auto' }, title())); };
    async function load(first) {
      const r = await OS.ask('messages', 'thread', own);
      if (over) return;
      if (!r.ok) { if (r.why === 'slow') return void setTimeout(() => load(first), 350); if (r.why === 'not_in') return self.group({ gone: true }); if (first && !list.length) box.replaceChildren(K.empty('alert', OS.why('messages', r), null, K.button(OS.say('again'), () => load(true), { icon: 'refresh' }))); return; }
      const got = arr(r.data.list).reverse(), from = got[0]?.at ?? 0, wait = list.filter((m) => m.pending || m.failed), before = r.data.more === true ? list.filter((m) => !m.pending && !m.failed && m.at < from) : [];
      list = [...before, ...got, ...wait]; info = { ...r.data, list: null }; if (!before.length) more = r.data.more === true;
      d.title = info.title ?? d.title;
      headUp(); drawFoot(); render(); if (first) { toEnd(); requestAnimationFrame(() => over || toEnd()); } readNow();
      if (more && api.body.scrollHeight <= api.body.clientHeight + 200) older();
    }
    const self = {
      shown, has: (x) => (d.group ? x.group === d.group : !x.group && x.number === d.number),
      add(m) { if (list.some((x) => x.id === m.id)) return; const stay = atEnd(), at = list.findIndex((x) => x.pending); if (at < 0) list.push(m); else list.splice(at, 0, m); render(); if (m.out) bump(m); if (m.out || stay) toEnd(true); else { unseen++; jump(); } readNow(); if (m.kind === 'sys') load(); },
      offer(r) { if (!r) return; if (r.text) { drafts.set(KEY, r.text); if (input) input.value = r.text; } if (r.kind) { ready = r; re = null; } strip(); },
      read(at) { if (info) { info.read = Math.max(info.read ?? 0, at); render(); } }, marks(id, marks) { const m = list.find((x) => x.id === id); if (m) { m.marks = arr(marks); render(); } },
      settled(id, state) { const m = list.find((x) => x.kind === 'ask' && x.data?.id === id); if (m) { m.data.state = state; render(); } },
      group(x) { if (!x.gone) return load(); info = { ...info, gone: true }; if (shown()) { leave('messages'); OS.toast(t('group.gone'), 'error'); } },
    };
    if (ready?.text) { drafts.set(KEY, ready.text); if (!ready.kind) ready = null; }
    const back = () => setTimeout(() => { say(); if (shown() && info) load(); }, 60);
    const l = live(['people'], () => { if (!info) return; headUp(); render(); if (!d.group && !!info.blocked !== book.blocked.has(d.number)) { info.blocked = book.blocked.has(d.number); drawFoot(); } });
    let offs = [];
    const quiet = () => { for (const f of offs.splice(0)) f(); l.onHide(); };
    const screen = { key: KEY, title: title(), large: false, right: [d.group ? null : { icon: 'phone', label: t('call'), run: () => dial(d.number) }, { icon: 'info', label: t('info'), run: () => ctx.push(d.group ? groupScreen(ctx, d.group, info) : personScreen(ctx, d.number)) }],
      body(el, a) {
        api = a; el.classList.add('t-chat'); box = h('div', { class: 't-list' }); el.append(box);
        el.addEventListener('scroll', () => { stuck = atEnd(); if (stuck) unseen = 0; jump(); if (el.scrollTop < 260) older(); }, { passive: true });
        down = h('button', { class: 't-down', 'data-k': 'down', 'aria-label': t('newest'), 'data-skip': '', onclick: () => toEnd(true) }, icon('back'), h('b')); a.el.append(down);
        const wait = setTimeout(() => { if (!info && !box.childElementCount) box.append(...[0, 1, 0, 0, 1].map((o) => h('div', { class: `t-m first last${o ? ' out' : ''}` }, h('span', { class: 'sk t-bone' })))); }, 120);
        load(true).finally(() => clearTimeout(wait));
        headUp();
        OS.game('here').then((r) => { if (!over && r?.ok && r.data?.x !== undefined) { here = r.data; if (info) render(); } });
      },
      foot(el) { foot = el; el.classList.add('t-foot'); drawFoot(); },
      onShow() { chat = self; OS.fire('detail'); if (info?.gone) return void setTimeout(() => top() && leave('messages'), 0); quiet(); offs = [OS.on('open', back), OS.on('unlocked', back), OS.on('front', () => (shown() ? back() : OS.ask('messages', 'at', {}))), OS.on('form', () => requestAnimationFrame(() => { if (over) return; grow(); if (stuck) toEnd(); })), OS.on('shut', () => OS.ask('messages', 'at', {}))]; l.onShow(); say(); if (info) load(); },
      onHide() { quiet(); OS.ask('messages', 'at', {}); }, onClose() { over = true; if (chat === self) chat = null; } };
    self.screen = screen;
    return screen;
  }
  const photoScreen = (id) => ({ title: t('p.photo'), large: false, ink: 'light', body(el, api) { api.el.classList.add('t-dark'); el.classList.add('t-view'); OS.picture(id, 'full').then((src) => { el.replaceChildren(src ? h('img', { src, alt: '' }) : K.empty('photo', t('photo.gone'))); }); } });
  // About a group: who is in it, and what its owner may do.
  function groupScreen(ctx, id, info) {
    let off, api;
    const load = async () => { const r = await OS.ask('messages', 'thread', { group: id }); if (r.ok) { info = r.data; api.setTitle(info.title); api.update(); } else if (r.why === 'slow') setTimeout(load, 400); };
    const flag = (op, field) => async (v, undo) => { if (!(await get('messages', op, { group: id, on: v }))) return undo(); info[field] = v; const x = threads?.find((y) => y.group === id); if (x) { x[field] = v; threads.sort(order); OS.fire('threads'); } };
    // Out of it: back to the list, past its chat.
    async function out(op, ask, text, yes) {
      if (!(await OS.confirm({ title: ask, text, yes, danger: true })) || !(await get('messages', op, { group: id }))) return;
      threads = threads?.filter((x) => x.group !== id) ?? null; OS.fire('threads');
      const run = runOf('messages'), under = run.stack.at(-2);
      if (under && chat?.screen === under.screen && chat.has({ group: id })) { run.stack.splice(-2, 1); OS.safe(under.screen.onClose); under.el.remove(); run.stack.forEach((x, i) => { x.el.dataset.at = i; }); }
      leave('messages');
    }
    return { key: `chat:${id}`, title: info?.title ?? '', large: false, body(el, a) {
      api = a;
      if (!info) { el.append(K.skeleton(4)); load(); return; }
      const mine = info.own, list = arr(info.members);
      el.classList.add('t-person');
      el.append(h('div', { class: 't-hero' }, groupFace(id, 112), h('div', {}, headline(info.title), h('p', {}, t('members.n', { n: list.filter((m) => !m.invited).length })))),
        K.list([K.switchRow({ icon: 'pin', title: t('pinned'), on: info.pinned, change: flag('pin', 'pinned') }), K.switchRow({ icon: 'bell-off', title: t('muted'), on: info.muted, change: flag('mute', 'muted') }), mine && { icon: 'edit', title: t('rename'), run: async () => { const v = await OS.prompt({ title: t('rename'), value: info.title, max: 28, yes: OS.say('save') }); if (v && v !== info.title) await get('messages', 'rename', { group: id, title: v }); } }]),
        K.list([...list.map((m) => ({ lead: face(m.number, 44), title: m.me ? S.me.name : nameOf(m.number), sub: m.me ? t('you') : nameOf(m.number) !== pretty(m.number) ? pretty(m.number) : null, right: m.owner ? K.pill(t('owner')) : m.invited ? K.pill(t('invited')) : null, chevron: false, k: `m-${m.number}`, run: m.me ? null : () => OS.menu([{ icon: 'message', label: t('message'), run: () => ctx.push(chatScreen(ctx, { number: m.number })) }, { icon: 'person', label: t('contact'), run: () => ctx.push(personScreen(ctx, m.number)) }, mine && { icon: 'minus', label: t('kick'), danger: true, run: () => get('messages', 'kick', { group: id, number: m.number }) }], nameOf(m.number)) })),
          mine && { icon: 'person-add', title: t('invite'), run: async () => { const n = await pick({ title: t('invite'), not: list.map((m) => m.number) }); if (n && (await get('messages', 'invite', { group: id, number: n }))) OS.toast(t('invite.sent'), 'ok'); } }], { title: t('members') }),
        K.list([mine ? { icon: 'trash', title: t('group.delete'), danger: true, run: () => out('drop', t('group.delete.ask'), t('group.delete.text'), OS.say('delete')) } : { icon: 'close', title: t('leave'), danger: true, run: () => out('leave', t('leave.ask'), t('leave.text'), t('leave')) }]));
    }, onShow() { off?.(); const a = OS.on('people', () => api.update()), b = OS.on('push:messages:group', (x) => { if (x.group === id && !x.gone) load(); }); off = () => { a(); b(); }; }, onHide() { off?.(); off = null; } };
  }

  // ------------------------------------------------------------------ Mail
  let letters = null, sent = null;
  const loadMail = async () => { const r = await OS.ask('mail', 'list'); if (r.ok) { letters = arr(r.data.list); OS.fire('mail'); } return r; };
  const loadSent = async () => { const r = await OS.ask('mail', 'sent'); if (r.ok) { sent = arr(r.data.list); OS.fire('mail'); } return r; };
  OS.on('push:mail:new', () => { if (letters) loadMail(); }); OS.on('reset', () => { letters = sent = null; });
  // City or person: `who` {name, handle, photo, number} is there for people.
  const writer = (l) => (l.who ? shownAs(l.who) ?? t('somebody') : l.from), letterFace = (l, size) => K.avatar(initials(writer(l)), { size, photo: l.who?.photo ?? undefined });
  const mailScreen = (ctx) => {
    let q = '', show = 'in', box, seg;
    const draw = () => {
      const all = show === 'in' ? letters : sent;
      if (!box || !all) return;
      const p = plain(q), list = all.filter((l) => !q || plain(`${writer(l)} ${l.who?.handle ?? ''} ${l.subject} ${l.text}`).includes(p));
      box.replaceChildren(list.length ? h('div', { class: 'card rows' }, ...list.map((l) => held(h('button', { class: `row t-letter${l.new ? ' unread' : ''}`, 'data-k': `l-${l.id}`, 'data-key': l.id, onclick: () => ctx.push(letterScreen(ctx, l, show === 'sent')) }, letterFace(l, 44), h('span', { class: 'row-mid' }, h('span', { class: 't-top' }, h('span', { class: 'row-t', dir: 'auto' }, show === 'sent' ? t('mail.to', { name: writer(l) }) : writer(l)), l.new && h('i', { class: 't-new' }), h('time', { class: 'num' }, OS.ago(l.at))), h('span', { class: 't-subject', dir: 'auto' }, l.subject), h('span', { class: 'row-s', dir: 'auto' }, l.text))), () => letterMenu(l, show === 'sent'))))
        : q ? K.empty('search', t('nothing')) : show === 'sent' ? K.empty('send', t('no.sent'), t('no.sent.sub'), K.button(t('mail.new'), () => ctx.push(writeScreen(ctx)), { icon: 'edit', kind: 'main' })) : K.empty('mail', t('no.mail'), t('no.mail.sub')));
      mark('mail', box); OS.focus?.keep();
    };
    const load = () => { if (show === 'in' ? letters : sent) draw(); else K.load(box, show === 'in' ? loadMail : loadSent, draw, 6); };
    return { title: t('mail'), right: [{ icon: 'edit', label: t('mail.new'), run: () => ctx.push(writeScreen(ctx)) }], search: (v) => { q = v; draw(); }, body(el) { box = h('div', { class: 't-box' }); seg = K.segment([{ id: 'in', label: t('mail.in') }, { id: 'sent', label: t('mail.sent') }], show, (v) => { show = v; box.replaceChildren(); load(); }); el.append(seg, box); load(); }, ...live(['mail', 'detail'], draw) };
  };
  async function removeLetter(l, out) {
    if (!(await get('mail', 'remove', { id: l.id, sent: out || undefined }))) return false;
    if (out) sent = sent?.filter((x) => x.id !== l.id) ?? null; else letters = letters?.filter((x) => x.id !== l.id) ?? null;
    OS.fire('mail'); return true;
  }
  const letterMenu = (l, out) => OS.menu([!l.new && !out && { icon: 'mail', label: t('mark.unread'), run: async () => { if (await get('mail', 'unread', { id: l.id })) { l.new = true; OS.fire('mail'); } } }, { icon: 'trash', label: OS.say('delete'), danger: true, run: () => removeLetter(l, out) }], writer(l));
  const letterScreen = (ctx, l, out) => ({ key: l.id, title: t('letter'), large: false, onShow() { OS.fire('detail'); }, right: [{ icon: 'trash', label: OS.say('delete'), run: async () => { if (await OS.confirm({ title: t('letter.delete'), yes: OS.say('delete'), danger: true }) && (await removeLetter(l, out))) leave('mail'); } }],
    body(el) {
      const box = h('div', { class: 't-box' }); el.append(box); el.classList.add('t-letterbox');
      K.load(box, () => OS.ask('mail', out ? 'sent' : 'get', { id: l.id }), (d) => {
        const x = !out && letters?.find((y) => y.id === l.id); if (x?.new) { x.new = false; OS.fire('mail'); }
        if (!out) unnotice(`mail:${l.id}`);
        box.append(h('article', { class: 'card t-paper' }, h('header', {}, letterFace(d, 48), h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, out ? t('mail.to', { name: writer(d) }) : writer(d)), h('small', { class: 'num' }, [d.who?.handle && d.who.name ? `@${d.who.handle}` : null, OS.time(d.at, { weekday: 'long', day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' })].filter(Boolean).join(' \u00b7 ')))), headline(d.subject), ...String(d.body).split(/\n{2,}/).map((p) => h('p', { dir: 'auto' }, p))),
          ...arr(d.actions).map((a, i) => (a.app && !OS.apps.has(a.app) ? '' : K.button(a.label, () => (a.app ? OS.go(a.app, a.params ?? undefined) : mapsIt(a)), { icon: a.app ? OS.apps.get(a.app).icon : 'route', kind: i ? 'soft' : 'main', wide: true, k: `a-${i}` }))),
          d.who ? K.button(out ? t('mail.again') : t('reply'), () => ctx.push(writeScreen(ctx, out ? { to: d.who.number ?? (d.who.handle ? `@${d.who.handle}` : ''), name: writer(d) } : { re: d.id, name: writer(d), subject: /^re:/i.test(d.subject) ? d.subject : `Re: ${d.subject}`.slice(0, 90) })), { icon: 'reply', kind: 'main', wide: true, k: 'reply' }) : '');
      }, 3);
    } });
  // A letter to a @handle or a number. d: {to, re, name, subject}. What was begun stays until it is sent or closed.
  let begun = null;
  function writeScreen(ctx, d = {}) {
    if (d.re || d.to) begun = null;
    const v = (begun ??= { to: '', subject: '', body: '', ...d });
    const go = K.once(async () => {
      const r = await get('mail', 'send', { re: v.re, to: v.re ? undefined : handleIn(v.to) ?? digits(v.to), subject: v.subject, body: v.body });
      if (!r) return;
      begun = null; if (sent) sent = [r, ...sent]; OS.fire('mail'); OS.sound('sent'); OS.toast(t('sent.to', { name: shownAs(r.who) ?? t('somebody') }), 'ok'); leave('mail');
    });
    return { key: 'new', title: v.re ? t('reply') : t('mail.new'), large: false, onShow() { OS.fire('detail'); }, body(el, api) {
      if (!S.account) return void el.append(K.empty('id', t('account.need'), t('account.need.sub'), OS.apps.has('account') && K.button(t('account.make'), () => OS.go('account'), { icon: 'plus', kind: 'main' })));
      const b = K.button(OS.say('send'), go, { icon: 'send', kind: 'main', wide: true, k: 'mail-send' }), ready = () => { b.disabled = !(v.re || handleIn(v.to) || digits(v.to).length === 6) || !v.subject.trim() || !v.body.trim(); };
      const set = (k) => (x) => { v[k] = x; taken('mail'); ready(); };
      el.classList.add('t-write');
      el.append(v.re ? h('p', { class: 't-numline', dir: 'auto' }, t('mail.to', { name: v.name })) : h('div', { class: 't-to' }, K.field({ label: t('mail.whom'), value: v.to, max: 25, placeholder: '@name / 000000', k: 'to', change: set('to') }), K.iconButton('people', t('contacts'), async () => { const n = await pick({ title: t('send.to') }); if (n) { v.to = stranger(n)?.handle ? `@${stranger(n).handle}` : n; api.update(); } })),
        K.field({ label: t('mail.subject'), value: v.subject, max: 90, k: 'subject', change: set('subject') }), K.field({ label: t('mail.text'), type: 'long', rows: 7, max: 2000, value: v.body, k: 'body', change: set('body') }), h('p', { class: 'note' }, t('mail.as', { name: S.account.name ? `${S.account.name} (@${S.account.handle})` : `@${S.account.handle}` })), b);
      ready();
    } };
  }

  // ------------------------------------------------------------------ the four apps
  const EN = {
    you: 'You', contacts: 'Contacts', contact: 'Contact', messages: 'Messages', message: 'Message', mail: 'Mail', letter: 'Letter', number: 'Number', name: 'Name', note: 'Note', all: 'All', open: 'Open', more: 'More', info: 'About', today: 'Today', yesterday: 'Yesterday', group: 'Group',
    who: 'Who?', 'name.number': 'Name, number or @name', 'use.number': 'Use this number', nobody: 'Nobody found', 'nobody.sub': 'Type all six digits to use a number you haven’t saved.', 'type.number': 'Type six digits or an @name.', 'last.chats': 'Latest chats', 'no.contacts': 'No contacts yet', 'no.contacts.sub': 'Add somebody by number, or let somebody beside you share theirs.', 'not.saved': 'Not in your contacts', 'contacts.of': '{n} of {most} contacts',
    'contact.new': 'New contact', 'contact.edit': 'Edit contact', 'contact.add': 'Add contact', 'contact.remove': 'Delete contact', 'photo.pick': 'Choose a photo', 'note.hint': 'Only you see this.', saved: 'Saved', 'remove.ask': 'Delete {name}?', 'remove.text': 'Your messages stay.', favourite: 'Favourite', favourites: 'Favourites', 'share.contact': 'Share contact', block: 'Block', unblock: 'Unblock', blocked: 'Blocked', 'blocked.sub': 'You blocked this number.', 'block.ask': 'Block {name}?', 'block.text': 'They can’t call or write to you. They aren’t told.',
    'my.card': 'My card', 'share.mine': 'Share my number', 'share.sub': 'With somebody beside you', 'send.mine': 'Send in a message', 'number.note': 'Your number is yours for good, whichever phone you carry.', 'share.near': 'Who should get your number?', 'near.none': 'Nobody beside you', 'near.hint': 'Stand close to somebody who has a phone.', share: 'Share', 'share.asked': 'Asked {name}. They have to accept.', offer: '{name} shares a number', 'offer.text': '{number}. Save it to your contacts?', 'offer.short': 'Wants to share a number with you', 'save.it': 'Save', 'no.thanks': 'No', taken: '{name} saved your number', 'send.to': 'Send to', 'sent.to': 'Sent to {name}',
    call: 'Call', 'app.call': 'Call', recents: 'Recents', keypad: 'Keypad', 'missed.many': 'Missed', missed: 'Missed', declined: 'Declined', unanswered: 'No answer', 'way.in': 'Incoming', 'way.out': 'Outgoing', 'no.recents': 'No calls yet', 'no.recents.sub': 'Who you called and who called you is kept here.', 'no.missed': 'No missed calls', 'no.favs': 'No favourites yet', 'no.favs.sub': 'Mark the people you call most as a favourite. One press calls them.', 'erase.all': 'Delete all', 'erase.ask': 'Delete all calls from the list?', 'own.number': 'This is your own number.', 'my.number': 'My number: {number}',
    'call.in': 'Incoming call', 'call.out': 'Calling…', 'call.on': 'On a call', answer: 'Answer', decline: 'Decline', hang: 'Hang up', hide: 'Hide', mute: 'Mute', 'my.place': 'My place', pay: 'Pay', 'call.again': 'Call again', 'call.lasted': 'Call ended \u00b7 {time}', 'talk.hint': 'Hold your talk key. People beside you hear you too.', 'decline.text': 'Decline with a message', 'later.1': 'I’ll call you back.', 'later.2': 'Can’t talk now. Write to me?', 'later.3': 'On my way.', 'own.words': 'Write something else',
    'over.ended': 'Call ended', 'over.declined': 'Declined', 'over.canceled': 'Call ended', 'over.no_answer': 'No answer', 'over.interrupted': 'The connection was lost', 'n.missed': 'Missed call', 'n.invite': '{name} invites you to this group',
    'place.ask': 'Send your place to {name}?', 'place.text': 'They see where you are now, not where you go.', 'pay.to': 'Pay {name}', 'in.bank': '{sum} in the bank', 'pay.sure': 'Pay {sum} to {name}?', 'what.for': 'What for? (optional)', 'paid.ok': '{sum} sent', ask: 'Ask for money', 'ask.from': 'Ask {name}', 'ask.text': 'They can pay with one press.', 'ask.sure': 'Ask for {sum}?',
    unread: 'Unread', groups: 'Groups', 'message.new': 'New message', 'group.new': 'New group', 'no.messages': 'No messages', 'no.messages.sub': 'Write to somebody. Chats are kept for 30 days.', 'no.groups': 'No groups yet', 'no.groups.sub': 'Pick two or more people for a new message.', 'all.read': 'Everything is read', nothing: 'Nothing found', 'nothing.sub': 'Try another word.', 'in.messages': 'In messages', 'invited.by': '{name} invites you', join: 'Join', refuse: 'No, thanks', 'you.said': 'You: {text}', pin: 'Pin to the top', unpin: 'Unpin', pinned: 'Pinned', 'mute.it': 'Mute', unmute: 'Unmute', muted: 'Muted', 'mark.read': 'Mark as read', 'mark.unread': 'Mark as unread', 'clear.it': 'Delete chat', 'clear.ask': 'Delete this chat?', 'clear.text': 'Only on your phone.', 'clear.group': 'Only on your phone. You stay in the group.',
    'pick.one': 'Pick somebody', 'write.to': 'Write to {name}', 'group.name': 'Name of the group', 'group.make': 'Make a group of {n}', missing: '{n} couldn’t be invited', 'group.empty': 'Nothing written yet', 'chat.empty': 'Say hello to {name}', 'chat.empty.sub': 'Send words, a photo, your place or money.', newest: 'Newest', attach: 'Add', 'goes.along': 'Goes with your message', reply: 'Reply', 'hide.it': 'Delete for me', 'photo.open': 'See the photo', 'photo.gone': 'Photo no longer there', 'maps.open': 'Open in Maps', way: 'Show the way', 'way.set': 'The way is on your map', 'way.no': 'The map can’t show it now', 'place.mine': 'Your place', 'place.of': 'Place of {name}',
    'mk.heart': 'Heart', 'mk.up': 'Thumb up', 'mk.laugh': 'Laughing', 'mk.wow': 'Surprised', 'mk.sad': 'Sad', 'mk.fire': 'Fire',
    'ask.mine': 'You asked for', 'ask.theirs': 'Asks you for', 'paid.mine': 'You sent', 'paid.theirs': 'You got', 'ask.paid': 'Paid', 'ask.refused': 'Closed', 'ask.back': 'Take back', 'st.sent': 'Sent', 'st.got': 'Delivered', 'st.read': 'Read', 'read.by': 'Read by {n}', 'st.failed': 'Not sent',
    'p.photo': 'Photo', 'p.place': 'Place', 'p.contact': 'Contact', 'p.paid': 'Money sent', 'p.ask': 'Asks for money', 'p.sys': 'News of the group', members: 'Members', 'members.n': '{n} in this group', owner: 'Owner', invited: 'Invited', invite: 'Invite', 'invite.sent': 'Invitation sent', rename: 'Rename group', kick: 'Remove from group', leave: 'Leave group', 'leave.ask': 'Leave this group?', 'leave.text': 'The owner can invite you again.', 'group.delete': 'Delete group', 'group.delete.ask': 'Delete this group for everybody?', 'group.delete.text': 'All its messages go too.', 'group.gone': 'You are no longer in this group.',
    'sys.made': '{name} made the group', 'sys.joined': '{name} joined', 'sys.left': '{name} left', 'sys.removed': '{name} removed {about}', 'sys.renamed': '{name} named it “{about}”', 'sys.made.short': 'New group', 'sys.joined.short': '{name} joined', 'sys.left.short': '{name} left', 'sys.removed.short': 'Somebody was removed', 'sys.renamed.short': 'The group has a new name',
    'use.handle': 'Look for this Leonida ID', 'number.handle': 'Number or @name', 'photo.drop': 'No photo', somebody: 'Somebody', account: 'My Leonida ID', 'account.make': 'Make a Leonida ID', 'account.sub': 'A @name to be found by', 'account.need': 'Your name first', 'account.need.sub': 'Letters are sent under your Leonida ID.', 'mail.new': 'New letter', 'mail.in': 'Inbox', 'mail.sent': 'Sent', 'mail.to': 'To {name}', 'mail.whom': 'To', 'mail.subject': 'Subject', 'mail.text': 'Letter', 'mail.as': 'From {name}', 'mail.again': 'Write again', 'no.sent': 'Nothing sent', 'no.sent.sub': 'Write to any @name in the city.', 'why.no_handle': 'Nobody has this @name.', 'why.no_account': 'Make your Leonida ID first.', 'why.subject': 'Give the letter a subject.', 'why.enough': 'Enough letters for now. Try again in an hour.',
    'no.mail': 'No letters', 'no.mail.sub': 'The city and its services write to you here.', 'letter.delete': 'Delete this letter?',
    'why.unknown': 'Nobody has this number.', 'why.self': 'That is your own number.', 'why.on_call': 'You are already on a call.', 'why.no_voice': 'Calls don’t work: voice isn’t running on this server.', 'why.you_blocked': 'You blocked this number.', 'why.away': 'Can’t be reached now. They will see that you called.', 'why.busy': 'The line is busy. They will see that you called.', 'why.wait': 'Wait a moment before you call again.', 'why.no_call': 'There is no call any more.', 'why.name': 'Enter a name.', 'why.contacts_full': 'Your contacts are full. Delete one first.', 'why.gone': 'Too late: it isn’t there any more.', 'why.text': 'Write something first, not too long.', 'why.not_in': 'You aren’t in this group.', 'why.cant_invite': 'Already invited, or there is no room for more.', 'why.groups_full': 'You own as many groups as you may.', 'why.no_place': 'Your place isn’t known right now.', 'why.no_photo': 'This photo can’t be sent.', 'why.amount': 'Enter another sum.', 'why.same_person': 'That is your own number.',
  };
  const FR = {
    you: 'Vous', contacts: 'Contacts', contact: 'Contact', messages: 'Messages', message: 'Message', mail: 'Courrier', letter: 'Lettre', number: 'Numéro', name: 'Nom', note: 'Note', all: 'Tout', open: 'Ouvrir', more: 'Plus', info: 'À propos', today: 'Aujourd’hui', yesterday: 'Hier', group: 'Groupe',
    who: 'Qui ?', 'name.number': 'Nom, numéro ou @nom', 'use.number': 'Utiliser ce numéro', nobody: 'Personne', 'nobody.sub': 'Tapez les six chiffres d’un numéro que vous n’avez pas enregistré.', 'type.number': 'Tapez six chiffres ou un @nom.', 'last.chats': 'Dernières discussions', 'no.contacts': 'Aucun contact', 'no.contacts.sub': 'Ajoutez un numéro, ou laissez quelqu’un à côté de vous partager le sien.', 'not.saved': 'Pas dans vos contacts', 'contacts.of': '{n} contacts sur {most}',
    'contact.new': 'Nouveau contact', 'contact.edit': 'Modifier le contact', 'contact.add': 'Ajouter', 'contact.remove': 'Supprimer le contact', 'photo.pick': 'Choisir une photo', 'note.hint': 'Vous seul la voyez.', saved: 'Enregistré', 'remove.ask': 'Supprimer {name} ?', 'remove.text': 'Vos messages restent.', favourite: 'Favori', favourites: 'Favoris', 'share.contact': 'Partager le contact', block: 'Bloquer', unblock: 'Débloquer', blocked: 'Bloqué', 'blocked.sub': 'Vous avez bloqué ce numéro.', 'block.ask': 'Bloquer {name} ?', 'block.text': 'Plus d’appels ni de messages de sa part. Personne ne le lui dit.',
    'my.card': 'Ma fiche', 'share.mine': 'Partager mon numéro', 'share.sub': 'Avec quelqu’un à côté de vous', 'send.mine': 'Envoyer dans un message', 'number.note': 'Votre numéro est à vous pour toujours, quel que soit le téléphone.', 'share.near': 'Qui doit recevoir votre numéro ?', 'near.none': 'Personne à côté', 'near.hint': 'Approchez-vous de quelqu’un qui a un téléphone.', share: 'Partager', 'share.asked': 'Demandé à {name}, qui doit accepter.', offer: '{name} partage un numéro', 'offer.text': '{number}. L’ajouter à vos contacts ?', 'offer.short': 'Veut partager un numéro avec vous', 'save.it': 'Ajouter', 'no.thanks': 'Non', taken: '{name} a enregistré votre numéro', 'send.to': 'Envoyer à', 'sent.to': 'Envoyé à {name}',
    call: 'Appeler', 'app.call': 'Appel', recents: 'Récents', keypad: 'Clavier', 'missed.many': 'Manqués', missed: 'Manqué', declined: 'Refusé', unanswered: 'Sans réponse', 'way.in': 'Entrant', 'way.out': 'Sortant', 'no.recents': 'Aucun appel', 'no.recents.sub': 'Vos appels, faits et reçus, sont gardés ici.', 'no.missed': 'Aucun appel manqué', 'no.favs': 'Aucun favori', 'no.favs.sub': 'Ajoutez les personnes que vous appelez le plus : une pression suffit.', 'erase.all': 'Tout supprimer', 'erase.ask': 'Supprimer tous les appels de la liste ?', 'own.number': 'C’est votre propre numéro.', 'my.number': 'Mon numéro : {number}',
    'call.in': 'Appel entrant', 'call.out': 'Appel…', 'call.on': 'En appel', answer: 'Répondre', decline: 'Refuser', hang: 'Raccrocher', hide: 'Masquer', mute: 'Muet', 'my.place': 'Ma position', pay: 'Payer', 'call.again': 'Rappeler', 'call.lasted': 'Appel terminé \u00b7 {time}', 'talk.hint': 'Tenez la touche pour parler. On vous entend aussi autour de vous.', 'decline.text': 'Refuser avec un message', 'later.1': 'Je vous rappelle.', 'later.2': 'Je ne peux pas parler. Écrivez-moi ?', 'later.3': 'J’arrive.', 'own.words': 'Écrire autre chose',
    'over.ended': 'Appel terminé', 'over.declined': 'Refusé', 'over.canceled': 'Appel terminé', 'over.no_answer': 'Pas de réponse', 'over.interrupted': 'La liaison est coupée', 'n.missed': 'Appel manqué', 'n.invite': '{name} vous invite dans ce groupe',
    'place.ask': 'Envoyer votre position à {name} ?', 'place.text': 'On voit où vous êtes maintenant, pas où vous allez.', 'pay.to': 'Payer {name}', 'in.bank': '{sum} en banque', 'pay.sure': 'Payer {sum} à {name} ?', 'what.for': 'Pour quoi ? (facultatif)', 'paid.ok': '{sum} envoyés', ask: 'Demander', 'ask.from': 'Demander à {name}', 'ask.text': 'Une pression suffit pour vous payer.', 'ask.sure': 'Demander {sum} ?',
    unread: 'Non lus', groups: 'Groupes', 'message.new': 'Nouveau message', 'group.new': 'Nouveau groupe', 'no.messages': 'Aucun message', 'no.messages.sub': 'Écrivez à quelqu’un. Les discussions sont gardées 30 jours.', 'no.groups': 'Aucun groupe', 'no.groups.sub': 'Choisissez au moins deux personnes pour un nouveau message.', 'all.read': 'Tout est lu', nothing: 'Rien trouvé', 'nothing.sub': 'Essayez un autre mot.', 'in.messages': 'Dans les messages', 'invited.by': '{name} vous invite', join: 'Rejoindre', refuse: 'Non merci', 'you.said': 'Vous : {text}', pin: 'Épingler', unpin: 'Détacher', pinned: 'Épinglé', 'mute.it': 'Mettre en silence', unmute: 'Rétablir le son', muted: 'En silence', 'mark.read': 'Marquer comme lu', 'mark.unread': 'Marquer comme non lu', 'clear.it': 'Supprimer la discussion', 'clear.ask': 'Supprimer cette discussion ?', 'clear.text': 'Seulement sur votre téléphone.', 'clear.group': 'Seulement sur votre téléphone. Vous restez dans le groupe.',
    'pick.one': 'Choisissez quelqu’un', 'write.to': 'Écrire à {name}', 'group.name': 'Nom du groupe', 'group.make': 'Créer un groupe de {n}', missing: '{n} n’ont pas pu être invités', 'group.empty': 'Rien d’écrit pour l’instant', 'chat.empty': 'Dites bonjour à {name}', 'chat.empty.sub': 'Envoyez des mots, une photo, votre position ou de l’argent.', newest: 'Les plus récents', attach: 'Ajouter', 'goes.along': 'Part avec votre message', reply: 'Répondre', 'hide.it': 'Supprimer pour moi', 'photo.open': 'Voir la photo', 'photo.gone': 'La photo n’est plus là', 'maps.open': 'Ouvrir la carte', way: 'Itinéraire', 'way.set': 'Le chemin est sur votre carte', 'way.no': 'La carte ne peut pas le montrer', 'place.mine': 'Votre position', 'place.of': 'Position de {name}',
    'mk.heart': 'Cœur', 'mk.up': 'Pouce levé', 'mk.laugh': 'Rire', 'mk.wow': 'Surprise', 'mk.sad': 'Triste', 'mk.fire': 'Feu',
    'ask.mine': 'Vous demandez', 'ask.theirs': 'Vous demande', 'paid.mine': 'Vous avez envoyé', 'paid.theirs': 'Vous avez reçu', 'ask.paid': 'Payé', 'ask.refused': 'Clos', 'ask.back': 'Annuler', 'st.sent': 'Envoyé', 'st.got': 'Distribué', 'st.read': 'Lu', 'read.by': 'Lu par {n}', 'st.failed': 'Non envoyé',
    'p.photo': 'Photo', 'p.place': 'Position', 'p.contact': 'Contact', 'p.paid': 'Argent envoyé', 'p.ask': 'Demande de l’argent', 'p.sys': 'Du nouveau dans le groupe', members: 'Membres', 'members.n': '{n} dans ce groupe', owner: 'Propriétaire', invited: 'Invité', invite: 'Inviter', 'invite.sent': 'Invitation envoyée', rename: 'Renommer le groupe', kick: 'Retirer du groupe', leave: 'Quitter le groupe', 'leave.ask': 'Quitter ce groupe ?', 'leave.text': 'Le propriétaire peut vous réinviter.', 'group.delete': 'Supprimer le groupe', 'group.delete.ask': 'Supprimer ce groupe pour tout le monde ?', 'group.delete.text': 'Tous ses messages partent aussi.', 'group.gone': 'Vous n’êtes plus dans ce groupe.',
    'sys.made': 'Groupe créé par {name}', 'sys.joined': '{name} a rejoint', 'sys.left': '{name} a quitté', 'sys.removed': '{name} a retiré {about}', 'sys.renamed': '{name} l’a nommé « {about} »', 'sys.made.short': 'Nouveau groupe', 'sys.joined.short': '{name} a rejoint', 'sys.left.short': '{name} a quitté', 'sys.removed.short': 'Quelqu’un a été retiré', 'sys.renamed.short': 'Le groupe a un nouveau nom',
    'use.handle': 'Chercher cet identifiant', 'number.handle': 'Numéro ou @nom', 'photo.drop': 'Sans photo', somebody: 'Quelqu’un', account: 'Mon identifiant Leonida', 'account.make': 'Créer un identifiant', 'account.sub': 'Un @nom pour vous trouver', 'account.need': 'D’abord votre nom', 'account.need.sub': 'Les lettres partent sous votre identifiant Leonida.', 'mail.new': 'Nouvelle lettre', 'mail.in': 'Reçues', 'mail.sent': 'Envoyées', 'mail.to': 'À {name}', 'mail.whom': 'À', 'mail.subject': 'Objet', 'mail.text': 'Lettre', 'mail.as': 'De {name}', 'mail.again': 'Écrire encore', 'no.sent': 'Rien d’envoyé', 'no.sent.sub': 'Écrivez à n’importe quel @nom de la ville.', 'why.no_handle': 'Personne n’a ce @nom.', 'why.no_account': 'Créez d’abord votre identifiant.', 'why.subject': 'Donnez un objet à la lettre.', 'why.enough': 'Assez de lettres pour l’instant. Réessayez dans une heure.',
    'no.mail': 'Aucune lettre', 'no.mail.sub': 'La ville et ses services vous écrivent ici.', 'letter.delete': 'Supprimer cette lettre ?',
    'why.unknown': 'Personne n’a ce numéro.', 'why.self': 'C’est votre propre numéro.', 'why.on_call': 'Vous êtes déjà en appel.', 'why.no_voice': 'Pas d’appels : la voix ne tourne pas sur ce serveur.', 'why.you_blocked': 'Vous avez bloqué ce numéro.', 'why.away': 'Injoignable pour l’instant. Votre appel sera affiché.', 'why.busy': 'La ligne est occupée. Votre appel sera affiché.', 'why.wait': 'Attendez un peu avant de rappeler.', 'why.no_call': 'Il n’y a plus d’appel.', 'why.name': 'Entrez un nom.', 'why.contacts_full': 'Vos contacts sont pleins. Supprimez-en un.', 'why.gone': 'Trop tard : ce n’est plus là.', 'why.text': 'Écrivez d’abord quelque chose, pas trop long.', 'why.not_in': 'Vous n’êtes pas dans ce groupe.', 'why.cant_invite': 'Déjà invité, ou il n’y a plus de place.', 'why.groups_full': 'Vous avez déjà le maximum de groupes.', 'why.no_place': 'Votre position est inconnue.', 'why.no_photo': 'Cette photo ne peut pas être envoyée.', 'why.amount': 'Entrez une autre somme.', 'why.same_person': 'C’est votre propre numéro.',
  };
  // "@rosa" from another app, or a number.
  const byHandle = (v, run) => { const at = handleIn(String(v)); if (!at) return run(digits(v)); get('contacts', 'find', { number: at }).then((r) => { if (r) { known.set(r.number, r.name || r.handle ? r : null); run(r.number); } }); };
  const words = (en, fr) => ({ en: { ...EN, app: en }, fr: { ...FR, app: fr } });
  OS.app({ id: 'phone', icon: 'phone', group: 'talk', background: true, words: words('Phone', 'Téléphone'),
    open(ctx, params, fresh) {
      if (fresh) {
        begin(ctx);
        tabs = ctx.tabs([{ id: 'favs', icon: 'star', label: t('favourites'), screen: () => favouritesScreen(ctx) }, { id: 'recents', icon: 'clock', label: t('recents'), screen: () => recentsScreen(ctx) }, { id: 'people', icon: 'people', label: t('contacts'), screen: () => contactsScreen(ctx) }, { id: 'pad', icon: 'keypad', label: t('keypad'), screen: keypadScreen }], params?.tab ?? (missed ? 'recents' : people().some((c) => c.favourite) ? 'favs' : 'pad'));
        tabs.badge('recents', missed);
      } else if (params?.tab && !isTop()) tabs.show(params.tab);
      if (params?.number && !isTop()) { typedNumber = digits(params.number); tabs.show('pad'); }
      if (params?.call) setTimeout(() => byHandle(params.call, dial), 0);
      else if (params?.screen || fresh && S.call) showCall(ctx);
    },
    // Open wide: beside the list the first of it, beside the keys one's own card.
    detail(ctx) {
      const run = runOf('phone'), list = people(), at = run.tab, first = at === 'favs' ? list.find((c) => c.favourite)?.number : at === 'recents' ? recents?.[0]?.number : at === 'people' ? list[0]?.number : null;
      if (at === 'recents' && !recents) return later('phone', new Promise((ok) => { const off = OS.on('recents', () => { off(); ok(); }); }));
      if (!book.ready) return later('phone', new Promise((ok) => { const off = OS.on('people', () => { off(); ok(); }); }));
      ctx.push(first ? personScreen(ctx, first) : mineScreen());
    },
    close() { ended('phone'); tabs = null; },
    widget: { sizes: ['m'], on: ['people'], draw(el) {
      const list = people().filter((c) => c.favourite).slice(0, 4);
      el.classList.add('t-w');
      el.append(...(list.length ? list.map((c) => h('button', { class: 't-wf', 'data-k': `wf-${c.number}`, onclick: (e) => { e.stopPropagation(); dial(c.number); } }, face(c.number, 58), h('span', { dir: 'auto' }, c.name.split(/\s+/)[0]))) : [h('p', { class: 't-wn' }, icon('star'), t('no.favs'))]));
    } } });
  OS.app({ id: 'messages', icon: 'message', group: 'talk', words: words('Messages', 'Messages'),
    open(ctx, params, fresh) {
      if (fresh) begin(ctx);
      if (fresh) ctx.push(inboxScreen(ctx, params?.tab)); else if (params?.tab) { const run = runOf('messages'); while (!run.panes && run.stack.length > 1) ctx.pop(); run.stack[0].screen.show(params.tab); }
      if (!params) return;
      if (handleIn(String(params.number ?? ''))) return byHandle(params.number, (number) => OS.go('messages', { ...params, number }));
      const to = params.number ? { number: digits(params.number) } : params.group ? { group: params.group, title: params.title } : null, text = params.text ? String(params.text).slice(0, 600) : undefined, p = params.place;
      const ready = params.photo ? { kind: 'photo', data: { id: String(params.photo) }, text } : p ? { kind: 'place', data: { x: Number(p.x), y: Number(p.y), z: Number(p.z ?? 0), name: p.name ? [...String(p.name)].slice(0, 60).join('') : undefined, spot: true }, text } : text ? { text } : undefined;
      if (to && !ready) openChat(ctx, to); else if (ready) setTimeout(() => sendTo(ctx, ready, to), to ? 0 : 260); else if (params.compose) ctx.push(composeScreen(ctx, arr(params.compose)));
    },
    show() { if (threads) loadThreads(); }, close() { ended('messages'); },
    detail(ctx) { if (!threads) return later('messages', loadThreads()); const x = threads.find((y) => !y.invite && y.at); if (x) openChat(ctx, x); else ctx.push(composeScreen(ctx)); },
    widget: { sizes: ['s', 'm'], on: ['threads', 'people'], draw(el, size) {
      if (!threads && S.me.number) soon();
      const list = (threads ?? []).filter((x) => !x.invite && x.at).slice(0, size === 'm' ? 3 : 2);
      el.classList.add('t-w', 'col');
      if (!list.length) return void el.append(h('p', { class: 't-wn' }, icon('message'), threads ? t('no.messages') : t('messages')));
      el.append(...list.map((x) => h('button', { class: 't-wm', 'data-k': `wm-${keyOf(x)}`, onclick: (e) => { e.stopPropagation(); OS.go('messages', { number: x.number, group: x.group, title: x.title }); } }, faceOf(x, 38), h('span', { class: 'row-mid' }, h('b', { dir: 'auto' }, titleOf(x)), h('span', { dir: 'auto' }, previewOf(x))), x.unread ? h('i', { class: 't-new' }) : null)));
    } } });
  OS.app({ id: 'contacts', icon: 'people', group: 'talk', words: words('Contacts', 'Contacts'),
    open(ctx, params, fresh) { if (fresh) { begin(ctx); ctx.push(contactsScreen(ctx)); } if (params?.number) byHandle(params.number, (n) => ctx.push(personScreen(ctx, n))); if (params?.offer) setTimeout(() => offered(params.offer), 300); if (params?.share) setTimeout(shareMine, 300); }, close() { ended('contacts'); },
    detail(ctx) { if (!book.ready) return later('contacts', new Promise((ok) => { const off = OS.on('people', () => { off(); ok(); }); })); const c = people()[0]; ctx.push(c ? personScreen(ctx, c.number) : mineScreen()); } });
  OS.app({ id: 'mail', icon: 'mail', group: 'talk', words: words('Mail', 'Courrier'),
    open(ctx, params, fresh) { if (fresh) { begin(ctx); ctx.push(mailScreen(ctx)); } if (params?.id) ctx.push(letterScreen(ctx, { id: String(params.id), from: '' })); else if (params?.to) ctx.push(writeScreen(ctx, { to: String(params.to), subject: String(params.subject ?? '').slice(0, 90) })); }, show() { if (letters) loadMail(); }, close() { ended('mail'); },
    detail(ctx) { if (!letters) return later('mail', loadMail()); ctx.push(letters[0] ? letterScreen(ctx, letters[0]) : writeScreen(ctx)); } });
}
