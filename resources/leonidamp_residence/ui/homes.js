// The card at a door and the page of a home. Nothing is decided here: what is pressed goes to the server, and what it
// answers is drawn.
//
// To the page:    {action: "open", mode: "home", id, tab, entry}, then {action: "card", card} or {action: "refused", text}
// From the page:  act {action, args}, people {}, show {place}, way {}, look {}, turn {x, y}, seen {}, decorate {}, again {}, staff {}, close {}
//
// card: as residence-contract.md has it, and what this game knows itself: plan {inside, doors, places, me}, far {storage: 12.4},
//       view (the inside may be looked at), police, inside, decorate.
'use strict';
(() => {
  const { root, h, icon, str, list, w, money, date, name, plate, ask, button, put, mark, swap, confirm, told, called, span } = Kit;
  const RIGHTS = ['storage', 'garage', 'decorate'], ICON = { storage: 'box', garage: 'car', decorate: 'sofa' };
  const TABS = { overview: 'home', keys: 'key', places: 'box', garage: 'car', money: 'money' };
  let id = 0, card = null, entry = {}, why = '', tab = 'overview', people = null, weeks = 1, wide = null, sent = '', looking = false, diary = null, want = '';

  const mine = () => card && (card.own || card.mine === 'key');
  const tabs = () => Object.keys(TABS).filter((t) => (t === 'keys' || t === 'money' ? card.own : t !== 'garage' || ((has('garage') || entry.kind === 'garage') && (card.own || card.rights?.garage))));
  const has = (what) => (card.has ? card.has[what] === true : !!card.plan?.places?.[what]);
  const where = () => [w(entry.kind in Kit.KIND ? entry.kind : 'house'), str(entry.area)].filter(Boolean);
  const STATE = { closed: ['closed', ''], free: ['free', 'ok'], owned: ['owned', ''], rented: ['rented', ''] };

  async function act(action, args = {}) {
    const r = await ask('act', { id, action, args });
    if (r.ok) told(str(r.value?.text ?? r.text) || w(`did_${action}`)); else told(r.text, true);
    return r;
  }

  // ---------------------------------------------------------------- the card at the door

  const rents = (n) => { const d = Number(entry.days) || 7; return d === 7 ? w(n === 1 ? 'oneWeek' : 'weeks', { n }) : w('days', { n: n * d }); };
  function offers(e) {
    const p = Number(e.price) || 0, r = Number(e.rent) || 0;
    if (e.state !== 'free' || (!p && !r)) return null;
    return h('div', { class: 'prices', 'data-in': true },
      p > 0 && h('div', {}, h('span', { class: 'eyebrow' }, w('toBuy')), h('strong', { class: 'display' }, money(p))),
      r > 0 && h('div', {}, h('span', { class: 'eyebrow' }, w('toRent')), h('strong', { class: 'display' }, money(r)), h('small', {}, span(e.days))));
  }
  function features(c) {
    const m = Math.round(Kit.floor(c.plan?.inside)), doors = Number(c.doorCount) || list(c.plan?.doors).filter((d) => !d.with).length;
    const all = [m > 0 && ['area', w('ground', { n: m })], doors > 0 && ['door', w(doors === 1 ? 'oneDoor' : 'doors', { n: doors })],
      ...['storage', 'wardrobe', 'garage', 'wake'].filter((k) => (c.has ? c.has[k] === true : c.plan?.places?.[k])).map((k) => [Kit.PLACE_ICONS[k], k === 'garage' && c.spaces > 0 ? w(c.spaces === 1 ? 'oneSpace' : 'spaces', { n: c.spaces }) : k === 'storage' && c.storage?.slots ? w('storageSize', { n: c.storage.slots }) : w(k)])].filter(Boolean);
    return all.length ? h('ul', { class: 'has', 'data-in': true }, all.map(([i, text]) => h('li', {}, icon(i), h('span', {}, text)))) : null;
  }
  // Also what staff see of a home they make: `c` is a card, `e` its entry.
  function face(c, e, foot) {
    const [key, cls] = STATE[e.state] ?? STATE.closed, whose = e.state === 'owned' || e.state === 'rented';
    const out = [
      h('header', {}, h('p', { class: 'eyebrow' }, h('span', {}, w(e.kind in Kit.KIND ? e.kind : 'house')), e.area && name(e.area, 'span', { class: 'area' }), h('span', { class: `state ${cls}` }, w(key))), plate(called(e))),
      h('div', { class: 'map', 'data-in': true }, Kit.plan({ ...c.plan })),
      whose && h('p', { class: 'whose', 'data-in': true }, icon('person'), h('span', {}, c.ownerName ? h('small', {}, w(e.state === 'rented' ? 'rentedBy' : 'ownedBy')) : w('someone'), c.ownerName && name(c.ownerName, 'b'))),
      offers(e), features(c), foot];
    return out.filter(Boolean);
  }
  Kit.face = face;

  function buy() {
    confirm({ title: w('buyTitle'), text: w('buyText', { home: called(entry) }), yes: w('buyYes', { price: money(entry.price) }), rows: sums(entry.price), blocked: short(entry.price), run: () => act('buy', { expected: entry.price }) });
  }
  function rent() {
    confirm({ title: w('rentTitle'), text: w('rentText', { home: called(entry), often: Kit.often(entry.days) }), yes: w('rentYes', { price: money(entry.rent) }), rows: sums(entry.rent, 'firstWeek'), blocked: short(entry.rent), run: () => act('rent', { expected: entry.rent }) });
  }
  const short = (price) => Number(card.bank) < price;
  function sums(price, key = 'price') {
    const bank = Number(card.bank), left = bank - price;
    return [[w(key), money(price)], Number.isFinite(bank) && [w('account'), money(bank)], Number.isFinite(bank) && [w(left < 0 ? 'missing' : 'after'), money(Math.abs(left)), left < 0 ? 'bad' : 'sum']];
  }
  async function look() {
    const r = await ask('look');
    if (!r.ok) return told(r.text, true);
    looking = true;
    root.querySelector('#door').hidden = true;
    root.append(h('div', { id: 'looking' }, h('p', {}, icon('eye'), name(called(entry), 'b'), h('span', {}, w('lookHelp')), button('primary', w('lookEnd'), seen))));
  }
  function seen() { looking = false; root.querySelector('#looking')?.remove(); const d = root.querySelector('#door'); if (d) d.hidden = false; ask('seen'); }
  let from = null, late = null;
  addEventListener('pointerdown', (e) => { if (looking && !e.target.closest('button')) from = [e.clientX, e.clientY]; });
  addEventListener('pointerup', () => { from = null; });
  addEventListener('pointermove', (e) => {
    if (!from || !looking) return;
    const go = !late;
    late = [(late?.[0] ?? 0) + e.clientX - from[0], (late?.[1] ?? 0) + e.clientY - from[1]]; from = [e.clientX, e.clientY];
    if (go) requestAnimationFrame(() => { ask('turn', { x: -late[0] * 90 / innerHeight, y: late[1] * 60 / innerHeight }); late = null; });
  });

  function door() {
    const free = entry.state === 'free', small = [];
    if (card.view) small.push(button('ghost', w('look'), look, { icon: 'eye' }));
    if (!card.near) small.push(button('ghost', w('way'), way, { icon: 'pin' }));
    if (card.near && (entry.state === 'owned' || entry.state === 'rented')) small.push(button('ghost', w('ring'), () => act('ring'), { icon: 'bell' }));
    if (card.police && card.near && (entry.state === 'owned' || entry.state === 'rented')) small.push(button('danger', w('warrant'), () => confirm({ title: w('warrant'), text: w('warrantText'), yes: w('warrantYes'), danger: true, run: () => act('warrant') }), { icon: 'open' }));
    if (card.medic && card.near && !free) small.push(button('primary', w('rescue'), () => act('rescue'), { icon: 'open' }));
    if (card.staff) small.push(button('ghost', w('staff'), () => ask('staff', { id }), { icon: 'edit' }));
    const can = free && (card.near || card.remote !== false), p = can && Number(entry.price) > 0, r = can && Number(entry.rent) > 0;
    const kept = list(card.held).filter((x) => x.home === id);
    if (!kept.length && !p && !r && !small.length) return null;
    return h('footer', {},
      kept.map((x) => h('div', { class: 'kept' }, icon('box'), h('span', { class: 'grow' }, w('kept', { n: x.days })), card.near && button('ghost', w('collect'), () => act('collect', { tenure: x.tenure })))),
      (p || r) && h('div', { class: 'main' }, p && button('primary', w('buy'), buy), r && button(p ? 'ghost' : 'primary', w('rent'), rent)),
      small.length > 0 && h('div', { class: 'small' }, small));
  }
  const way = async () => { const r = await ask('way', { id }); if (r.ok) Kit.shut(); else told(r.text, true); };

  // ---------------------------------------------------------------- the page of a home one has, or has a key of

  const block = (title, ...kids) => h('section', { class: 'block' }, title && h('h3', {}, title), kids);
  const line = (i, title, text, ...ends) => h('li', {}, icon(i), h('div', { class: 'grow' }, h('b', {}, title), text && h('small', {}, text)), ends);
  const toggle = (on, text, onclick, more = {}) => h('button', { type: 'button', role: 'switch', class: 'switch', 'aria-checked': String(!!on), 'aria-label': text, 'data-k': more.key ?? text, onclick }, h('i'), more.bare ? null : h('span', {}, text));
  const metres = (place) => { const m = Number(card.far?.[place]); return Number.isFinite(m) ? w('metres', { n: Math.round(m) }) : ''; };
  const show = async (place) => { const r = await ask('show', { place }); if (r.ok) Kit.shut(); else told(r.text, true); };
  const overdue = () => card.paidUntil && card.paidUntil * 1000 < Date.now();

  // What there is to say of the home in numbers: only what the server sent.
  function summary(about) {
    const s = card.storage, garage = Number(card.spaces) || 0;
    return [s?.slots > 0 && figure('storage', w('slots', { n: s.slots }), s.maxWeight > 0 && w('kilos', { n: Math.round(s.maxWeight / 1000).toLocaleString('en-US') })),
      garage > 0 && figure('garage', String(garage), w(garage === 1 ? 'spaceForOne' : 'spacesFor')), card.own && card.mostKeys > 0 && figure('tab_keys', `${list(card.keys).length} / ${card.mostKeys}`, w('givenOut')),
      Number.isFinite(about.pieces) && figure('decorate', String(about.pieces), Number(about.worth) > 0 ? w('worth', { price: money(about.worth) }) : ''), Number.isFinite(about.clean) && figure('clean', `${Math.round(about.clean)} %`, w(about.clean >= 70 ? 'cleanGood' : about.clean >= 35 ? 'cleanFair' : 'cleanBad'), about.clean < 35)].filter(Boolean);
  }
  // What others did at their home, newest first.
  async function readDiary() {
    diary ??= [];
    const mine = id, r = await ask('diary');
    if (mine !== id || !card) return;
    diary = r.ok ? list(r.value) : []; diary.read = true; diary.why = r.ok ? '' : r.text;
    if (tab === 'overview') draw();
  }
  const DID = { key: 'key', 'key taken': 'key', 'key over': 'key', storage: 'box', forced: 'open', searched: 'search', 'paid rent': 'money', 'rent late': 'clock' };
  const latest = () => h('div', { class: 'latest' }, h('h3', {}, w('latest')), diary?.length ? h('ul', {}, diary.slice(0, 5).map((e) => { const key = `diary_${str(e.action).replace(/ /g, '_')}`; return h('li', {}, icon(DID[e.action] ?? 'clock'), h('span', { class: 'grow' }, name(w(key, { name: e.name || w('somebody') }))), h('small', {}, date(e.at))); })) : h('p', { class: 'muted' }, diary?.why || w(diary?.read ? 'latestNone' : 'loading')));
  // In one row or two, always full: the last one takes what is left.
  function tiles(all) {
    const across = all.length > 7 ? Math.ceil(all.length / 2) : all.length, el = h('div', { class: 'tiles' }, all);
    el.style.setProperty('--across', across);
    if (all.length > 7 && all.length % 2) all.at(-1).style.gridColumn = 'span 2';
    return el;
  }
  // Everything there is to do, each in one press. What can't be done from where they stand says why, and stays.
  function deeds() {
    const tile = (i, key, text, onclick, off) => h('button', { type: 'button', class: key === 'sell' || key === 'leave' ? 'tile ends' : 'tile', 'data-k': `do ${key}`, disabled: !!off, onclick }, icon(i), h('b', {}, w(`do_${key}`)), h('small', {}, off || text));
    const about = card.home ?? {}, inside = card.inside ? '' : w('fromInside'), put_ = (key, i, tab_, text) => card.mayDecorate && tile(i, key, text, () => decorate(tab_), inside);
    const place = (k) => has(k) && tile(Kit.PLACE_ICONS[k], k, metres(k), () => use(k), k === 'storage' && !card.own && !card.rights?.storage ? w('noRight') : !card.near && w('notHere'));
    return [put_('decorate', 'sofa', 'placed', Number.isFinite(about.pieces) ? w('piecesUp', { n: about.pieces }) : w('do_decorateText')), put_('shop', 'cart', 'shop', w('do_shopText')), put_('stored', 'crate', 'stored', w('do_storedText')), put_('lights', 'lamp', 'lights', w('do_lightsText')), put_('clear', 'rubber', 'game', w('do_clearText')),
      card.own && put_('cleaner', 'broom', 'cleaner', Number.isFinite(about.clean) ? w('cleanIs', { n: Math.round(about.clean) }) : w('do_cleanerText')), place('storage'), place('wardrobe'),
      tabs().includes('garage') && tile('car', 'garage', card.spaces > 0 ? w(card.spaces === 1 ? 'oneSpace' : 'spaces', { n: card.spaces }) : w('do_garageText'), () => go('garage')),
      card.own && tile('key', 'keys', w('keysOut', { n: list(card.keys).length }), () => go('keys')), card.own && ['storage', 'wardrobe', 'wake'].some(has) && tile('pin', 'spots', w('do_spotsText'), () => go('places')), card.own && tile('edit', 'rename', w('do_renameText'), rename),
      tile('walk', 'way', w('do_wayText'), way), card.own && tile('money', entry.state === 'rented' ? 'leave' : 'sell', entry.state === 'rented' ? w('do_leaveText') : Number(card.sellBack) > 0 ? money(card.sellBack) : w('do_sellText'), () => go('money'))];
  }
  // At the storage or the wardrobe it opens; further away its mark shows the way.
  async function use(place) { const r = await ask('use', { place }); if (r.ok) Kit.shut(true); else told(r.text, true); }
  function rename() {
    const field = h('input', { class: 'input', type: 'text', dir: 'auto', maxlength: 40, value: str(entry.label), 'aria-label': w('renameLabel'), placeholder: str(entry.name) });
    confirm({ title: w('rename'), text: w('renameText', { name: entry.name }), body: h('label', {}, h('span', { class: 'label' }, w('renameLabel')), field), yes: w('renameYes'), run: () => act('rename', { name: field.value.trim() }) });
  }

  // How many rents may be paid now: the server takes them up to `ahead` from today, the running one included.
  function ahead() {
    const now = Date.now() / 1000, day = 86400 * (Number(entry.days) || 7), most = Number(card.ahead) || 0, from = Math.max(Number(card.paidUntil) || 0, now - day);
    return Math.max(0, Math.floor((now + most * day - from) / day));
  }
  const VIEW = {
    // The hub: how it stands, the doors, and everything else one press away.
    overview() {
      const shut = card.locked, rented = entry.state === 'rented', doors = list(card.doors), sums = summary(card.home ?? {});
      if (card.own && !diary) readDiary();
      return [sums.length > 1 && h('div', { class: 'figures small' }, sums), h('div', { class: 'three' },
        h('div', { class: 'map big' }, Kit.plan({ ...card.plan })),
        h('div', {},
          h('div', { class: `lock ${shut ? 'is-shut' : ''}` }, icon(shut ? 'lock' : 'open'), h('div', { class: 'grow' }, h('strong', { class: 'display' }, w(shut ? 'locked' : 'unlocked')), h('small', {}, w(shut ? 'lockedText' : 'unlockedText'))),
            button(shut ? 'ghost' : 'primary', w(shut ? 'unlock' : 'lock'), () => act('lock', { on: !shut }))),
          doors.length > 1 && h('div', { class: 'leaves' }, doors.map((d) => toggle(d.locked, `${w(d.n === 1 ? 'mainDoor' : 'doorN', { n: d.n })} · ${w(d.locked ? 'locked' : 'unlocked')}`, () => act('lock', { on: !d.locked, door: d.n }), { key: `lock ${d.n}` }))),
          h('ul', { class: 'lines' },
            card.own && rented && line('clock', w(overdue() ? 'rentLate' : 'paidUntil'), date(card.paidUntil), button('ghost', w('payRent'), () => go('money'))),
            has('wake') && line('bed', w('wake'), w(card.wakes ? 'wakeOn' : 'wakeText'), toggle(card.wakes, w('wake'), () => act('wake', { on: !card.wakes }), { bare: true })),
            !card.own && card.me && line('key', w('backKey'), card.keyUntil ? w('keyUntil', { date: date(card.keyUntil) }) : w('backKeyText'), button('danger', w('backKeyGo'), () => confirm({ title: w('backKeyGo'), text: w('backKeySure', { home: called(entry) }), yes: w('backKeyGo'), danger: true, run: () => act('unkey', { citizenid: card.me }) }))))),
        card.own ? latest() : h('div', { class: 'latest' }, features(card))),
        tiles(deeds().filter(Boolean))];
    },
    keys() {
      const keys = list(card.keys), most = Number(card.mostKeys) || 0;
      const rights = (k) => h('div', { class: 'rights' }, RIGHTS.map((r) => h('button', { type: 'button', role: 'switch', class: 'right', 'aria-checked': String(k.rights?.[r] === true), 'data-k': `${k.citizenid} ${r}`, title: w(r), onclick: () => act('rights', { citizenid: k.citizenid, rights: { enter: true, ...Object.fromEntries(RIGHTS.map((x) => [x, k.rights?.[x] === true])), [r]: k.rights?.[r] !== true } }) }, icon(ICON[r]), h('span', {}, w(`short_${r}`)))));
      return [
        keys.length ? h('ul', { class: 'lines keys' }, keys.map((k) => h('li', {}, icon('person'), h('div', { class: 'grow' }, name(k.name, 'b'), k.untilAt > 0 && h('small', {}, w('keyUntil', { date: date(k.untilAt) }))), rights(k),
          h('button', { type: 'button', class: 'btn btn-ghost only', title: w('takeKey'), 'aria-label': w('takeKey'), 'data-k': `x${k.citizenid}`, onclick: () => confirm({ title: w('takeKey'), text: w('takeKeyText', { name: k.name }), yes: w('takeKeyYes'), danger: true, run: () => act('unkey', { citizenid: k.citizenid }) }) }, icon('cross')))))
          : h('div', { class: 'empty' }, icon('key'), h('strong', { class: 'display' }, w('noKeys')), h('p', {}, w('noKeysText')), most > 0 && button('primary', w('giveKey'), giveKey, { icon: 'plus' })),
        keys.length > 0 && h('div', { class: 'after' }, most > 0 && h('span', { class: 'count' }, w('keysOf', { n: keys.length, most })), button('primary', w('giveKey'), giveKey, { icon: 'plus', disabled: most > 0 && keys.length >= most })),
      ];
    },
    places() {
      const all = ['storage', 'wardrobe', 'wake'].filter(has);
      if (!all.length) return h('div', { class: 'empty' }, icon('box'), h('strong', { class: 'display' }, w('noPlaces')), h('p', {}, w('noPlacesText')));
      return [
        h('ul', { class: 'lines tall' }, all.map((k) => {
          const may = k === 'storage' ? card.own || card.rights?.storage : true;
          return line(Kit.PLACE_ICONS[k], w(k), w(may ? `${k}Text` : 'noRight'), may && h('span', { class: 'far' }, metres(k)), may && card.near && button('ghost', w('showMe'), () => show(k)),
            card.own && (card.moved ? card.moved[k] : true) && link(w('spotBack'), () => act('spot', { what: k, off: true }), `off ${k}`), card.own && card.inside && button('ghost', w('spotHere'), () => confirm({ title: w('spotTitle'), text: w('spotText', { place: w(k) }), yes: w('spotHere'), run: () => act('spot', { what: k }) }), { 'data-k': `spot ${k}` }));
        })),
        h('div', { class: 'map big fill' }, Kit.plan({ ...card.plan }))];
    },
    garage() {
      const box = h('div', { class: 'cars' });
      Kit.cars.show(box, id, { told, me: () => (card.own ? null : card.me), keys: () => go('keys'), who: card.own ? list(card.keys).filter((k) => k.rights?.garage).map((k) => k.name) : null });
      return box;
    },
    money() {
      if (entry.state === 'rented') {
        const most = ahead(), due = Number(card.rentDue) || 0;
        weeks = Math.max(1, Math.min(weeks, most || 1));
        const total = due * weeks;
        return [
          h('div', { class: 'figures' }, figure('rentDue', money(due), span(entry.days)), figure(overdue() ? 'rentLate' : 'paidUntil', date(card.paidUntil), Number.isFinite(card.late) ? w('outIn', { n: card.late }) : '', overdue()), figure('account', money(card.bank))),
          block(w(overdue() ? 'payLate' : 'payTitle'), most > 0 ? h('div', { class: 'pay' },
            h('div', { class: 'stepper' }, h('button', { type: 'button', 'aria-label': w('less'), 'data-k': '-', disabled: weeks <= 1, onclick: () => { weeks--; draw(); } }, icon('minus')), h('b', {}, rents(weeks)), h('button', { type: 'button', 'aria-label': w('more'), 'data-k': '+', disabled: weeks >= most, onclick: () => { weeks++; draw(); } }, icon('plus'))),
            h('strong', { class: 'display' }, money(total)),
            button('primary', w('pay'), () => confirm({ title: w('payTitle'), text: w('payText', { home: called(entry), weeks: rents(weeks) }), yes: w('payYes', { price: money(total) }), rows: sums(total), blocked: short(total), run: () => act('pay', { weeks, expected: total }) }))) : h('p', { class: 'muted' }, w('paidAhead'))),
          block(w('leaveTitle'), h('div', { class: 'way' }, h('p', {}, w('leaveText')), button('danger', w('leave'), () => confirm({ title: w('leaveTitle'), text: w('leaveSure', { home: called(entry) }), rows: furniture(), yes: w('leaveYes'), danger: true, run: () => act('leave') })))),
        ];
      }
      const back = Number(card.sellBack) || 0;
      return [
        h('div', { class: 'figures' }, back > 0 && figure('cityPays', money(back), card.sellShare ? w('share', { n: Math.round(card.sellShare * 100) }) : ''), figure('account', money(card.bank)), Number(card.furniture) > 0 && figure('furniture', money(card.furniture))),
        block(w('sellTitle'), h('div', { class: 'way' }, h('p', {}, back > 0 ? w('sellText') : w('sellNone')), back > 0 && button('danger', w('sell'), () => confirm({ title: w('sellTitle'), text: w('sellSure', { home: called(entry) }), rows: [[w('youGet'), money(back), 'sum'], ...furniture()], yes: w('sellYes'), danger: true, run: () => act('sell', { expected: back }) })))),
        Number(card.resale) !== 0 && block(w('offerTitle'), h('div', { class: 'way' }, h('p', {}, w('offerText')), button('ghost', w('offer'), offer))),
      ];
    },
  };
  const link = (text, onclick, k) => h('button', { type: 'button', class: 'link', 'data-k': k, onclick }, text);
  const figure = (key, value, small, bad) => h('div', { class: bad ? 'bad' : '' }, h('span', { class: 'eyebrow' }, w(key)), h('strong', { class: 'display' }, value), small && h('small', {}, small));
  const furniture = () => (Number(card.furniture) > 0 ? [[w('furnitureLost'), money(card.furniture), 'bad']] : []);
  const decorate = async (to) => { const r = await ask('decorate', { tab: to }); if (r.ok) Kit.shut(true); else told(r.text, true); };

  // Somebody beside them: asked for when it is needed, as they stand then.
  async function near() { const r = await ask('people'); people = r.ok ? list(r.value) : []; return r; }
  function choose(state) {
    if (!people.length) return h('p', { class: 'nobody' }, icon('person'), w('nobody'));
    state.to ??= people[0].source;
    const box = h('div', { class: 'people', role: 'radiogroup', 'aria-label': w('who') }, people.map((p) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(p.source === state.to), onclick: (e) => { state.to = p.source; for (const b of box.children) b.setAttribute('aria-checked', String(b === e.currentTarget)); } }, icon('person'), name(p.name))));
    return box;
  }
  async function giveKey() {
    const r = await near(), state = { rights: {}, hours: 0 };
    if (!r.ok) return told(r.text, true);
    const boxes = h('div', { class: 'rights wide' }, h('span', { class: 'right fixed', 'aria-checked': 'true' }, icon('door'), w('short_enter')), RIGHTS.map((k) => h('button', { type: 'button', role: 'switch', class: 'right', 'aria-checked': 'false', onclick: (e) => { state.rights[k] = !state.rights[k]; e.currentTarget.setAttribute('aria-checked', String(state.rights[k])); } }, icon(ICON[k]), h('span', {}, w(`short_${k}`)))));
    const spans = h('div', { class: 'rights wide', role: 'radiogroup', 'aria-label': w('howLong') }, [[0, 'forGood'], [1, 'anHour'], [24, 'aDay'], [168, 'oneWeek']].map(([n, key]) => h('button', { type: 'button', role: 'radio', class: 'right', 'aria-checked': String(n === 0), onclick: (e) => { state.hours = n; for (const b of spans.children) b.setAttribute('aria-checked', String(b === e.currentTarget)); } }, w(key))));
    confirm({ title: w('giveKey'), text: w('giveKeyText'), body: [choose(state), people.length > 0 && h('div', {}, h('span', { class: 'label' }, w('mayAlso')), boxes), people.length > 0 && h('div', {}, h('span', { class: 'label' }, w('howLong')), spans)], yes: w('giveKeyYes'), check: () => !state.to && w('nobody'),
      run: () => act('key', { to: state.to, rights: { enter: true, ...Object.fromEntries(RIGHTS.map((k) => [k, state.rights[k] === true])) }, ...(state.hours > 0 ? { hours: state.hours } : {}) }) });
  }
  async function offer() {
    const r = await near(), state = {};
    if (!r.ok) return told(r.text, true);
    const price = h('input', { class: 'input', type: 'text', inputmode: 'numeric', maxlength: 13, 'aria-label': w('offerPrice'), oninput: (e) => { const n = e.target.value.replace(/\D/g, ''); e.target.value = n ? Number(n).toLocaleString('en-US') : ''; } });
    const amount = () => Number(price.value.replace(/\D/g, ''));
    confirm({ title: w('offerTitle'), text: w('offerSure', { home: called(entry) }), body: [choose(state), h('label', {}, h('span', { class: 'label' }, w('offerPrice')), price)], rows: furniture(), yes: w('offerYes'),
      check: () => (!state.to ? w('nobody') : amount() < 1 && w('offerNoPrice')), run: () => act('offer', { to: state.to, price: amount() }) });
  }

  function go(t) {
    want = '';
    if (t === tab || !tabs().includes(t)) return;
    const all = tabs(), back = all.indexOf(t) < all.indexOf(tab);
    tab = t; draw(); swap(root.querySelector('#content'), back);
    const c = root.querySelector('#content'); c.scrollTop = 0;
  }

  // ---------------------------------------------------------------- drawing

  const wait = () => h('div', { class: 'wait', role: 'status', 'aria-busy': 'true', 'aria-label': w('loading') }, [1, 2, 3].map(() => h('i')));
  const no = () => h('div', { class: 'empty' }, icon('lock'), h('strong', { class: 'display' }, w('refused')), h('p', { role: 'alert' }, why), button('ghost', w('again'), () => { why = ''; draw(); ask('again'); }));

  function draw() {
    if (card && !tabs().includes(tab)) tab = 'overview';
    const big = card ? !!mine() : wide;
    if (big !== wide || !root.firstChild) { // from the card at the door to the page, when they have just got it
      const first = !root.firstChild;
      wide = big;
      Kit.drop(true); root.querySelector('#looking')?.remove(); looking = false;
      root.replaceChildren(wide ? h('div', { id: 'page', class: 'panel m-pop' }) : h('div', { id: 'door', class: 'panel' }, h('div', { class: 'hold' }), h('p', { id: 'told', role: 'status', hidden: true })));
      if (!first && Motion.reduced() === false) root.firstChild.querySelectorAll('[data-in]').forEach((el, i) => Motion.item(el, i));
      sent = '';
    }
    if (!wide) {
      const box = root.querySelector('#door > .hold');
      if (why) return put(box, Kit.close(), h('header', {}, plate(called(entry))), no());
      if (!card) return put(box, Kit.close(), h('header', {}, h('p', { class: 'eyebrow' }, where().map((t) => name(t))), plate(called(entry))), wait());
      return put(box, Kit.close(), h('div', { class: 'body', 'data-scroll': 'door' }, face(card, entry, null)), door());
    }
    const page = root.querySelector('#page');
    if (!page.firstChild) page.append(
      h('nav', { class: 'rail', 'data-marks': true }), h('div', { class: 'side' }, h('header', { class: 'top' }), h('div', { id: 'content', 'data-scroll': 'content' }), h('p', { id: 'told', role: 'status', hidden: true })));
    const rail = page.querySelector('.rail'), key = card ? tabs().join() : '';
    if (rail.dataset.tabs !== key) {
      rail.dataset.tabs = key;
      rail.replaceChildren(h('span', { class: 'm-select' }), h('span', { class: 'sign', 'aria-hidden': 'true' }, icon('home')), ...(card ? tabs() : ['overview']).map((t) => h('button', { type: 'button', 'data-k': `tab ${t}`, 'data-tab': t, 'data-in': true, onclick: () => go(t) }, icon(TABS[t]), h('span', {}, w(`tab_${t}`)))));
    }
    for (const b of rail.querySelectorAll('button')) b.setAttribute('aria-current', String(b.dataset.tab === tab));
    const rented = entry.state === 'rented';
    put(page.querySelector('.top'), h('div', { class: 'title' }, plate(called(entry)), card?.own && h('button', { type: 'button', class: 'btn btn-ghost only', title: w('rename'), 'aria-label': w('rename'), 'data-k': 'rename', onclick: rename }, icon('edit')), h('p', { class: 'eyebrow' }, where().map((t) => name(t)), card && h('span', { class: 'state ok' }, w(card.own ? (rented ? 'youRent' : 'youOwn') : 'youKey')))), Kit.close());
    put(page.querySelector('#content'), why ? no() : card ? VIEW[tab]() : wait());
    mark(rail);
  }

  Kit.pages.home = {
    open(m) {
      const same = m.id === id && root.firstChild && root.dataset.mode === 'home' && card;
      id = m.id; entry = m.entry && typeof m.entry === 'object' ? m.entry : {}; tab = want = str(m.tab) || 'overview'; why = ''; people = null; weeks = 1; sent = ''; diary = null;
      if (!same) { card = null; wide = entry.mine === 'own' || entry.mine === 'key'; root.replaceChildren(); }
      draw();
    },
    message(m) {
      if (m.action === 'card' && m.card && typeof m.card === 'object' && m.card.id === id) {
        const key = JSON.stringify(m.card);
        if (key === sent && !why) return; // nothing new: nothing is drawn
        const first = !card, was = wide; card = m.card; why = ''; entry = { ...entry, ...card };
        if (want) { if (tabs().includes(want)) tab = want; want = ''; }
        if (diary?.read && m.card.own) readDiary();
        draw(); sent = key;
        if (first && was === wide) swap(root.querySelector('#content, .body'));
      } else if (m.action === 'refused') { why = str(m.text) || w('lost'); card = null; sent = ''; draw(); }
      else if (m.action === 'told') told(str(m.text), m.bad === true);
    },
    pad(key) { const by = { left: [-15, 0], right: [15, 0], up: [0, 10], down: [0, -10] }[key]; if (looking && by) ask('turn', { x: by[0], y: by[1] }); return looking && key !== 'b' && key !== 'a'; },
    key(e) { if (e.key === 'Escape' && looking) { seen(); return true; } return false; },
    shut() { looking = false; from = null; card = null; sent = ''; },
  };
})();
