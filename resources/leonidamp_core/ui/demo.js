// Preview in an ordinary browser: open index.html?demo. Not part of the game (leave it out of resource.toml).
//   ?demo=inventory         one screen (the names are the keys of SCREENS)
//   &theme=light            one of THEMES
//   &bg=day | night | white | black, or &image=<address> for a picture of your own
//   &safe=0.5 &shift=90     the player's safe zone, and the money moved down
//   &hud=always             init.hudMode
//   &clean                  hides the switcher; &nogame leaves out the stand-ins for the game's own HUD
'use strict';

(() => {
  const query = new URLSearchParams(location.search);
  const { h } = UI;
  const send = (message) => window.dispatchEvent(new MessageEvent('message', { data: message }));
  const copy = (value) => JSON.parse(JSON.stringify(value));

  // ---------------------------------------------------------------- made-up data

  const THEMES = { default: {}, light: { style: 'light' }, dark: { style: 'dark' } };

  const CATALOG = {
    water: ['Water bottle', 500, 'Takes the edge off a long shift.', true],
    sandwich: ['Cuban sandwich', 350, 'Pressed, still warm.', true],
    coffee: ['Coffee', 250, '', true],
    phone: ['Phone', 180, 'Calls, messages and contacts.', true],
    id_card: ['ID card', 10, 'Show it to someone close by.', true],
    bandage: ['Bandage', 60, 'Stops light bleeding.', true],
    medkit: ['First aid kit', 900, 'Brings a player back on their feet. Medics only.', true],
    lockpick: ['Lockpick', 90, 'Opens a locked car. It can break.', true],
    radio: ['Radio', 320, '', true],
    car_key: ['Car key', 30, 'A key to one vehicle.', true],
    repair_kit: ['Repair kit', 2500, 'Fixes an engine by the road.', true],
    ammo_9mm: ['9 mm rounds', 12, '', false],
    fishing_bait: ['Shrimp bait', 20, '', false],
    scrap_metal: ['Scrap metal', 1000, 'Sell it at the recycling yard.', false],
    marked_bills: ['Marked bills', 5, 'Worth less than it says until somebody washes it.', false],
    rope: ['Rope', 1200, '', false],
    unknown_thing: ['Sealed package', 4000, '', false],
  };
  const item = (slot, name, count, metadata) => {
    const [label, weight, description, usable] = CATALOG[name];
    return { slot, name, label, count, weight, description, usable, metadata, ...LOOKS[name] };
  };
  const weigh = (inv) => ({ ...inv, items: inv.items.map(i => ({ ...i, weight: i.weight * i.count })), weight: inv.items.reduce((sum, i) => sum + i.weight * i.count, 0) });

  const LOOKS = { bandage: { kind: 'care' }, medkit: { rarity: 'uncommon' }, lockpick: { rarity: 'uncommon' }, radio: { rarity: 'uncommon', condition: 62 }, repair_kit: { rarity: 'rare' }, unknown_thing: { rarity: 'legendary' }, marked_bills: { rarity: 'epic' }, rope: { condition: 18 } };
  const GEAR = [{ place: 'phone', state: 'carried', slot: 1, name: 'phone', label: 'Phone' }, { place: 'radio', state: 'carried', slot: 8, name: 'radio', label: 'Radio', condition: 62 },
    { place: 'backpack', state: 'worn', name: 'lm_daypack', label: 'Daypack' }, { place: 'mask', state: 'none' }, { place: 'armour', state: 'none' }, { place: 'tool', state: 'none' }];
  const NEAR = { ground: true, trunk: true, glovebox: false, car: false };
  const whole = (label, left = 100, words = 'Unhurt', bleeding = false) => ({ label, left, level: left >= 100 ? 'whole' : bleeding || left < 50 ? 'heavy' : 'light', text: words, bleeding });
  // As leonidamp_bodycare and leonidamp_craftbench say it.
  const HEALTH = { parts: { head: whole('Head'), torso: whole('Chest', 88, 'Grazed'), left_arm: whole('Left arm', 42, 'Wounded', true), right_arm: whole('Right arm'), left_leg: whole('Left leg', 71, 'Grazed'), right_leg: whole('Right leg') },
    items: { bandage: { count: 8, able: true }, kit: { label: 'First aid kit', count: 2, able: true } }, words: { pick: 'Put a bandage on' }, tip: 'You are bleeding. A bandage stops it.' };
  const CRAFT = { title: 'By hand', recipes: [
    { id: 'bandage', item: 'bandage', label: 'Bandage', count: 2, seconds: 5, needs: [{ item: 'water', label: 'Water bottle', need: 1, have: 3 }, { item: 'scrap_metal', label: 'Scrap metal', need: 1, have: 0 }], why: 'missing' },
    { id: 'lockpick', item: 'lockpick', label: 'Lockpick', count: 2, seconds: 6, needs: [{ item: 'scrap_metal', label: 'Scrap metal', need: 2, have: 4 }] },
    { id: 'repair_kit', item: 'repair_kit', label: 'Repair kit', count: 1, seconds: 12, needs: [{ item: 'scrap_metal', label: 'Scrap metal', need: 5, have: 4 }, { item: 'lockpick', label: 'Lockpick', need: 1, have: 4 }], why: 'missing' }], queue: {}, shelf: {} };

  let player = { id: 'player', label: 'Pockets', slots: 30, maxWeight: 30000, items: [
    item(1, 'phone', 1), item(2, 'id_card', 1), item(3, 'water', 3), item(4, 'sandwich', 2), item(5, 'bandage', 8),
    item(7, 'medkit', 2), item(8, 'radio', 1), item(9, 'car_key', 1, { plate: '46EEK572' }), item(11, 'lockpick', 4),
    item(12, 'ammo_9mm', 48), item(13, 'marked_bills', 1250), item(18, 'coffee', 1)] };
  let trunk = { id: 'trunk-46EEK572', label: 'Trunk', slots: 40, maxWeight: 60000, items: [
    item(1, 'repair_kit', 1), item(2, 'scrap_metal', 36), item(3, 'rope', 2), item(4, 'fishing_bait', 60),
    item(6, 'water', 12), item(8, 'unknown_thing', 1)] };
  let worn = { id: 'bag', label: 'Daypack', slots: 40, maxWeight: 50000, items: [item(1, 'ammo_9mm', 120), item(2, 'repair_kit', 1), item(3, 'scrap_metal', 4), item(4, 'rope', 1)] };
  const nearby = [{ id: 14, name: 'Marcus Webb' }, { id: 27, name: '<b>Ines</b> Okafor' }];

  const people = [
    { citizenid: 'KTR48213', fullname: 'Rosa Delgado', dob: '1994-03-14', sex: 'f', job: 'Paramedic', cash: 1240, bank: 18300, lastPlayed: 1797200000 },
    { citizenid: 'BWN90377', fullname: 'Marcus Webb', dob: '1987-11-02', sex: 'm', job: 'Mechanic', cash: 85, bank: 4120, lastPlayed: '2026-11-30 21:14:05' },
    { citizenid: 'QHD11562', fullname: 'Ines Okafor', dob: '2001-06-27', sex: 'f', job: 'Unemployed', cash: 500, bank: 2500 },
  ];
  const models = {
    m: [{ id: 'm_casual', label: 'Casual', model: 'a1' }, { id: 'm_work', label: 'Work clothes', model: 'a2' }, { id: 'm_beach', label: 'Beach', model: 'a3' }, { id: 'm_suit', label: 'Suit', model: 'a4' }],
    f: [{ id: 'f_casual', label: 'Casual', model: 'b1' }, { id: 'f_work', label: 'Work clothes', model: 'b2' }, { id: 'f_beach', label: 'Beach', model: 'b3' }, { id: 'f_suit', label: 'Suit', model: 'b4' }],
  };

  // ---------------------------------------------------------------- screens

  const hud = () => send({ action: 'hud', visible: true, peek: false, id: 12, fullname: 'Rosa Delgado', job: 'Paramedic', grade: 'Field supervisor',
    onDuty: true, gang: '', cash: 3146, bank: 15150, dirty: 0, hunger: 64, thirst: 38 });
  const showInventory = (other) => send({ action: 'inventory', open: true, drop: true, name: 'Rosa Delgado', player: weigh(player), bag: weigh(worn), ...(other ? { other: weigh(trunk), kind: 'trunk' } : {}),
    nearby, gear: GEAR, tabs: [], near: NEAR, pages: { health: true, crafting: true }, health: 74, armour: 0.72 });
  const feed = (id, view) => send({ action: 'inventoryTab', id, view });
  // The same things as in the preview of Phantom Inventory's own page (index.html?demo=1), to lay the two side by side.
  function same() {
    const L = { cash: ['Cash', 0], id: ['ID card', 10], bandage: ['Bandage', 80, 'uncommon', true, 'Stops bleeding.', 1], water: ['Water', 500, '', true, '', 1], burger: ['Burger', 350, '', true, '', 1], car_key: ['Car keys', 60],
      lockpick: ['Lockpick', 60, 'uncommon', false, '', 1], pistol_ammo: ['Pistol ammo', 200, 'uncommon', true, '', 1], repairkit: ['Repair kit', 2500, 'rare'], scrap: ['Scrap', 1000, '', false, '', 1], rifle: ['Rifle', 3800, 'epic', true],
      radio: ['Radio', 400, 'rare', true], pistol: ['Pistol', 1000, 'uncommon', true], knife: ['Knife', 300, '', true] };
    const X = (slot, name, count = 1) => { const [label, w, rarity, usable, description, stack] = L[name]; return { slot, name, label, count, weight: w * count, rarity: rarity || undefined, usable: !!usable, description, stack: !!stack }; };
    const gear = (place, name, label, more) => ({ place, state: 'worn', name, label, ...more });
    send({ action: 'inventory', open: true, drop: true, name: 'BlckPhantom', kind: 'ground', near: { ground: true, trunk: true, stash: true }, pages: { health: true, crafting: true }, tabs: [], nearby, health: 74, armour: 0.72,
      player: { id: 'pockets', slots: 20, maxWeight: 30000, weight: 10320, items: [X(1, 'pistol'), X(2, 'knife'), X(3, 'bandage', 2), X(6, 'cash', 1240), X(7, 'id'), X(8, 'bandage', 5), X(9, 'water', 3), X(10, 'burger', 2), X(11, 'car_key'), X(12, 'lockpick', 4)] },
      bag: { id: 'bag', label: 'Duffel bag', slots: 15, maxWeight: 20000, weight: 9900, items: [X(1, 'pistol_ammo', 8), X(2, 'repairkit'), X(3, 'scrap', 2), X(4, 'rifle')] },
      other: { id: 'g', label: 'Ground', slots: 15, maxWeight: 50000, weight: 2900, items: [X(1, 'scrap', 2), X(2, 'radio'), X(3, 'water')] },
      gear: [gear('phone', 'phone', 'Phone'), gear('backpack', 'duffel', 'Duffel bag', { rarity: 'uncommon' }), gear('mask', 'mask', 'Mask'), gear('armour', 'vest', 'Armor', { rarity: 'rare', condition: 72 })] });
    feed('health', { parts: { ...HEALTH.parts, head: whole('Head'), torso: whole('Torso', 88, 'Bruised'), left_arm: whole('Left arm', 42, 'Hurt', true), left_leg: whole('Left leg', 71, 'Hurt') }, items: {}, tip: 'You are bleeding. Stop it before it drains you.' });
    feed('crafting', { recipes: [{ id: 1, item: 'bandage', label: 'Bandage', count: 2, seconds: 5, needs: [{ label: 'Water', need: 1, have: 3 }, { label: 'Scrap', need: 1, have: 2 }] }, { id: 2, item: 'lockpick', label: 'Lockpick', count: 2, seconds: 6, needs: [{ label: 'Scrap', need: 2, have: 2 }] },
      { id: 3, item: 'repairkit', label: 'Repair kit', count: 1, seconds: 12, needs: [{ label: 'Scrap', need: 5, have: 2 }, { label: 'Lockpick', need: 1, have: 4 }], why: 'missing' }] });
  }
  const showCharacters = (list) => {
    send({ action: 'characters', open: true, max: 4, canDelete: true, list, models });
    if (!new URLSearchParams(location.search).has('own')) send({ action: 'characterState', ready: true, wait: 0, outfits: true });
  };

  const CAR = { open: true, kind: 'car', speed: 87, fuel: 62, body: 96, odometer: 187.4, headlights: false, beams: false, indicators: 'off', locked: false };
  const kind = (key, label, icon, colour, count, now = 'on') => ({ key, label, icon, colour, count, now });
  const BLIP_KINDS = [
    { title: 'Around the city', kinds: [
      kind('city.banks', 'Banks', 'blip_location_bank', 'green', 14, 'always'), kind('city.stores', 'Stores', 'blip_store_convenience', 'teal', 27),
      kind('city.fuel', 'Petrol stations', 'blip_store_gas_station', 'yellow', 17, 'always'), kind('city.clothes', 'Clothes shops', 'blip_store_clothes', 'purple', 11),
      kind('city.hospitals', 'Hospitals', 'blip_marker_heart', 'red', 7), kind('city.police', 'Police stations', 'blip_location_police_station', 'black', 9),
      kind('city.barbers', 'Barbers', 'blip_store_barber', 'white', 7, 'off')] },
    { own: true, kinds: [
      kind('place.Bank', 'Bank', 'blip_location_bank', 'green', 1), kind('place.Garage', 'Garage', 'blip_garage', 'teal', 5),
      kind('place.Fuel', 'Fuel', 'blip_vehicle_fuel', 'grey', 4), kind('place.Job centre', 'Job centre', 'blip_ambient_info', 'purple', 1),
      kind('place.Casino', 'Casino', 'blip_tips_cash', 'pink', 1), kind('place.Party', 'Party', undefined, undefined, 1)] },
  ];

  const SCREENS = {
    // At the wheel. &dash=bars: the other look; &side=right: above the prompts; &unit=mph.
    drive() { hud(); send({ action: 'drive', ...CAR }); },
    night() { hud(); send({ action: 'drive', ...CAR, speed: 8, fuel: 11, body: 41, headlights: true, indicators: 'left', locked: false }); },
    parked() { hud(); send({ action: 'drive', ...CAR, speed: 0, fuel: 0, engine: false, locked: true, odometer: 0.4 }); },
    revs() { hud(); send({ action: 'drive', ...CAR, rpm: 0.9, gear: 3, headlights: true, beams: true }); },
    boat() { hud(); send({ action: 'drive', ...CAR, kind: 'boat', speed: 61 }); },
    plane() { hud(); send({ action: 'drive', ...CAR, kind: 'air', speed: 312, height: 486 }); },
    bicycle() { hud(); send({ action: 'drive', ...CAR, kind: 'pedal', speed: 23, fuel: false, odometer: false, body: false }); },
    // Nothing but a need that runs low.
    rest() { send({ action: 'hud', thirst: 16 }); },
    pay() {
      setTimeout(() => send({ action: 'hud', bank: 16000 }), 50);
      send({ action: 'notify', type: 'success', title: 'Salary paid', text: '$850 to your bank account', ms: 60000 });
    },
    spend() { setTimeout(() => send({ action: 'hud', cash: 3026, hunger: 89 }), 50); },
    duty() { setTimeout(() => send({ action: 'hud', onDuty: false }), 50); },
    // The player holds the show key.
    peek() {
      send({ action: 'hud', visible: false });
      send({ action: 'hud', visible: true, dirty: 820, peek: true });
      send({ action: 'prompt', visible: true, key: 'E', text: 'Open the trunk' });
    },
    notes() {
      send({ action: 'notify', type: 'info', text: 'Your shift starts at the hospital in five minutes.', ms: 60000 });
      send({ action: 'notify', type: 'success', title: 'Paycheck', text: '$450 went to your bank account.', ms: 60000 });
      send({ action: 'notify', type: 'warning', text: 'This car is low on fuel.', ms: 60000 });
      send({ action: 'notify', type: 'error', text: '<img src=x onerror=alert(1)> is not a place you can enter.', ms: 60000 });
      send({ action: 'notify', type: 'warning', text: 'This car is low on fuel.', ms: 60000 });
    },
    prompt() { send({ action: 'prompt', visible: true, key: 'E', text: 'Open the trunk' }); },
    progress() {
      send({ action: 'progress', open: true, id: 'p1', label: 'Bandaging Marcus Webb', ms: 8000, cancel: true });
      send({ action: 'prompt', visible: true, key: 'E', text: 'Talk to the nurse' });
    },
    characters() { showCharacters(people); },
    create() { showCharacters({}); },
    inventory() { showInventory(true); feed('health', HEALTH); },
    pockets() { showInventory(false); feed('health', HEALTH); },
    health() { showInventory(false); feed('health', HEALTH); document.querySelector('[data-page=health]').click(); },
    crafting() { showInventory(false); feed('health', HEALTH); document.querySelector('[data-page=crafting]').click(); },
    same,
    quick() { hud(); send({ action: 'quick', slot: 3, items: weigh(player).items.filter((i) => i.slot <= 5) }); },
    edit() { hud(); send({ action: 'hud', health: 82 }); send({ action: 'edit', open: true, scene: query.get('scene') ?? 'hud', map: BLIP_KINDS }); },
    menu() {
      send({ action: 'menu', open: true, id: 'm1', title: 'Bayside corner store', subtitle: 'Open all night', items: [
        { label: 'Water bottle', right: '$2', icon: 'water' },
        { label: 'Cuban sandwich', right: '$6', icon: 'sandwich' },
        { label: 'Coffee', right: '$3', icon: 'coffee' },
        { label: 'Bandage', description: 'Stops light bleeding', right: '$15', icon: 'bandage' },
        { label: 'Phone', description: 'You already carry one', right: '$220', icon: 'phone', disabled: true },
        { label: 'Fishing rod', description: 'Comes with ten shrimp', right: '$80', icon: 'rod' },
        { label: 'Talk to the clerk', icon: 'person' },
      ] });
    },
    blips() {
      send({ action: 'menu', open: true, id: 'symbols', title: 'Map symbols', items: [
        { label: 'Bar', description: 'Shops', blip: 'blip_store_bar' },
        { label: 'Barber', blip: 'blip_store_barber', right: '32 m' },
        { label: 'Unnamed symbol', blip: '0xfef0efca', disabled: true },
        { label: 'Information', blip: 'unknown', icon: 'info' },
        { label: 'No marker' },
      ] });
    },
    submenu() {
      send({ action: 'menu', open: true, id: 'm2', back: true, title: 'Standing', items: [
        { label: 'Looking', right: '26' }, { label: 'Moods', right: '8' }, { label: 'Doing something', right: '64' }, { label: 'Ways of standing', right: '34' },
      ] });
    },
    dialog() {
      send({ action: 'dialog', open: true, id: 'd1', title: 'Register this vehicle', text: 'The plate is checked against the city register.', confirm: 'Register', fields: [
        { name: 'plate', label: 'Plate', type: 'text', required: true, min: 2, max: 8, placeholder: '46EEK572' },
        { name: 'price', label: 'Price', type: 'number', required: true, min: 1, max: 100000, default: 2500 },
        { name: 'class', label: 'Vehicle type', type: 'select', required: true, options: [
          { value: 1, label: 'Car' }, { value: 2, label: 'Motorcycle' }, { value: 3, label: 'Boat' }, { value: 4, label: 'Truck' }, { value: 5, label: 'Trailer' }] },
        { name: 'plan', label: 'Insurance', type: 'select', default: 'basic', options: [{ value: 'none', label: 'None' }, { value: 'basic', label: 'Basic' }, { value: 'full', label: 'Full' }] },
        { name: 'terms', label: 'The car is mine to register', type: 'check', required: true }] });
    },
    longform() {
      const fields = [{ name: 'label', label: 'Name on the map', type: 'text', default: 'Blackjack' }, { name: 'name', label: 'Short name', type: 'text', default: '3' }];
      for (const name of ['company', 'minimum', 'maximum', 'seats', 'decks', 'croupier', 'dealerHits', 'payout', 'insurance', 'split', 'double', 'surrender', 'limit']) {
        fields.push({ name, label: `${name}: a setting of the table`, type: 'text', default: '' });
      }
      fields.push({ name: 'people', label: 'Someone standing there', type: 'select', default: '', options: [{ value: '', label: 'As usual' }, { value: 'none', label: 'Nobody' }, { value: 'yes', label: 'Someone' }] });
      fields.push({ name: 'marker', label: 'Ground marker', type: 'select', default: '', options: [{ value: '', label: 'As usual' }, { value: 'none', label: 'None' }, { value: 'cylinder', label: 'Column' }, { value: 'chevron', label: 'Arrow' }] });
      send({ action: 'dialog', open: true, id: 'd3', title: 'Blackjack', text: 'It goes where you stand.', confirm: 'Put it here', fields });
    },
    confirm() { send({ action: 'dialog', open: true, id: 'd2', title: 'Sell the car to Marcus Webb?', text: 'You get $2,500 and lose the key.' }); },
    death() { send({ action: 'death', visible: true, seconds: 8, fee: 500, canRespawn: true }); },
  };

  function reset() {
    for (const action of ['menu', 'dialog', 'characters', 'inventory', 'progress']) send({ action, open: false });
    for (const action of ['death', 'prompt']) send({ action, visible: false });
    send({ action: 'drive', open: false });
    hud();
  }

  // ---------------------------------------------------------------- the Luau side, stubbed

  const posts = [];
  window.demo = { posts, send, people, get player() { return player; }, get trunk() { return trunk; }, refuse: null };

  function moveItem(body) {
    const box = { player, bag: worn, other: trunk };
    const from = box[body.from].items;
    const to = box[body.to].items;
    const source = from.find((i) => i.slot === body.fromSlot);
    if (!source || body.count > source.count) return 'That item has moved.';
    let slot = body.toSlot;
    if (slot === 0 && body.from !== body.to) {
      const match = to.find((i) => i.name === source.name && JSON.stringify(i.metadata) === JSON.stringify(source.metadata));
      slot = match?.slot ?? 1;
      while (!match && to.some((i) => i.slot === slot)) slot += 1;
      if (slot > box[body.to].slots) return 'There is no free slot.';
    }
    const target = to.find((i) => i.slot === slot);
    if (body.from !== body.to && weigh(box[body.to]).weight + source.weight * body.count > box[body.to].maxWeight) return 'That is too heavy to fit.';
    if (target && target.name !== source.name) {
      if (body.count < source.count) return 'That slot is taken.';
      from.splice(from.indexOf(source), 1);
      to.splice(to.indexOf(target), 1);
      to.push({ ...source, slot });
      from.push({ ...target, slot: body.fromSlot });
      return '';
    }
    if (target) target.count += body.count;
    else to.push({ ...source, slot, count: body.count });
    source.count -= body.count;
    if (source.count === 0) from.splice(from.indexOf(source), 1);
    return '';
  }

  const ANSWERS = {
    inventoryMove(body) { const error = moveItem(body); if (!error) showInventory(current !== 'pockets'); return error; },
    inventoryPage(body) { if (body.id === 'crafting' && current !== 'same') setTimeout(() => feed('crafting', CRAFT), 20); },
    inventorySort(body) {
      const box = body.side === 'other' ? trunk : player, first = body.side === 'other' ? 1 : 6;
      const rest = box.items.filter((i) => i.slot >= first).sort((a, b) => (body.by === 'weight' ? b.weight * b.count - a.weight * a.count : a.label.localeCompare(b.label)));
      rest.forEach((i, n) => { i.slot = first + n; });
      showInventory(current !== 'pockets');
    },
    inventoryBulk(body) {
      const [from, to] = body.from === 'other' ? ['other', 'player'] : ['player', 'other'];
      const names = new Set(({ player, other: trunk })[to].items.map((i) => i.name));
      for (const i of [...({ player, other: trunk })[from].items]) if (body.what === 'all' || (i.slot > 5 && names.has(i.name))) moveItem({ from, fromSlot: i.slot, to, toSlot: 0, count: i.count });
      showInventory(true);
    },
    inventoryUse(body) { return take(body.slot, 1); },
    inventoryGive(body) { return take(body.slot, body.count); },
    inventoryDrop(body) { return take(body.slot, body.count); },
    inventoryDestroy(body) { return take(body.slot, body.count); },
    characterSelect() { setTimeout(() => send({ action: 'characters', open: false }), 900); },
    // As the game does with people shown: no wait, and an outfit at random read back
    // a moment after it stands (`roll`). Without people shown (?demo=characters&own):
    // a new look comes some seconds after the last one.
    characterLook(body) {
      if (!new URLSearchParams(location.search).has('own')) {
        if (body.roll) {
          const preset = (Math.random() * 2 ** 32 >>> 0).toString(16).padStart(8, '0');
          setTimeout(() => send({ action: 'characterState', ready: true, wait: 0, outfits: true, read: { model: body.model, roll: body.roll, preset } }), 600);
        }
        return;
      }
      clearInterval(ANSWERS.lookTimer);
      let wait = 4;
      send({ action: 'characterState', ready: false, wait });
      ANSWERS.lookTimer = setInterval(() => {
        wait -= 1;
        send({ action: 'characterState', ready: wait <= 0, wait: Math.max(0, wait) });
        if (wait <= 0) clearInterval(ANSWERS.lookTimer);
      }, 1000);
    },
    characterDelete(body) { setTimeout(() => showCharacters(people.filter((p) => p.citizenid !== body.citizenid)), 700); },
    characterCreate(body) {
      if (body.lastname === 'Taken') setTimeout(() => send({ action: 'charactersError', text: 'That name is already in use.' }), 500);
      else setTimeout(() => send({ action: 'characters', open: false }), 900);
    },
    editOpen(body) { setTimeout(() => send({ action: 'edit', open: true, scene: body.scene, map: BLIP_KINDS }), 50); },
    editSave(body) { window.demo.ui = body.ui; },
    menuBack() { setTimeout(() => SCREENS.menu(), 100); },
    menuSelect() { setTimeout(() => send({ action: 'menu', open: false }), 250); },
    dialogSubmit() { setTimeout(() => send({ action: 'dialog', open: false }), 250); },
    respawn() { setTimeout(() => send({ action: 'death', visible: false }), 300); },
  };
  function take(slot, count) {
    const found = player.items.find((i) => i.slot === slot);
    found.count -= count;
    if (found.count <= 0) player.items.splice(player.items.indexOf(found), 1);
    showInventory(current !== 'pockets');
    return '';
  }

  window.fetch = async (url, options) => {
    const route = String(url).slice(1);
    const body = JSON.parse(options.body);
    posts.push([route, body]);
    console.log(route, options.body);
    const error = window.demo.refuse ?? ANSWERS[route]?.(body);
    return { json: async () => (error ? { ok: false, error } : { ok: true }) };
  };

  // ---------------------------------------------------------------- something to look at behind the page

  function scenery(kind) {
    const canvas = h('canvas', { style: 'position:fixed;inset:0;width:100%;height:100%;z-index:-1' });
    const w = canvas.width = innerWidth;
    const y = canvas.height = innerHeight;
    const g = canvas.getContext('2d');
    const fill = (color, ...box) => { g.fillStyle = color; g.fillRect(...box); };
    const blend = (top, bottom, a, b) => { const s = g.createLinearGradient(0, a, 0, b); s.addColorStop(0, top); s.addColorStop(1, bottom); return s; };
    let seed = 7;
    const random = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
    if (query.get('image')) {
      const picture = new Image();
      picture.onload = () => {
        const scale = Math.max(w / picture.width, y / picture.height);
        g.drawImage(picture, (w - picture.width * scale) / 2, (y - picture.height * scale) / 2, picture.width * scale, picture.height * scale);
        if (query.has('game')) standIns();
      };
      picture.src = query.get('image');
      return canvas;
    }
    if (kind === 'white' || kind === 'black') fill(kind === 'white' ? '#fff' : '#000', 0, 0, w, y);
    else {
      const night = kind === 'night';
      fill(night ? blend('#070b16', '#1c2137', 0, y * .5) : blend('#5fb2e6', '#f3f6ee', 0, y * .52), 0, 0, w, y);
      for (let x = w * .3; x < w; x += y * (.03 + random() * .05)) { // the far shore
        const tall = y * (.03 + random() * .16);
        const wide = y * (.03 + random() * .04);
        fill(night ? '#0b1020' : '#b9cdd6', x, y * .5 - tall, wide, tall);
        if (night) for (let n = 0; n < 14; n += 1) if (random() > .45) fill('#f4cf86', x + random() * wide * .9, y * .5 - random() * tall, y * .0022, y * .0034);
      }
      fill(night ? blend('#101a30', '#0a1120', y * .5, y * .64) : blend('#49a3b8', '#9fd8d3', y * .5, y * .64), 0, y * .5, w, y * .14);
      for (let n = 0; n < 160; n += 1) fill(night ? 'rgb(244 207 134 / .2)' : 'rgb(255 255 255 / .5)', random() * w, y * (.505 + random() * .125), y * .035 * random(), y * .0016);
      fill(night ? blend('#1a1a22', '#0c0c11', y * .63, y) : blend('#fdf3d8', '#ecd5a4', y * .63, y), 0, y * .63, w, y * .37);
      g.fillStyle = night ? '#05070c' : '#3f5d4c';
      for (const [px, size] of [[w * .1, .6], [w * .17, .42], [w * .9, .5]]) { // palms
        const base = y * .74;
        const top = base - y * size;
        const cx = px + y * .035;
        g.beginPath(); g.moveTo(px - y * .007, base); g.quadraticCurveTo(px + y * .03, (base + top) / 2, cx - y * .003, top);
        g.lineTo(cx + y * .003, top); g.quadraticCurveTo(px + y * .042, (base + top) / 2, px + y * .007, base); g.fill();
        for (let leaf = 0; leaf < 13; leaf += 1) {
          const turn = Math.PI * (.94 + leaf / 12 * 1.12);
          const far = y * size * (.3 + random() * .07);
          const [ex, ey] = [cx + Math.cos(turn) * far, top + Math.sin(turn) * far * .55 + far * .42];
          const [mx, my] = [cx + Math.cos(turn) * far * .55, top + Math.sin(turn) * far * .8 - far * .06];
          g.beginPath(); g.moveTo(cx, top); g.quadraticCurveTo(mx, my, ex, ey); g.quadraticCurveTo(mx + far * .03, my + far * .17, cx, top + far * .03); g.fill();
        }
      }
    }
    if (!query.has('nogame')) standIns();

    // Where the game draws its own HUD: plain shapes, so the page can be seen carrying it on.
    function standIns() {
      const u = y / 1080;
      const safe = Number(query.get('safe') ?? 0) * 108;
      const box = (x, top, wide, high, round) => { g.beginPath(); g.roundRect(x * u, top * u, wide * u, high * u, round * u); g.fill(); g.stroke(); };
      g.lineWidth = u;
      g.fillStyle = 'rgb(255 255 255 / .55)';
      g.strokeStyle = 'rgb(43 45 82 / .7)';
      for (const row of [45, 76, 107]) {
        box(33.5 + safe, row - 12.5 + safe, 25, 25, 12.5);
        box(65 + safe, row - 7.5 + safe, 224, 15, 0);
      }
      box(34 + safe, 885 - safe, 310, 168, 18);
    }
    return canvas;
  }

  // ---------------------------------------------------------------- switcher

  let current = Object.hasOwn(SCREENS, query.get('demo')) ? query.get('demo') : 'peek';
  const theme = { ...(THEMES[query.get('theme')] ?? {}) };
  if (query.get('style')) theme.style = query.get('style');
  for (const key of ['logo', 'displayFont']) if (query.get(key)) theme[key] = query.get(key);

  function show(name) {
    current = name;
    const to = new URLSearchParams(location.search);
    to.set('demo', name);
    history.replaceState(null, '', `?${to}`);
    reset();
    SCREENS[name]();
  }

  const go = (key, value) => { const to = new URLSearchParams(location.search); to.set(key, value); location.search = to; };
  const pick = (label, names, value, change) => {
    const select = document.createElement('select');
    select.setAttribute('aria-label', label);
    select.append(...names.map((name) => new Option(name, name, false, name === value)));
    select.addEventListener('change', () => change(select.value));
    return select;
  };

  let back = scenery(query.get('bg') ?? 'day');
  document.body.prepend(back);
  window.addEventListener('resize', () => { const next = scenery(query.get('bg') ?? 'day'); back.replaceWith(next); back = next; });
  if (!query.has('clean')) {
    const button = (title, onclick) => h('button', { type: 'button', onclick }, title);
    let cash = 3146;
    document.body.append(h('div', { style: 'position:fixed;top:8px;left:50%;transform:translateX(-50%);z-index:100;display:flex;flex-wrap:wrap;justify-content:center;gap:5px;padding:6px;background:var(--surface);border-top:2px solid var(--accent)' },
      pick('Screen', Object.keys(SCREENS), current, show),
      pick('Theme', Object.keys(THEMES), query.get('theme') ?? 'default', (v) => { document.documentElement.dataset.theme = v === 'default' ? 'auto' : v; }),
      pick('Background', ['day', 'night', 'white', 'black'], query.get('bg') ?? 'day', (v) => go('bg', v)),
      pick('Motion', ['full', 'reduced'], 'full', (v) => { document.documentElement.dataset.motion = v; }),
      button('Open', () => show(current)),
      button('Close', () => { reset(); send({ action: 'hud', visible: false }); }),
      button('Update', () => send({ action: 'hud', visible: true, peek: true, cash: cash += 50 })),
      button('Notify', () => send({ action: 'notify', type: 'success', text: 'Preview updated', ms: 2500 }))));
  }

  // main.js starts the page when this file has loaded; the first messages follow.
  setTimeout(() => {
    send({ action: 'init', locale: { meta_plate: 'Plate' }, currency: '$', keys: { inventory: 'i', interact: 'e', hud: 'z', cancel: 'x' }, theme: copy(theme),
      hudMode: query.get('hud') ?? 'auto', drive: { style: query.get('dash') ?? undefined, side: query.get('side') ?? 'map', unit: query.get('unit') ?? 'kmh', full: { car: 260, boat: 120, air: 500, pedal: 60 } }, safeZone: Number(query.get('safe') ?? 0), hudShift: Number(query.get('shift') ?? 0) });
    show(current);
  }, 0);
})();
