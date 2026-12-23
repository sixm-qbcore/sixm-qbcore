// The bench as the server tells it. What is pressed goes to the server, what it answers is drawn: nothing counts as made here.
//
// To the page:    {sheet, state, folded, theme} opens it, {state, folded} changes it, {close: true};
//                 and from the platform {type: "sixm-controller", action}, the controller while the page has the keys
// From the page:  do {what, a, b}: make (recipe, pieces), drop (line), take, fold, close
//
// sheet: {title, eyebrow, words, most, categories: [{id, label}], recipes: [{id, category, item, label, text, count, by, seconds, limit,
//   needs: [{item, label, need}], tool: {item, label, wear}}]}
// state: {recipes: [{have: [n], most, left, again, tool, why}] in the same order, queue: [{id, item, label, left}], shelf: [{item, label, count}],
//   run: {key, ms, left}, told: {text, kind, n}}
'use strict';
(() => {
  const $ = (id) => document.getElementById(id);
  const root = $('bench');
  const str = (v) => (typeof v === 'string' || typeof v === 'number' ? String(v) : '');
  const list = (v) => (Array.isArray(v) ? v : []); // Luau's empty table is {}
  const num = (v) => (Number.isFinite(Number(v)) ? Number(v) : 0);
  const KINDS = { tools: 'toolbox', textiles: 'cloth', food: 'food', home: 'birdhouse', repairs: 'tool', salvage: 'ore' };

  function h(tag, props = {}, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(props)) {
      if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (k === 'style') for (const [name, value] of Object.entries(v)) el.style.setProperty(name, value);
      else if (v === true) el.setAttribute(k, '');
      else if (v !== false && v !== null && v !== undefined) el.setAttribute(k, v);
    }
    el.append(...kids.flat().filter((k) => k !== null && k !== undefined && k !== false));
    return el;
  }
  // The same picture as in the pockets: coloured where items/pictures.js has one, else its stamp of icons.js.
  const PICTURES = window.ITEM_PICTURES || {};
  const thing = (name) => (Object.hasOwn(PICTURES, str(name)) ? h('img', { src: `items/${encodeURIComponent(PICTURES[name])}`, alt: '', decoding: 'async', draggable: 'false' })
    : art(itemArt(str(name)) || itemIcon(str(name))));
  // Ours has Latin letters only: other scripts stand upright in the system's type.
  const latin = (text) => !/[^\u0000-\u024f\u1e00-\u1eff\u2000-\u20bf]/.test(text);
  const named = (el, text) => { el.textContent = str(text); el.dir = 'auto'; (el.closest('.plate') || el).classList.toggle('script', !latin(str(text))); return el; };
  const name = (tag, text) => named(h(tag), text);
  // The same for the page's own words, wherever they are drawn slanted.
  const upright = (box) => { for (const el of box.querySelectorAll('.tab,.btn,.eyebrow,.chip,h3,.need strong,.now time')) el.classList.toggle('upright', !latin(el.textContent)); };
  // What is pressed for it: the key, or the button of the controller once that was used.
  const press = (key, button) => h('span', { class: 'kbd', 'aria-hidden': 'true' }, h('span', { class: 'key' }, key), h('span', { class: 'button' }, button));
  const post = (what, a, b) => {
    if (typeof GetParentResourceName !== 'function') return;
    fetch(`https://${GetParentResourceName()}/do`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ what, a, b }) }).catch(() => {});
  };

  let sheet = null, state = {}, shown = [], rows = [], chosen = 0, tab = '', amount = 1, folded = false, opened = false, clock, late = 0, went = -1000, toldAt = 0, end = 0;
  const word = (key, values) => str(sheet?.words?.[key]).replace(/\{(\w+)\}/g, (all, name) => (values && name in values ? str(values[name]) : all));
  const time = (s) => (s < 60 ? word('seconds', { n: s }) : word(s % 60 ? 'minutes' : 'whole_minutes', { m: Math.floor(s / 60), s: s % 60 }));
  const now = (i) => list(state.recipes)[i] || {};
  const waiting = () => list(state.queue).reduce((n, q) => n + num(q.left), 0);

  // What stands in the way of a piece, as a word of the page; nothing when one can be made.
  function lacks(i) {
    const n = now(i);
    if (n.left === 0) return 'spent';
    if (n.why) return { missing: 'lack', noTool: 'toolless', nothingWorn: 'whole' }[n.why] || 'lack';
    return '';
  }
  const possible = (i) => { const n = now(i), left = typeof n.left === 'number' ? n.left : Infinity; return lacks(i) ? 0 : Math.min(num(n.most), left); };
  const room = (i) => Math.max(0, Math.min(possible(i), num(sheet.most) - waiting()));

  // ---------------------------------------------------------------- pressing

  function make() {
    const button = $('make');
    if (!sheet || !button || performance.now() - late < 300) return;
    if (button.disabled) return Motion.flash(button, 'm-error');
    late = performance.now();
    post('make', sheet.recipes[chosen].id, amount);
    amount = 1;
  }
  // Once, until the page is told to go: a second Escape would reach what opened meanwhile. After a second it may be asked again.
  function leave(what) {
    if (performance.now() - went < 1000) return;
    went = performance.now();
    post(what);
  }
  const away = () => leave(list(state.queue).length ? 'fold' : 'close');
  function step(by) { amount = Math.max(1, Math.min(room(chosen), amount + by)); order(); }
  function walk(by) {
    const at = shown.indexOf(chosen), next = shown[Math.max(0, Math.min(shown.length - 1, at + by))];
    if (next !== undefined && next !== chosen) pick(next);
  }
  function turn(by) {
    const all = ['', ...list(sheet.categories).map((c) => c.id)];
    show(all[(all.indexOf(tab) + by + all.length) % all.length]);
  }
  function pick(i) { chosen = i; amount = 1; mark(); detail(); }

  // ---------------------------------------------------------------- drawing

  function show(id) {
    tab = id;
    for (const b of $('tabs').children) b.setAttribute('aria-selected', String(b.dataset.id === tab));
    filter();
  }
  function filter() {
    const wanted = $('search').value.trim().toLowerCase(), all = list(sheet.recipes);
    shown = all.map((r, i) => i).filter((i) => (!tab || all[i].category === tab)
      && (!wanted || [all[i].label, ...list(all[i].needs).map((n) => n.label), all[i].tool?.label].some((t) => str(t).toLowerCase().includes(wanted))));
    rows.forEach((row, i) => { row.hidden = !shown.includes(i); });
    $('list').querySelector('.empty').hidden = shown.length > 0;
    if (!shown.includes(chosen)) { chosen = shown[0] ?? -1; amount = 1; }
    mark(); detail();
  }
  function mark() {
    const bar = $('list').querySelector('.m-select');
    bar.hidden = chosen < 0;
    rows.forEach((row, i) => row.setAttribute('aria-selected', String(i === chosen)));
    if (chosen >= 0) Motion.select($('list'), rows[chosen]);
  }

  function build() {
    $('eyebrow').textContent = str(sheet.eyebrow);
    named($('title').firstElementChild, sheet.title);
    $('search').placeholder = word('search');
    $('search').setAttribute('aria-label', word('search'));
    $('search').value = '';
    $('fold').replaceChildren(word('fold'), press('ESC', 'B'));
    $('tabs').replaceChildren(...[{ id: '', label: word('all') }, ...list(sheet.categories)].map((c) => h('button',
      { class: 'tab', role: 'tab', 'data-id': c.id, 'aria-selected': 'false', tabindex: -1, onclick: () => show(c.id) }, c.id && icon(KINDS[c.id] || 'work'), str(c.label))));
    rows = list(sheet.recipes).map((r, i) => Motion.item(h('button', { class: 'row', role: 'option', tabindex: -1, onclick: () => pick(i) },
      h('span', { class: 'pic' }, thing(r.item)),
      h('span', {}, h('b', {}, name('bdi', r.label)), h('small', {}, h('bdi', {}, time(num(r.seconds))), r.by ? ` · ${word('mends', { by: r.by })}` : r.count > 1 && ` · ${word('gives', { count: r.count })}`)),
      h('span', { class: 'state' })), i));
    $('list').replaceChildren(h('i', { class: 'm-select', 'aria-hidden': 'true' }), ...rows, h('p', { class: 'empty', hidden: true }, word('none')));
    $('list').scrollTop = 0;
    chosen = rows.findIndex((_, i) => possible(i) > 0);
    if (chosen < 0) chosen = rows.length ? 0 : -1;
  }

  function counts() {
    rows.forEach((row, i) => {
      const why = lacks(i), box = row.lastElementChild, text = why || String(possible(i));
      if (box.dataset.v === text) return;
      box.dataset.v = text;
      row.toggleAttribute('data-why', !!why);
      box.title = why ? word(why) : word('ready', { count: text });
      box.replaceChildren(why === 'whole' ? minus() : why ? icon(why === 'spent' ? 'clock' : 'cross') : text);
    });
  }

  function need(line, have) {
    const enough = have >= line.need;
    return h('li', { class: enough ? 'need' : 'need lack' }, thing(line.item), h('span', {}, h('bdi', {}, str(line.label))),
      h('strong', {}, String(have), h('i', {}, ` / ${line.need}`)), h('span', { class: 'mark' }, icon(enough ? 'check' : 'cross')));
  }
  function tool(t, left) {
    const has = typeof left === 'number';
    const bar = has && h('div', { class: left <= 20 ? 'bar is-low' : 'bar' }, h('i'));
    if (bar) Motion.bar(bar, left / 100);
    return h('li', { class: has ? 'need' : 'need lack' }, thing(t.item), h('span', {}, h('bdi', {}, str(t.label)), ' ', h('small', { class: 'eyebrow' }, word('wears', { wear: t.wear }))),
      h('strong', {}, has ? word('worn', { left }) : word('noTool')), h('span', { class: 'mark' }, icon(has ? 'check' : 'cross')), bar);
  }
  function detail() {
    const r = list(sheet.recipes)[chosen], n = now(chosen), box = $('detail');
    if (!r) return box.replaceChildren(h('p', { class: 'nothing' }, word('pick')));
    const at = box.dataset.id === r.id ? box.querySelector('.needs')?.scrollTop : 0;
    const limit = r.limit > 0 && (n.left === 0 ? word('again', { minutes: n.again }) : word('limit', { left: n.left ?? r.limit, limit: r.limit }));
    box.replaceChildren(
      h('div', { class: box.dataset.id === r.id ? 'top' : 'top m-swap' }, h('span', { class: 'pic' }, thing(r.item)), h('div', {}, name('h2', r.label), r.text && h('p', { dir: 'auto' }, str(r.text)),
        h('div', { class: 'facts' }, h('span', { class: 'chip' }, icon('clock'), word('time', { time: time(num(r.seconds)) })),
          h('span', { class: 'chip' }, r.by ? word('mends', { by: r.by }) : word('gives', { count: r.count })), limit && h('span', { class: 'chip' }, limit)))),
      h('div', { class: 'needs' }, h('h3', {}, word('needs')), h('ul', {}, list(r.needs).map((line, i) => need(line, num(list(n.have)[i])))),
        r.tool && [h('h3', {}, word('tool')), h('ul', {}, tool(r.tool, n.tool))]),
      h('div', { class: 'order' }));
    box.dataset.id = r.id;
    box.querySelector('.needs').scrollTop = at || 0;
    order();
  }
  function order() {
    const box = $('detail').querySelector('.order');
    if (!box) return;
    const most = room(chosen), why = lacks(chosen), focus = document.activeElement?.closest?.('.order') && document.activeElement.id;
    amount = Math.max(1, Math.min(most, amount));
    const button = (id, by, off) => h('button', { id, 'aria-label': word(id), disabled: off, onclick: () => step(by) }, by > 0 ? icon('plus') : minus());
    const less = button('less', -1, amount <= 1), more = button('more', 1, amount >= most);
    box.replaceChildren(h('div', { class: 'step', role: 'group', 'aria-label': word('amount') }, less, h('output', {}, String(amount)), more),
      h('button', { id: 'make', class: 'btn btn-primary', disabled: most < 1, onclick: make },
        why ? word(why) : most < 1 ? `${waiting()} / ${sheet.most}` : [word('make'), press('ENTER', 'A')]));
    if (focus) $(focus)?.focus();
    upright($('detail'));
  }
  function minus() { const svg = icon('plus'); svg.firstChild.setAttribute('d', 'M3 10h18v4H3z'); return svg; }

  // ---------------------------------------------------------------- the work

  function tick() {
    const left = Math.max(0, Math.ceil((end - performance.now()) / 1000));
    for (const el of root.querySelectorAll('.now time')) el.textContent = time(left);
  }
  function progress() {
    const line = list(state.queue)[0], run = state.run;
    if (!line) return null;
    const pieces = num(line.left);
    return h('div', { class: 'now', 'data-key': run ? run.key : '' }, thing(line.item), h('b', {}, name('bdi', line.label), pieces > 1 && h('i', {}, ` x ${pieces}`)), h('time'),
      h('div', { class: 'run', role: 'progressbar', 'aria-label': word('working') }, run && h('i', { style: { '--ms': `${num(run.ms)}ms`, '--gone': `${num(run.left) - num(run.ms)}ms` } })));
  }
  // The bar goes on by itself: it is only drawn anew for another piece.
  function put(box, ...others) {
    const old = box.querySelector('.now'), line = list(state.queue)[0], key = `${state.run?.key ?? ''}/${line?.id}/${line?.left}`;
    const bar = old && old.dataset.is === key ? old : progress();
    if (bar) bar.dataset.is = key;
    const kids = [bar, ...others].filter(Boolean);
    if (old !== bar || !bar) box.replaceChildren(...kids);
    else { for (const el of [...box.children]) if (el !== bar) el.remove(); box.append(...kids.slice(1)); }
  }
  function work() {
    clearInterval(clock);
    if (state.run) end = performance.now() + num(state.run.left);
    const queue = list(state.queue), told = state.told, line = told && h('p', { class: 'told', 'data-kind': str(told.kind), role: 'status' }, str(told.text));
    if (folded) put($('strip'));
    else {
      const stop = queue.length > 0 && h('div', { class: 'queue' }, queue.map((q, i) => h('button', { title: word('drop'), 'aria-label': `${word('drop')}: ${str(q.label)}`, onclick: () => post('drop', q.id) },
        i > 0 && thing(q.item), h('span', {}, i ? `${str(q.label)} x ${num(q.left)}` : word('stop')), icon('cross'))));
      put($('work'), stop, line || (!queue.length && h('p', {}, word('hint'))));
      if (line && told.n !== toldAt) { toldAt = told.n; Motion.flash(line, told.kind === 'success' ? 'm-swap' : 'm-error'); }
    }
    if (state.run) { tick(); clock = setInterval(tick, 250); }
    const things = list(state.shelf);
    $('shelf').hidden = !things.length;
    $('shelf').replaceChildren(h('div', {}, h('span', { class: 'eyebrow' }, word('shelf')), h('div', { class: 'things' },
      things.slice(0, 5).map((t) => h('span', { class: 'pic', title: str(t.label) }, thing(t.item), t.count > 1 && h('em', {}, String(t.count)))), things.length > 5 && h('span', { class: 'more' }, `+${things.length - 5}`))),
    h('button', { id: 'take', class: 'btn btn-ghost', onclick: () => post('take') }, word('take')));
    $('fold').hidden = !queue.length;
    $('close').replaceChildren(word('close'), ...(queue.length ? [] : [press('ESC', 'B')]));
  }

  function hide() {
    clearInterval(clock);
    opened = false; sheet = null; state = {};
    document.activeElement?.blur?.();
    Motion.close(() => { if (!opened) { folded = false; root.removeAttribute('data-folded'); $('strip').replaceChildren(); $('work').replaceChildren(); } });
  }
  function take(message) {
    if (message.close) return hide();
    if (message.type === 'sixm-controller') return pad(message.action);
    const anew = message.sheet && typeof message.sheet === 'object';
    if (anew) { sheet = { ...message.sheet, recipes: list(message.sheet.recipes) }; toldAt = 0; went = -1000; }
    if (!sheet || !message.state) return;
    state = message.state;
    folded = message.folded === true;
    root.toggleAttribute('data-folded', folded);
    if (anew) { build(); amount = 1; }
    if (!opened) { opened = true; Motion.open(); }
    counts(); work();
    if (anew) { show(''); } else if (!folded) detail();
    upright(root);
  }

  function pad(key) {
    if (!sheet || folded) return;
    root.dataset.input = 'pad';
    ({ up: () => walk(-1), down: () => walk(1), left: () => step(-1), right: () => step(1), accept: make, back: away, page_up: () => turn(-1), page_down: () => turn(1),
      secondary: () => list(state.shelf).length && post('take'), tertiary: () => list(state.queue).length && post('drop', state.queue[0].id) }[key] || (() => {}))();
  }
  addEventListener('keydown', (e) => {
    if (!sheet || folded || e.ctrlKey || e.altKey || e.metaKey) return;
    delete root.dataset.input;
    const typing = e.target === $('search');
    const act = { Escape: () => (typing && $('search').value ? ($('search').value = '', filter()) : away()), ArrowUp: () => walk(-1), ArrowDown: () => walk(1), PageUp: () => turn(-1), PageDown: () => turn(1) }[e.key]
      || (typing ? e.key === 'Enter' && (() => $('search').blur()) : { ArrowLeft: () => step(-1), ArrowRight: () => step(1), '/': () => $('search').focus(),
        Enter: e.target.closest?.('button:not(.row,#make,.tab)') ? null : make }[e.key]);
    if (!act) return;
    e.preventDefault();
    act();
  });
  $('search').addEventListener('input', () => sheet && filter());
  $('fold').addEventListener('click', () => leave('fold'));
  $('close').addEventListener('click', () => leave('close'));
  addEventListener('message', ({ data }) => { if (data && typeof data === 'object') take(data); });
  if (typeof GetParentResourceName === 'function') fetch(`https://${GetParentResourceName()}/ready`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {});
})();
