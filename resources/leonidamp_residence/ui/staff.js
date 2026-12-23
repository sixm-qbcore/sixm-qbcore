// The creator: staff make a home in five steps and look after those there are. The server checks all of it again.
//
// To the page:    {action: "open", mode: "staff", list, limits, id?}, {action: "list", list}, {action: "point", step, at}: something
//                 set while walking, {action: "back"}: the walk is over, {action: "strip", title, text, keys}: the line meanwhile
//                 {action: "sky", lens}: the camera above the house has moved
// From the page:  get {id}, save {id, draft}, publish {id, on}, evict {id, reason, refund}, remove {id}, goto {id}, test {door}, doors {},
//                 street {}, here {}, walk {step, n}, tally {n}, marks {draft}, seen {at}, way {id}, sky {on, z, dx, dy, zoom}, close {}
'use strict';
(() => {
  const { root, h, icon, str, list, w, money, date, name, plate, ask, button, put, mark, swap, confirm, told, called, span } = Kit;
  const STEPS = [['name', 'home'], ['doors', 'door'], ['inside', 'area'], ['places', 'pin'], ['price', 'money']], PLACES = ['storage', 'wardrobe', 'garage', 'wake'];
  const FILTERS = [['all', 'home'], ['free', 'money'], ['lived', 'person'], ['closed', 'edit']];
  let homes = [], limits = {}, usual = {}, filter = 'all', query = '', picked = null, full = null; // the list
  let draft = null, step = 0, found = null, clean = '', busy = false, walking = false, lens = null, ground = null; // the home being made

  const lived = (e) => e.state === 'owned' || e.state === 'rented';
  const fits = (e, f) => f === 'all' || (f === 'lived' ? lived(e) : e.state === f);
  const rows = () => homes.filter((e) => fits(e, filter) && `${str(e.name)} ${str(e.area)} ${e.id}`.toLowerCase().includes(query.trim().toLowerCase()));
  const number = (v) => Number(str(v).replace(/\D/g, '')) || 0;
  const blank = () => ({ id: null, name: '', area: '', kind: 'house', price: 0, rent: 0, closed: true, doors: [], inside: null, places: {}, height: 3, spaces: 0, slots: 0, weight: 0 });
  const kindOf = (e) => (e.kind in Kit.KIND ? e.kind : 'house'), alone = () => draft.kind === 'garage';
  const dirty = () => draft && JSON.stringify(draft) !== clean;
  const maximum = (key, usual) => Number(limits[key]) || usual;

  // ---------------------------------------------------------------- what is missing, by step

  function lacks() {
    const d = draft, out = {};
    if (d.name.trim().length < 2) out.name = w('make_lackName');
    if (!d.doors.length) out.doors = w('make_lackDoors');
    if (d.inside ? Kit.corners(d.inside).length < 3 : !alone()) out.inside = w('make_lackCorners');
    else if (d.inside && tangled(Kit.corners(d.inside))) out.inside = w('make_tangled');
    else if (d.inside && taken().length) out.inside = w('make_ground', { list: taken().join(', ') });
    if (alone() && !d.places.garage) out.places = w('make_lackBay');
    if (!d.price && !d.rent) out.price = w('make_lackPrice');
    return out;
  }
  // An outline whose walls cross each other has no inside.
  function tangled(c) {
    const side = (a, b, p) => (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x), at = (i) => c[i % c.length];
    for (let i = 0; i < c.length; i++) for (let j = i + 2; j < c.length; j++) {
      if (i === 0 && j === c.length - 1) continue;
      const [a, b, p, q] = [at(i), at(i + 1), at(j), at(j + 1)];
      if (side(a, b, p) * side(a, b, q) < 0 && side(p, q, a) * side(p, q, b) < 0) return true;
    }
    return false;
  }
  // The main door first, each leaf after the door it belongs to.
  const inOrder = (all) => all.filter((d) => !d.leafOf).flatMap((d) => [d, ...all.filter((x) => x.leafOf === d.id)]);
  const done = (key) => !lacks()[key] && (key === 'inside' ? !!draft.inside : key === 'places' ? PLACES.some((p) => draft.places[p]) : true);

  // What the server gets: only what a home has. `false` takes the inside or a place away.
  function cargo() {
    const d = draft, places = {}, doors = inOrder(d.doors);
    for (const p of PLACES) places[p] = d.places[p] ?? false;
    return {
      name: d.name.trim(), area: d.area.trim(), kind: d.kind, price: d.price, rent: d.rent, places, spaces: d.places.garage ? d.spaces : 0, slots: d.slots, weight: d.weight,
      doors: doors.map(({ id, x, y, z, leafOf }) => ({ id, x, y, z, ...(leafOf ? { with: doors.findIndex((x) => x.id === leafOf) + 1 } : {}) })),
      inside: d.inside ? { corners: d.inside.corners.map(({ x, y }) => ({ x, y })), bottom: d.inside.bottom, top: d.inside.top } : false,
    };
  }
  function load(f, copy) {
    const places = {};
    for (const p of PLACES) if (f.places?.[p]) places[p] = f.places[p];
    draft = {
      id: copy ? null : f.id, name: copy ? w('make_copyOf', { name: f.name }).slice(0, maximum('name', 40)) : str(f.name), area: str(f.area), kind: kindOf(f),
      price: Number(f.price) || 0, rent: Number(f.rent) || 0, closed: copy ? true : f.closed === true, lived: !copy && !!f.owner,
      spaces: Number(f.spaces) || 0, slots: Number(f.slots) || 0, weight: Number(f.weight) || 0,
      doors: copy ? [] : list(f.doors).map((d, _, all) => ({ ...d, leafOf: d.with ? all[d.with - 1]?.id : undefined })), inside: copy || !f.inside ? null : f.inside, places: copy ? {} : places, height: f.inside && !copy ? Math.round((f.inside.top - f.inside.bottom) * 10) / 10 : 3,
    };
  }
  function edit(f, copy) {
    if (f) load(f, copy); else draft = blank();
    clean = copy ? '' : JSON.stringify(draft); step = 0; found = null;
    marks(); draw(); swap(root.querySelector('.work'));
    if (!draft.area) street();
  }
  async function street() {
    const r = await ask('street');
    if (!r.ok || !draft || draft.area || !r.value) return;
    const was = !dirty();
    draft.area = str(r.value).slice(0, maximum('area', 40));
    if (was) clean = JSON.stringify(draft);
    draw();
  }
  const marks = () => ask('marks', { draft: draft ? { doors: draft.doors, corners: Kit.corners(draft.inside), places: draft.places } : null });
  function leave() {
    const go = () => { draft = null; found = null; marks(); draw(); swap(root.querySelector('.work'), true); };
    if (!dirty()) return go();
    confirm({ title: w('make_leave'), text: w('make_leaveText'), yes: w('make_leaveYes'), danger: true, run: async () => { setTimeout(go); return { ok: true }; } });
  }

  async function save(publish) {
    if (busy) return;
    const missing = lacks(), first = STEPS.findIndex(([key]) => missing[key] && (publish || key === 'name' || key === 'doors' || (key === 'inside' && draft.inside)));
    if (first >= 0) { goto(first); return told(missing[STEPS[first][0]], true); }
    busy = true; draw();
    let r = await ask('save', { id: draft.id, draft: cargo() });
    if (r.ok) {
      draft.id = Number(r.value) || draft.id;
      if (publish) { r = await ask('publish', { id: draft.id, on: true }); if (r.ok) draft.closed = false; }
      clean = JSON.stringify(draft);
    }
    busy = false;
    if (!r.ok) { draw(); return told(r.text, true); }
    const id = draft.id;
    if (publish) { draft = null; marks(); pick(id); } else draw();
    told(w(publish ? 'make_published' : 'make_saved'));
  }

  // ---------------------------------------------------------------- the list, and the home picked in it

  async function pick(id) {
    picked = id; full = null; draw();
    const r = await ask('get', { id });
    if (picked !== id) return;
    full = r.ok ? r.value : { why: r.text }; draw();
  }
  function after(r, text) { if (r.ok) { told(text); if (picked) pick(picked); } return r; }
  const entryOf = (d) => ({ id: d.id, name: d.name, area: d.area, kind: d.kind, price: d.price, rent: d.rent, label: d.label, days: usual.days, state: d.state ?? (d.price || d.rent ? 'free' : 'closed') });
  const cardOf = (d) => ({ plan: { inside: d.inside, doors: d.doors, places: d.places }, has: Object.fromEntries(PLACES.map((p) => [p, !!d.places?.[p]])), ownerName: d.ownerName, spaces: d.places?.garage ? d.spaces || usual.spaces : 0, storage: (d.slots || usual.slots) > 0 ? { slots: d.slots || usual.slots } : null, doorCount: list(d.doors).filter((x) => !x.with && !x.leafOf).length });

  function evict() {
    let refund = false;
    const back = h('button', { type: 'button', role: 'switch', class: 'switch', 'aria-checked': 'false', onclick: (e) => { refund = !refund; e.currentTarget.setAttribute('aria-checked', String(refund)); } }, h('i'), h('span', {}, w('make_refund')));
    const reason = h('textarea', { class: 'input', maxlength: 200, 'aria-label': w('make_reason') });
    confirm({ title: w('make_evict'), text: w('make_evictText', { name: full.ownerName || full.owner, home: full.name }), body: [h('label', {}, h('span', { class: 'label' }, w('make_reason')), reason), full.state === 'owned' && back], yes: w('make_evictYes'), danger: true,
      check: () => reason.value.trim().length < 3 && w('make_lackReason'), run: async () => after(await ask('evict', { id: full.id, reason: reason.value.trim(), refund, tenure: full.tenure }), w('make_evicted')) });
  }
  function remove() {
    confirm({ title: w('make_remove'), text: w('make_removeText', { home: full.name }), yes: w('make_removeYes'), danger: true, run: async () => {
      const r = await ask('remove', { id: full.id });
      if (r.ok) { homes = homes.filter((e) => e.id !== picked); picked = full = null; draw(); told(w('make_removed')); }
      return r;
    } });
  }
  // To somebody beside them, or to a character by its code. No money moves.
  async function give() {
    const r = await ask('people'), all = r.ok ? list(r.value) : [], state = { to: all[0]?.source };
    const code = h('input', { class: 'input', type: 'text', maxlength: 64, 'aria-label': w('make_giveCode'), oninput: () => { if (code.value) pickOne(null); } });
    const people = all.length > 0 && h('div', { class: 'people', role: 'radiogroup', 'aria-label': w('who') }, all.map((p) => h('button', { type: 'button', role: 'radio', 'data-to': p.source, 'aria-checked': String(p.source === state.to), onclick: () => { code.value = ''; pickOne(p.source); } }, icon('person'), name(p.name))));
    function pickOne(to) { state.to = to; if (people) for (const b of people.children) b.setAttribute('aria-checked', String(Number(b.dataset.to) === to)); }
    confirm({ title: w('make_give'), text: w('make_giveText', { home: full.name }), body: [people, h('label', {}, h('span', { class: 'label' }, w('make_giveCode')), code)], yes: w('make_giveYes'), check: () => !state.to && code.value.trim().length < 3 && w('make_giveNobody'),
      run: async () => after(await ask('give', { id: full.id, to: code.value.trim() || state.to }), w('make_given')) });
  }
  async function publish(on) {
    const r = after(await ask('publish', { id: full.id, on }), w(on ? 'make_published' : 'make_hidden'));
    if (!r.ok) told(r.text, true);
  }
  const waiting = () => h('div', { class: 'wait', 'aria-busy': 'true' }, [1, 2, 3].map(() => h('i')));
  const empty = (i, title, text, more) => h('div', { class: 'empty' }, icon(i), title && h('strong', { class: 'display' }, title), h('p', {}, text), more);

  function chosen() {
    if (!picked) return empty('home', '', w('make_pickOne'));
    if (!full) return waiting();
    if (full.why) return empty('lock', w('refused'), full.why, button('ghost', w('again'), () => pick(picked)));
    const f = full, open = f.closed !== true, taken = !!f.owner, past = list(f.history);
    return [
      h('div', { class: 'preview', 'data-scroll': 'preview' }, !taken && !open && list(f.missing).length > 0 && h('p', { class: 'note' }, w('make_missing', { list: list(f.missing).map((k) => (k === 'price' ? w('price') : k === 'inside' ? w('make_step_inside') : w(k))).join(', ') })), Kit.face(cardOf(f), entryOf(f), null),
        past.length > 0 && h('div', { class: 'history' }, h('h3', {}, w('make_history')), h('ul', {}, past.map((e) => h('li', {}, h('small', {}, date(e.at), e.actor && [' · ', name(e.actor)]), name([e.text ?? e.action, e.detail].filter(Boolean).join(': '))))))),
      h('footer', { class: 'deeds' },
        button('primary', w('make_edit'), () => edit(f), { icon: 'edit' }),
        button('ghost', w('make_copy'), () => edit(f, true), { icon: 'copy' }),
        button('ghost', w('make_goto'), async () => { const r = await ask('goto', { id: f.id }); if (r.ok) Kit.shut(); else told(r.text, true); }, { icon: 'pin' }),
        !taken && button('ghost', w('make_give'), give, { icon: 'key' }),
        !taken && button('ghost', w(open ? 'make_hide' : 'make_publish'), () => publish(!open), { icon: open ? 'lock' : 'check' }),
        taken ? button('danger', w('make_evict'), evict, { icon: 'cross' }) : button('danger', w('make_remove'), remove, { icon: 'bin' }))];
  }
  // A row is made once and used again while its home stays the same: a letter in the search draws no 500 rows.
  const made = new Map(); // home -> {of, row}
  function row(e) {
    const of = JSON.stringify(e);
    let one = made.get(e.id);
    if (one?.of !== of) {
      one = { of, row: h('button', { type: 'button', class: 'home', 'data-k': `home ${e.id}`, onclick: () => pick(e.id) },
        h('span', { class: 'no' }, String(e.id)), h('span', { class: 'grow' }, name(called(e), 'b'), h('small', {}, name([w(kindOf(e)), e.area].filter(Boolean).join(' · ')))),
        h('span', { class: 'sums' }, e.price > 0 && h('span', {}, money(e.price)), e.rent > 0 && h('small', {}, `${money(e.rent)} ${span(e.days)}`)), h('span', { class: `state ${e.state === 'free' ? 'ok' : ''}` }, w(e.state))) };
      made.set(e.id, one);
    }
    one.row.setAttribute('aria-current', String(e.id === picked));
    return one.row;
  }
  function table() {
    const all = rows(), add = () => button('primary', w('make_new'), () => edit(null), { icon: 'plus' });
    if (!homes.length) return empty('home', w('make_none'), w('make_noneText'), add());
    return [
      h('div', { class: 'tools' }, h('label', { class: 'search' }, icon('search'), h('input', { class: 'input', type: 'text', dir: 'auto', maxlength: 40, value: query, placeholder: w('make_search'), 'aria-label': w('make_search'), 'data-k': 'search', oninput: (e) => { query = e.target.value; draw(); } })), add()),
      all.length ? h('div', { class: 'table', 'data-scroll': 'table', 'data-marks': true }, h('span', { class: 'm-select' }), all.map(row))
        : empty('search', w('make_noneFound'), w('make_noneFoundText'))];
  }

  // ---------------------------------------------------------------- the five steps

  const change = (key, v) => { draft[key] = v; if (key === 'price' || key === 'rent') draw(); else { side(); steps(); } }; // the list below the price says what is missing
  const field = (key, label) => h('label', { class: 'field' }, h('span', { class: 'label' }, label), h('input', { class: 'input', type: 'text', dir: 'auto', value: draft[key], maxlength: maximum(key, 40), 'data-k': key, oninput: (e) => change(key, e.target.value) }));
  const amount = (key, label, text) => h('label', { class: 'field sum' }, h('span', { class: 'label' }, label), h('input', { class: 'input display', type: 'text', inputmode: 'numeric', maxlength: 13, 'data-k': key, value: draft[key] ? draft[key].toLocaleString('en-US') : '', placeholder: '0', oninput: (e) => { const n = Math.min(number(e.target.value), maximum(key, 1e9)); e.target.value = n ? n.toLocaleString('en-US') : ''; change(key, n); } }), h('small', {}, text));
  const help = (key) => h('p', { class: 'help' }, w(key));
  const count = (key, n, most) => h('span', { class: 'count' }, w(key, { n, most }));
  const tally = (s) => (s === 'doors' ? draft.doors.length : s === 'inside' ? Kit.corners(draft.inside).length : 0);
  async function walk(s) { const r = await ask('walk', { step: s, n: tally(s) }); if (r.ok) { walking = true; root.classList.add('away'); } else told(r.text, true); }

  let looking = false, here_ = null;
  async function doors() {
    if (looking) return;
    looking = true;
    const [r, at] = await Promise.all([ask('doors'), ask('here')]);
    here_ = at.ok ? at.value : null;
    looking = false; found = r.ok ? list(r.value) : { why: r.text };
    if (draft) draw();
  }
  const apart = (a, b) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);
  function toggleDoor(d) {
    const all = draft.doors, at = all.findIndex((x) => x.id === d.id), most = maximum('doors', 8);
    if (at >= 0) { all.splice(at, 1); for (const x of all) if (x.leafOf === d.id) delete x.leafOf; }
    else if (all.length >= most) return told(w('make_tooManyDoors', { n: most }), true);
    else { // right beside one that is picked it is most likely its second leaf
      const twin = all.find((x) => !x.leafOf && apart(x, d) < 1.8);
      all.push({ id: d.id, x: d.x, y: d.y, z: d.z, leafOf: twin?.id });
    }
    draft.doors = inOrder(all); marks(); draw();
  }
  async function test(d) { const r = await ask('test', { door: d.id }); told(r.ok ? w('make_opened') : r.text, !r.ok); }
  function doorRow(d) {
    const all = draft.doors, at = all.findIndex((x) => x.id === d.id), mine = all[at], taken = d.home && d.home !== draft.id, whole = all.filter((x) => !x.leafOf), n = mine && whole.findIndex((x) => x.id === (mine.leafOf ?? mine.id)) + 1;
    const what = taken ? w('make_taken') : mine?.leafOf ? w('make_leaf', { n }) : n === 1 ? w('make_main') : n ? w('make_other', { n }) : d.locked === true ? w('locked') : d.locked === false ? w('unlocked') : '';
    const main = whole.length > 0 && whole[0].id;
    return h('li', { class: `${mine ? 'on' : ''}${mine?.leafOf ? ' leaf' : ''}`, onpointerenter: () => ask('seen', { at: { x: d.x, y: d.y, z: d.z } }) },
      h('button', { type: 'button', role: 'checkbox', class: 'tick', 'aria-checked': String(!!mine), 'data-main': !!mine && d.id === main, 'aria-label': w('make_take'), disabled: !!taken, 'data-k': `door ${d.id}`, onclick: () => toggleDoor(d) }, mine && icon('check')),
      h('div', { class: 'grow' }, h('b', {}, Number.isFinite(d.distance) ? w('make_away', { n: d.distance.toFixed(1) }) : w('make_far')), h('small', {}, what, h('code', {}, d.id.slice(-6)))),
      mine?.leafOf && h('button', { type: 'button', class: 'link', 'data-k': `apart ${d.id}`, onclick: () => { delete mine.leafOf; draft.doors = inOrder(all); marks(); draw(); } }, w('make_apart')),
      mine && !mine.leafOf && d.id !== main && h('button', { type: 'button', class: 'link', 'data-k': `join ${d.id}`, onclick: () => { const near = whole.filter((x) => x.id !== d.id).sort((p, q) => apart(p, d) - apart(q, d))[0]; for (const x of all) if (x.leafOf === d.id) x.leafOf = near.id; mine.leafOf = near.id; draft.doors = inOrder(all); marks(); draw(); } }, w('make_join')),
      mine && !mine.leafOf && d.id !== main && h('button', { type: 'button', class: 'link', 'data-k': `main ${d.id}`, onclick: () => { draft.doors = inOrder([mine, ...all.filter((x) => x !== mine)]); marks(); draw(); } }, w('make_setMain')),
      !taken && button('ghost', w('make_test'), () => test(d), { 'data-k': `test ${d.id}` }));
  }

  const STEP = {
    name: () => [help('make_nameHelp'), h('div', { class: 'half' }, field('name', w('make_name')), field('area', w('make_area'))),
      h('div', { class: 'field' }, h('span', { class: 'label' }, w('make_kind')), h('div', { class: 'pick', role: 'radiogroup' }, Object.keys(Kit.KIND).map((k) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(draft.kind === k), 'data-k': k, onclick: () => { draft.kind = k; draw(); } }, icon(Kit.KIND[k]), h('span', {}, w(k), h('small', {}, w(`make_kind_${k}`)))))))],
    doors() {
      if (!found) doors();
      const seen = Array.isArray(found) ? found : [], mine = draft.doors.map((d) => ({ ...d, ...seen.find((s) => s.id === d.id) })), all = [...mine, ...seen.filter((d) => !draft.doors.some((x) => x.id === d.id))];
      return [help('make_doorsHelp'),
        h('div', { class: 'tools' }, button('primary', w('make_walkDoors'), () => walk('doors'), { icon: 'walk' }), button('ghost', w('make_again'), () => { found = null; draw(); }, { icon: 'search' }), count('make_nDoors', draft.doors.length, maximum('doors', 8))),
        !found && !all.length ? waiting() : all.length ? h('div', { class: 'pair' }, h('ul', { class: 'lines doors' }, all.map(doorRow)), h('div', { class: 'map big' }, Kit.plan({ inside: draft.inside, doors: draft.doors, places: {}, me: here_, wide: true, tall: true }), h('p', { class: 'legend' }, [['main', 'main'], ['', 'others'], ['you', 'you']].map(([c, key]) => h('span', {}, h('i', { class: c }), w(`make_${key}`)))))) : empty('door', w('make_noDoors'), found?.why || w('make_noDoorsText'))];
    },
    inside() {
      readGround();
      const c = Kit.corners(draft.inside), most = maximum('corners', 16);
      return [help('make_insideHelp'),
        h('div', { class: 'tools' }, button('primary', w(c.length ? 'make_walkMore' : 'make_walkInside'), () => walk('inside'), { icon: 'walk', disabled: c.length >= most }), button('ghost', w('make_sky'), () => sky(true), { icon: 'sky' }),
          c.length > 0 && button('ghost', w('make_undo'), () => { c.pop(); if (!c.length) draft.inside = null; marks(); draw(); }), c.length > 0 && button('ghost', w('make_clear'), () => { draft.inside = null; marks(); draw(); }), count('make_nCorners', c.length, most)),
        h('div', { class: 'map big fill' }, Kit.plan({ inside: draft.inside, doors: draft.doors, places: draft.places, numbers: true, on: c.length })), standing(), tangled(c) && h('p', { class: 'note', 'data-bad': true }, w('make_tangled')),
        c.length > 0 && h('div', { class: 'field row' }, h('div', { class: 'grow' }, h('span', { class: 'label' }, w('make_height')), h('small', {}, w('make_heightHelp'))), h('div', { class: 'stepper' },
          h('button', { type: 'button', 'aria-label': w('less'), 'data-k': 'lower', disabled: draft.height <= 2, onclick: () => tall(-0.5) }, icon('minus')), h('b', {}, `${draft.height} m`), h('button', { type: 'button', 'aria-label': w('more'), 'data-k': 'higher', disabled: draft.height >= 40, onclick: () => tall(0.5) }, icon('plus'))))];
    },
    places: () => [help('make_placesHelp'), h('ul', { class: 'lines tall' }, PLACES.map((p) => {
      const at = draft.places[p];
      return h('li', { class: at ? 'on' : '' }, icon(Kit.PLACE_ICONS[p]), h('div', { class: 'grow' }, h('b', {}, w(p)), h('small', {}, at ? w('make_isSet') : w(`make_${p}Help`))), at && p === 'garage' && stepper('spaces', 0, maximum('spaces', 20), 1, w('make_cars'), String), at && p === 'storage' && [stepper('slots', 0, maximum('slots', 200), 10, w('make_slots'), String), stepper('weight', 0, maximum('weight', 1e8), 50000, w('make_weight'), (n) => `${(n / 1000).toLocaleString('en-US')} kg`)],
        at && h('button', { type: 'button', class: 'btn btn-ghost only', title: w('make_takeAway'), 'aria-label': `${w('make_takeAway')}: ${w(p)}`, 'data-k': `no ${p}`, onclick: () => { delete draft.places[p]; marks(); draw(); } }, icon('cross')),
        button('ghost', w('make_here'), async () => { const r = await ask('here'); if (!r.ok) return told(r.text, true); set(p, r.value); }, { 'data-k': `here ${p}` }), button('ghost', w('make_walk'), () => walk(p), { icon: 'walk', 'data-k': `walk ${p}` }));
    })), h('div', { class: 'map big fill' }, Kit.plan({ inside: draft.inside, doors: draft.doors, places: draft.places }))],
    price() {
      const missing = lacks();
      readGround();
      return [help('make_priceHelp'), h('div', { class: 'half' }, amount('price', w('make_price'), w('make_priceText')), amount('rent', w('make_rent'), w('make_rentText', { often: Kit.often(usual.days) }))), draft.lived && h('p', { class: 'note' }, w('make_livedText')), standing(),
        h('ul', { class: 'lines check' }, STEPS.map(([key], i) => h('li', { class: missing[key] ? 'bad' : done(key) ? 'on' : '' }, icon(missing[key] ? 'cross' : done(key) ? 'check' : 'minus'), h('div', { class: 'grow' }, h('b', {}, w(`make_step_${key}`)), h('small', {}, missing[key] || w(done(key) ? 'make_ok' : 'make_optional'), key === 'places' && done(key) && [': ', PLACES.filter((p) => draft.places[p]).map((p) => w(p)).join(', ')])), i < 4 && h('button', { type: 'button', class: 'link', 'data-k': `fix ${key}`, onclick: () => goto(i) }, w('make_change')))))];
    },
  };
  // 0 is as the server's settings have it: that number is shown with it.
  const stepper = (key, least, most, by, title, say) => h('div', { class: 'sized' }, h('span', { class: 'label' }, title), h('div', { class: 'stepper' }, h('button', { type: 'button', 'aria-label': `${title}: ${w('less')}`, 'data-k': `${key} -`, disabled: draft[key] <= least, onclick: () => { draft[key] = Math.max(least, draft[key] - by); draw(); } }, icon('minus')), h('b', {}, draft[key] ? say(draft[key]) : usual[key] ? w('make_usualIs', { n: say(usual[key]) }) : w('make_usual')), h('button', { type: 'button', 'aria-label': `${title}: ${w('more')}`, 'data-k': `${key} +`, disabled: draft[key] >= most, onclick: () => { draft[key] = Math.min(most, draft[key] + by); draw(); } }, icon('plus'))));
  function tall(by) { draft.height = Math.max(2, Math.min(40, draft.height + by)); draft.inside.top = draft.inside.bottom + draft.height; draw(); }
  function set(p, at) { draft.places[p] = { x: at.x, y: at.y, z: at.z, ...(p === 'garage' || p === 'wake' ? { h: at.h || 0 } : {}) }; marks(); draw(); }

  // Set while walking: the same as by hand, and the line on the screen says how far it is.
  function point(m) {
    if (!draft || !m.at) return;
    if (m.step === 'doors') toggleDoor(m.at);
    else if (m.step === 'inside') {
      const c = [...Kit.corners(draft.inside), { x: m.at.x, y: m.at.y }], low = Math.min(draft.inside?.bottom ?? Infinity, m.at.z - 1.2); // they stand about a metre over the floor
      if (c.length > maximum('corners', 16)) return;
      draft.inside = { corners: c, bottom: low, top: low + draft.height }; marks(); draw();
    } else if (PLACES.includes(m.step)) set(m.step, m.at);
    if (walking) ask('tally', { n: tally(m.step) });
  }

  // ---------------------------------------------------------------- the outline from above: the camera looks straight down, a click is a corner

  // lens: where a place on the floor is on the screen: {x, y} lies at {sx, sy}, a metre east moves it by {ax, ay}, a metre north by {bx, by}.
  const toScreen = (p) => ({ x: (lens.sx + lens.ax * (p.x - lens.x) + lens.bx * (p.y - lens.y)) * innerWidth, y: (lens.sy + lens.ay * (p.x - lens.x) + lens.by * (p.y - lens.y)) * innerHeight });
  function toFloor(px, py) {
    const u = px / innerWidth - lens.sx, v = py / innerHeight - lens.sy, det = lens.ax * lens.by - lens.bx * lens.ay;
    return { x: Math.round((lens.x + (u * lens.by - v * lens.bx) / det) * 100) / 100, y: Math.round((lens.y + (v * lens.ax - u * lens.ay) / det) * 100) / 100 };
  }
  const floor = () => draft.inside?.bottom ?? (draft.doors[0] ? draft.doors[0].z - 1.2 : null);
  async function sky(on, move = {}) {
    const r = await ask('sky', { on, z: floor() ?? false, at: Kit.corners(draft.inside)[0] ?? draft.doors[0] ?? false, ...move });
    if (!on || !r.ok) { lens = null; root.querySelector('#sky')?.remove(); root.querySelector('#page').hidden = false; if (!r.ok) told(r.text, true); draw(); marks(); return; }
    lens = r.value; root.querySelector('#page').hidden = true;
    if (draft.inside == null) draft.floor = lens.z;
    drawSky();
  }
  function corner(p) {
    const c = [...Kit.corners(draft.inside), p], low = draft.inside?.bottom ?? draft.floor ?? lens.z;
    if (c.length > maximum('corners', 16)) return;
    draft.inside = { corners: c, bottom: low, top: low + draft.height }; drawSky();
  }
  const NS = (tag, props) => { const el = document.createElementNS('http://www.w3.org/2000/svg', tag); for (const [k, v] of Object.entries(props)) el.setAttribute(k, v); return el; };
  function drawSky() {
    let el = root.querySelector('#sky');
    if (!el) { el = h('div', { id: 'sky' }, h('div', { class: 'glass' }), h('div', { class: 'tray panel' })); root.append(el); skyMouse(el.firstChild); }
    const c = Kit.corners(draft.inside).map(toScreen), svg = NS('svg', { width: '100%', height: '100%' }), bad = tangled(Kit.corners(draft.inside));
    if (c.length > 1) svg.append(NS(c.length > 2 ? 'polygon' : 'polyline', { class: bad ? 'bad' : '', points: c.map((p) => `${p.x.toFixed(1)},${p.y.toFixed(1)}`).join(' ') }));
    draft.doors.map(toScreen).forEach((p, i) => svg.append(NS('rect', { class: i ? 'door' : 'door main', x: p.x - 7, y: p.y - 7, width: 14, height: 14 })));
    c.forEach((p, i) => svg.append(NS('rect', { class: i === c.length - 1 ? 'corner on' : 'corner', x: p.x - 5, y: p.y - 5, width: 10, height: 10 })));
    el.firstChild.replaceChildren(svg);
    const low = floor() ?? lens.z, base = draft.doors[0]?.z ?? lens.z + 1.2, step = (text, down, up, value) => h('div', { class: 'level' }, h('span', { class: 'label' }, text), h('div', { class: 'stepper' }, h('button', { type: 'button', 'aria-label': `${text}: ${w('less')}`, onclick: down }, icon('minus')), h('b', {}, value), h('button', { type: 'button', 'aria-label': `${text}: ${w('more')}`, onclick: up }, icon('plus'))));
    const lift = (by) => { if (draft.inside) { draft.inside.bottom += by; draft.inside.top += by; } draft.floor = low + by; sky(true); };
    put(el.lastChild, h('b', { class: 'plate display' }, w('make_step_inside')), h('p', {}, w(bad ? 'make_tangled' : 'make_skyHelp')), step(w('make_floor'), () => lift(-0.5), () => lift(0.5), `${(low + 1.2 - base).toFixed(1)} m`),
      step(w('make_height'), () => { if (draft.height > 2) { draft.height -= 0.5; if (draft.inside) draft.inside.top -= 0.5; drawSky(); } }, () => { if (draft.height < 40) { draft.height += 0.5; if (draft.inside) draft.inside.top += 0.5; drawSky(); } }, `${draft.height} m`),
      h('span', { class: 'count' }, w('make_nCorners', { n: c.length, most: maximum('corners', 16) })), button('ghost', w('make_undo'), undo, { disabled: !c.length }), button('primary', w('make_done'), () => sky(false), { icon: 'check' }));
  }
  function undo() { const c = Kit.corners(draft.inside); c.pop(); if (!c.length) { draft.floor = draft.inside?.bottom ?? draft.floor; draft.inside = null; } drawSky(); }
  // A click sets a corner, held and moved it takes the view along; the wheel goes up and down.
  let late = null;
  function move(dx, dy, zoom) {
    const go = !late;
    late = { dx: (late?.dx ?? 0) + dx, dy: (late?.dy ?? 0) + dy, zoom: (late?.zoom ?? 0) + zoom };
    if (go) setTimeout(async () => { const m = late; late = null; if (lens) await sky(true, m); }, 60);
  }
  function skyMouse(el) {
    let from = null, far = false;
    el.addEventListener('pointerdown', (e) => { from = [e.clientX, e.clientY]; far = false; });
    el.addEventListener('pointermove', (e) => {
      if (!from || (!far && Math.hypot(e.clientX - from[0], e.clientY - from[1]) < 6)) return;
      const a = toFloor(...from), b = toFloor(e.clientX, e.clientY);
      far = true; from = [e.clientX, e.clientY]; move(a.x - b.x, a.y - b.y, 0);
    });
    el.addEventListener('pointerup', (e) => { if (from && !far && lens) corner(toFloor(e.clientX, e.clientY)); from = null; });
    el.addEventListener('wheel', (e) => move(0, 0, Math.sign(e.deltaY)), { passive: true });
  }

  // What already stands within the walls: asked for once for each outline.
  async function readGround() {
    const inside = cargo().inside, key = JSON.stringify(inside);
    if (!inside || inside.corners.length < 3 || ground?.key === key) return;
    ground = { key };
    const r = await ask('ground', { inside });
    if (ground.key !== key || !draft || !r.ok) return;
    ground = { key, ...r.value }; draw();
  }
  // Places of the server within the walls: a business may be round one, a home is refused.
  const taken = () => (draft.kind === 'business' || ground?.key !== JSON.stringify(cargo().inside) ? [] : list(ground.places));
  const standing = () => { const all = [...list(ground?.places), ground?.plants > 0 && w('make_plants', { n: ground.plants })].filter(Boolean); return all.length > 0 && draft.inside && h('p', { class: 'note', 'data-bad': taken().length > 0 }, w('make_ground', { list: all.join(', ') })); };
  function goto(i) {
    if (!draft || i === step || !STEPS[i]) return;
    const back = i < step;
    step = i; draw(); swap(root.querySelector('.work'), back);
  }

  // ---------------------------------------------------------------- drawing

  function steps() {
    const rail = root.querySelector('.rail'), all = draft ? STEPS : FILTERS, key = draft ? 'steps' : 'list';
    if (rail.dataset.tabs !== key) {
      rail.dataset.tabs = key;
      rail.replaceChildren(h('span', { class: 'm-select' }), h('span', { class: 'sign', 'aria-hidden': 'true' }, icon('home')), ...all.map(([k, i], n) => h('button', { type: 'button', 'data-tab': k, 'data-k': `tab ${k}`, 'data-in': true, onclick: () => { if (draft) goto(n); else { filter = k; draw(); swap(root.querySelector('.work')); } } },
        icon(i), h('span', {}, draft && h('em', {}, `${n + 1}`), w(`make_${draft ? 'step' : 'show'}_${k}`)), h('i', { class: 'tag' }))));
    }
    [...rail.querySelectorAll('button')].forEach((b, i) => {
      b.setAttribute('aria-current', String(draft ? i === step : b.dataset.tab === filter));
      const tag = b.querySelector('.tag'), ok = draft && done(b.dataset.tab);
      tag.className = `tag${ok ? ' ok' : ''}`;
      tag.replaceChildren(draft ? (ok ? icon('check') : '') : String(homes.filter((e) => fits(e, b.dataset.tab)).length));
    });
    mark(rail);
  }
  function side() {
    put(root.querySelector('.beside'), draft ? [h('p', { class: 'eyebrow seen' }, icon('eye'), w('make_preview')), h('div', { class: 'preview', 'data-scroll': 'preview' }, Kit.face(cardOf(draft), entryOf(draft), null))] : chosen());
  }
  function draw() {
    if (!root.querySelector('#page')) root.replaceChildren(h('div', { id: 'page', class: 'panel m-pop staff' }, h('nav', { class: 'rail', 'data-marks': true }), h('div', { class: 'side' }, h('header', { class: 'top' }), h('div', { class: 'desk' }, h('div', { class: 'work' }), h('aside', { class: 'beside' })), h('p', { id: 'told', role: 'status', hidden: true }))));
    const [key] = STEPS[step], last = step === STEPS.length - 1;
    put(root.querySelector('.top'), h('div', { class: 'title' }, plate(draft ? w(`make_step_${key}`) : w('make_title')), h('p', { class: 'eyebrow' }, draft ? [h('span', {}, w(draft.id ? 'make_editing' : 'make_making')), draft.name && name(draft.name)] : h('span', {}, w('make_sub', { n: homes.length })))), Kit.close());
    put(root.querySelector('.work'), draft ? [h('div', { class: 'steps', 'data-scroll': `step ${key}` }, STEP[key]()), h('footer', {},
      button('ghost', w(step ? 'make_back' : 'make_toList'), () => (step ? goto(step - 1) : leave())), h('span', { class: 'grow' }),
      button(last && !draft.closed ? 'primary' : 'ghost', w(draft.closed ? 'make_save' : 'make_saveOpen'), () => save(false), { disabled: busy }),
      last ? draft.closed && button('primary', w('make_publish'), () => save(true), { disabled: busy, icon: 'check' }) : button('primary', w('make_next'), () => goto(step + 1)))] : table);
    root.querySelector('.desk').toggleAttribute('data-bare', !draft && !homes.length);
    side(); steps(); mark(root.querySelector('.table'));
  }

  Kit.pages.staff = {
    open(m) {
      homes = list(m.list).filter((e) => e && typeof e === 'object'); limits = m.limits ?? {}; usual = m.usual ?? {};
      walking = false; lens = null; root.classList.remove('away'); made.clear(); // the words may be others
      root.replaceChildren(); full = null; draw();
      if (draft) marks();
      if (m.id && !draft) pick(m.id); else if (picked && !draft) pick(picked);
    },
    message(m) {
      if (m.action === 'list') { homes = list(m.list); if (root.querySelector('#page')) draw(); }
      else if (m.action === 'point') point(m);
      else if (m.action === 'back') { walking = false; root.classList.remove('away'); requestAnimationFrame(() => root.querySelectorAll('[data-marks]').forEach(mark)); }
      else if (m.action === 'told') told(str(m.text), m.bad === true);
    },
    key(e) {
      if (lens) {
        const by = { ArrowUp: [0, 3], ArrowDown: [0, -3], ArrowLeft: [-3, 0], ArrowRight: [3, 0], KeyW: [0, 3], KeyS: [0, -3], KeyA: [-3, 0], KeyD: [3, 0] }[e.code];
        if (by) move(...by, 0); else if (e.key === 'Backspace') undo(); else if (e.key === 'Escape') sky(false);
        return true;
      }
      if (e.key === 'Escape' && draft) { leave(); return true; }
      return false;
    },
    // Above the house: the arrows move, A sets a corner in the middle, X takes the last away, B is done.
    pad(key) {
      if (!lens) return false;
      const by = { up: [0, 2], down: [0, -2], left: [-2, 0], right: [2, 0] }[key];
      root.querySelector('#sky').dataset.pad = '';
      if (by) move(...by, 0); else if (key === 'a') corner(toFloor(innerWidth / 2, innerHeight / 2)); else if (key === 'x') undo(); else if (key === 'b') sky(false); else if (key === 'lb' || key === 'rb') move(0, 0, key === 'lb' ? 1 : -1);
      return true;
    },
    shut() { lens = null; made.clear(); },
  };

  // The line on the screen while staff walk: words from the game, no focus.
  const strip = document.getElementById('strip');
  addEventListener('message', ({ data: m }) => {
    if (m?.action === 'close') strip.hidden = true;
    if (m?.action !== 'strip') return;
    strip.hidden = !m.text;
    if (m.text) strip.replaceChildren(h('b', { class: 'plate display' }, str(m.title)), h('span', {}, str(m.text)), ...list(m.keys).map((k) => h('span', { class: 'keys' }, h('kbd', { class: 'kbd' }, str(k.key)), str(k.text))));
  });
})();
