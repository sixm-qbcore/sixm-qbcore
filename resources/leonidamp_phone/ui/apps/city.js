// The services of the city: wallet, bills, market, taxi, jobs, sos, identity, radio. The page only shows and asks; every deed is
// done and checked by the resource that owns it (server/apps/city.luau). Money: the sum is said in full before it goes, a button
// that pays is pressed once, and an answer that didn't come is never a reason to send again.
'use strict';
{
  const K = OS.kit, { h, s, icon, once } = K, arr = OS.arr, money = OS.money;
  const has = (name) => (state) => !!state.has[name];
  const plus = (n) => (n > 0 ? `+${money(n)}` : money(n));
  const spaced = (n) => String(n ?? '').replace(/^(\d{3})(\d{3})$/, '$1 $2');
  const far = (m) => (m === undefined || m === null ? '' : m < 1000 ? `${Math.round(m)} m` : `${(m / 1000).toFixed(m < 10000 ? 1 : 0)} km`);
  const add = (el, ...kids) => el.append(...kids.flat().filter((k) => k !== null && k !== undefined && k !== false && k !== 0));
  const stack = (...kids) => h('div', { class: 'cy-stack' }, ...kids);
  const note = (t, cls = '') => h('p', { class: `note ${cls}` }, t);
  const head = (title, more, run) => h('div', { class: 'cy-head' }, h('h2', {}, title), more && h('button', { class: 'cy-more', onclick: run, 'data-k': `more-${title}` }, more));
  const chip = (label, on, run, i) => h('button', { class: 'cy-chip', 'aria-pressed': String(!!on), onclick: run, 'data-k': `chip-${label}` }, i && icon(i), h('span', {}, label));
  // A sum as people read it: the sign small, the digits big.
  const sum = (n, cls = '') => { const t = money(n), at = t.search(/\d/); return h('span', { class: `cy-sum num ${cls}` }, h('small', {}, t.slice(0, at)), t.slice(at)); };
  const fact = (label, value, i) => h('div', { class: 'cy-fact' }, i && icon(i), h('span', {}, label), h('b', { dir: 'auto' }, value));
  const say = (ctx, r) => OS.toast(ctx.why(r), 'error');
  const way = (ctx, at) => OS.game('waypoint', { x: at.x, y: at.y, z: at.z }).then((r) => OS.toast(ctx.lang(r?.ok ? 'way.set' : 'way.no'), r?.ok ? 'ok' : 'error'));
  const WAY = { en: { 'way.set': 'Marked on your map', 'way.no': 'The map can’t be marked right now' }, fr: { 'way.set': 'Marqué sur votre carte', 'way.no': 'Impossible de marquer la carte' } };
  const words = (en, fr) => ({ en: { ...WAY.en, ...en }, fr: { ...WAY.fr, ...fr } });
  // The mark that says it is done: a disc that springs open, and the check in it.
  function done(title, text, i = 'check', tone = 'ok') {
    const disc = h('span', { class: `cy-done-disc ${tone}` }, icon(i)), ring = h('i', { class: `cy-done-ring ${tone}` });
    requestAnimationFrame(() => { OS.move(disc, { transform: 'scale(1)', opacity: '1' }, { from: { transform: 'scale(.3)', opacity: '0' }, ms: 560, ease: OS.EASE.pop }); OS.move(ring, { transform: 'scale(1.7)', opacity: '0' }, { from: { transform: 'scale(.7)', opacity: '.6' }, ms: 900, delay: 90, ease: OS.EASE.out }); });
    return h('div', { class: 'cy-done', role: 'status' }, h('div', { class: 'cy-done-mark' }, ring, disc), h('b', { dir: 'auto' }, title), text && h('p', { dir: 'auto' }, text));
  }
  // One answer of the server that several screens show: asked once, kept while the app lives, drawn again when it changes.
  function source(ctx, op, args) {
    const views = new Set();
    let data = null;
    const src = {
      get data() { return data; },
      set(d) { data = d; for (const v of [...views]) if (v.el.isConnected) v.update(); else views.delete(v); },
      async pull() { const r = await ctx.ask(op, args?.()); if (r.ok) src.set(r.data ?? {}); return r; },
      // Where it is drawn; `draw(data, el)`.
      into(el, api, draw, bones) {
        views.add(api);
        if (data) return void OS.safe(draw, data, el);
        K.load(el, async () => { const r = await ctx.ask(op, args?.()); if (r.ok) data = r.data ?? {}; return r; }, draw, bones);
      },
    };
    return src;
  }
  // Back from this screen, if it is still the one in front: somebody may have gone on while an answer was on its way. In two
  // panes the right side has nothing under it: what `rest` gives comes there.
  function leave(ctx, scr, rest) {
    const run = OS.running.get(ctx.id);
    if (!scr || OS.front() !== ctx.id || OS.overOpen() || !(run?.stack.length > 1) || run.stack.at(-1) !== scr) return;
    if (run.panes && run.stack.length === 2) { if (rest) ctx.replace(rest()); } else ctx.pop();
  }
  // Two columns where there is room, else one after the other.
  const cols = (a, b, cls = '') => h('div', { class: `cy-cols ${cls}` }, stack(...a), stack(...b));
  // What belongs at the right, once its data is there; it goes again when the phone is folded.
  const aside = (ctx, screen) => { const run = OS.running.get(ctx.id); if (run?.panes && run.stack.length === 1) { ctx.push(screen); run.auto = true; } };
  const face = (name, o) => K.avatar(String(name ?? '').replace(/[^\p{L}\p{N}\s-]/gu, ''), { seed: name, ...o });
  const part = (el) => el.appendChild(stack());
  // Somebody who stands beside: [{id, name}] -> a list to choose from.
  const people = (ctx, list, at, pick, empty) => (arr(list).length ? K.list(arr(list).map((p) => ({ lead: face(p.name, { size: 40 }), title: p.name, k: `p-${p.id}`, chevron: false, right: at === p.id ? h('span', { class: 'cy-tick' }, icon('check')) : null, run: () => pick(p) }))) : h('div', { class: 'cy-none' }, icon('people'), h('span', {}, empty)));

  // ================================================================== wallet
  const MOVES = { sent: 'send', got: 'transfer', deposit: 'deposit', withdraw: 'cash', salary: 'briefcase', transfer: 'transfer' };
  const wallet = { ctx: null };
  const label = (ctx, m) => (m.who ? m.who : m.kind && m.kind !== 'transfer' ? ctx.lang(`k.${m.kind}`) : m.text ?? ctx.lang('k.other'));
  const moveRow = (ctx, m) => ({
    k: `m-${m.at}-${m.balance}`, lead: m.who ? face(m.who, { size: 42 }) : h('span', { class: `cy-mark ${m.delta > 0 ? 'in' : ''}` }, icon(MOVES[m.kind] ?? (m.delta > 0 ? 'deposit' : 'card'))), title: label(ctx, m), chevron: false,
    sub: [OS.time(m.at), m.note ?? (m.who ? ctx.lang(`k.${m.kind}`) : null)].filter(Boolean).join('  ·  '), right: h('b', { class: `cy-delta num ${m.delta > 0 ? 'in' : ''}` }, plus(m.delta)), run: () => receipt(ctx, m),
  });
  function receipt(ctx, m) {
    OS.sheet({ title: ctx.lang('move'), body: (el) => add(el, 
      h('div', { class: 'cy-paper' }, m.who ? face(m.who, { size: 64 }) : h('span', { class: `cy-mark big ${m.delta > 0 ? 'in' : ''}` }, icon(MOVES[m.kind] ?? (m.delta > 0 ? 'deposit' : 'card'))), h('b', { class: 'cy-who', dir: 'auto' }, label(ctx, m)), h('span', { class: `cy-big num ${m.delta > 0 ? 'in' : ''}` }, plus(m.delta)), m.note && h('p', { dir: 'auto' }, m.note)),
      h('div', { class: 'card cy-facts' }, m.who && fact(ctx.lang('what'), ctx.lang(`k.${m.kind}`)), fact(ctx.lang('when'), OS.time(m.at, { weekday: 'long', day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' })), fact(ctx.lang('after'), money(m.balance)))) });
  }
  const dayKey = (t) => new Date(t * 1000).toDateString();
  function dayName(ctx, t) { const k = dayKey(t); return k === dayKey(OS.now()) ? ctx.lang('today') : k === dayKey(OS.now() - 86400) ? ctx.lang('yesterday') : OS.time(t, { weekday: 'long', day: 'numeric', month: 'long' }); }
  // Seven days, in and out side by side.
  function flow(ctx, data) {
    const days = Array.from({ length: 7 }, (_, i) => { const t = OS.now() - (6 - i) * 86400; return { t, key: dayKey(t), in: 0, out: 0 }; }), by = new Map(days.map((d) => [d.key, d]));
    for (const m of arr(data.list)) { const d = by.get(dayKey(m.at)); if (d) d[m.delta > 0 ? 'in' : 'out'] += Math.abs(m.delta); }
    const most = Math.max(1, ...days.flatMap((d) => [d.in, d.out])), all = (k) => days.reduce((n, d) => n + d[k], 0);
    // The list stops before the week does: then it isn't the whole of it, and that is said.
    const short = data.more && arr(data.list).at(-1)?.at > OS.now() - 6 * 86400;
    return h('section', { class: 'card cy-flow' },
      h('div', { class: 'cy-legend' }, h('div', {}, h('span', { class: 'in' }, h('i'), ctx.lang('in')), h('b', { class: 'num' }, money(all('in')))), h('div', {}, h('span', { class: 'out' }, h('i'), ctx.lang('out')), h('b', { class: 'num' }, money(all('out'))))),
      h('div', { class: 'cy-bars', role: 'img', 'aria-label': `${ctx.lang('in')} ${money(all('in'))}, ${ctx.lang('out')} ${money(all('out'))}` }, ...days.map((d, i) => h('span', { class: i === 6 ? 'now' : '' }, h('span', { class: 'cy-pair' }, h('i', { class: 'in', style: { '--v': d.in / most } }), h('i', { class: 'out', style: { '--v': d.out / most } })), h('small', {}, OS.time(d.t, { weekday: 'narrow' }))))),
      note(ctx.lang(short ? 'week.part' : 'week'), 'mid'));
  }
  function bankCard(ctx, api) {
    const hidden = ctx.kept('hide', false), me = OS.state.me;
    const eye = h('button', { class: 'cy-eye', 'aria-label': ctx.lang(hidden ? 'show' : 'hide'), 'data-k': 'eye', onclick: () => { ctx.keep('hide', !hidden); api.update(); } }, icon(hidden ? 'lock' : 'eye'));
    return h('div', { class: 'cy-card' }, h('i', { class: 'cy-slash', 'aria-hidden': 'true' }), h('div', { class: 'cy-card-top' }, h('span', {}, ctx.lang('bank')), eye),
      hidden ? h('span', { class: 'cy-sum num' }, '• • • •') : sum(OS.state.money.bank ?? 0, String(OS.state.money.bank ?? 0).length > 6 ? 'many' : ''), h('div', { class: 'cy-card-foot' }, h('span', { dir: 'auto' }, me.name ?? ''), h('span', { class: 'num' }, spaced(me.number))));
  }
  function walletHome(ctx) {
    return { title: ctx.lang('app'), body(el, api) {
      wallet.home = api;
      add(el, bankCard(ctx, api),
        h('div', { class: 'cy-cash' }, icon('cash'), h('span', {}, ctx.lang('cash')), h('b', { class: 'num' }, ctx.kept('hide', false) ? '• • •' : money(OS.state.money.cash ?? 0))),
        h('div', { class: 'cy-acts' }, ...[['send', 'send', () => sendTo(ctx)], OS.state.wallet?.request !== false && ['request', 'deposit', () => sendTo(ctx, { ask: true })], ['banks', 'bank', () => ctx.push(walletBanks(ctx))], ['moves', 'list', () => ctx.push(walletMoves(ctx))]].filter(Boolean).map(([k, i, run], n) => h('button', { onclick: run, 'data-k': `act-${k}`, 'data-first': n === 0 ? '' : null }, icon(i), h('span', {}, ctx.lang(k))))));
      wallet.src.into(part(el), api, (d, into) => {
        if (d.company) add(into, h('div', { class: 'card cy-company' }, icon('briefcase'), h('div', {}, h('span', {}, ctx.lang('company')), h('b', { dir: 'auto' }, d.company.label)), h('b', { class: 'num' }, money(d.company.balance))));
        const list = arr(d.list);
        add(into, h('div', { class: 'cy-stack cy-solo' }, ...(list.length ? [flow(ctx, d), h('section', {}, head(ctx.lang('last'), ctx.lang('all'), () => ctx.push(walletMoves(ctx))), K.list(list.slice(0, 4).map((m) => moveRow(ctx, m))))] : [K.empty('receipt', ctx.lang('none'), ctx.lang('none.sub'))])));
      }, 3);
    } };
  }
  function walletMoves(ctx) {
    let way_ = 'all', find = '';
    const draw = (d, into) => {
      const list = arr(d.list).filter((m) => (way_ === 'all' || (way_ === 'in') === m.delta > 0) && (!find || `${label(ctx, m)} ${m.note ?? ''} ${Math.abs(m.delta)}`.toLowerCase().includes(find)));
      if (!list.length) return void add(into, K.empty(find ? 'search' : 'receipt', ctx.lang(find ? 'nomatch' : 'none'), find ? null : ctx.lang('none.sub')));
      if (way_ === 'all' && !find) add(into, h('div', { class: 'cy-paned' }, flow(ctx, d)));
      const days = new Map();
      for (const m of list) { const k = dayKey(m.at); if (!days.has(k)) days.set(k, []); days.get(k).push(m); }
      for (const day of days.values()) { const n = day.reduce((a, m) => a + m.delta, 0); add(into, h('section', {}, h('div', { class: 'cy-day' }, h('h2', {}, dayName(ctx, day[0].at)), h('span', { class: 'num' }, plus(n))), K.list(day.map((m) => moveRow(ctx, m))))); }
      if (d.more) add(into, note(ctx.lang('older'), 'mid'));
    };
    return { title: ctx.lang('moves'), search: (t, api) => { find = t.toLowerCase(); api.update(); }, body(el, api) { add(el, K.segment(['all', 'in', 'out'].map((id) => ({ id, label: ctx.lang(id) })), way_, (id) => { way_ = id; api.update(); })); wallet.src.into(part(el), api, draw, 7); } };
  }
  function walletBanks(ctx) {
    return { title: ctx.lang('banks'), right: [{ icon: 'refresh', label: ctx.lang('again.near'), run: () => wallet.near.pull() }], body(el, api) {
      wallet.near.into(part(el), api, (list, into) => {
        list = arr(list);
        if (!list.length) return void add(into, K.empty('bank', ctx.lang('banks.none')));
        const [first, ...rest] = list;
        add(into, h('button', { class: 'cy-near', onclick: () => way(ctx, first), 'data-k': 'near-0', 'data-first': '' }, h('span', {}, ctx.lang(first.kind === 'atm' ? 'nearest.atm' : 'nearest.bank')), h('b', { dir: 'auto' }, first.name), h('strong', { class: 'num' }, far(first.away)), h('span', { class: 'cy-go' }, icon('route'), ctx.lang('route'))));
        if (rest.length) add(into, K.list(rest.map((p, i) => ({ icon: p.kind === 'atm' ? 'card' : 'bank', tint: p.kind === 'atm' ? '#3d6fd6' : '#0f8a5c', title: p.name, sub: ctx.lang(p.kind), right: far(p.away), k: `near-${i + 1}`, chevron: true, run: () => way(ctx, p) })), { note: ctx.lang('banks.note') }));
      }, 5);
    } };
  }
  // Whom, how much, sure? `ask`: a request instead of a payment.
  function sendTo(ctx, { ask = false, number } = {}) {
    if (number) return howMuch(ctx, { number: String(number) }, ask);
    const box = stack();
    let find = '', contacts = null, scr = null;
    const draw = () => {
      box.replaceChildren();
      const handle = /^@[\w.-]{2,24}$/.test(find) ? find.toLowerCase() : null, digits = handle ? '' : find.replace(/\D/g, ''), recent = arr(ctx.kept('recent', [])), all = arr(contacts), hit = all.filter((c) => !find || c.name.toLowerCase().includes(find.toLowerCase()) || digits && String(c.number).includes(digits));
      const pick = (c) => ({ lead: face(c.name, { size: 42 }), title: c.name, sub: spaced(c.number), k: `to-${c.number}`, run: () => howMuch(ctx, c, ask, scr) });
      if (digits.length === 6 && !all.some((c) => String(c.number) === digits)) add(box, K.list([{ icon: 'person-add', title: spaced(digits), sub: ctx.lang('to.number'), k: 'to-new', run: () => howMuch(ctx, { number: digits }, ask, scr) }]));
      if (handle) add(box, K.list([{ icon: 'person-add', title: handle, sub: ctx.lang('to.handle'), k: 'to-new', run: () => howMuch(ctx, { number: handle }, ask, scr) }]));
      if (!find && recent.length) add(box, h('section', {}, h('div', { class: 'cy-recent' }, ...recent.slice(0, 4).map((c) => h('button', { onclick: () => howMuch(ctx, c, ask, scr), 'data-k': `r-${c.number}` }, face(c.name, { size: 62 }), h('span', { dir: 'auto' }, c.name.split(' ')[0]))))));
      if (hit.length) add(box, K.list(hit.map(pick), { title: ctx.lang('contacts') }));
      else if (contacts && digits.length !== 6 && !handle) add(box, K.empty('people', ctx.lang(find ? 'nomatch' : 'contacts.none'), ctx.lang('to.hint')));
      OS.focus?.keep();
    };
    scr = ctx.push({ title: ctx.lang(ask ? 'request' : 'send'), body(el) { add(el, K.search((t) => { find = t; draw(); }, ctx.lang('to.find')), box); draw(); if (!contacts) ctx.ask('people').then((r) => { contacts = r.ok ? arr(r.data) : []; draw(); }); } });
  }
  function howMuch(ctx, to, ask, under) {
    let v = '', text = '', who = to.name && to.sure ? to : null, bad = null;
    const most = OS.state.wallet?.max ?? OS.state.config.transfer ?? 1e9, bank = () => OS.state.money.bank ?? 0, n = () => Number(v || 0);
    const name = () => to.name ?? who?.name ?? spaced(to.number), id = () => String(who?.number ?? to.number), shown = () => who?.handle ? `@${String(who.handle).replace(/^@/, '')}` : spaced(id());
    const show = h('div', { class: 'cy-type num', 'aria-live': 'polite' }), hint = h('p', { class: 'note mid' }), chip_ = h('div', { class: 'cy-to' }), go = K.button(ctx.lang('next'), () => sure(), { kind: 'main', wide: true, k: 'go' });
    const draw = () => {
      const over = !ask && n() > bank() ? 'poor' : n() > most ? 'much' : null;
      show.replaceChildren(sum(n())); show.classList.toggle('bad', !!over); show.classList.toggle('long', v.length > 6);
      hint.textContent = bad ? ctx.why(bad) : over ? ctx.lang(over, { max: money(most) }) : ask ? ctx.lang('ask.hint') : ctx.lang('have', { sum: money(bank()) });
      hint.classList.toggle('cy-bad', !!(over || bad)); go.disabled = !who || !!bad || !!over || n() < 1;
      chip_.replaceChildren(face(name(), { size: 46, photo: who?.photo }), h('div', {}, h('b', { dir: 'auto' }, name()), h('span', { dir: 'auto' }, who ? (to.name && who.name !== to.name ? `${who.name}  ·  ` : '') + shown() : bad ? spaced(to.number) : ctx.lang('looking'))));
    };
    const type = (k) => { if (v.length < 9) v = (v + k).replace(/^0+/, ''); draw(); };
    const f = K.field({ placeholder: ctx.lang('note'), max: 40, k: 'note', change: (t) => { text = t; } });
    const scr = ctx.push({ title: ctx.lang(ask ? 'request' : 'send'), large: false, body(el) { add(el, h('div', { class: 'cy-pay' }, chip_, show, hint, f, K.keypad(type, { left: { label: '00', run: () => type('00') }, right: { icon: 'erase', label: OS.say('erase'), run: () => { v = v.slice(0, -1); draw(); } } }), go)); draw(); } });
    if (!who) ctx.ask('who', { number: String(to.number) }).then((r) => { if (r.ok) who = r.data; else bad = r; draw(); });

    function sure() {
      const amount = n(), total = money(amount);
      let at = 'ask';
      OS.sheet({ title: ctx.lang(ask ? 'sure.ask' : 'sure'), body(el, api) {
        const close = () => api.close();
        if (at === 'done') return void add(el, done(ctx.lang(ask ? 'asked' : 'sent', { sum: total }), ctx.lang(ask ? 'asked.to' : 'sent.to', { name: who.name })), K.button(OS.say('done'), close, { kind: 'main', wide: true, k: 'done' }));
        if (at === 'unsure') return void add(el, done(ctx.lang('unsure'), ctx.lang('unsure.sub'), 'clock', 'warn'), K.button(ctx.lang('moves'), () => { left = false; close(); wallet.src.pull(); ctx.push(walletMoves(ctx)); }, { kind: 'main', wide: true, k: 'look' }));
        const pay = once(async () => {
          back.disabled = true;
          const r = await ctx.ask(ask ? 'request' : 'pay', { number: id(), amount, note: text.trim() || undefined });
          back.disabled = false;
          if (r.ok) {
            at = 'done'; OS.sound(ask ? 'sent' : 'paid');
            ctx.keep('recent', [{ name: to.name ?? who.name, number: id() }, ...arr(ctx.kept('recent', [])).filter((c) => String(c.number) !== id())].slice(0, 4));
            if (!ask) wallet.src.pull();
          } else if (r.why === 'timeout' || r.why === 'lost') at = 'unsure'; else return void say(ctx, r);
          if (el.isConnected) api.update(); else OS.toast(ctx.lang(at === 'done' ? (ask ? 'asked' : 'sent') : 'unsure', { sum: total }), at === 'done' ? 'ok' : 'error');
          left = true;
        });
        const back = K.button(OS.say('cancel'), close, { k: 'no' });
        add(el, h('div', { class: 'cy-paper' }, face(who.name, { size: 58, photo: who.photo }), h('b', { class: 'cy-who', dir: 'auto' }, who.name), h('span', { class: 'cy-big num' }, total), text.trim() && h('p', { dir: 'auto' }, text.trim())),
          h('div', { class: 'card cy-facts' }, to.name && to.name !== who.name && fact(ctx.lang('saved'), to.name), fact(ctx.lang(who.handle ? 'handle' : 'number'), shown()), !ask && fact(ctx.lang('from'), ctx.lang('bank')), !ask && fact(ctx.lang('after'), money(bank() - amount))),
          !ask && note(ctx.lang('final'), 'mid'), h('div', { class: 'cy-two' }, back, K.button(ctx.lang(ask ? 'do.ask' : 'do.send', { sum: total }), pay, { kind: 'main', k: 'yes', icon: ask ? 'deposit' : 'send' })));
      } }).then(() => { if (left) { leave(ctx, scr, () => walletMoves(ctx)); setTimeout(() => leave(ctx, under, () => walletMoves(ctx)), 60); } });
    }
    let left = false;
  }
  OS.app({
    id: 'wallet', icon: 'wallet', group: 'money', when: has('banking'),
    words: words({
      app: 'Wallet', home: 'Home', bank: 'Bank', cash: 'Cash on you', hide: 'Hide the sums', show: 'Show the sums', send: 'Send', request: 'Request', banks: 'Banks', moves: 'Activity', all: 'All', in: 'In', out: 'Out', last: 'Latest', company: 'Company account', none: 'Nothing yet', 'none.sub': 'What comes in and goes out of your account shows up here.', nomatch: 'No match',
      week: 'The last seven days', 'week.part': 'The latest movements of the last seven days', older: 'Older movements: ask at a bank.', today: 'Today', yesterday: 'Yesterday', move: 'Movement', what: 'What', when: 'When', after: 'Balance after',
      'k.sent': 'You sent', 'k.got': 'Sent to you', 'k.transfer': 'Transfer', 'k.deposit': 'Paid in', 'k.withdraw': 'Taken out', 'k.salary': 'Salary', 'k.other': 'Movement',
      'banks.none': 'No bank on the map', 'banks.note': 'Paying in and taking out is done at the counter or a cash machine.', 'nearest.bank': 'Nearest bank', 'nearest.atm': 'Nearest cash machine', atm: 'Cash machine', route: 'Show the way', 'again.near': 'Look again',
      'to.find': 'Name, number or @name', 'to.number': 'This phone number', 'to.handle': 'This Leonida ID', handle: 'Leonida ID', 'to.hint': 'Type a six digit phone number, or an @name.', contacts: 'Contacts', 'contacts.none': 'No contacts yet', looking: 'Looking up the account…', have: '{sum} in your account', poor: 'That is more than your account holds.', much: 'At most {max} in one go.', 'ask.hint': 'They get a message and decide.', note: 'What for? (optional)', next: 'Next',
      sure: 'Send money', 'sure.ask': 'Ask for money', saved: 'In your contacts', number: 'Number', from: 'From', final: 'It arrives at once and can’t be called back.', 'do.send': 'Send {sum}', 'do.ask': 'Ask for {sum}', sent: '{sum} sent', 'sent.to': '{name} has it now.', asked: 'Asked for {sum}', 'asked.to': 'You will hear when {name} pays.', unsure: 'No answer yet', 'unsure.sub': 'It may have gone through. Look at your movements before you send anything again.',
      'n.got': '{name} sent you {sum}', 'n.gotText': 'It is in your account.', 'n.gotNote': '“{note}”', 'n.salary': 'Paycheck: {sum}', 'n.sent': '{sum} sent', 'n.sentText': 'To {name}', 'why.amount': 'That sum can’t be sent.', 'why.same_person': 'That is your own number.', 'why.number': 'Nobody can be reached there.', 'why.you_blocked': 'You have blocked this number.', 'why.place': 'Your place isn’t known right now.',
    }, {
      app: 'Portefeuille', home: 'Accueil', bank: 'Banque', cash: 'Liquide sur vous', hide: 'Cacher les montants', show: 'Montrer les montants', send: 'Envoyer', request: 'Demander', banks: 'Banques', moves: 'Activité', all: 'Tout', in: 'Entrées', out: 'Sorties', last: 'Derniers', company: 'Compte de l’entreprise', none: 'Rien pour l’instant', 'none.sub': 'Ce qui entre et sort de votre compte s’affiche ici.', nomatch: 'Aucun résultat',
      week: 'Les sept derniers jours', 'week.part': 'Derniers mouvements des sept derniers jours', older: 'Mouvements plus anciens : demandez à la banque.', today: 'Aujourd’hui', yesterday: 'Hier', move: 'Mouvement', what: 'Quoi', when: 'Quand', after: 'Solde après',
      'k.sent': 'Vous avez envoyé', 'k.got': 'Reçu', 'k.transfer': 'Virement', 'k.deposit': 'Dépôt', 'k.withdraw': 'Retrait', 'k.salary': 'Salaire', 'k.other': 'Mouvement',
      'banks.none': 'Aucune banque sur la carte', 'banks.note': 'Déposer et retirer se fait au guichet ou au distributeur.', 'nearest.bank': 'Banque la plus proche', 'nearest.atm': 'Distributeur le plus proche', atm: 'Distributeur', route: 'Montrer le chemin', 'again.near': 'Chercher encore',
      'to.find': 'Nom, numéro ou @nom', 'to.number': 'Ce numéro', 'to.handle': 'Cet identifiant Leonida', handle: 'Identifiant', 'to.hint': 'Tapez un numéro à six chiffres, ou un @nom.', contacts: 'Contacts', 'contacts.none': 'Pas encore de contacts', looking: 'Recherche du compte…', have: '{sum} sur votre compte', poor: 'C’est plus que votre compte ne contient.', much: '{max} au plus à la fois.', 'ask.hint': 'La personne reçoit un message et décide.', note: 'Pour quoi ? (facultatif)', next: 'Suivant',
      sure: 'Envoyer de l’argent', 'sure.ask': 'Demander de l’argent', saved: 'Dans vos contacts', number: 'Numéro', from: 'Depuis', final: 'L’argent arrive tout de suite et ne peut pas être repris.', 'do.send': 'Envoyer {sum}', 'do.ask': 'Demander {sum}', sent: '{sum} envoyés', 'sent.to': '{name} les a reçus.', asked: '{sum} demandés', 'asked.to': 'Vous serez prévenu quand {name} paiera.', unsure: 'Pas encore de réponse', 'unsure.sub': 'C’est peut-être passé. Regardez vos mouvements avant de renvoyer quoi que ce soit.',
      'n.got': '{name} vous a envoyé {sum}', 'n.gotText': 'C’est sur votre compte.', 'n.gotNote': '« {note} »', 'n.salary': 'Paie : {sum}', 'n.sent': '{sum} envoyés', 'n.sentText': 'À {name}', 'why.amount': 'Ce montant ne peut pas être envoyé.', 'why.same_person': 'C’est votre propre numéro.', 'why.number': 'Personne n’est joignable là.', 'why.you_blocked': 'Vous avez bloqué ce numéro.', 'why.place': 'Votre position est inconnue pour l’instant.',
    }),
    open(ctx, params, fresh) {
      if (fresh) {
        wallet.src = source(ctx, 'history'); wallet.near = source(ctx, 'near');
        ctx.push(walletHome(ctx));
        ctx.on('changed', () => wallet.src.pull());
        let was = JSON.stringify(OS.state.money);
        ctx.watch('state', () => { const now = JSON.stringify(OS.state.money); if (now === was) return; was = now; if (wallet.home?.el.isConnected) wallet.home.update(); });
      }
      if (params?.tab === 'moves') ctx.push(walletMoves(ctx)); else if (params?.tab === 'banks') ctx.push(walletBanks(ctx));
      if (params?.to || params?.request) howMuch(ctx, { number: String(params.to ?? params.request), name: params.name, direct: true }, !params.to);
    },
    detail: (ctx) => ctx.push(walletMoves(ctx)),
    show() { wallet.src?.pull(); },
    close() { wallet.src = wallet.near = wallet.home = null; },
    widget: { sizes: ['s', 'm'], on: ['state'], draw(el, size) { const m = OS.state.money; add(el, h('div', { class: `cy-w wallet ${size}` }, h('span', {}, OS.sayIn('wallet', 'bank')), sum(m.bank ?? 0), h('small', { class: 'num' }, `${OS.sayIn('wallet', 'cash')}  ${money(m.cash ?? 0)}`))); } },
  });

  // ================================================================== bills
  const bills = {};
  const billWhen = (b) => OS.time(b.at, { day: 'numeric', month: 'short' });
  function billCard(ctx, b, mine) {
    return h('button', { class: `cy-bill${b.busy ? ' busy' : ''}`, onclick: () => ctx.push(mine ? payBill(ctx, b) : ownBill(ctx, b)), 'data-k': `b-${b.id}`, disabled: b.busy },
      h('span', { class: 'cy-bill-top' }, h('b', { dir: 'auto' }, mine ? b.company : b.name), h('span', { class: 'num' }, money(b.amount))), h('span', { class: 'cy-bill-what', dir: 'auto' }, b.what), h('span', { class: 'cy-bill-foot' }, h('span', { dir: 'auto' }, mine || bills.src.data?.boss ? b.writer : b.company), h('span', {}, b.busy ? ctx.lang('being') : billWhen(b))));
  }
  const billPaper = (ctx, b, name, last) => h('div', { class: 'cy-paper torn' }, h('div', { class: 'cy-paper-top' }, h('b', { dir: 'auto' }, name), h('span', { class: 'num' }, b.id)), h('span', { class: 'cy-big num' }, money(b.amount)), h('p', { dir: 'auto' }, b.what),
    h('div', { class: 'cy-lines' }, fact(ctx.lang('by'), b.writer), fact(ctx.lang('date'), OS.time(b.at, { day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' })), last && fact(...last)));
  function payBill(ctx, b) {
    let at = 'ask', account = null;
    return { title: ctx.lang('bill'), large: false, bill: b.id, body(el, api) {
      const next = () => { const rest = arr(bills.src?.data?.pay).find((x) => x.id !== b.id && !x.busy); leave(ctx, api, rest && (() => payBill(ctx, rest))); };
      if (at === 'done') return void add(el, done(ctx.lang('paid', { sum: money(b.amount) }), ctx.lang('paid.to', { name: b.company })), K.button(OS.say('done'), next, { kind: 'main', wide: true, k: 'done' }));
      if (at === 'unsure') return void add(el, done(ctx.lang('unsure'), ctx.lang('unsure.sub'), 'clock', 'warn'), K.button(OS.say('done'), next, { kind: 'main', wide: true, k: 'done' }));
      const have = (a) => OS.state.money[a] ?? 0, accounts = arr(bills.src.data?.accounts);
      if (!account || have(account) < b.amount) account = ['bank', 'cash'].find((a) => accounts.includes(a) && have(a) >= b.amount) ?? null;
      const pay = once(async () => {
        const r = await ctx.ask('pay', { id: b.id, account, expected: b.amount });
        if (r.ok) { at = 'done'; OS.sound('paid'); } else if (r.why === 'timeout' || r.why === 'lost') at = 'unsure'; else { say(ctx, r); if (r.why === 'gone' || r.why === 'changed') next(); }
        bills.src?.pull();
        if (at !== 'ask') { if (el.isConnected) api.update(); else OS.toast(ctx.lang(at === 'done' ? 'paid' : 'unsure', { sum: money(b.amount) }), at === 'done' ? 'ok' : 'error'); }
      });
      add(el, billPaper(ctx, b, b.company), h('div', { class: 'cy-accounts' }, ...accounts.map((a) => h('button', { 'aria-pressed': String(account === a), disabled: have(a) < b.amount, 'data-k': `acc-${a}`, onclick: () => { account = a; api.update(); } }, icon(a === 'cash' ? 'cash' : 'card'), h('span', {}, ctx.lang(a)), h('b', { class: 'num' }, money(have(a)))))),
        account ? null : note(ctx.lang('poor'), 'mid cy-bad'), K.button(ctx.lang('pay', { sum: money(b.amount) }), pay, { kind: 'main', wide: true, disabled: !account, k: 'pay' }));
    } };
  }
  function ownBill(ctx, b) {
    return { title: ctx.lang('bill'), large: false, bill: b.id, body(el, api) {
      add(el, billPaper(ctx, b, b.name, [ctx.lang('state'), ctx.lang(b.busy ? 'being' : 'open')]),
        K.button(ctx.lang('revoke'), once(async () => { if (!(await OS.confirm({ title: ctx.lang('revoke.sure'), text: ctx.lang('revoke.text', { name: b.name, sum: money(b.amount) }), yes: ctx.lang('revoke.yes'), danger: true }))) return; const r = await ctx.ask('revoke', { id: b.id }); if (!r.ok) say(ctx, r); else OS.toast(ctx.lang('revoked'), 'ok'); await bills.src.pull(); const rest = arr(bills.src.data?.wrote).find((x) => !x.busy); leave(ctx, api, () => (rest ? ownBill(ctx, rest) : { title: ctx.lang('bill'), large: false, body: (e) => add(e, K.empty('bill', ctx.lang('sentnone'), ctx.lang('sentnone.sub'))) })); }), { kind: 'danger', wide: true, icon: 'trash', k: 'revoke' }));
    } };
  }
  function newBill(ctx) {
    const can = bills.src.data?.issue;
    if (can && !can.ok) return OS.toast(can.why ?? ctx.lang('why.not_allowed'), 'error');
    if (can) ctx.push(newBillScreen(ctx));
  }
  function newBillScreen(ctx) {
    const can = bills.src.data.issue;
    let who = null, amount = '', what = '', list = null;
    const near = stack(), sendB = K.button(ctx.lang('give'), once(async () => {
      const r = await ctx.ask('issue', { to: who.id, amount: Number(amount), what: what.trim() });
      if (!r.ok) return say(ctx, r);
      OS.sound('sent'); OS.toast(ctx.lang('given', { name: who.name }), 'ok'); const rest = arr(bills.src.data?.pay).find((b) => !b.busy); leave(ctx, scr, () => (rest ? payBill(ctx, rest) : newBillScreen(ctx)));
    }), { kind: 'main', wide: true, icon: 'send', k: 'give' });
    const ready = () => { const n = Number(amount); sendB.disabled = !who || !(n >= can.min && n <= can.max) || !what.trim(); };
    const draw = () => { near.replaceChildren(list ? people(ctx, list, who?.id, (p) => { who = p; draw(); ready(); }, ctx.lang('nobody')) : K.skeleton(2)); OS.focus?.keep(); };
    function look() { ctx.ask('people').then((r) => { if (!r.ok) { if (!list) list = []; } else list = arr(r.data); if (who && !list.some((p) => p.id === who.id)) who = null; if (!who && list.length === 1) who = list[0]; draw(); ready(); }); }
    let scr = null;
    return { title: ctx.lang('new'), right: [{ icon: 'refresh', label: ctx.lang('again.near'), run: look }], body(el, api) {
      scr = api; add(el, h('section', {}, head(ctx.lang('who')), near), K.field({ label: ctx.lang('amount', { max: money(can.max) }), type: 'number', placeholder: '0', max: 9, k: 'amount', change: (t) => { amount = t; ready(); } }), K.field({ label: ctx.lang('what'), placeholder: ctx.lang('what.ex'), max: can.length, k: 'what', change: (t) => { what = t; ready(); } }),
        note([ctx.lang('from.company', { name: can.company }), can.share ? ctx.lang('share', { n: can.share }) : null, can.refuse ? ctx.lang('may.refuse') : ctx.lang('no.refuse')].filter(Boolean).join(' ')), sendB);
      draw(); ready(); look();
    } };
  }
  OS.app({
    id: 'bills', icon: 'bill', group: 'money', when: has('bills'),
    words: words({
      app: 'Bills', pay_: 'To pay', wrote: 'Sent', due: 'To pay', bills: '{n} open bills', bill1: '1 open bill', clear: 'All paid', 'clear.sub': 'Bills people give you wait here.', sentnone: 'No open bills', 'sentnone.sub': 'What you or your company billed waits here until it is paid.', owed: 'Still owed', being: 'Being paid', bill: 'Bill', by: 'From', date: 'Date', nr: 'Number', state: 'State', open: 'Not paid yet', bank: 'Bank', cash: 'Cash', pay: 'Pay {sum}', poor: 'Neither account holds enough for this bill.', paid: '{sum} paid', 'paid.to': '{name} has it.',
      unsure: 'No answer yet', 'unsure.sub': 'The bill settles by itself in a moment. Look again before you do anything.', revoke: 'Take the bill back', 'revoke.sure': 'Take this bill back?', 'revoke.text': '{name} won’t have to pay the {sum}.', 'revoke.yes': 'Take back', revoked: 'The bill is cancelled',
      new: 'New bill', who: 'For', nobody: 'Nobody stands beside you.', amount: 'Amount, up to {max}', what: 'What for', 'what.ex': 'Repair, ride, treatment…', give: 'Give the bill', given: '{name} has your bill in front of them', 'from.company': 'In the name of {name}.', share: 'Your share is {n} %.', 'may.refuse': 'They may refuse it.', 'no.refuse': 'It can’t be refused.', 'again.near': 'Look again',
      'why.gone': 'That bill is paid or cancelled.', 'why.changed': 'The bill has changed. Look again.',
    }, {
      app: 'Factures', pay_: 'À payer', wrote: 'Envoyées', due: 'À payer', bills: '{n} factures ouvertes', bill1: '1 facture ouverte', clear: 'Tout est payé', 'clear.sub': 'Les factures qu’on vous donne attendent ici.', sentnone: 'Aucune facture ouverte', 'sentnone.sub': 'Vos factures et celles de l’entreprise attendent ici jusqu’au paiement.', owed: 'Encore dû', being: 'En cours', bill: 'Facture', by: 'De', date: 'Date', nr: 'Numéro', state: 'État', open: 'Pas encore payée', bank: 'Banque', cash: 'Liquide', pay: 'Payer {sum}', poor: 'Aucun compte ne suffit pour cette facture.', paid: '{sum} payés', 'paid.to': '{name} les a reçus.',
      unsure: 'Pas encore de réponse', 'unsure.sub': 'La facture se règle toute seule dans un moment. Regardez avant de recommencer.', revoke: 'Annuler la facture', 'revoke.sure': 'Annuler cette facture ?', 'revoke.text': '{name} n’aura pas à payer les {sum}.', 'revoke.yes': 'Annuler la facture', revoked: 'La facture est annulée',
      new: 'Nouvelle facture', who: 'Pour', nobody: 'Il n’y a personne à côté de vous.', amount: 'Montant, {max} au plus', what: 'Motif', 'what.ex': 'Réparation, course, soins…', give: 'Donner la facture', given: '{name} a votre facture sous les yeux', 'from.company': 'Au nom de {name}.', share: 'Votre part est de {n} %.', 'may.refuse': 'Elle peut être refusée.', 'no.refuse': 'Elle ne peut pas être refusée.', 'again.near': 'Chercher encore',
      'why.gone': 'Cette facture est payée ou annulée.', 'why.changed': 'La facture a changé. Regardez encore.',
    }),
    open(ctx, params, fresh) {
      if (fresh) {
        let tab = params?.tab === 'wrote' ? 'wrote' : 'pay';
        bills.src = source(ctx, 'list'); bills.ctx = ctx;
        ctx.push({ title: ctx.lang('app'), body(el, api) {
          bills.src.into(part(el), api, (d, into) => {
            const pay = arr(d.pay), wrote = arr(d.wrote), two = d.issue || wrote.length;
            api.setRight([d.issue && { icon: 'plus', label: ctx.lang('new'), run: () => newBill(ctx), kind: 'main' }]);
            if (!two) tab = 'pay';
            if (two) add(into, K.segment([{ id: 'pay', label: `${ctx.lang('pay_')}${pay.length ? `  ${pay.length}` : ''}` }, { id: 'wrote', label: `${ctx.lang('wrote')}${wrote.length ? `  ${wrote.length}` : ''}` }], tab, (id) => { tab = id; api.update(); }));
            const list = tab === 'pay' ? pay : wrote;
            if (!list.length) return void add(into, K.empty(tab === 'pay' ? 'check' : 'bill', ctx.lang(tab === 'pay' ? 'clear' : 'sentnone'), ctx.lang(tab === 'pay' ? 'clear.sub' : 'sentnone.sub'), tab === 'wrote' && d.issue?.ok ? K.button(ctx.lang('new'), () => newBill(ctx), { kind: 'tint', icon: 'plus' }) : null));
            add(into, h('div', { class: 'cy-due' }, h('span', {}, ctx.lang(tab === 'pay' ? 'due' : 'owed')), sum(tab === 'pay' ? d.total : d.owed), h('small', {}, list.length === 1 ? ctx.lang('bill1') : ctx.lang('bills', { n: list.length }))), h('div', { class: 'cy-bills' }, ...list.map((b) => billCard(ctx, b, tab === 'pay'))));
          }, 4);
        } });
        ctx.on('changed', () => bills.src.pull());
      }
      if (params?.id) bills.src.pull().then(() => { const b = arr(bills.src.data?.pay).find((x) => x.id === params.id); if (b && !b.busy && !OS.overOpen()) ctx.push(payBill(ctx, b)); });
    },
    detail(ctx) { const go = () => { const b = arr(bills.src?.data?.pay).find((x) => !x.busy); if (b) aside(ctx, payBill(ctx, b)); }; if (bills.src.data) go(); else bills.src.pull().then(go); },
    show() { bills.src?.pull(); }, close() { bills.src = null; },
  });

  // ================================================================== market
  const market = {};
  const since = (ctx, sec) => OS.ago(OS.now() - sec);
  function adCard(ctx, a) {
    const calls = a.number && !a.mine;
    return h('article', { class: `card cy-ad${a.company ? ' firm' : ''}` }, h('header', {}, face(a.author, { size: 44, icon: a.company ? 'store' : undefined }), h('div', {}, h('b', { dir: 'auto' }, a.author), h('span', {}, [a.company ? ctx.lang('firm') : null, since(ctx, a.age + (OS.now() - market.at))].filter(Boolean).join('  ·  '))), a.mine ? K.pill(ctx.lang('mine')) : null, a.may ? K.iconButton('trash', ctx.lang('remove'), once(async () => { if (!(await OS.confirm({ title: ctx.lang('remove.sure'), text: a.body, yes: ctx.lang('remove'), danger: true }))) return; const r = await ctx.ask('remove', { id: a.id }); if (!r.ok) say(ctx, r); else OS.toast(ctx.lang('removed'), 'ok'); market.src.pull(); }), { kind: 'round' }) : null),
      h('p', { dir: 'auto' }, a.body), calls ? h('footer', {}, K.button(ctx.lang('message'), () => OS.go('messages', { number: a.number, name: a.author }), { icon: 'message', k: `msg-${a.id}` }), K.button(ctx.lang('call'), () => OS.go('phone', { call: a.number }), { icon: 'phone', kind: 'tint', k: `call-${a.id}` })) : !a.mine ? h('small', {}, ctx.lang(a.here ? 'nonumber' : 'away')) : null);
  }
  function newAd(ctx) {
    const d = market.src.data;
    if (!d) return;
    let text = ctx.kept('draft', ''), as = 'me', open = true;
    ctx.push({ title: ctx.lang('new'), body(el, api) {
      const price = () => (as === 'firm' ? d.company.price : d.price), free = h('span', { class: 'cy-count num' });
      const send = K.button('', once(async () => {
        const cost = price();
        if (cost > 0 && !(await OS.confirm({ title: ctx.lang('sure', { sum: money(cost) }), text: ctx.lang(as === 'firm' ? 'sure.firm' : 'sure.me'), yes: ctx.lang('post', { sum: money(cost) }) }))) return;
        const r = await ctx.ask('post', { text: text.trim(), company: as === 'firm', open: as === 'me' && open, expected: cost });
        if (!r.ok) { say(ctx, r); if (r.why === 'changed') { leave(ctx, api); market.src.pull(); } return; }
        ctx.keep('draft', null); OS.sound('sent'); OS.toast(ctx.lang('posted'), 'ok'); leave(ctx, api); market.src.pull();
      }), { kind: 'main', wide: true, icon: 'send', k: 'post' });
      const draw = () => { const n = [...text].length; free.textContent = `${n} / ${d.length}`; free.classList.toggle('cy-bad', n > d.length); send.disabled = !text.trim() || n > d.length; send.querySelector('span').textContent = price() > 0 ? ctx.lang('post', { sum: money(price()) }) : ctx.lang('post.free'); like(); };
      const show = h('div', { class: 'cy-preview' }), like = () => show.replaceChildren(h('small', {}, ctx.lang('looks')), h('article', { class: `card cy-ad${as === 'firm' ? ' firm' : ''}` }, h('header', {}, face(as === 'firm' ? d.company.label : OS.state.me.name, { size: 40, icon: as === 'firm' ? 'store' : undefined }), h('div', {}, h('b', { dir: 'auto' }, as === 'firm' ? d.company.label : OS.state.me.name), h('span', {}, OS.say('now')))), h('p', { dir: 'auto' }, text.trim() || ctx.lang('ex'))));
      const f = K.field({ type: 'long', rows: 4, placeholder: ctx.lang('ex'), max: d.length, value: text, k: 'text', change: (t) => { text = t; draw(); } });
      f.addEventListener('blur', () => ctx.keep('draft', text.trim() || null));
      const left = [], right = [];
      if (d.company) left.push(K.segment([{ id: 'me', label: OS.state.me.name }, { id: 'firm', label: d.company.label }], as, (id) => { as = id; api.update(); }));
      left.push(h('div', { class: 'cy-write' }, f, free));
      if (as === 'me') left.push(K.list([K.switchRow({ icon: 'phone', title: ctx.lang('open'), sub: ctx.lang('open.sub', { number: spaced(OS.state.me.number) }), lines: 2, on: open, change: (v) => { open = v; } })]));
      right.push(show, note([as === 'firm' ? ctx.lang('as.firm', { name: d.company.label }) : ctx.lang('as.me'), ctx.lang('limit', { n: d.most, min: d.minutes })].join(' ')), send);
      add(el, cols(left, right)); draw();
    } });
  }
  OS.app({
    id: 'market', split: false, icon: 'tag', group: 'money', when: has('ads'),
    words: words({
      app: 'Market', all: 'All', people: 'People', firms: 'Companies', mine: 'Yours', firm: 'Company', none: 'No ads right now', 'none.sub': 'Selling, looking for something, opening tonight? Tell the city.', nomatch: 'No match', new: 'New ad', ex: 'What do you sell, or look for?', call: 'Call', message: 'Message', nonumber: 'Left no phone number', away: 'Not in the city right now', remove: 'Take down', 'remove.sure': 'Take this ad down?', removed: 'The ad is gone',
      open: 'People may call me', 'open.sub': 'Shows your number {number} with the ad', 'as.me': 'Everyone sees it, with your name.', 'as.firm': 'Everyone sees it, in the name of {name}.', looks: 'This is how it looks', limit: 'At most {n} in {min} minutes.', post: 'Publish for {sum}', 'post.free': 'Publish', sure: 'Publish for {sum}?', 'sure.me': 'Taken from your account, or your cash.', 'sure.firm': 'The company pays.', posted: 'Your ad is out', 'why.changed': 'The price has changed. Look again.',
    }, {
      app: 'Annonces', all: 'Tout', people: 'Particuliers', firms: 'Entreprises', mine: 'La vôtre', firm: 'Entreprise', none: 'Aucune annonce', 'none.sub': 'À vendre, cherche, ouvert ce soir ? Dites-le à la ville.', nomatch: 'Aucun résultat', new: 'Nouvelle annonce', ex: 'Que vendez-vous, ou que cherchez-vous ?', call: 'Appeler', message: 'Message', nonumber: 'N’a pas laissé de numéro', away: 'N’est pas en ville pour l’instant', remove: 'Retirer', 'remove.sure': 'Retirer cette annonce ?', removed: 'L’annonce est retirée',
      open: 'On peut m’appeler', 'open.sub': 'Montre votre numéro {number} avec l’annonce', 'as.me': 'Tout le monde la voit, avec votre nom.', 'as.firm': 'Tout le monde la voit, au nom de {name}.', looks: 'Voilà à quoi ça ressemble', limit: '{n} au plus en {min} minutes.', post: 'Publier pour {sum}', 'post.free': 'Publier', sure: 'Publier pour {sum} ?', 'sure.me': 'Pris sur votre compte, ou votre liquide.', 'sure.firm': 'L’entreprise paie.', posted: 'Votre annonce est passée', 'why.changed': 'Le prix a changé. Regardez encore.',
    }),
    open(ctx, params, fresh) {
      if (fresh) {
        let kind = 'all', find = '';
        market.src = source(ctx, 'list'); market.at = OS.now();
        const set = market.src.set; market.src.set = (d) => { market.at = OS.now(); set(d); };
        ctx.push({ title: ctx.lang('app'), right: [{ icon: 'plus', label: ctx.lang('new'), run: () => newAd(ctx), kind: 'main' }], search: (t, api) => { find = t.toLowerCase(); api.update(); }, body(el, api) {
          market.src.into(part(el), api, (d, into) => {
            const all = arr(d.list), list = all.filter((a) => (kind === 'all' || (kind === 'firms') === !!a.company) && (!find || `${a.author} ${a.body}`.toLowerCase().includes(find)));
            if (all.some((a) => a.company) && all.some((a) => !a.company)) add(into, K.segment(['all', 'people', 'firms'].map((id) => ({ id, label: ctx.lang(id) })), kind, (id) => { kind = id; api.update(); }));
            if (!list.length) return void add(into, K.empty(find ? 'search' : 'tag', ctx.lang(find ? 'nomatch' : 'none'), find ? null : ctx.lang('none.sub'), find ? null : K.button(ctx.lang('new'), () => newAd(ctx), { kind: 'tint', icon: 'plus' })));
            add(into, h('div', { class: 'cy-wall' }, ...list.map((a) => adCard(ctx, a))));
          }, 4);
        } });
        ctx.on('changed', () => market.src.pull());
      }
      if (params?.new) market.src.pull().then(() => newAd(ctx));
    },
    show() { market.src?.pull(); }, close() { market.src = null; },
  });

  // ================================================================== taxi
  const taxi = { data: null, api: null };
  const T = (k, f) => OS.sayIn('taxi', k, f);
  // While the app is shut as well: the ride goes on beside the camera.
  function rideIsland(d) {
    const r = d?.ride, f = d?.fare;
    if (r) OS.island?.show?.({ id: 'taxi', app: 'taxi', kind: 'ride', icon: r.phase === 'due' ? 'cash' : 'taxi', left: '', right: r.phase === 'queued' ? '…' : r.phase === 'pickup' ? far(r.away) : money(r.price ?? 0), title: T(`st.${r.phase}`), text: r.driver ?? T('st.queued.sub'), open: 'taxi' });
    else if (f) OS.island?.show?.({ id: 'taxi', app: 'taxi', kind: 'ride', icon: 'taxi', left: '', right: f.phase === 'pickup' || f.kind === 'task' ? far(f.away) : money(f.price ?? 0), title: f.name, text: T(f.phase === 'pickup' ? 'fetch' : 'driving'), open: 'taxi' });
    else OS.island?.hide?.('taxi');
  }
  function taxiSet(d) { taxi.data = d; rideIsland(d); if (taxi.api?.el.isConnected) taxi.api.update(); }
  let first = null;
  OS.on('state', () => { const d = OS.state.taxi; if (d && d !== first) { first = d; taxiSet(d); } });
  OS.on('push:taxi:status', taxiSet);
  OS.on('reset', () => { taxi.data = first = null; OS.island?.hide?.('taxi'); });
  const act = (ctx, op, data, ok) => once(async () => { const r = await ctx.ask(op, data?.()); if (!r.ok) say(ctx, r); else if (ok) OS.toast(ctx.lang(ok), 'ok'); taxi.pull(); });
  const PHASES = ['queued', 'pickup', 'travel', 'due'];
  function rideView(ctx, d) {
    const r = d.ride, at = PHASES.indexOf(r.phase);
    const hero = h('div', { class: 'cy-ride' }, h('div', { class: 'cy-steps', 'aria-hidden': 'true' }, ...PHASES.map((p, i) => h('i', { class: i < at ? 'past' : i === at ? 'now' : '' }))), h('b', { class: 'cy-ride-t' }, ctx.lang(`st.${r.phase}`)),
      r.phase === 'pickup' ? h('span', { class: 'cy-huge num' }, far(r.away) || '…') : r.price !== undefined ? sum(r.price, 'cy-huge') : null, h('p', {}, r.phase === 'queued' ? ctx.lang('st.queued.sub') : r.phase === 'pickup' ? ctx.lang('st.pickup.sub') : ctx.lang(r.phase === 'due' ? 'km.all' : 'km', { n: Number(r.km ?? 0).toFixed(1) })));
    const kids = [];
    if (r.driver) kids.push(K.list([{ lead: face(r.driver, { size: 44 }), title: r.driver, sub: ctx.lang('driver') }]));
    if (r.phase === 'due') { const accounts = arr(d.accounts), have = (a) => OS.state.money[a] ?? 0; kids.push(...accounts.map((a, i) => K.button(`${ctx.lang(`pay.${a}`)}  ·  ${money(r.price)}`, once(async () => {
      if (!(await OS.confirm({ title: ctx.lang('pay.sure', { sum: money(r.price) }), text: ctx.lang('pay.text', { name: r.driver ?? '', from: ctx.lang(a) }), yes: ctx.lang('pay') }))) return;
      const p = await ctx.ask('pay', { id: r.id, account: a, expected: r.price }); if (p.ok) { OS.sound('paid'); OS.toast(ctx.lang('paid', { sum: money(r.price) }), 'ok'); } else say(ctx, p); taxi.pull();
    }), { kind: i ? 'soft' : 'main', wide: true, icon: a === 'cash' ? 'cash' : 'card', disabled: have(a) < r.price, k: `pay-${a}` })), note(ctx.lang('due.note'), 'mid')); }
    if (r.phase === 'queued' || r.phase === 'pickup') kids.push(K.button(ctx.lang('cancel'), async () => { if (await OS.confirm({ title: ctx.lang('cancel.sure'), text: r.driver ? ctx.lang('cancel.text', { name: r.driver }) : null, yes: ctx.lang('cancel'), no: ctx.lang('keep'), danger: true })) act(ctx, 'cancel', () => ({ id: r.id }), 'cancelled')(); }, { kind: 'danger', wide: true, k: 'cancel' }));
    if (r.phase === 'travel') kids.push(tariff(ctx, d));
    return cols([hero], kids);
  }
  const tariff = (ctx, d) => h('div', { class: 'cy-tariff' }, ...[['start', d.start], ['perKm', d.perKm], ['most', d.most]].map(([k, v]) => h('div', {}, h('b', { class: 'num' }, money(v)), h('span', {}, ctx.lang(k)))));
  const callView = (ctx, d) => cols([h('div', { class: 'cy-cab' }, cab(), h('b', {}, ctx.lang(d.drivers ? 'ready' : 'nobody')), h('p', {}, d.drivers ? ctx.lang(d.drivers === 1 ? 'drivers1' : 'drivers', { n: d.drivers }) : ctx.lang('nobody.sub')))], [K.button(ctx.lang('call'), act(ctx, 'call', null, 'called'), { kind: 'tint', wide: true, icon: 'taxi', disabled: !d.drivers, k: 'call' }), tariff(ctx, d), note(ctx.lang('call.note'), 'mid')]);
  function driveView(ctx, d) {
    const f = d.fare, open = arr(d.open);
    if (f) return cols([h('div', { class: 'cy-ride' }, h('b', { class: 'cy-ride-t' }, ctx.lang(f.phase === 'pickup' ? 'fetch' : f.phase === 'due' ? 'st.due' : 'driving')), h('span', { class: 'cy-huge num' }, f.phase === 'pickup' || f.kind === 'task' ? far(f.away) || '…' : money(f.price ?? 0)), h('p', { dir: 'auto' }, f.kind === 'task' ? `${f.name}  ·  ${money(f.price)}` : f.name))],
      [h('div', { class: 'cy-two' }, K.button(ctx.lang('route'), () => way(ctx, f), { icon: 'route', kind: 'tint', k: 'route' }), K.button(ctx.lang('leave'), async () => { if (await OS.confirm({ title: ctx.lang('leave.sure'), yes: ctx.lang('leave'), no: ctx.lang('keep'), danger: true })) act(ctx, 'leave')(); }, { kind: 'danger', disabled: f.kind === 'call' && f.phase !== 'pickup', k: 'leave' })), note(ctx.lang(f.kind === 'task' ? 'task.note' : 'fare.note'), 'mid')]);
    const kids = [], left = [h('section', {}, head(ctx.lang('waiting')), open.length ? h('div', { class: 'cy-stack tight' }, ...open.map((o) => h('div', { class: 'card cy-fare' }, face(o.name, { size: 46 }), h('div', {}, h('b', { dir: 'auto' }, o.name), h('span', { dir: 'auto' }, `${o.where}  ·  ${OS.ago(OS.now() - o.since)}`)), K.button(ctx.lang('take'), act(ctx, 'take', () => ({ id: o.id })), { kind: 'tint', k: `take-${o.id}` })))) : h('div', { class: 'cy-none' }, icon('taxi'), h('span', {}, ctx.lang('nocalls'))))];
    if (d.look) kids.push(h('section', { class: 'card pad cy-look' }, h('div', {}, h('b', {}, ctx.lang('look')), h('p', {}, ctx.lang('look.sub'))), K.button(ctx.lang('look.go'), act(ctx, 'look', null, 'found'), { icon: 'search', kind: 'tint', wide: true, k: 'look' })));
    if (d.share) kids.push(note(ctx.lang('share', { n: d.share }), 'mid'));
    return cols(left, kids);
  }
  function cab() {
    return s('svg', { viewBox: '0 0 220 96', class: 'cy-cabpic', 'aria-hidden': 'true' }, s('ellipse', { cx: 110, cy: 86, rx: 96, ry: 6, class: 'sh' }), s('path', { class: 'b', d: 'M12 66c0-10 6-16 16-18l26-4 20-19c4-4 9-6 15-6h42c6 0 11 2 15 5l22 19 26 5c9 2 14 8 14 17v5c0 5-3 8-8 8H20c-5 0-8-3-8-8z' }), s('path', { class: 'g', d: 'M66 44l15-14c3-3 6-4 10-4h14v18zM112 26h18c4 0 7 1 10 4l16 14h-44z' }),
      s('rect', { class: 'r', x: 92, y: 8, width: 36, height: 12, rx: 4 }), s('path', { class: 'k', d: 'M20 60h10v6H20zM40 60h10v6H40zM60 60h10v6H60zM80 60h10v6H80zM100 60h10v6h-10zM120 60h10v6h-10zM140 60h10v6h-10zM160 60h10v6h-10zM180 60h10v6h-10zM30 66h10v6H30zM50 66h10v6H50zM70 66h10v6H70zM90 66h10v6H90zM110 66h10v6h-10zM130 66h10v6h-10zM150 66h10v6h-10zM170 66h10v6h-10zM190 66h10v6h-10z' }),
      ...[54, 168].flatMap((x) => [s('circle', { class: 'w', cx: x, cy: 76, r: 14 }), s('circle', { class: 'c', cx: x, cy: 76, r: 6 })]));
  }
  OS.app({
    id: 'taxi', split: false, icon: 'taxi', group: 'city', when: has('taxi'),
    words: words({
      app: 'Taxi', ride: 'Ride', drive: 'Drive', ready: 'Where are you off to?', drivers: '{n} taxis are on the road', drivers1: 'One taxi is on the road', nobody: 'No taxi on the road', 'nobody.sub': 'Look again a little later.', call: 'Call a taxi', called: 'Your call is out', start: 'To start', perKm: 'Per kilometre', most: 'At most', 'call.note': 'It comes to where you stand now. Stay there.',
      'st.queued': 'Looking for a taxi', 'st.queued.sub': 'Every driver has your call.', 'st.pickup': 'Your taxi is coming', 'st.pickup.sub': 'away from you', 'st.travel': 'On the way', 'st.due': 'Time to pay', km: '{n} km so far', 'km.all': 'for {n} km', driver: 'Your driver', cancel: 'Cancel the taxi', keep: 'Keep it', 'cancel.sure': 'Cancel your taxi?', 'cancel.text': '{name} is on the way to you.', cancelled: 'Your taxi is cancelled',
      pay: 'Pay', 'pay.bank': 'Bank', 'pay.cash': 'Cash', bank: 'your account', cash: 'your cash', 'pay.sure': 'Pay {sum}?', 'pay.text': 'To {name}, from {from}.', paid: '{sum} paid', 'due.note': 'No other taxi comes before this ride is paid.',
      waiting: 'Who waits', nocalls: 'Nobody is waiting right now.', take: 'Take', fetch: 'Pick up', driving: 'On the way', route: 'Route', leave: 'Give up', 'leave.sure': 'Give this fare up?', 'fare.note': 'The meter starts when they sit in your taxi.', 'task.note': 'Stop there for a moment with your taxi.', look: 'Quiet hour?', 'look.go': 'Look for a fare', 'look.sub': 'There is always someone who needs a ride. Pays less.', found: 'A customer is waiting', share: 'The company keeps {n} % of each ride.', 'why.late': 'Too late: that has changed meanwhile.', 'why.changed': 'The price has changed. Look again.',
    }, {
      app: 'Taxi', ride: 'Course', drive: 'Conduire', ready: 'Où allez-vous ?', drivers: '{n} taxis roulent', drivers1: 'Un taxi roule', nobody: 'Aucun taxi en route', 'nobody.sub': 'Regardez un peu plus tard.', call: 'Appeler un taxi', called: 'Votre appel est parti', start: 'Au départ', perKm: 'Par kilomètre', most: 'Au plus', 'call.note': 'Il vient là où vous êtes maintenant. Restez-y.',
      'st.queued': 'On cherche un taxi', 'st.queued.sub': 'Tous les chauffeurs ont votre appel.', 'st.pickup': 'Votre taxi arrive', 'st.pickup.sub': 'de vous', 'st.travel': 'En route', 'st.due': 'À payer', km: '{n} km jusqu’ici', 'km.all': 'pour {n} km', driver: 'Votre chauffeur', cancel: 'Annuler le taxi', keep: 'Garder', 'cancel.sure': 'Annuler votre taxi ?', 'cancel.text': '{name} est en route vers vous.', cancelled: 'Votre taxi est annulé',
      pay: 'Payer', 'pay.bank': 'Banque', 'pay.cash': 'Liquide', bank: 'votre compte', cash: 'votre liquide', 'pay.sure': 'Payer {sum} ?', 'pay.text': 'À {name}, depuis {from}.', paid: '{sum} payés', 'due.note': 'Aucun autre taxi ne vient avant que cette course soit payée.',
      waiting: 'Qui attend', nocalls: 'Personne n’attend pour l’instant.', take: 'Prendre', fetch: 'À chercher', driving: 'En route', route: 'Itinéraire', leave: 'Abandonner', 'leave.sure': 'Abandonner cette course ?', 'fare.note': 'Le compteur part quand la personne est assise.', 'task.note': 'Arrêtez-vous là un instant avec votre taxi.', look: 'Heure creuse ?', 'look.go': 'Chercher un client', 'look.sub': 'Il y a toujours quelqu’un à conduire. Paie moins.', found: 'Un client vous attend', share: 'L’entreprise garde {n} % de chaque course.', 'why.late': 'Trop tard : ça a changé entre-temps.', 'why.changed': 'Le prix a changé. Regardez encore.',
    }),
    open(ctx, params, fresh) {
      if (!fresh) return;
      let side = params?.tab ?? null;
      taxi.pull = async () => { const r = await ctx.ask('status'); if (r.ok) taxiSet(r.data); return r; };
      ctx.push({ title: ctx.lang('app'), body(el, api) {
        taxi.api = api;
        const draw = (d, into) => {
          const at = d.driver ? side ?? (d.ride ? 'ride' : 'drive') : 'ride';
          if (d.driver) add(into, K.segment([{ id: 'drive', label: ctx.lang('drive') }, { id: 'ride', label: ctx.lang('ride') }], at, (id) => { side = id; api.update(); }));
          add(into, (at === 'drive' ? driveView(ctx, d) : d.ride ? rideView(ctx, d) : callView(ctx, d)));
        };
        const into = part(el);
        if (taxi.data) OS.safe(draw, taxi.data, into); else K.load(into, async () => { const r = await ctx.ask('status'); if (r.ok) { taxi.data = r.data; rideIsland(r.data); } return r; }, draw, 3);
      } });
      ctx.every(5000, () => { if ((taxi.data?.ride || taxi.data?.fare) && !OS.overOpen()) taxi.pull(); });
      if (taxi.data) taxi.pull();
    },
    show() { taxi.pull?.(); }, close() { taxi.api = null; },
  });

  // ================================================================== jobs
  const jobs = {};
  const JOBS = { police: 'shield', ambulance: 'medic', mechanic: 'wrench', taxi: 'taxi', fisher: 'boat', courier: 'box', cardealer: 'car' };
  const jobIcon = (id) => [JOBS[id] ?? 'briefcase'];
  function jobMine(ctx) {
    return { title: ctx.lang('app'), body(el, api) {
      const j = OS.state.job, [i] = jobIcon(j.name);
      jobs.card.into(part(el), api, (d, into) => {
        const can = d.duty?.duty, on = j.duty;
        const flip = once(async () => { const want = !on; const r = await ctx.ask('duty', { on: want }); if (!r.ok) return say(ctx, r); OS.state.job.duty = want; OS.sound('tap'); api.update(); });
        add(into, h('div', { class: `cy-job ${on ? 'on' : ''}`, 'data-job': j.name }, h('div', { class: 'cy-job-top' }, h('span', { class: 'cy-job-ic' }, icon(i)), h('div', {}, h('b', { dir: 'auto' }, j.label), h('span', { dir: 'auto' }, j.grade))),
          can ? h('button', { class: 'cy-duty', role: 'switch', 'aria-checked': String(!!on), 'aria-label': ctx.lang('duty'), onclick: flip, disabled: !d.duty.anywhere, 'data-k': 'duty', 'data-first': '' }, h('i', {}, icon(on ? 'check' : 'clock')), h('span', {}, ctx.lang(on ? 'on' : 'off'))) : null),
          can && !d.duty.anywhere ? note(ctx.lang('duty.place'), 'mid') : null,
          h('div', { class: 'cy-tariff' }, d.pay !== undefined ? h('div', {}, h('b', { class: 'num' }, money(d.pay)), h('span', {}, ctx.lang('pay'))) : null, can ? h('div', {}, h('b', { class: 'num' }, String(d.mates)), h('span', {}, ctx.lang(d.mates === 1 ? 'mate' : 'mates'))) : null, h('div', {}, h('b', { class: 'num' }, String((j.level ?? 0) + 1)), h('span', {}, ctx.lang('level')))));
        const near = arr(jobs.near.data);
        add(into, K.list([OS.state.has.jobcenter && { icon: 'search', title: ctx.lang('find'), sub: ctx.lang('find.sub'), run: () => ctx.push(jobFind(ctx)), k: 'find' }, OS.state.has.jobcenter && j.boss && { icon: 'people', title: ctx.lang('team'), sub: ctx.lang('team.sub'), badge: arr(d.company?.list).filter((a) => !a.accepted).length, run: () => ctx.push(jobTeam(ctx)), k: 'team' },
          OS.state.has.bills && d.pay !== undefined && { icon: 'bill', title: OS.appName('bills'), sub: ctx.lang('bills.sub'), run: () => OS.go('bills', { tab: 'wrote' }), k: 'bills' }, near[0] && { icon: 'pin', title: near[0].name, sub: ctx.lang('center'), right: far(near[0].away), chevron: true, run: () => way(ctx, near[0]), k: 'center' }]));
      }, 3);
      if (!jobs.near.data && OS.state.has.jobcenter) jobs.near.pull().then((r) => { if (r.ok && api.el.isConnected) api.update(); });
    } };
  }
  const TONE = { hiring: 'ok', public: 'ok', closed: '', noBoss: '' };
  function jobFind(ctx) {
    return { title: ctx.lang('find'), body(el, api) {
      jobs.list.into(part(el), api, (d, into) => {
        const list = arr(d.list), group = (title, items) => items.length && add(into, h('section', {}, head(title), h('div', { class: 'cy-stack tight' }, ...items.map((j) => { const [i] = jobIcon(j.id); return h('button', { class: 'card cy-offer', onclick: () => offer(ctx, j), 'data-k': `j-${j.id}` }, h('span', { class: 'row-ic' }, icon(i)), h('div', {}, h('b', { dir: 'auto' }, j.label), h('span', { dir: 'auto' }, j.about ?? '')), h('div', { class: 'cy-offer-r' }, j.pay !== undefined ? h('b', { class: 'num' }, money(j.pay)) : null, j.mine ? K.pill(ctx.lang('yours')) : j.asked ? K.pill(ctx.lang(j.asked), j.asked === 'accepted' ? 'ok' : 'warn') : K.pill(ctx.lang(`s.${j.state}`), TONE[j.state]))); }))));
        if (!list.length) return void add(into, K.empty('briefcase', ctx.lang('none')));
        group(ctx.lang('answers'), list.filter((j) => j.asked && !j.mine)); group(ctx.lang('publics'), list.filter((j) => j.state === 'public' && !j.asked)); group(ctx.lang('companies'), list.filter((j) => j.state !== 'public' && !j.asked));
        add(into, note(ctx.lang('person'), 'mid'));
      }, 6);
    } };
  }
  function offer(ctx, j) {
    const [i] = jobIcon(j.id), near = arr(jobs.near.data)[0];
    OS.sheet({ title: j.label, body: (el, api) => add(el, h('div', { class: 'cy-paper' }, h('span', { class: 'cy-mark big' }, icon(i)), j.pay !== undefined && h('span', { class: 'cy-big num' }, money(j.pay)), j.pay !== undefined && h('small', {}, ctx.lang('pay')), j.about && h('p', { dir: 'auto' }, j.about)),
      h('p', { class: 'cy-say' }, ctx.lang(j.mine ? 'is.mine' : j.asked ? `is.${j.asked}` : `is.${j.state}`)), near && !j.mine && (j.asked || j.state !== 'closed' && j.state !== 'noBoss') ? K.button(ctx.lang('go.center', { far: far(near.away) }), () => { api.close(); way(ctx, near); }, { kind: 'main', wide: true, icon: 'route', k: 'go' }) : null) });
  }
  function jobTeam(ctx) {
    return { title: ctx.lang('team'), body(el, api) {
      jobs.co.into(part(el), api, (d, into) => {
        const list = arr(d.list);
        add(into, K.list([K.switchRow({ icon: 'people', title: ctx.lang(d.hiring ? 'hiring' : 'nothiring'), sub: ctx.lang('hiring.sub'), on: d.hiring, change: async (v, undo) => { const r = await ctx.ask('set', { hiring: v }); if (!r.ok) { undo(); say(ctx, r); } jobs.co.pull(); } }),
          { icon: 'edit', title: ctx.lang('line'), sub: d.line || ctx.lang('line.none'), lines: 2, k: 'line', run: () => OS.prompt({ title: ctx.lang('line'), text: ctx.lang('line.sub'), value: d.line ?? '', max: d.length, type: 'long', rows: 4, empty: true, yes: OS.say('save') }).then(async (t) => { if (t === null) return; const r = await ctx.ask('set', { line: t }); if (!r.ok) return say(ctx, r); OS.toast(ctx.lang('line.ok'), 'ok'); jobs.co.pull(); jobs.list.pull(); }) }]),
          h('section', {}, head(ctx.lang('asks')), list.length ? h('div', { class: 'cy-stack tight' }, ...list.map((a) => h('button', { class: 'card cy-apply', onclick: () => applicant(ctx, d, a), 'data-k': `a-${a.id}` }, face(a.name, { size: 46 }), h('div', {}, h('span', { class: 'cy-bill-top' }, h('b', { dir: 'auto' }, a.name), h('small', {}, OS.ago(a.at))), h('span', { class: 'two', dir: 'auto' }, a.text), a.accepted ? K.pill(ctx.lang('told'), 'ok') : null)))) : h('div', { class: 'cy-none' }, icon('people'), h('span', {}, ctx.lang('asks.none')))));
      }, 4);
    } };
  }
  function applicant(ctx, d, a) {
    OS.sheet({ title: ctx.lang('ask1'), body(el, api) {
      const answer = (yes) => once(async () => {
        if (!yes && !(await OS.confirm({ title: ctx.lang('refuse.sure', { name: a.name }), yes: ctx.lang('refuse'), danger: true }))) return;
        const r = await ctx.ask('answer', { id: a.id, yes }); api.close(); jobs.co.pull();
        if (!r.ok) return say(ctx, r); OS.toast(ctx.lang(yes ? 'hired' : 'refused', { name: a.name }), 'ok');
      });
      add(el, h('div', { class: 'cy-paper' }, face(a.name, { size: 72 }), h('b', { class: 'cy-who', dir: 'auto' }, a.name), h('small', {}, OS.time(a.at, { day: 'numeric', month: 'long', hour: '2-digit', minute: '2-digit' }))), h('p', { class: 'cy-say left', dir: 'auto' }, a.text), a.accepted ? note(ctx.lang('told.sub'), 'mid') : null,
        h('div', { class: 'cy-two' }, K.button(ctx.lang('refuse'), answer(false), { kind: 'danger', k: 'no' }), a.accepted || !d.grade ? null : K.button(ctx.lang('hire', { grade: d.grade }), answer(true), { kind: 'main', k: 'yes' })));
    } });
  }
  OS.app({
    id: 'jobs', icon: 'briefcase', group: 'city', when: (state) => !!(state.has.jobs || state.has.jobcenter),
    words: words({
      app: 'Work', mine: 'My job', find: 'Find work', team: 'My company', 'team.sub': 'Hiring and applications', duty: 'On duty', on: 'On duty', off: 'Off duty', 'duty.place': 'You go on duty at your workplace.', pay: 'per paycheck', mates: 'colleagues on duty', mate: 'colleague on duty', level: 'your grade', 'find.sub': 'Every job in the city, and what it pays', 'bills.sub': 'What you billed, and what is still open', center: 'Job center',
      publics: 'Start right away', companies: 'Companies', answers: 'Your applications', none: 'No jobs listed', person: 'Applying, starting and leaving a job is done in person at a job center.', yours: 'Yours', waiting: 'Applied', accepted: 'Accepted', 's.public': 'Open to all', 's.hiring': 'Hiring', 's.closed': 'Not hiring', 's.noBoss': 'No boss yet',
      'is.mine': 'This is your job.', 'is.waiting': 'You applied. They haven’t answered yet.', 'is.accepted': 'They want you! Start at a job center.', 'is.public': 'Anyone can take it, at a job center.', 'is.hiring': 'They are hiring. Apply in person at a job center.', 'is.closed': 'They aren’t hiring right now.', 'is.noBoss': 'Nobody runs it yet.', 'go.center': 'Way to the job center  ·  {far}',
      hiring: 'We are hiring', nothiring: 'We are not hiring', 'hiring.sub': 'Shown at every job center', line: 'What people read about you', 'line.none': 'Nothing yet', 'line.sub': 'One or two sentences, at every job center.', 'line.ok': 'Changed', asks: 'Applications', 'asks.none': 'Nobody has applied yet.', ask1: 'Application', refuse: 'Refuse', 'refuse.sure': 'Refuse {name}?', hire: 'Hire as {grade}', hired: '{name} was told', refused: '{name} was refused', told: 'Accepted', 'told.sub': 'They start when they come to a job center.', 'why.place': 'That is done at your workplace.',
    }, {
      app: 'Travail', mine: 'Mon métier', find: 'Trouver', team: 'Mon entreprise', 'team.sub': 'Embauche et candidatures', duty: 'En service', on: 'En service', off: 'Hors service', 'duty.place': 'On prend son service sur son lieu de travail.', pay: 'par paie', mates: 'collègues en service', mate: 'collègue en service', level: 'votre grade', 'find.sub': 'Tous les métiers de la ville, et leur paie', 'bills.sub': 'Vos factures, et ce qui reste dû', center: 'Pôle emploi',
      publics: 'Commencer tout de suite', companies: 'Entreprises', answers: 'Vos candidatures', none: 'Aucun métier', person: 'Postuler, commencer ou quitter un travail se fait sur place, au pôle emploi.', yours: 'Le vôtre', waiting: 'Postulé', accepted: 'Accepté', 's.public': 'Ouvert à tous', 's.hiring': 'Recrute', 's.closed': 'Ne recrute pas', 's.noBoss': 'Sans patron',
      'is.mine': 'C’est votre métier.', 'is.waiting': 'Vous avez postulé. Pas encore de réponse.', 'is.accepted': 'Vous êtes pris ! Commencez au pôle emploi.', 'is.public': 'Ouvert à tout le monde, au pôle emploi.', 'is.hiring': 'L’entreprise recrute. Postulez sur place, au pôle emploi.', 'is.closed': 'L’entreprise ne recrute pas pour l’instant.', 'is.noBoss': 'Personne ne la dirige encore.', 'go.center': 'Vers le pôle emploi  ·  {far}',
      hiring: 'Nous recrutons', nothiring: 'Nous ne recrutons pas', 'hiring.sub': 'Affiché dans chaque pôle emploi', line: 'Ce que les gens lisent sur vous', 'line.none': 'Rien pour l’instant', 'line.sub': 'Une ou deux phrases, dans chaque pôle emploi.', 'line.ok': 'C’est changé', asks: 'Candidatures', 'asks.none': 'Personne n’a encore postulé.', ask1: 'Candidature', refuse: 'Refuser', 'refuse.sure': 'Refuser {name} ?', hire: 'Embaucher : {grade}', hired: '{name} est prévenu', refused: '{name} est refusé', told: 'Accepté', 'told.sub': 'Le travail commence à son passage au pôle emploi.', 'why.place': 'Ça se fait sur votre lieu de travail.',
    }),
    open(ctx, params, fresh) {
      const to = () => { if (params?.tab === 'find') ctx.push(jobFind(ctx)); else if (params?.tab === 'team' && OS.state.job.boss) ctx.push(jobTeam(ctx)); };
      if (!fresh) return to();
      jobs.card = source(ctx, 'card'); jobs.list = source(ctx, 'list'); jobs.near = source(ctx, 'centers'); jobs.co = source(ctx, 'company');
      const top = ctx.push(jobMine(ctx)); to();
      const key = () => { const j = OS.state.job; return `${j.name}/${j.level}/${j.duty}`; };
      let was = key();
      ctx.watch('state', () => { const now = key(); if (now === was) return; if (now.split('/')[0] !== was.split('/')[0]) jobs.co = source(ctx, 'company'); was = now; if (top.el.isConnected) top.update(); jobs.card.pull(); });
    },
    detail(ctx) { if (OS.state.has.jobcenter) ctx.push(jobFind(ctx)); },
    show() { jobs.card?.pull(); }, close() { jobs.card = jobs.list = jobs.near = jobs.co = null; },
  });

  // ================================================================== sos
  const sos = {};
  const HELP = { law: ['shield'], medical: ['medic'], mechanic: ['wrench'] };
  const SERVICE = { medic: 'medical', medics: 'medical', medical: 'medical', police: 'law', law: 'law', mechanic: 'mechanic' };
  // Held for a second: the button fills. With keys or a controller a question takes its place.
  function holdButton(ctx, label, send) {
    const fill = h('i', { class: 'cy-hold-fill' }), b = h('button', { class: 'cy-hold', 'data-k': 'hold', 'aria-label': label }, fill, h('span', {}, icon('siren'), h('b', {}, label)));
    let t = 0;
    const stop = () => { if (!t) return; clearTimeout(t); t = 0; b.classList.remove('held'); OS.move(fill, { transform: 'scaleX(0)', opacity: '0' }, { ms: 260 }); };
    b.addEventListener('pointerdown', (e) => { if (e.button || b.disabled || t) return; b.classList.add('held'); OS.move(fill, { transform: 'scaleX(1)', opacity: '1' }, { from: { transform: 'scaleX(0)', opacity: '1' }, ms: 1000, ease: 'linear' }); t = setTimeout(() => { stop(); send(); }, 1000); });
    for (const n of ['pointerup', 'pointercancel', 'pointerleave']) b.addEventListener(n, () => { if (t) { stop(); OS.toast(ctx.lang('hold.more')); } });
    b.addEventListener('click', async (e) => { if (e.detail) return; if (await OS.confirm({ title: ctx.lang('sure'), text: ctx.lang('place'), yes: ctx.lang('yes'), danger: true })) send(); });
    return b;
  }
  function sosAsk(ctx, d, into, api) {
    const to = arr(d.to).filter((k) => HELP[k]);
    if (sos.to) for (const k of sos.to) if (!to.includes(k)) sos.to.delete(k);
    if (!sos.to) sos.to = new Set(to.includes('medical') ? ['medical'] : to.slice(0, 1));
    if (sos.sent && OS.now() - sos.sent.at < 600) {
      add(into, h('div', { class: 'card pad' }, done(ctx.lang('sent'), ctx.lang('sent.sub', { who: sos.sent.to.map((k) => ctx.lang(k)).join(', ') })), h('div', { class: 'cy-gap' }), K.button(ctx.lang('again'), () => { sos.sent = null; api.update(); }, { wide: true, k: 'again' })));
      return;
    }
    const cards = h('div', { class: 'cy-helps' }), tell = note('', 'mid'), ready = () => { hold.disabled = !sos.to.size || !sos.text.trim(); tell.textContent = ctx.lang(!sos.to.size ? 'hold.who' : hold.disabled ? 'hold.what' : 'hold.note'); };
    const drawCards = () => { cards.replaceChildren(...to.map((k) => { const [i] = HELP[k]; return h('button', { 'aria-pressed': String(sos.to.has(k)), 'data-k': `to-${k}`, onclick: () => { if (sos.to.has(k)) sos.to.delete(k); else sos.to.add(k); drawCards(); ready(); OS.focus?.keep(); } }, h('i', {}, icon(i)), h('span', {}, ctx.lang(k)), h('em', { class: 'cy-tick' }, icon('check'))); })); };
    const f = K.field({ type: 'long', rows: 3, max: d.length, placeholder: ctx.lang('ex'), value: sos.text ??= '', k: 'text', change: (t) => { sos.text = t; ready(); } });
    const quick = h('div', { class: 'cy-chips' }, ...['hurt', 'rob', 'crash', 'broke'].map((q) => chip(ctx.lang(`q.${q}`), false, () => { sos.text = [...`${sos.text.trim()} ${ctx.lang(`q.${q}`)}.`.trim()].slice(0, d.length).join(''); f.value = sos.text; ready(); })));
    const hold = holdButton(ctx, ctx.lang('hold'), once(async () => {
      if (!sos.to?.size || !sos.text.trim() || sos.busy) return;
      sos.busy = true; const r = await ctx.ask('call', { to: [...sos.to], text: sos.text.trim() }); sos.busy = false;
      if (!r.ok) return say(ctx, r);
      OS.sound('sent'); sos.sent = { at: OS.now(), to: [...sos.to] }; sos.text = ''; api.update();
    }));
    add(into, cols([cards, h('div', { class: 'cy-write' }, f), quick], [hold, h('div', { class: 'cy-place' }, icon('pin'), h('span', {}, ctx.lang('place'))), tell], 'sos'));
    drawCards(); ready();
  }
  function callCard(ctx, c) {
    const kind = c.kind === 'down' || c.kind === 'medical' ? HELP.medical : c.kind === 'heist' ? ['alert'] : ['siren'], going = arr(c.going);
    const act_ = (act__) => once(async () => { const r = await ctx.ask('act', { id: c.id, act: act__ }); if (!r.ok) say(ctx, r); else if (act__ === 'route') OS.toast(ctx.lang('routed'), 'ok'); sos.calls.pull(); });
    return h('article', { class: `card cy-call${c.mine ? ' mine' : ''}` }, h('header', {}, h('span', { class: 'row-ic' }, icon(kind[0])), h('div', {}, h('b', { dir: 'auto' }, c.title), h('span', { dir: 'auto' }, [c.from, c.place, OS.ago(OS.now() - c.since)].filter(Boolean).join('  ·  '))), h('b', { class: 'num' }, far(c.away))),
      c.text && h('p', { dir: 'auto' }, c.text), h('div', { class: 'cy-goers' }, icon('people'), h('span', { dir: 'auto' }, going.length ? going.join(', ') : ctx.lang('alone'))),
      h('footer', {}, K.button(ctx.lang(c.mine ? 'stop' : 'go'), act_(c.mine ? 'stop' : 'go'), { kind: c.mine ? 'danger' : 'main', k: `go-${c.id}` }), K.button(ctx.lang('route'), act_('route'), { icon: 'route', k: `route-${c.id}` }), c.number ? K.iconButton('phone', ctx.lang('back'), () => OS.go('phone', { call: c.number }), { kind: 'cy-callback' }) : null));
  }
  OS.app({
    id: 'sos', split: false, icon: 'siren', group: 'city', when: has('jobs'),
    words: words({
      app: 'SOS', ask: 'Get help', calls: 'Calls', law: 'Police', medical: 'Medics', mechanic: 'Mechanic', ex: 'What happened? What do you need?', 'q.hurt': 'Somebody is hurt', 'q.rob': 'A robbery', 'q.crash': 'A crash', 'q.broke': 'My car broke down', place: 'Your place goes along, so they find you.', hold: 'Hold to send', 'hold.more': 'Hold it for a second', 'hold.note': 'Only for people who really need help.', 'hold.what': 'Write or choose what happened first.', 'hold.who': 'Choose who should come.', sure: 'Send this call for help?', yes: 'Send', sent: 'Your call went out', 'sent.sub': '{who}: they know where you are. Stay there if you can.', again: 'Write another one',
      none: 'No open calls', 'none.sub': 'New calls show up here at once.', off: 'You are off duty', 'off.sub': 'Go on duty to see the calls.', duty: 'To my job', alone: 'Nobody is going yet', go: 'Respond', stop: 'Stop responding', route: 'Route', routed: 'The route is on your map', back: 'Call them back',
    }, {
      app: 'SOS', ask: 'À l’aide', calls: 'Appels', law: 'Police', medical: 'Secours', mechanic: 'Dépanneur', ex: 'Que se passe-t-il ? De quoi avez-vous besoin ?', 'q.hurt': 'Quelqu’un est blessé', 'q.rob': 'Un vol', 'q.crash': 'Un accident', 'q.broke': 'Ma voiture est en panne', place: 'Votre position est envoyée, pour qu’on vous trouve.', hold: 'Maintenir pour envoyer', 'hold.more': 'Maintenez une seconde', 'hold.what': 'Écrivez ou choisissez d’abord ce qui se passe.', 'hold.who': 'Choisissez qui doit venir.', 'hold.note': 'Seulement pour qui a vraiment besoin d’aide.', sure: 'Envoyer cet appel à l’aide ?', yes: 'Envoyer', sent: 'Votre appel est parti', 'sent.sub': '{who} : on sait où vous êtes. Restez-y si vous pouvez.', again: 'En écrire un autre',
      none: 'Aucun appel ouvert', 'none.sub': 'Les nouveaux appels arrivent ici tout de suite.', off: 'Vous n’êtes pas en service', 'off.sub': 'Prenez votre service pour voir les appels.', duty: 'Vers mon métier', alone: 'Personne n’y va encore', go: 'J’y vais', stop: 'Ne plus y aller', route: 'Itinéraire', routed: 'L’itinéraire est sur votre carte', back: 'Rappeler',
    }),
    open(ctx, params, fresh) {
      if (params?.x !== undefined && params?.x !== null) way(ctx, params);
      const service = SERVICE[params?.service] ?? null;
      if (!fresh) { if (service) sos.choose(service); return; }
      sos.help = source(ctx, 'help'); sos.calls = source(ctx, 'calls'); sos.text = ''; sos.to = service && new Set([service]);
      let tab = service ? 'ask' : null, top;
      sos.choose = (one) => { tab = 'ask'; sos.to = new Set([one]); sos.sent = null; top.update(); };
      top = ctx.push({ title: ctx.lang('app'), body(el, api) {
        sos.help.into(part(el), api, (d, into) => {
          const at = d.desk ? tab ?? (OS.state.job.duty ? 'calls' : 'ask') : 'ask';
          if (d.desk) add(into, K.segment([{ id: 'calls', label: ctx.lang('calls') }, { id: 'ask', label: ctx.lang('ask') }], at, (id) => { tab = id; api.update(); }));
          if (at === 'ask') return sosAsk(ctx, d, into, api);
          sos.calls.into(into.appendChild(stack()), api, (c, box) => {
            const list = arr(c.list);
            if (!c.duty) return void add(box, K.empty('clock', ctx.lang('off'), ctx.lang('off.sub'), K.button(ctx.lang('duty'), () => OS.go('jobs'), { kind: 'tint' })));
            if (!list.length) return void add(box, K.empty('shield', ctx.lang('none'), ctx.lang('none.sub')));
            add(box, h('div', { class: 'cy-wall two' }, ...list.map((x) => callCard(ctx, x))));
          }, 3);
        }, 3);
      } });
      const again = () => { if (sos.help.data?.desk) sos.calls.pull(); };
      ctx.on('changed', again);
      let was = `${OS.state.job.name}/${OS.state.job.duty}`;
      ctx.watch('state', () => { const now = `${OS.state.job.name}/${OS.state.job.duty}`; if (now !== was) { was = now; sos.help.pull().then(again); } });
    },
    show() { if (sos.help?.data?.desk) sos.calls.pull(); }, close() { sos.help = sos.calls = sos.to = null; sos.text = ''; },
  });

  // ================================================================== identity
  const LOOKS = { id: 'id', driver: 'car', weapon: 'shield' };
  function paper(p) {
    const [name, ...rest] = arr(p.fields).map(arr);
    return h('div', { class: `cy-id ${LOOKS[p.kind] ? p.kind : 'id'}` }, h('header', {}, h('div', {}, h('span', {}, p.issuer), h('b', {}, p.title)), icon(LOOKS[p.kind] ?? 'id')), h('div', { class: 'cy-id-body' }, face(name?.[1], { size: 84 }), h('div', { class: 'cy-id-name' }, h('span', {}, name?.[0]), h('b', { dir: 'auto' }, name?.[1]))),
      h('div', { class: 'cy-id-grid' }, ...rest.map(([k, v]) => h('div', {}, h('span', {}, k), h('b', { dir: 'auto' }, v)))), h('code', { 'aria-hidden': 'true' }, p.code));
  }
  function showCard(ctx) {
    let list = null;
    OS.sheet({ title: ctx.lang('show'), body(el, api) {
      add(el, note(ctx.lang('show.sub')), list ? people(ctx, list, null, once(async (p) => { const r = await ctx.ask('show', { to: p.id }); if (!r.ok) return say(ctx, r); OS.sound('sent'); OS.toast(ctx.lang('showed', { name: p.name }), 'ok'); api.close(); }), ctx.lang('nobody')) : K.skeleton(2), K.button(ctx.lang('again'), () => look(), { icon: 'refresh', wide: true, k: 'again' }));
      function look() { ctx.ask('people').then((r) => { list = r.ok ? arr(r.data) : list ?? []; if (el.isConnected) api.update(); }); }
      if (!list) look();
    } });
  }
  OS.app({
    id: 'identity', split: false, icon: 'id', group: 'city', when: has('id'),
    words: words({ app: 'Identity', show: 'Show it', 'show.sub': 'Who stands beside you sees your ID card and your licences for a moment.', nobody: 'Nobody stands beside you.', again: 'Look again', showed: '{name} sees your card', number: 'Your number', licences: 'Licences', none: 'No licences yet', 'none.sub': 'Driving and weapon licences show up here when you get them.', copy: 'Share my number' },
      { app: 'Identité', show: 'La montrer', 'show.sub': 'La personne à côté de vous voit votre carte et vos permis un moment.', nobody: 'Il n’y a personne à côté de vous.', again: 'Chercher encore', showed: '{name} voit votre carte', number: 'Votre numéro', licences: 'Permis', none: 'Pas encore de permis', 'none.sub': 'Permis de conduire et de port d’arme s’affichent ici quand vous les obtenez.', copy: 'Partager mon numéro' }),
    open(ctx, params, fresh) {
      if (!fresh) return;
      const src = (ctx.src = source(ctx, 'card'));
      ctx.push({ title: ctx.lang('app'), body(el, api) {
        src.into(part(el), api, (d, into) => {
          const [card, ...more] = arr(d.papers);
          add(into, cols([paper(card), K.button(ctx.lang('show'), () => showCard(ctx), { kind: 'main', wide: true, icon: 'people', k: 'show' }), K.list([{ icon: 'phone', title: ctx.lang('number'), right: h('b', { class: 'cy-num num' }, spaced(OS.state.me.number)) }])],
            [h('section', {}, head(ctx.lang('licences')), more.length ? stack(...more.map(paper)) : h('div', { class: 'cy-none' }, icon('id'), h('span', {}, h('b', {}, ctx.lang('none')), ctx.lang('none.sub'))))]));
        }, 4);
      } });
    },
    show(ctx) { ctx.src?.pull(); },
  });

  // ================================================================== radio
  const radio = {};
  OS.app({
    id: 'radio', split: false, icon: 'radio', group: 'talk', when: has('radio'),
    words: words({ app: 'Radio', off: 'Off', live: 'On the air', silent: 'Not tuned in', tune: 'Tune in', turnoff: 'Turn off', ex: '98.5', presets: 'Your channels', add: 'Keep this channel', 'presets.none': 'Tune in, then keep the channel here.', name: 'Name of the channel', gone: 'Removed', kept: 'Channel kept', bands: 'Reserved for you', say: 'Say something', 'say.sub': 'Everyone on this channel reads it. People close by hear you.', said: 'Said', range: '{min} to {max}', none: 'You carry no radio', 'none.sub': 'Shops sell them. With one in your pockets you tune in here.', remove: 'Remove {name}?' },
      { app: 'Radio', off: 'Éteinte', live: 'À l’antenne', silent: 'Sans fréquence', tune: 'Écouter', turnoff: 'Éteindre', ex: '98.5', presets: 'Vos canaux', add: 'Garder ce canal', 'presets.none': 'Réglez une fréquence, puis gardez-la ici.', name: 'Nom du canal', gone: 'Retiré', kept: 'Canal gardé', bands: 'Réservé pour vous', say: 'Parler', 'say.sub': 'Tout le canal le lit. Les gens proches vous entendent.', said: 'Dit', range: '{min} à {max}', none: 'Vous n’avez pas de radio', 'none.sub': 'Les magasins en vendent. Avec une radio en poche, vous la réglez ici.', remove: 'Retirer {name} ?' }),
    open(ctx, params, fresh) {
      if (!fresh) return;
      const src = (radio.src = source(ctx, 'status'));
      const tune = async (to) => { const r = await ctx.ask('tune', { to }); if (!r.ok) return say(ctx, r); OS.sound('tap'); await src.pull(); };
      ctx.push({ title: ctx.lang('app'), body(el, api) {
        src.into(part(el), api, (d, into) => {
          if (!d.has) return void add(into, K.empty('radio', ctx.lang('none'), ctx.lang('none.sub')));
          const on = d.on, list = arr(ctx.kept('presets', []));
          const f = K.field({ placeholder: ctx.lang('ex'), max: 6, k: 'freq', enter: (t) => t.trim() && tune(t.trim()) });
          const left = [], right = [];
          left.push(h('div', { class: `cy-radio${on ? ' on' : ''}` }, h('span', {}, ctx.lang(on ? 'live' : 'silent')), h('b', { class: 'num' }, on ?? '– – –'), h('div', { class: 'cy-dial', 'aria-hidden': 'true' }, ...Array.from({ length: 41 }, (_, i) => h('i', { class: i % 5 ? '' : 'l' })), h('em', { style: { '--at': on ? Math.min(1, Math.log(Number(on) + 1) / Math.log(Number(d.max) + 1)) : 0 } }))),
            h('div', { class: 'cy-tune' }, f, K.button(ctx.lang('tune'), once(async () => { if (f.value.trim()) await tune(f.value.trim()); }), { kind: 'tint', k: 'tune' })), note(ctx.lang('range', { min: d.min, max: d.max }), 'mid'));
          if (on) left.push(h('div', { class: 'cy-two' }, K.button(ctx.lang('say'), () => OS.prompt({ title: `${on}`, text: ctx.lang('say.sub'), max: d.length, yes: OS.say('send') }).then(async (t) => { if (!t) return; const r = await ctx.ask('say', { text: t }); if (!r.ok) say(ctx, r); else OS.toast(ctx.lang('said'), 'ok'); }), { kind: 'main', icon: 'mic', k: 'say' }), K.button(ctx.lang('turnoff'), once(() => tune('off')), { k: 'off' })));
          const mine = arr(d.bands).map((b) => ({ freq: b.from, name: `${b.from} – ${b.to}` }));
          if (mine.length) right.push(h('section', {}, head(ctx.lang('bands')), h('div', { class: 'cy-chips' }, ...mine.map((b) => chip(b.name, false, () => tune(b.freq), 'shield')))));
          right.push(h('section', {}, head(ctx.lang('presets')), list.length ? K.list(list.map((p) => ({ lead: h('span', { class: `cy-freq num${p.freq === on ? ' on' : ''}` }, p.freq), title: p.name, k: `ch-${p.freq}`, chevron: false, right: K.iconButton('trash', ctx.lang('gone'), async (e) => { e.stopPropagation(); if (!(await OS.confirm({ title: ctx.lang('remove', { name: p.name }), danger: true, yes: OS.say('delete') }))) return; ctx.keep('presets', list.filter((x) => x.freq !== p.freq)); api.update(); }, { kind: 'round' }) })).map((o, i) => { const e = K.row(o); e.classList.add('cy-press'); e.querySelector('.row-mid').replaceWith(h('button', { class: 'row-mid', 'data-k': `ch-${i}`, onclick: () => tune(list[i].freq) }, h('span', { class: 'row-t', dir: 'auto' }, list[i].name))); return e; })) : note(ctx.lang('presets.none'))));
          if (on && !list.some((p) => p.freq === on) && list.length < 12) right.push(K.button(ctx.lang('add'), () => OS.prompt({ title: ctx.lang('name'), value: '', placeholder: on, max: 24, empty: true }).then((t) => { if (t === null) return; ctx.keep('presets', [...list, { freq: on, name: t || on }]); api.update(); }), { icon: 'plus', wide: true, k: 'add' }));
          add(into, cols(left, right));
        }, 3);
      } });
    },
    show() { radio.src?.pull(); }, close() { radio.src = null; },
  });
}
