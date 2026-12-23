/* The inventory screen: Phantom Inventory's page, created by BlckPhantom (Zach Insco, MIT, see LICENSE-phantom.txt),
 * joined to the core. The markup, the classes and what the mouse does are its own. Changed for LeonidaMP: the items are
 * the core's and come with the `inventory` message, the first five slots of the pockets are the hotkeys, the gear places
 * show what is worn or held, health and crafting come from leonidamp_bodycare and leonidamp_craftbench, slots are patched
 * one by one, and all of it works with the keyboard alone or a controller.
 * The page never changes a slot by itself: it asks, and draws the message that comes back. */
'use strict';

(() => {
  const { t, text, list, number } = UI;
  const root = document.getElementById('inventory');
  const $ = (s, r = root) => r.querySelector(s);
  const esc = (s) => String(s == null ? '' : s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const HOT = 5; // the first slots of the pockets
  const RARE = ['common', 'uncommon', 'rare', 'epic', 'legendary'];
  const PARTS = ['head', 'torso', 'left_arm', 'right_arm', 'left_leg', 'right_leg'];
  const GEAR = [['phone', 0, 8], ['radio', 0, 150], ['backpack', 0, 292], ['mask', 392, 8], ['armour', 392, 150], ['tool', 392, 292]];
  const ICON = { phone: 'phone', radio: 'radio', backpack: 'backpack', mask: 'mask', armour: 'vest', tool: 'tool' };

  let st = null;               // the last state from the server, as this page reads it
  let page = 'inventory';
  let sel = null;              // { side, slot, n }
  let amount = null;           // null: all of it
  let panel = '';              // '', 'give', 'destroy'
  let drag = null;
  let carry = null;            // { side, slot, count }: lifted with the keyboard or a controller
  let hover = null;
  let feeds = {};              // page -> what its owner last said
  let looked = false;          // the ground beside the pockets was asked for since it opened
  let order = 0;               // which order the next press of SORT asks for

  const layer = UI.layer($('#stage'), 10, { key: onKey, letter: onLetter, focus: land });
  const act = (route, body = {}) => { if (!previewing) UI.post(route, body); };

  /* --------------------------------------------------------- pictures */
  // Phantom's own pictures, for what they show. The table of our own (items/pictures.js) goes first; what has neither
  // keeps its icon on the same tile.
  const ART = [[/^cash$/, 'cash'], [/^id$|id_?card|licen[cs]e/, 'id'], [/phone/, 'phone'], [/^radio$|walkie/, 'radio'], [/^water/, '../../items/water'], [/^burger$/, 'burger'],
    [/^bandage$/, 'bandage'], [/repair_?kit/, 'kit'], [/lock_?pick/, 'pick'], [/^scrap/, 'scrap'], [/^pistol$|^sidearm_/, 'pistol'], [/^rifle$/, '../../items/rifle'],
    [/^knife$/, 'knife'], [/ammo|^rounds_/, 'ammo'], [/duffel|haulbag|daypack|backpack/, 'duffel'], [/^mask/, 'mask'], [/vest|^armou?r$/, 'vest'], [/^gps/, 'gps'],
    [/keycard/, 'keycard'], [/(^|_)keys?$/, 'key']];
  function picture(n) {
    const own = Object.hasOwn(window.ITEM_PICTURES ?? {}, n) && window.ITEM_PICTURES[n];
    if (own) return 'items/' + own;
    const hit = ART.find(([word]) => word.test(n));
    return hit ? `inventory/art/${hit[1]}.webp` : '';
  }
  const stamp = (n) => { const box = document.createElement('div'); box.append(UI.picture(n)); return box.innerHTML; };
  const pic = (n) => { const file = picture(n); return file ? `<img src="${esc(file)}" alt="" draggable="false" data-n="${esc(n)}">` : `<div class="noart">${stamp(n)}</div>`; };
  // A picture that isn't there becomes the icon.
  root.addEventListener('error', (e) => {
    if (e.target.tagName !== 'IMG' || !e.target.dataset.n) return;
    const x = document.createElement('div'); x.className = 'noart'; x.innerHTML = stamp(e.target.dataset.n);
    e.target.replaceWith(x);
  }, true);

  /* --------------------------------------------------------- numbers */
  const kg = (g) => (g / 1000).toFixed(g % 1000 && g < 100000 ? 2 : 1).replace(/\.?0+$/, '') || '0';
  const wt = (g) => (g <= 0 ? '' : g < 1000 ? Math.round(g) + ' g' : (g / 1000).toFixed(1) + ' kg');
  const qty = (it) => (it.n === 'cash' ? UI.money(it.c) : it.many || it.c > 1 ? 'x' + it.c : '');
  const rar = (it) => (RARE.includes(it.r) ? it.r : 'common');

  /* ------------------------------------------------------ the message */
  // The slots of the pockets are h1 to h5 and then 1, 2, 3 on the page; a bag's and a container's are numbers.
  const keyOf = (side, slot) => (side !== 'me' ? String(slot) : slot <= HOT ? 'h' + slot : String(slot - HOT));
  function real(side, key) {
    if (side !== 'me') return Number(key);
    if (/^h[1-5]$/.test(key)) return Number(key[1]);
    return /^\d+$/.test(key) ? Number(key) + HOT : st?.gear[key]?.slot ?? 0;
  }
  function item(raw, side) {
    const c = Math.max(1, number(raw.count, 1));
    return { s: keyOf(side, number(raw.slot)), slot: number(raw.slot), n: text(raw.name), l: text(raw.label) || text(raw.name), c, w: number(raw.weight) / c, all: number(raw.weight),
      i: text(raw.description), u: raw.usable === true, r: text(raw.rarity) || 'common', kind: itemKind(raw), d: typeof raw.condition === 'number' ? raw.condition : null,
      mark: raw.mark, many: raw.stack === true, g: text(raw.gear), on: raw.held === true, drawn: raw.drawn === true, meta: extras(raw.metadata) };
  }
  // Data a script put there, such as a serial number: only plain values that have words of their own, `meta_<key>`.
  const extras = (m) => (m && typeof m === 'object' ? Object.entries(m).filter(([k, v]) => UI.has(`meta_${k}`) && ['string', 'number'].includes(typeof v)).slice(0, 4).map(([k, v]) => `${t(`meta_${k}`)}: ${v}`) : []);
  function box(raw, side) {
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
    const items = list(raw.items).map((i) => item(i, side));
    const slots = clamp(Math.round(number(raw.slots)), 0, 500);
    return { id: String(raw.id), label: text(raw.label), slots: side === 'me' ? Math.max(0, slots - HOT) : slots, all: slots, weight: number(raw.weight), most: number(raw.maxWeight),
      items, by: new Map(items.map((i) => [i.s, i]).reverse()) };
  }
  const sideBox = (side) => st && (side === 'me' ? st.me : side === 'bag' ? st.bag : st.other);
  function itemAt(side, slot) {
    const b = sideBox(side);
    if (!b) return null;
    if (side === 'me' && Object.hasOwn(ICON, slot)) return st.gear[slot]?.it ?? null;
    return b.by.get(slot) ?? null;
  }
  const SIDE = { me: 'player', bag: 'bag', other: 'other' };

  /* ------------------------------------------------------------ slots */
  const inner = (it) => `${pic(it.n)}<span class="q">${qty(it)}</span><span class="w">${it.d != null ? Math.round(it.d) + '%' : wt(it.all)}</span>${it.on ? `<span class="held">${esc(t('inventory_drawn'))}</span>` : ''}<span class="n${tongue(it.l)}">${esc(it.l)}</span>` +
    (it.d != null ? `<span class="d"><i class="${it.d < 25 ? 'low' : ''}" style="width:${clamp(it.d, 0, 100)}%"></i></span>` : '<span class="u"></span>');

  const term = () => $('#find').value.trim().toLocaleLowerCase();
  const matches = (it, q = term()) => !q || [it.l, it.n, t('kind_' + it.kind), it.r === 'common' ? '' : t('rarity_' + it.r)].join(' ').toLocaleLowerCase().includes(q);

  function slotEl(side, s) {
    const el = document.createElement('div');
    el.className = 'slot';
    Object.assign(el.dataset, { side, slot: s });
    el.tabIndex = 0;
    el.setAttribute('role', 'button');
    return el;
  }
  // One slot is drawn anew only when what lies in it changed.
  function patch(el, it, more = '') {
    const { side, slot } = el.dataset;
    const key = it ? JSON.stringify([it.n, it.c, it.l, it.all, it.d, it.on, it.r]) : '';
    if (el.key !== key) {
      const was = el.key;
      el.key = key;
      el.innerHTML = it ? inner(it) : '';
      if (it) el.style.setProperty('--r', `var(--${rar(it)})`); else el.style.removeProperty('--r');
      el.setAttribute('aria-label', it ? [it.l, it.c, it.d != null && `${t('inventory_condition')} ${it.d}%`].filter(Boolean).join(', ') : t('inventory_slot_empty'));
      if (was !== undefined && layer.open) Motion.flash(el, 'in');
    }
    const held = carry && carry.side === side && carry.slot === slot;
    const want = ['slot', it && 'item', it?.on && 'out', sel && sel.side === side && sel.slot === slot && 'sel', it && !matches(it) && 'dim', (held || (drag?.on && drag.side === side && drag.slot === slot)) && 'moving',
      el.classList.contains('in') && 'in', el.classList.contains('over') && 'over', el.classList.contains('no') && 'no', el.classList.contains('can') && 'can', more].filter(Boolean).join(' ');
    if (el.className !== want) el.className = want;
  }

  function boxSkeleton(el, side) {
    el.innerHTML = `<div class="head"><div><div class="t"><small></small><h2></h2></div>` +
      `<button type="button" class="sort" data-sort="${side}">${esc(t('inventory_sort')).toUpperCase()}</button><div class="kg"></div></div><div class="bar"><i></i></div></div>` +
      '<div class="scroll"><div class="grid"></div><div class="thumb"></div></div><div class="shut"></div>';
    const refs = { small: $('small', el), h2: $('h2', el), sort: $('.sort', el), kg: $('.kg', el), bar: $('.bar', el), fill: $('.bar i', el), scroll: $('.scroll', el), grid: $('.grid', el), shut: $('.shut', el), slots: [] };
    refs.thumb = $('.thumb', el);
    refs.grid.addEventListener('scroll', () => thumbs([refs]), { passive: true });
    return refs;
  }
  const say = (el, words) => { if (el.textContent !== words) { el.textContent = words; el.classList.toggle('script', UI.foreign(words)); } };
  const tongue = (words) => (UI.foreign(words) ? ' script' : ''); // a class more for letters that aren't Latin
  const boxes = {};
  function drawBox(el, side, b, small, title) {
    if (!b) { el.innerHTML = ''; delete boxes[side]; return; }
    const r = boxes[side]?.grid.isConnected ? boxes[side] : (boxes[side] = boxSkeleton(el, side));
    say(r.small, small);
    say(r.h2, title);
    if (foretold !== side) drawWeight(side);
    r.sort.hidden = r.kg.hidden = !!b.why || b.ground === 'bare';
    r.scroll.hidden = !!b.why;
    r.shut.hidden = !b.why;
    say(r.shut, b.why ?? '');
    if (b.why) return;
    while (r.slots.length < b.slots) { const one = slotEl(side, String(r.slots.length + 1)); r.slots.push(one); r.grid.append(one); }
    while (r.slots.length > b.slots) r.slots.pop().remove();
    r.slots.forEach((one, i) => patch(one, b.by.get(String(i + 1))));
  }
  function drawWeight(side, weight = sideBox(side).weight, words = '') {
    const r = boxes[side], b = sideBox(side);
    if (!r || !b) return;
    const full = b.weight > 0 && weight >= b.most * 0.95;
    say(r.kg, words || `${kg(weight)} / ${kg(b.most)} KG`);
    r.kg.classList.toggle('full', full);
    r.kg.title = !full ? '' : t(weight >= b.most ? 'inventory_full' : 'inventory_nearly');
    r.bar.classList.toggle('full', full);
    r.fill.style.width = `${b.most ? clamp(weight / b.most * 100, 0, 100) : 0}%`;
  }
  // How far a grid is scrolled. All are measured first and then changed, so that the page is laid out once.
  function thumbs(all = Object.values(boxes)) {
    const seen = all.map(({ grid: g }) => [g.scrollHeight, g.clientHeight, g.scrollTop]);
    all.forEach(({ thumb }, i) => {
      const [whole, high, top] = seen[i], more = whole > high + 1;
      thumb.hidden = !more;
      if (more) { thumb.style.height = high / whole * high + 'px'; thumb.style.transform = `translateY(${top / whole * high}px)`; }
    });
  }
  // While something is over another side: what that side would weigh, or by how much too much.
  let foretold = null;
  function foretell(side, slot) {
    if (foretold) { const was = foretold; foretold = null; drawWeight(was); }
    const b = side && sideBox(side);
    if (!drag?.on || !b || b.ground === 'bare' || side === drag.side) return;
    const there = slot && itemAt(side, slot);
    const after = b.weight + drag.it.w * drag.count - (there && there.n !== drag.it.n ? there.all : 0);
    foretold = side;
    drawWeight(side, after, after > b.most ? t('inventory_over', { n: kg(after - b.most) + ' KG' }) : '');
  }

  /* ------------------------------------------------------------- draw */
  const body = () => feeds.health?.parts ?? {};
  const part = (p) => { const v = body()[p]; return v ? { v: clamp(Math.round(number(v.left, 100)), 0, 100), tone: v.bleeding === true || v.level === 'heavy' ? 'bad' : v.level === 'light' ? 'mid' : v.level === 'whole' ? '' : number(v.left, 100) < 40 ? 'bad' : number(v.left, 100) < 100 ? 'mid' : '', bleeds: v.bleeding === true, label: text(v.label), text: text(v.text), hurt: number(v.left, 100) < 100 || v.bleeding === true } : { v: 100, tone: '', bleeds: false, label: t('part_' + p), text: '', hurt: false }; };
  const drawn = {};
  // Markup that is made anew only when what it shows changed. The control that had the focus gets it back.
  function html(el, markup) {
    if (drawn[el.id] === markup) return;
    drawn[el.id] = markup;
    const active = el.contains(document.activeElement) ? document.activeElement : null;
    const key = active && ['do', 'give', 'part', 'act', 'arg', 'page', 'look'].map((k) => (active.dataset[k] ? `[data-${k}="${CSS.escape(active.dataset[k])}"]` : '')).join('');
    const top = el.scrollTop;
    el.innerHTML = markup;
    el.scrollTop = top;
    if (active) { if (!key || !UI.focus(el.querySelector(key + ':not(:disabled)'))) land(); }
  }

  function drawBody() {
    let imgs = '<img src="inventory/art/body/body.webp" alt="" draggable="false">';
    const hurt = [];
    for (const p of PARTS) {
      const { v, bleeds, label, tone } = part(p);
      if (tone) imgs += `<img src="inventory/art/body/${p}.webp" alt="" draggable="false" class="${bleeds ? 'bleeds' : ''}" style="opacity:${bleeds ? 1 : 0.85}">`;
      if (tone === 'bad' || v < 70) hurt.push([p, v, bleeds, label]);
    }
    html($('#body'), imgs);
    hurt.sort((x, y) => (y[2] ? 1 : 0) - (x[2] ? 1 : 0) || x[1] - y[1]);
    html($('#marks'), page !== 'inventory' ? '' : hurt.slice(0, 3).map(([p, v, x, label]) =>
      `<div class="mark${x ? ' bleeds' : ''}" style="left:${FIGURE[p].label[0]}px;top:${FIGURE[p].label[1]}px">${esc(label)}<em>${x ? esc(t('part_bleeding')) : v + '%'}</em></div>`).join(''));
    $('#hurtdot').hidden = !hurt.length;
    // On the page Health the figure itself is pointed at and pressed: the outlines come with the picture (figure.js).
    const able = feeds.health?.items?.bandage?.able === true;
    html($('#hits'), page !== 'health' ? '' : PARTS.map((p) => `<path data-at="${p}"${part(p).hurt && able ? ' data-hurt="1"' : ''} d="${FIGURE[p].area}"/>`).join(''));
  }

  function drawVitals() {
    const all = feeds.health ?? {}, able = all.items?.bandage?.able === true;
    let h = '', any = false;
    for (const p of PARTS) {
      const { v, bleeds, label, tone, text: words, hurt } = part(p);
      any = any || bleeds;
      const tag = hurt && able ? 'button type="button"' : 'div';
      h += `<${tag} class="part${bleeds ? ' bleeds' : ''} ${tone}" ${hurt && able ? `data-part="${p}" title="${esc(text(all.words?.pick) || t('part_treat'))}"` : ''} data-at="${p}"><b><span>${esc(label)}</span><span>${v}%</span></b><div class="bar"><i style="width:${v}%"></i></div><em>${esc(bleeds ? t('part_bleeding') : words || t(v < 40 ? 'part_bad' : v < 75 ? 'part_hurt' : v < 100 ? 'part_bruised' : 'part_fine'))}</em></${tag.split(' ')[0]}>`;
    }
    const v = (name, n, c) => `<div class="v" style="--a:var(--${c})"><b><span>${esc(name)}</span><span>${n == null ? '-' : n + '%'}</span></b><div class="bar"><i style="width:${n || 0}%"></i></div></div>`;
    h += `<div class="whole">${v(t('part_health').toUpperCase(), st.health, st.health != null && st.health < 35 ? 'rose' : 'teal')}${v(t('worn_armour').toUpperCase(), st.armour, 'rare')}</div>`;
    h += `<div class="tip">${esc(text(all.tip) || (any ? t('part_tip') : ''))}</div>`;
    if (all.items?.kit?.able === true) h += `<div class="kit"><button type="button" class="btn main" data-part="kit">${esc(text(all.items.kit.label) || t('part_kit'))} x${number(all.items.kit.count)}</button></div>`;
    html($('#vitals'), h);
  }

  function drawCraft() {
    const all = feeds.crafting ?? {}, busy = all.run && typeof all.run === 'object';
    const known = (n) => [st.me, st.bag, st.other].flatMap((b) => b?.items ?? []).find((i) => i.n === n);
    const tile = (n, c, l) => { const it = known(n); return `<div class="slot item" style="--r:var(--${it ? rar(it) : 'common'})">${pic(n)}<span class="q">${c > 1 ? 'x' + c : ''}</span><span class="w">${it ? wt(it.w * c) : ''}</span><span class="n">${esc(l)}</span><span class="u"></span></div>`; };
    const seconds = Math.ceil(number(all.run?.left) / 1000);
    const lines = list(all.queue).map((q, i) => `<div class="rec">${tile(text(q.item), number(q.left, 1), text(q.label))}<div class="mk"><h3>${esc(text(q.label))}<small>${i === 0 && busy ? seconds + ' s' : ''}</small></h3>${i === 0 && busy ? '<div class="bar run"><i id="run"></i></div>' : ''}</div><button type="button" class="btn" data-act="drop" data-arg="${esc(q.id)}">${esc(t('craft_stop'))}</button></div>`);
    const shelf = list(all.shelf);
    if (shelf.length) lines.push(`<div class="rec">${tile(text(shelf[0].item), number(shelf[0].count, 1), text(shelf[0].label))}<div class="mk"><h3>${esc(t('craft_waits'))}</h3><div class="needs">${shelf.map((x) => `<span>${esc(text(x.label))} x${number(x.count, 1)}</span>`).join('')}</div></div><button type="button" class="btn main" data-act="take">${esc(t('inventory_take'))}</button></div>`);
    if (all.told?.text) lines.push(`<div class="nobagtext">${esc(text(all.told.text))}</div>`);
    const recipes = list(all.recipes).map((r) => {
      const ok = !busy && !r.why && r.left !== 0;
      return `<div class="rec">${tile(text(r.item), number(r.count, 1), text(r.label))}<div class="mk"><h3>${esc(text(r.label))}<small>${number(r.seconds)} s</small></h3><div class="needs">` +
        list(r.needs).map((x) => `<span class="${number(x.have) >= number(x.need) ? '' : 'no'}">${esc(text(x.label))} ${number(x.have)}/${number(x.need)}</span>`).join('') +
        (r.tool ? `<span class="${r.why === 'noTool' ? 'no' : ''}">${esc(text(r.tool.label))}</span>` : '') +
        `</div></div><button type="button" class="btn main" data-act="make" data-arg="${esc(r.id)}" ${ok ? '' : 'disabled'}>${esc(t('craft_make'))}</button></div>`;
    });
    html($('#craft'), [...lines, ...recipes].join('') || `<div class="shut">${esc(t('craft_nothing'))}</div>`);
    const run = $('#run');
    if (run && busy && run.key !== all.run.key) {
      run.key = all.run.key;
      const ms = Math.max(1, number(all.run.ms, 1)), left = clamp(number(all.run.left), 0, ms);
      if (!Motion.reduced()) run.animate([{ transform: `scaleX(${1 - left / ms})` }, { transform: 'none' }], { duration: left });
    }
  }

  // A page another resource added: words, bars and buttons.
  function drawExtra(id) {
    const given = feeds[id];
    const a = { good: 'teal', warn: 'amber', bad: 'rose' };
    html($('#craft'), !given ? `<div class="shut">${esc(t('tab_wait'))}</div>` : (text(given.text) ? `<div class="nobagtext">${esc(text(given.text))}</div>` : '') + list(given.rows).map((r) =>
      `<div class="rec" data-tone="${esc(text(r.tone))}" style="--a:var(--${a[r.tone] ?? 'teal'})">${text(r.icon) ? `<div class="slot item" style="--r:var(--common)">${pic(text(r.icon))}</div>` : ''}<div class="mk"><h3>${esc(text(r.label))}<small>${esc(text(r.value))}</small></h3>${typeof r.bar === 'number' ? `<div class="bar"><i style="width:${clamp(r.bar, 0, 1) * 100}%"></i></div>` : ''}</div>` +
      (r.button ? `<button type="button" class="btn main" data-act="tab" data-arg="${esc(text(r.button.id))}" ${r.button.disabled ? 'disabled' : ''}>${esc(text(r.button.label))}</button>` : '') + '</div>').join(''));
  }

  const bare = () => !st.other || !!st.other.ground; // drops go to the ground
  function drawCard() {
    const el = $('#card');
    const it = sel && itemAt(sel.side, sel.slot);
    if (!it || (sel.n && sel.n !== it.n)) { sel = null; panel = ''; html(el, `<div class="none">${esc(t('inventory_pick'))}</div>`); return; }
    const most = it.c, n = clamp(amount == null ? most : amount, 1, most);
    const mine = sel.side === 'me', far = sel.side === 'other', worn = mine && sel.slot === 'backpack' && !it.slot;
    const btn = (what, words, ok = true, main = false) => `<button type="button" class="btn${main ? ' main' : ''}" data-do="${what}" ${ok ? '' : 'disabled'}>${esc(words)}</button>`;
    const buttons = worn ? btn('bag', t('inventory_bag_menu'), true, true)
      : far ? btn('take', t('inventory_take'), true, true) + btn('split', t('inventory_split'), most > 1)
        : (mine ? btn('use', t(it.on ? 'inventory_put_away' : it.g === 'backpack' ? 'inventory_wear' : 'inventory_use'), it.u, true) : btn('take', t('inventory_take'), true, true)) +
          btn('give', t('inventory_give')) + btn('split', t('inventory_split'), most > 1) + (st.drop ? btn('drop', t('inventory_drop')) : btn('destroy', t('inventory_destroy')));
    const about = [it.i, ...it.meta].filter(Boolean).join(' · ');
    let over = '';
    if (panel === 'give') {
      over = `<div class="pick"><small>${esc(t('inventory_give_to', { n: `${n > 1 ? n + 'x ' : ''}${it.l}` }).toUpperCase())}</small><div class="list">${st.nearby.length
        ? st.nearby.map((p) => `<button type="button" class="btn" data-give="${esc(p.id)}"><span class="${tongue(text(p.name))}">${esc(text(p.name))}</span></button>`).join('') : `<span class="none">${esc(t('inventory_give_nobody'))}</span>`}</div><div class="btns">${btn('back', t('inventory_back'))}</div></div>`;
    } else if (panel === 'destroy') {
      over = `<div class="pick"><small>${esc(t('inventory_destroy_do', { n: `${n > 1 ? n + 'x ' : ''}${it.l}` }).toUpperCase())}</small><div class="list"><p>${esc(t('inventory_destroy_text'))}</p></div><div class="btns">${btn('gone', t('inventory_destroy'), true, true)}${btn('back', t('inventory_back'))}</div></div>`;
    }
    html(el, `<div class="top" style="--r:var(--${rar(it)})"><div class="pic">${pic(it.n)}</div><div class="facts"><small>${esc(t('rarity_' + rar(it)))}</small><h2 class="${tongue(it.l)}">${esc(it.l)}</h2><p class="${tongue(about)}" title="${esc(about)}">${esc(about)}</p>` +
      `<div class="stat"><span>${esc(t('inventory_sort_weight')).toUpperCase()}</span>${it.w ? (it.c > 1 ? `${wt(it.w)} ${esc(t('inventory_each'))}` : wt(it.all)) : esc(t('worn_none'))}</div>${it.d != null ? `<div class="stat"><span>${esc(t('inventory_condition')).toUpperCase()}</span>${Math.round(it.d)}%</div>` : `<div class="stat"><span>${esc(t('inventory_count')).toUpperCase()}</span>${it.n === 'cash' ? qty(it) : 'x' + it.c}</div>`}</div></div>` +
      (far || worn || !st.drop ? '' : `<button type="button" class="bin" data-do="destroy" title="${esc(t('inventory_destroy'))}" aria-label="${esc(t('inventory_destroy'))}">${stamp('trash')}</button>`) +
      `<div class="amount" ${most < 2 ? 'style="visibility:hidden"' : ''}><span>${esc(t('inventory_how_many')).toUpperCase()}</span><input type="range" min="1" max="${most}" value="${n}" aria-label="${esc(t('inventory_count'))}" style="--p:${most > 1 ? (n - 1) / (most - 1) * 100 : 100}%"><input type="number" min="1" max="${most}" value="${n}" aria-label="${esc(t('inventory_count'))}"></div>` +
      `<div class="btns">${buttons}</div>${over}`);
  }

  function pages() {
    return ['inventory', st.pages.health && 'health', st.pages.crafting && 'crafting', ...st.tabs.filter((x) => !x.button).map((x) => x.id)].filter(Boolean);
  }
  function drawTabs() {
    const all = pages();
    if (!all.includes(page)) page = 'inventory';
    const own = { inventory: t('inventory_title'), health: t('part_health'), crafting: t('craft_title') };
    const key = JSON.stringify([all, st.tabs]);
    if (drawn.tabs !== key) {
      drawn.tabs = key;
      const dot = $('#hurtdot');
      const nav = $('.tabs');
      nav.replaceChildren(...[...Object.keys(own).filter((id) => all.includes(id)).map((id) => ({ id, label: own[id] })), ...st.tabs].map((x) => {
        const b = document.createElement('button');
        b.type = 'button'; b.dataset.page = x.id; b.textContent = x.label.toUpperCase();
        if (x.id === 'health') b.append(dot);
        return b;
      }));
      if (!all.includes('health')) { dot.hidden = true; root.append(dot); }
      $('#nav').hidden = nav.childElementCount < 2;
    }
    for (const b of $('.tabs').children) { b.classList.toggle('on', b.dataset.page === page); b.setAttribute('aria-pressed', String(b.dataset.page === page)); }
    underline();
  }
  // The red line under the chosen page slides there. Hidden, nothing has a place yet: again once the screen is shown.
  function underline() {
    const on = $('.tabs .on');
    if (!on?.offsetWidth) return;
    $('.tabs').style.setProperty('--at', on.offsetLeft);
    $('.tabs').style.setProperty('--wide', on.offsetWidth);
  }

  document.fonts.addEventListener('loadingdone', underline); // the words are as wide as their letters

  const gears = {}, hots = [];
  function drawGear() {
    if (!hots.length) {
      for (const [k, x, y] of GEAR) {
        const el = document.createElement('div');
        el.className = 'gear'; el.style.cssText = `left:${x}px;top:${y}px`;
        el.innerHTML = `<b>${esc(t('worn_' + k))}</b>`;
        gears[k] = { el, slot: slotEl('me', k), bar: Object.assign(document.createElement('div'), { className: 'bar', innerHTML: '<i></i>' }) };
        el.append(gears[k].slot, gears[k].bar);
        $('#gear').append(el);
      }
      for (let i = 1; i <= HOT; i++) {
        const el = document.createElement('div');
        el.innerHTML = `<div class="key"><b></b>${esc(t('inventory_hotkey')).toUpperCase()}</div>`;
        hots.push({ el, key: $('.key', el), cap: $('b', el), slot: slotEl('me', 'h' + i) });
        el.append(hots[i - 1].slot);
        $('#hot').append(el);
      }
    }
    for (const [k] of GEAR) {
      const { it } = st.gear[k] ?? {}, g = gears[k];
      patch(g.slot, it);
      const v = k === 'backpack' && st.bag ? st.bag.weight / st.bag.most * 100 : k === 'armour' && it && st.armour ? st.armour : null;
      g.bar.hidden = v === null;
      if (v !== null) { g.bar.style.setProperty('--a', k === 'backpack' ? 'var(--amber)' : 'var(--teal)'); g.bar.firstChild.style.width = clamp(v, 0, 100) + '%'; }
    }
    const keys = list(UI.keys.quick);
    hots.forEach((h, i) => { say(h.cap, text(keys[i] ?? i + 1).toUpperCase()); const it = st.me.by.get('h' + (i + 1)); h.key.classList.toggle('on', !!it); patch(h.slot, it); });
  }

  function draw() {
    if (!st) return;
    drawTabs();
    $('#left').classList.toggle('nobag', !st.bag);
    drawBox($('#me'), 'me', st.me, st.name, t('edit_pockets'));
    if (st.bag) drawBox($('#bag'), 'bag', st.bag, t('inventory_wearing'), st.bag.label);
    else { delete boxes.bag; html($('#bag'), `<div class="nobagtext">${esc(t('inventory_no_bag'))}</div>`); }
    if (st.bag) delete drawn.bag;
    drawBox($('#other'), 'other', st.other, t('inventory_near'), st.other.label);
    drawGear();
    const kinds = st.near.car ? ['glovebox'] : ['ground', 'trunk', 'stash'];
    html($('#where'), kinds.map((k) => `<button type="button" data-look="${k}" class="${st.kind === k ? 'on' : ''}" ${st.near[k] || st.kind === k ? '' : 'disabled'}>${esc(t('near_' + k))}</button>`).join(''));
    const inv = page === 'inventory';
    $('#left').dataset.page = page;
    $('#gear').hidden = !inv;
    $('#scan').hidden = !inv && page !== 'health';
    $('#vitals').hidden = page !== 'health';
    $('#craft').hidden = inv || page === 'health';
    drawBody();
    if (page === 'health') drawVitals();
    else if (page === 'crafting') drawCraft();
    else if (!inv) drawExtra(page);
    drawCard();
    if (layer.open) thumbs();
    if (drag?.on) mark();
  }

  function go(id) {
    const one = st.tabs.find((x) => x.id === id);
    if (one) act('inventoryTab', { id });
    else if (st.tabs.some((x) => x.id === page)) act('inventoryTab', { id: 'pockets' });
    if (one?.button || id === page) return;
    if (id === 'crafting') act('inventoryPage', { id });
    page = id;
    delete drawn.craft;
    draw();
  }
  function turn(by) {
    const all = pages();
    if (all.length > 1) go(all[(all.indexOf(page) + by + all.length) % all.length]);
  }

  /* ------------------------------------------------------ open, close */
  const fit = () => { root.style.setProperty('--fit', Math.min(innerWidth / 1600, innerHeight / 900)); if (layer.open) underline(); };
  addEventListener('resize', fit); fit();
  // Where the focus belongs: the chosen slot, else the first one that holds something.
  const elOf = (side, slot) => root.querySelector(`.slot[data-side="${side}"][data-slot="${CSS.escape(slot)}"]`);
  function land() {
    if (sel && UI.focus(elOf(sel.side, sel.slot))) return;
    if (page === 'inventory') UI.focus(root.querySelector('#hot .slot, #me .slot'));
    else UI.focus(root.querySelector('.tabs .on'));
  }
  function hide() {
    endDrag();
    keys(false);
    st = null; sel = null; panel = ''; amount = null; hover = null; click = null; carry = null; feeds = {}; looked = false; page = 'inventory';
    $('#find').value = '';
    root.classList.remove('open');
    layer.hide();
  }
  function shut() {
    hide();
    UI.post('inventoryClose');
  }

  /* ------------------------------------------------------------- moves */
  const guard = {};
  const once = (what) => { const now = performance.now(); if (now - (guard[what] ?? -1e9) < 300) return false; guard[what] = now; return true; };
  const out = (side) => (side === 'bag' ? { bag: 'bag' } : {}); // out of the worn bag, not the pockets
  function moveTo(side, slot, to, there, count) {
    const it = itemAt(side, slot);
    if (!it?.slot) return;
    const n = clamp(count ?? it.c, 1, it.c);
    if (to === 'other' && bare() && !st.other.real) { if (side !== 'other') act('inventoryDrop', { slot: it.slot, count: n, ...out(side), mark: it.mark }); return; }
    if (to === 'me' && Object.hasOwn(ICON, there)) { if (side === 'me' && it.u) act('inventoryUse', { slot: it.slot, mark: it.mark }); return; }
    const toSlot = there === '' ? 0 : real(to, there);
    if (side === to && toSlot === it.slot) return;
    act('inventoryMove', { from: SIDE[side], fromSlot: it.slot, to: SIDE[to], toSlot, count: n, mark: it.mark });
    if (n === it.c && there !== '') sel = { side: to, slot: there, n: it.n };
  }
  // Shift+click: to wherever makes sense from here.
  function quick(side, slot, count) {
    const it = itemAt(side, slot);
    if (!it?.slot) return;
    const fits = (b) => b && b.weight + it.w * (count ?? it.c) <= b.most;
    // Bare ground isn't somewhere you mean to throw things by a click.
    const to = side === 'other' ? (st.bag && !fits(st.me) && fits(st.bag) ? 'bag' : 'me') : st.other.real ? 'other' : side === 'bag' ? 'me' : st.bag ? 'bag' : '';
    if (to) moveTo(side, slot, to, '', count);
  }
  function freeSlot(side) {
    const b = sideBox(side);
    for (let i = side === 'me' ? HOT + 1 : 1; i <= b.all; i++) if (!b.by.has(keyOf(side, i))) return keyOf(side, i);
    for (let i = 1; side === 'me' && i <= Math.min(HOT, b.all); i++) if (!b.by.has('h' + i)) return 'h' + i;
    return '';
  }
  function split(side, slot, n) {
    const it = itemAt(side, slot), free = freeSlot(side);
    if (it && it.c > 1 && free) { moveTo(side, slot, side, free, n >= it.c ? Math.floor(it.c / 2) : n); amount = null; }
  }
  const ORDERS = ['kind', 'name', 'weight'];
  function sort(side) {
    if (once('sort')) act('inventorySort', { side: SIDE[side], by: ORDERS[order++ % 3] });
  }
  // Everything out of the container, or into it what it has some of already.
  function bulk() {
    if (!st.other.real || !once('bulk')) return;
    const away = sel && sel.side !== 'other';
    act('inventoryBulk', away ? { from: 'player', what: 'alike' } : { from: 'other', what: 'all' });
  }

  /* ------------------------------------------------------------- drag */
  const at = (x, y) => { const e = document.elementFromPoint(x, y); return e && e.closest('#inventory .slot[data-side]'); };
  function allowed(it, side, s) {
    if (side !== 'me' || !Object.hasOwn(ICON, s)) return true;
    return it.g === s && it.u && !!it.slot && !st.gear[s]?.worn;
  }
  function mark() {
    root.querySelectorAll('.slot[data-side]').forEach((el) => {
      const same = el.dataset.side === drag.side && el.dataset.slot === drag.slot;
      el.classList.toggle('moving', same);
      el.classList.toggle('can', !same && !el.classList.contains('item') && Object.hasOwn(ICON, el.dataset.slot) && allowed(drag.it, 'me', el.dataset.slot));
    });
  }
  function endDrag() {
    if (!drag) return;
    drag = null;
    cancelAnimationFrame(frame);
    foretell(null);
    $('#ghost').hidden = true;
    root.querySelectorAll('.slot:is(.moving,.over,.no,.can)').forEach((e) => e.classList.remove('moving', 'over', 'no', 'can'));
  }
  root.addEventListener('pointerdown', (e) => {
    if (e.button !== 0 || !layer.open || carry) return;
    const el = e.target.closest('.slot.item[data-side]');
    const it = el && itemAt(el.dataset.side, el.dataset.slot);
    if (!it) return;
    e.preventDefault();
    drag = { side: el.dataset.side, slot: el.dataset.slot, it, x: e.clientX, y: e.clientY, half: e.ctrlKey, shift: e.shiftKey, on: false };
  });
  let frame = 0, edge = {};
  const ROW = 96; // a slot and the gap under it
  addEventListener('pointermove', (e) => {
    if (!layer.open) return;
    if (!drag) { const el = e.target.closest?.('#inventory .slot.item[data-side]'); hover = el ? { side: el.dataset.side, slot: el.dataset.slot } : null; return; }
    const g = $('#ghost');
    if (!drag.on) {
      if (Math.hypot(e.clientX - drag.x, e.clientY - drag.y) < 6 || !drag.it.slot) return;
      drag.on = true;
      drag.half = e.ctrlKey || drag.half;
      drag.count = drag.half ? Math.max(1, Math.floor(drag.it.c / 2)) : drag.it.c;
      ghost();
      g.hidden = false;
      mark();
    }
    const f = Math.min(innerWidth / 1600, innerHeight / 900), { clientX: x, clientY: y } = e;
    cancelAnimationFrame(frame);
    frame = requestAnimationFrame(() => { g.style.transform = `translate(${x - 44 * f}px,${y - 44 * f}px) scale(${f}) rotate(-3deg)`; });
    const el = at(x, y);
    if (el !== drag.over) {
      drag.over?.classList.remove('over', 'no');
      drag.over = el;
      if (el && !(el.dataset.side === drag.side && el.dataset.slot === drag.slot)) el.classList.add(allowed(drag.it, el.dataset.side, el.dataset.slot) ? 'over' : 'no');
      foretell(el?.dataset.side, el?.dataset.slot);
    }
    // Held near the upper or lower end of a long grid: a whole row further, a few times a second. Passing by does nothing.
    const grid = el?.closest('.grid'), r = grid?.getBoundingClientRect(), way = !r ? 0 : y < r.top + 14 * f ? -1 : y > r.bottom - 14 * f ? 1 : 0, now = performance.now();
    if (!way || edge.grid !== grid || edge.way !== way) edge = { grid, way, next: now + 180 };
    else if (now >= edge.next) { edge.next = now + 110; grid.scrollTop = (Math.round(grid.scrollTop / ROW) + way) * ROW; }
  });
  function ghost() {
    $('#ghost').innerHTML = `<div class="slot item sel" style="--r:var(--${rar(drag.it)})">${inner({ ...drag.it, c: drag.count, all: drag.it.w * drag.count })}</div>`;
  }
  addEventListener('pointerup', (e) => {
    if (!drag) return;
    const d = drag, el = d.on ? at(e.clientX, e.clientY) : null;
    endDrag();
    if (!d.on) {
      if (d.shift) { quick(d.side, d.slot); return; }
      choose(d.side, d.slot);
      twice(d);
      return;
    }
    if (!el || (el.dataset.side === d.side && el.dataset.slot === d.slot)) { draw(); return; }
    if (!allowed(d.it, el.dataset.side, el.dataset.slot)) { Motion.flash(el, 'm-error'); return; }
    moveTo(d.side, d.slot, el.dataset.side, el.dataset.slot, d.count);
    amount = null;
    draw();
  });
  addEventListener('pointercancel', endDrag);
  addEventListener('blur', endDrag);
  // Two quick clicks on one item, counted here: whatever is drawn anew in between.
  let click = null;
  function twice(d) {
    const now = performance.now(), key = `${d.side}/${d.slot}/${d.it.n}`;
    if (!click || click.key !== key || now - click.at > 450) { click = { key, at: now }; return; }
    click = null;
    if (d.side !== 'me') quick(d.side, d.slot);
    else use();
  }
  root.addEventListener('contextmenu', (e) => e.preventDefault());
  // What is pointed at on the figure shows in the list beside it.
  root.addEventListener('mouseover', (e) => {
    if (page !== 'health') return;
    const at = e.target.closest?.('#hits [data-at]')?.dataset.at;
    for (const el of $('#vitals').querySelectorAll('.part')) el.classList.toggle('at', el.dataset.at === at);
  });

  function choose(side, slot) {
    const it = itemAt(side, slot);
    if (!sel || sel.side !== side || sel.slot !== slot) { amount = null; panel = ''; }
    sel = it ? { side, slot, n: it.n } : { side, slot, n: '' };
    UI.focus(elOf(side, slot));
    draw();
  }
  // The keyboard's way to a slot chooses it.
  root.addEventListener('focusin', (e) => {
    const el = e.target.closest?.('.slot[data-side]');
    if (!el || !st || UI.input === 'mouse' || (sel?.side === el.dataset.side && sel.slot === el.dataset.slot)) return;
    amount = null; panel = '';
    sel = { side: el.dataset.side, slot: el.dataset.slot, n: itemAt(el.dataset.side, el.dataset.slot)?.n ?? '' };
    draw();
  });

  /* ----------------------------------------------------------- clicks */
  const picked = () => sel && itemAt(sel.side, sel.slot);
  function use() {
    const it = picked();
    if (it && sel.side === 'me' && it.slot && it.u && once('use')) act('inventoryUse', { slot: it.slot, mark: it.mark });
  }
  function ask(what) { panel = what; drawCard(); UI.focus($('#card .pick .btn')); }
  root.addEventListener('click', (e) => {
    const limb = e.target.closest('#hits [data-hurt]');
    if (limb && st) return act('inventoryAct', { id: 'health', args: ['treat', 'bandage', limb.dataset.at] });
    const b = e.target.closest('button');
    if (!b || !st) return;
    const d = b.dataset;
    if (d.shut) return shut();
    if (d.page) return go(d.page);
    if (d.sort) return sort(d.sort);
    if (d.look) { if (d.look !== 'stash') { if (sel?.side === 'other') sel = null; act('inventoryLook', { kind: d.look }); } return; }
    if (d.part) return act('inventoryAct', { id: 'health', args: d.part === 'kit' ? ['treat', 'kit'] : ['treat', 'bandage', d.part] });
    if (d.act === 'tab') return act('inventoryTab', { id: page, button: d.arg });
    if (d.act) return act('inventoryAct', { id: 'crafting', args: d.act === 'make' ? ['make', d.arg, 1] : d.act === 'drop' ? ['drop', number(d.arg)] : ['take'] });
    const it = picked();
    if (!it) return;
    const n = clamp(amount == null ? it.c : amount, 1, it.c);
    if (d.give) { act('inventoryGive', { slot: it.slot, count: n, target: number(d.give), ...out(sel.side), mark: it.mark }); panel = ''; amount = null; drawCard(); return land(); }
    if (d.do === 'use') use();
    else if (d.do === 'bag') act('inventoryBag');
    else if (d.do === 'take') { quick(sel.side, sel.slot, n); amount = null; }
    else if (d.do === 'drop') { act('inventoryDrop', { slot: it.slot, count: n, ...out(sel.side), mark: it.mark }); amount = null; }
    else if (d.do === 'split') split(sel.side, sel.slot, n);
    else if (d.do === 'give' || d.do === 'destroy') ask(d.do);
    else if (d.do === 'gone') { act('inventoryDestroy', { slot: it.slot, count: n, ...out(sel.side), mark: it.mark }); panel = ''; amount = null; drawCard(); land(); }
    else if (d.do === 'back') { panel = ''; drawCard(); land(); }
  });
  $('#card').addEventListener('input', (e) => {
    const it = picked();
    if (it) setAmount(it, Math.floor(Number(e.target.value) || 1), e.target);
  });
  function setAmount(it, n, from) {
    amount = n = clamp(n, 1, it.c);
    const [r, field] = $('#card').querySelectorAll('.amount input');
    if (from !== r) r.value = n;
    if (from !== field) field.value = n;
    r.style.setProperty('--p', (it.c > 1 ? (n - 1) / (it.c - 1) * 100 : 100) + '%');
    delete drawn.card; // the next change draws it with this amount
  }
  $('#find').addEventListener('input', draw);

  /* --------------------------------------------- keyboard, controller */
  let free = false, typing = false;
  // While they walk the page has no keyboard: a field asks for it.
  function keys(on) {
    if (on === typing || (on && !free)) return;
    typing = on;
    UI.post('inventoryKeys', { on });
  }
  const field = (el) => el?.matches?.('input:not([type=range])');
  root.addEventListener('pointerdown', (e) => keys(field(e.target) || !!e.target.closest('.find')), true);
  root.addEventListener('focusout', (e) => { if (field(e.target)) queueMicrotask(() => { if (!field(document.activeElement)) keys(false); }); });
  $('#find').onAct = (what) => {
    if (what === 'back' && $('#find').value) { $('#find').value = ''; draw(); } else if (what === 'back' || what === 'down') land();
    else if (what === 'accept' && UI.input !== 'pad') { const el = [...root.querySelectorAll('.slot.item[data-side]')].find((x) => !x.classList.contains('dim') && x.closest('.box, #hot')); if (el) UI.focus(el); } else return false;
    return true;
  };

  function lift(half) {
    const it = picked();
    if (!it?.slot) return;
    carry = { side: sel.side, slot: sel.slot, n: it.n, count: half ? Math.max(1, Math.floor(it.c / 2)) : it.c };
    draw();
  }
  function putDown(el) {
    const from = carry;
    carry = null;
    if (el && !(el.dataset.side === from.side && el.dataset.slot === from.slot)) moveTo(from.side, from.slot, el.dataset.side, el.dataset.slot, from.count);
    draw();
  }

  function onKey(what, el) {
    const slot = el?.closest('.slot[data-side]');
    if (what === 'back') {
      if (drag) endDrag();
      else if (carry) { sel = { side: carry.side, slot: carry.slot, n: carry.n }; carry = null; draw(); land(); } else if (panel) { panel = ''; drawCard(); land(); } else if (el?.closest('#card') && UI.input !== 'mouse') land();
      else shut();
      return true;
    }
    if (what === 'tertiary') { if (slot && !carry) use(); return true; }
    if (what === 'secondary') { if (!slot) return UI.input === 'pad'; if (carry) putDown(slot); else lift(false); return true; }
    if (what === 'delete') { if (slot && !carry && sel?.side !== 'other' && picked()?.slot) ask('destroy'); return true; }
    if (what === 'accept' && slot) { if (carry) putDown(slot); else if (picked()) UI.focus($('#card .btns .btn:not(:disabled)')); return true; }
    if ((what === 'left' || what === 'right') && el?.type === 'range') { const it = picked(); if (it) setAmount(it, (amount ?? it.c) + (what === 'left' ? -1 : 1)); return true; }
    if (what === 'page_up' || what === 'page_down') { turn(what === 'page_up' ? -1 : 1); land(); return true; }
    if (!el && what !== 'accept') { land(); return true; }
    if (['up', 'down', 'left', 'right'].includes(what)) { step(what); return true; }
    return false;
  }
  // Only what is in sight: a slot scrolled away is reached by going on in its own grid.
  function step(way) {
    const el = document.activeElement, grid = el.closest('.grid');
    if (grid && UI.step(grid, way)) return;
    UI.step($('#stage'), way, (x) => { const g = x.closest('.grid'); if (!g) return true; if (g === grid) return false; const a = x.getBoundingClientRect(), b = g.getBoundingClientRect(); return a.top >= b.top - 2 && a.bottom <= b.bottom + 2; });
  }

  function assign(n) {
    const spot = hover && UI.input === 'mouse' || hover && free ? hover : sel ?? hover;
    if (drag || carry || panel || n > st.me.all || !spot || !itemAt(spot.side, spot.slot)) return;
    moveTo(spot.side, spot.slot, 'me', 'h' + n);
  }
  function onLetter(key) {
    if (!st || (free && !typing && !UI.isKey(key, 'inventory'))) return false;
    const pressed = key.toLowerCase(), is = (name) => t(`key_${name}`).toLowerCase() === pressed;
    if (UI.isKey(key, 'inventory')) { shut(); return true; }
    if (carry || panel) return false;
    if (/^[1-5]$/.test(key)) { const under = hover; if (under) moveUnder(under, Number(key)); else assign(Number(key)); return true; }
    if (pressed === 'q') { turn(-1); return true; }
    if (pressed === 'e') { turn(1); return true; }
    if (is('find')) { UI.focus($('#find')); return true; }
    if (is('order')) { sort(sel?.side ?? 'me'); return true; }
    if (is('all')) { bulk(); return true; }
    const it = picked();
    if (!it?.slot) return false;
    if (is('half') && it.c > 1) lift(true);
    else if (is('use')) use();
    else if (is('send')) quick(sel.side, sel.slot);
    else if (is('split')) split(sel.side, sel.slot, Math.floor(it.c / 2));
    else if (is('give') && sel.side !== 'other') ask('give');
    else if (is('drop') && sel.side !== 'other' && st.drop) { act('inventoryDrop', { slot: it.slot, count: it.c, ...out(sel.side), mark: it.mark }); } else return false;
    return true;
  }
  function moveUnder(spot, n) { if (!drag && itemAt(spot.side, spot.slot)) moveTo(spot.side, spot.slot, 'me', 'h' + n); }
  UI.handlers.inventoryKey = (m) => { const n = number(m.slot); if (st && layer.open && ['q', 'e'].includes(m.key)) { turn(m.key === 'q' ? -1 : 1); return; } if (st && layer.open && n >= 1 && n <= HOT) { if (hover) moveUnder(hover, n); else assign(n); } };

  /* ------------------------------------------------ over the game */
  let peekT = 0;
  UI.handlers.quick = (m) => {
    if (layer.open) return;
    const by = new Map(list(m.items).map((i) => [number(i.slot), item(i, 'me')]));
    const el = $('#peek');
    el.innerHTML = [1, 2, 3, 4, 5].map((i) => { const it = by.get(i); return it ? `<div class="slot item ${i === number(m.slot) ? 'sel' : ''}" style="--r:var(--${rar(it)})">${inner(it)}</div>` : `<div class="slot ${i === number(m.slot) ? 'sel' : ''}"></div>`; }).join('');
    el.classList.add('on');
    clearTimeout(peekT);
    peekT = setTimeout(() => el.classList.remove('on'), 1600);
  };

  /* --------------------------------------------------------- messages */
  UI.handlers.inventoryTab = (m) => {
    if (!st) return;
    const id = text(m.id);
    if (m.view?.closed) delete feeds[id]; else feeds[id] = m.view;
    if (id === 'health' || id === page) draw();
  };

  function read(m) {
    const me = box(m.player, 'me');
    if (!me) return null;
    const near = m.near && typeof m.near === 'object' ? m.near : { ground: m.drop === true };
    const s = { name: text(m.name) || me.label, me, bag: box(m.bag, 'bag'), nearby: list(m.nearby), drop: m.drop === true, near, kind: text(m.kind), gear: {}, tabs: list(m.tabs).filter((x) => text(x.id) && text(x.label)).map((x) => ({ id: text(x.id), label: text(x.label), button: x.button === true })),
      pages: m.pages && typeof m.pages === 'object' ? m.pages : {}, health: typeof m.health === 'number' ? Math.round(m.health) : null, armour: typeof m.armour === 'number' ? Math.round(m.armour * 100) : null };
    const other = box(m.other, 'other');
    if (other) {
      s.other = other;
      other.real = true;
      s.kind ||= 'stash';
      other.ground = s.kind === 'ground' ? 'pile' : null;
      other.label ||= t(s.kind === 'ground' ? 'near_ground' : 'inventory_storage');
    } else if (m.drop === true && !near.car) {
      s.kind = 'ground';
      s.other = { id: 'ground', label: t('near_ground'), slots: 15, all: 15, weight: 0, most: 0, items: [], by: new Map(), ground: 'bare' };
    } else {
      s.kind = '';
      s.other = { id: '', label: t('near_nothing'), slots: 0, all: 0, weight: 0, most: 0, items: [], by: new Map(), ground: 'bare', why: t(near.car ? 'near_in_car' : 'near_nothing') };
    }
    for (const g of list(m.gear)) {
      if (!Object.hasOwn(ICON, g.place) || g.state === 'none') continue;
      const mine = number(g.slot) && me.items.find((i) => i.slot === number(g.slot));
      const it = mine ? { ...mine, s: g.place } : { n: text(g.name), l: text(g.label) || t('worn_state_worn'), c: 1, w: 0, all: 0, i: '', u: false, r: text(g.rarity) || 'common', kind: 'gear', d: typeof g.condition === 'number' ? g.condition : null, g: g.place, meta: [], slot: 0 };
      s.gear[g.place] = { it, slot: it.slot, worn: !mine };
    }
    return s;
  }

  let open = null; // the last message of one that is open
  let previewing = false;
  // The player arranges their HUD: this is out of the way meanwhile (null: over).
  UI.inventoryPreview = (on) => {
    previewing = on !== null;
    root.hidden = previewing;
    if (!previewing) show(open ?? { open: false });
  };
  UI.handlers.inventory = (message) => {
    open = message.open ? message : null;
    if (!previewing) show(message);
  };
  function show(message) {
    if (!message.open) { if (layer.open) hide(); return; }
    const next = read(message);
    if (!next) return;
    const other = st?.other.id;
    st = next;
    free = message.free === true;
    if (!free) keys(false);
    if (other !== st.other.id && sel?.side === 'other') sel = null;
    // What is in the hand stays there whatever else changes, as long as there is any of it.
    if (drag) {
      const it = itemAt(drag.side, drag.slot);
      if (it?.n !== drag.it.n || (drag.side === 'other' && other !== st.other.id)) endDrag();
      else { drag.it = it; if (drag.on && drag.count > it.c) { drag.count = it.c; ghost(); } }
    }
    if (carry) { const it = itemAt(carry.side, carry.slot); if (it?.n !== carry.n) carry = null; else carry.count = Math.min(carry.count, it.c); }
    const it = picked();
    if (amount != null && it) amount = clamp(amount, 1, it.c);
    if (!layer.open) {
      $('#peek').classList.remove('on');
      root.classList.add('open');
      say($('.brand small'), text(UI.brand.name));
      draw();
      layer.show();
      underline(); // hidden, nothing had a place to measure
      thumbs();
    } else draw();
    // The ground beside them: a pile they can reach comes by itself, and goes when they walk on.
    if (!looked && !message.other && st.near.ground && !previewing) { looked = true; act('inventoryLook', { kind: 'ground' }); }
  }
  function words() {
    drawn.tabs = null;
    for (const k of Object.keys(boxes)) delete boxes[k];
    for (const k of Object.keys(drawn)) delete drawn[k];
    $('#gear').innerHTML = $('#hot').innerHTML = '';
    hots.length = 0;
    say($('.brand h1'), t('inventory_title').toUpperCase());
    $('#find').placeholder = t('inventory_find');
    $('#shut').setAttribute('aria-label', t('inventory_close'));
    $('footer').innerHTML = [['foot_drag', 'foot_move'], ['foot_shift', 'foot_quick'], ['foot_ctrl', 'foot_half'], ['foot_double', 'foot_use'], ['foot_keys', 'foot_hotkey'], ['foot_esc', 'foot_close']].map(([a, b]) => `<b>${esc(t(a))}</b> ${esc(t(b))}`).join(' ');
    if (layer.open) draw();
  }
  words();
  // Once, a moment after the page has loaded: the whole screen is made while it is hidden, so that the first opening is as
  // quick as the later ones. After that nothing here runs until it opens.
  setTimeout(() => (window.requestIdleCallback ?? setTimeout)(() => {
    if (layer.open || st || previewing) return;
    const names = Object.keys(window.ITEM_PICTURES ?? {}), empty = (slots) => ({ id: '', label: '', slots, maxWeight: 1, weight: 0, items: [] });
    const full = (slots, from) => ({ ...empty(slots), items: names.slice(from, from + slots).map((name, i) => ({ slot: i + 1, name, count: 1, rarity: RARE[i % 5] })) });
    feeds = { health: { parts: Object.fromEntries(PARTS.map((p) => [p, { left: 50, level: 'light' }])) } }; // the wounds' shapes come now, too
    st = read({ player: full(30, 0), bag: full(40, 30), other: full(40, 70), drop: true });
    draw();
    // Laid out once unseen: the letters and pictures come now, too.
    const stage = $('#stage');
    stage.style.visibility = 'hidden';
    stage.hidden = false;
    void stage.offsetWidth;
    stage.hidden = true;
    stage.style.visibility = '';
    feeds = {};
    st = read({ player: empty(30), bag: empty(40), other: empty(40), drop: true });
    draw();
    st = null;
  }), 400);
  UI.onInit.push(words);
})();
