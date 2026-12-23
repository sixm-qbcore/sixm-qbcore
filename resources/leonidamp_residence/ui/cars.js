// Cars: the garage of a home, as a part of its page or alone for whoever may use only the garage, and all cars of somebody
// from the phone. The server says where each is, what may be done and for how much.
//
// To the page:    {action: "open", mode: "garage", id | false, name}, {action: "cars"}: something changed, read them again
// From the page:  cars {home}, car {action, vehicle, args}, people {}, spot {x, y}, close {}
'use strict';
Kit.cars = (() => {
  const { root, h, icon, str, list, w, money, name, plate, ask, button, put, confirm } = Kit;
  const ORDER = ['here', 'out', 'home', 'garage', 'impound'];
  let box = null, home = false, o = {}, data = null, why = '', open = null, turn = 0;

  async function read() {
    const mine = ++turn, r = await ask('cars', { home: home || false });
    if (mine !== turn || !box) return;
    if (r.ok) { data = r.value ?? {}; why = ''; } else { why = r.text; data = null; }
    draw();
  }
  async function act(action, car, args = {}) {
    const r = await ask('car', { action, vehicle: car.id, args: home ? { home, ...args } : args });
    o.told(r.ok ? w(`car_${action}`, { car: car.label }) : r.text, !r.ok);
    read();
    return r;
  }
  // Paid: the sum is asked about, and sent as it was shown.
  const pay = (action, car, fee, key) => confirm({ title: w(`${key}Title`), text: w(`${key}Text`, { car: car.label }), rows: [[w('price'), fee > 0 ? money(fee) : w('nothing'), 'sum']], yes: w(`${key}Yes`), run: () => act(action, car, { expected: fee }) });
  async function give(car) {
    const r = await ask('people');
    if (!r.ok) return o.told(r.text, true);
    const all = list(r.value), state = { to: all[0]?.source };
    const people = all.length ? h('div', { class: 'people', role: 'radiogroup', 'aria-label': w('who') }, all.map((p) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(p.source === state.to), onclick: (e) => { state.to = p.source; for (const b of people.children) b.setAttribute('aria-checked', String(b === e.currentTarget)); } }, icon('person'), name(p.name)))) : h('p', { class: 'nobody' }, icon('person'), w('nobody'));
    confirm({ title: w('carKeyTitle'), text: w('carKeyText', { car: car.label }), body: people, yes: w('giveKeyYes'), check: () => !state.to && w('nobody'), run: () => act('key', car, { to: state.to }) });
  }

  const place = (c) => (c.where === 'here' ? w('carHere') : c.where === 'out' ? (Number.isFinite(c.far) ? w('carOutFar', { n: Math.round(c.far) }) : w('carOut')) : c.where === 'impound' ? w('carImpound', { price: money(c.fee) }) : str(c.place) || w('carElsewhere'));
  function row(c) {
    const fees = data.fees ?? {}, keys = list(c.keys), most = Number(data.mostKeys) || 0, shown = open === c.id, does = [];
    if (c.where === 'here') does.push(button('primary', w('carTake'), () => act('take', c), { disabled: c.takes !== true, 'data-k': `take ${c.id}` }));
    if (c.where === 'out') {
      if (Number.isFinite(c.x)) does.push(button('ghost', w('way'), async () => { const r = await ask('spot', { x: c.x, y: c.y }); o.told(r.ok ? w('carWay', { car: c.label }) : r.text, !r.ok); }, { icon: 'pin', 'data-k': `way ${c.id}` }));
      if (home && c.far <= 25) does.push(button('primary', w('carPark'), () => act('park', c), { 'data-k': `park ${c.id}` }));
      else if (c.mine) does.push(home ? button('ghost', w('carBring', { price: money(fees.bring) }), () => pay('bring', c, Number(fees.bring) || 0, 'carBring'), { 'data-k': `bring ${c.id}` }) : button('ghost', w('carBack', { price: money(fees.back) }), () => pay('bring', c, Number(fees.back) || 0, 'carBack'), { 'data-k': `bring ${c.id}` }));
    } else if (home && c.mine && (c.where === 'home' || c.where === 'garage')) does.push(button('ghost', w('carBring', { price: money(fees.bring) }), () => pay('bring', c, Number(fees.bring) || 0, 'carBring'), { 'data-k': `bring ${c.id}` }));
    if (c.mine) does.push(h('button', { type: 'button', class: 'btn btn-ghost only', title: w('carKeys'), 'aria-label': w('carKeys'), 'aria-expanded': String(shown), 'data-k': `keys ${c.id}`, onclick: () => { open = shown ? null : c.id; draw(); } }, icon('key')));
    else if (o.me?.()) does.push(button('ghost', w('backKeyGo'), () => confirm({ title: w('backKeyGo'), text: w('carKeyBack', { car: c.label }), yes: w('backKeyGo'), danger: true, run: () => act('unkey', c, { citizenid: o.me() }) }), { 'data-k': `back ${c.id}` }));
    return [h('li', { class: 'car', 'data-where': c.where }, icon('car'), h('div', { class: 'grow' }, h('b', {}, str(c.label), h('span', { class: 'number' }, str(c.plate))), h('small', {}, place(c), !c.mine && c.owner && [' · ', w('carOf', { name: c.owner })])), does),
      shown && h('li', { class: 'inner' }, h('div', { class: 'grow' }, keys.length ? h('ul', { class: 'holders' }, keys.map((k) => h('li', {}, icon('person'), name(k.name), h('button', { type: 'button', class: 'link', 'data-k': `x ${c.id} ${k.citizenid}`, onclick: () => act('unkey', c, { citizenid: k.citizenid }) }, w('takeKeyYes'))))) : h('p', { class: 'muted' }, w('carNoKeys'))),
        button('ghost', w('giveKey'), () => give(c), { icon: 'plus', disabled: most > 0 && keys.length >= most, 'data-k': `give ${c.id}` }))];
  }
  function draw() {
    if (!box) return;
    if (why) return put(box, h('div', { class: 'empty' }, icon('lock'), h('strong', { class: 'display' }, w('refused')), h('p', { role: 'alert' }, why), button('ghost', w('again'), () => { why = ''; draw(); read(); })));
    if (!data) return put(box, h('div', { class: 'wait', role: 'status', 'aria-busy': 'true', 'aria-label': w('loading') }, [1, 2, 3].map(() => h('i'))));
    const cars = list(data.list).slice().sort((a, b) => ORDER.indexOf(a.where) - ORDER.indexOf(b.where) || str(a.label).localeCompare(str(b.label))), spaces = Number(data.spaces) || 0, used = Number(data.used) || 0;
    const bar = h('div', { class: `bar${used >= spaces ? ' is-low' : ''}`, role: 'img', 'aria-label': w('spacesUsed', { n: used, most: spaces }) }, h('i')); Motion.bar(bar, spaces ? used / spaces : 0);
    const part = (title, all) => all.length > 0 && [h('h3', {}, title), h('ul', { class: 'lines' }, all.map(row))];
    put(box, home && spaces > 0 && h('div', { class: 'room' }, h('strong', { class: 'display' }, `${used} / ${spaces}`), h('div', { class: 'grow' }, h('small', {}, w(used >= spaces ? 'garageFull' : 'spacesUsed', { n: used, most: spaces })), bar), h('small', { class: 'tip' }, w('garageTip'))),
      cars.length === 0 && h('div', { class: 'empty' }, icon('car'), h('strong', { class: 'display' }, w('noCars')), h('p', {}, w(home ? 'noCarsText' : 'noCarsAtAll'))),
      part(w('carsHere'), cars.filter((c) => c.where === 'here')), part(w(home ? 'carsElsewhere' : 'carsYours'), cars.filter((c) => c.where !== 'here' && c.mine)), part(w('carsShared'), cars.filter((c) => c.where !== 'here' && !c.mine)),
      o.who && h('p', { class: 'who' }, icon('key'), h('span', { class: 'grow' }, `${w('garageWho')}: ${o.who.length ? o.who.join(', ') : w('garageOnlyYou')}`), h('button', { type: 'button', class: 'link', 'data-k': 'garage keys', onclick: o.keys }, w('manageKeys'))));
  }
  // Into `el`: the cars at home `id`, or all of theirs without one.
  function show(el, id, options) {
    if (id !== home || !box) { data = null; open = null; }
    box = el; home = id; o = options; why = '';
    draw(); read();
  }

  let me = null;
  Kit.pages.garage = {
    open(m) {
      me = str(m.me) || null;
      root.replaceChildren(h('div', { id: 'page', class: 'panel m-pop alone' }, h('div', { class: 'side' }, h('header', { class: 'top' }, h('div', { class: 'title' }, plate(m.id ? w('garage') : w('carsTitle')), m.name && h('p', { class: 'eyebrow' }, name(m.name))), Kit.close()), h('div', { id: 'content', 'data-scroll': 'content' }, h('div', { class: 'cars', 'data-in': true })), h('p', { id: 'told', role: 'status', hidden: true }))));
      box = null;
      show(root.querySelector('.cars'), Number(m.id) || false, { told: Kit.told, me: () => me });
    },
    message(m) { if (m.action === 'cars') read(); else if (m.action === 'told') Kit.told(str(m.text), m.bad === true); },
    shut() { box = null; },
  };
  return { show, read: () => box && box.isConnected && read() };
})();
