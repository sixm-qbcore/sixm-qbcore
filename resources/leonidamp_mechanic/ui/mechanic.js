// The job sheet as the server tells it. Nothing is worked out here: what is pressed goes to the server, what it answers is drawn.
//
// To the page:    {sheet, state} opens it, {state} changes it, {pad: "a"} or the platform's {type: "sixm-controller", action} a button of the controller, {close: true}
// From the page:  do {id, what, a, b}: pick (line, option), repair (on), labour (amount), quote, withdraw, end
//                 and for the camera: view (name), turn (degrees, degrees), zoom (1 or -1), fold
//
// sheet.lines: [{id, drawer, label, price, own, count, under, view, first, swatches, names, hex, tags}]
//   Its options are numbered from 1. first: the label of option 1 when it is what the vehicle came with and nothing else is.
//   swatches: "3-250 260-262", places in sheet.swatches; names and hex: one for each; tags: [{label, count}], in order.
//   under: the line it is shown below, as a finish under its paint.
// sheet.swatches: {names: "a|b", hexes: "a|b", groups: [{label, from}], paints}.
'use strict';
(() => {
  const $ = (id) => document.getElementById(id);
  const shop = $('shop'), stage = $('stage'), rail = $('rail');
  const str = (v) => (typeof v === 'string' || typeof v === 'number' ? String(v) : '');
  const list = (v) => (Array.isArray(v) ? v : []); // Luau's empty table is {}
  const HEX = /^#[0-9a-f]{6}$/i;
  const COLUMNS = { named: 4, tones: 8, tiles: 5, rows: 1 };

  function h(tag, props = {}, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(props)) {
      if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
      else if (v === true) el.setAttribute(k, '');
      else if (v !== false && v !== null && v !== undefined) el.setAttribute(k, v);
    }
    el.append(...kids.flat().filter((k) => k !== null && k !== undefined && k !== false));
    return el;
  }
  function icon(name) {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    svg.setAttribute('viewBox', '0 0 24 24'); svg.setAttribute('class', 'icon'); svg.setAttribute('aria-hidden', 'true');
    path.setAttribute('d', ICONS[name] ?? ICONS.repair); path.setAttribute('fill-rule', 'evenodd');
    svg.append(path);
    return svg;
  }

  let sheet = null, state = {}, drawer = null, line = null, tag = null, sure = false, pad = false, timer = 0, late = null, drawn = '', hinted = '', dir = 1;
  const tell = (what, a, b) => {
    if (!sheet) return;
    fetch('/do', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ id: sheet.id, what, a, b }) }).catch(() => {});
  };
  const word = (key) => str(sheet.words?.[key]);

  const rtl = () => document.documentElement.dir === 'rtl';
  const put = (el, text) => { if (el.textContent !== text) el.textContent = text; };
  // One mark slides: down the categories, along the parts. At its first place it stands at once.
  function mark(box, on) {
    const m = box.querySelector('.m-select, .slide');
    if (!m) return;
    m.classList.toggle('still', !m.dataset.set); m.dataset.set = 1;
    if (box === rail) Motion.select(box, on); else { m.style.setProperty('--x', `${on.offsetLeft}px`); m.style.setProperty('--y', `${on.offsetTop + on.offsetHeight}px`); m.style.setProperty('--w', on.offsetWidth); }
  }
  const marks = () => { for (const box of [rail, $('tabs')]) { const on = box.querySelector('[aria-current="true"], [aria-selected="true"]'); if (on) mark(box, on); } };
  addEventListener('resize', () => requestAnimationFrame(marks));

  // ---------------------------------------------------------------- what the server sent, unpacked

  function unpack(l) {
    const options = [];
    if (l.first) options.push({ name: str(l.first) });
    if (l.swatches) {
      for (const run of str(l.swatches).split(' ')) { const [a, b] = run.split('-').map(Number); for (let i = a; i <= b; i++) options.push({ name: sheet.names[i - 1], hex: sheet.hexes[i - 1], group: sheet.groupOf[i - 1] }); }
    } else if (l.names) list(l.names).forEach((name, i) => options.push({ name: str(name), hex: list(l.hex)[i] }));
    let at = options.length && l.first ? 1 : 0;
    for (const t of list(l.tags)) for (let n = 1; n <= t.count; n++, at++) {
      options[at] = options[at] ? { ...options[at], group: str(t.label) } : { name: list(l.tags).length > 1 ? `${str(t.label)} ${n}` : String(n), group: str(t.label) };
    }
    while (options.length < l.count) options.push({ name: String(options.length + 1) });
    options.forEach((o, i) => { o.n = i + 1; });
    return { ...l, options, kind: l.named || l.hex ? 'named' : l.swatches ? 'tones' : l.steps ? 'steps' : l.names ? 'chips' : 'tiles' };
  }

  const linesOf = (id) => sheet.lines.filter((l) => l.drawer === id && !l.under);
  const under = (l) => sheet.lines.find((x) => l && x.under === l.id) ?? null;
  const at = (l) => list(state.at)[l.i] || l.own;
  const changed = (l) => at(l) !== l.own;

  // ---------------------------------------------------------------- pressing

  function flush() { clearTimeout(timer); if (late) tell('pick', late[0] + 1, late[1]); late = null; }
  function pick(l, n) {
    if (state.waiting || n < 1 || n > l.options.length || n === at(l)) return;
    if (late && late[0] !== l.i) flush();
    state.at[l.i] = n; late = [l.i, n];
    clearTimeout(timer); timer = setTimeout(flush, 90); // going along a row sends only where it ends
    sync();
  }
  function labour(by) {
    const r = sheet.labour, n = Math.max(r.min, Math.min(r.max, Number(state.labour) + by * r.step));
    if (!state.waiting && n !== state.labour) tell('labour', n);
  }
  const repair = () => { if (!state.waiting && sheet.repairPrice) tell('repair', !state.repair); };
  const send = () => {
    if (!sheet || $('done').disabled) return;
    flush();
    tell(state.waiting ? 'withdraw' : 'quote');
  };
  $('done').addEventListener('click', send);
  function end() { if (sure) return tell('end'); sure = true; foot(); setTimeout(() => { sure = false; if (sheet) foot(); }, 3000); }

  // ---------------------------------------------------------------- drawing

  function show(id, l) {
    const before = drawer, all = list(sheet.drawers), b4 = linesOf(before?.id).indexOf(line);
    drawer = list(sheet.drawers).find((d) => d.id === id);
    line = l ?? linesOf(id)[0] ?? null;
    tag = null; drawn = '';
    dir = (before?.id === id ? linesOf(id).indexOf(line) < b4 : all.indexOf(drawer) < all.findIndex((d) => d.id === before?.id)) !== rtl() ? -1 : 1;
    tell('view', line?.view || drawer.view || 'front34', id);
    draw();
  }
  function choice(l, o) {
    const props = { 'data-n': o.n, 'data-own': o.n === l.own && word('own'), 'aria-pressed': 'false', title: o.name, tabindex: -1, onclick: () => pick(l, o.n) };
    let b;
    if (l.kind === 'steps') b = h('button', props, l.first && o.n === 1 ? '\u2013' : String(l.first ? o.n - 1 : o.n));
    else if (l.kind === 'chips') b = h('button', { ...props, class: 'chip' }, o.name);
    else if (l.kind === 'tones') {
      b = h('button', { ...props, class: HEX.test(o.hex) ? 'tone' : 'tone word' }, HEX.test(o.hex) ? icon('check') : o.name);
      if (HEX.test(o.hex)) b.style.setProperty('--c', o.hex); // never into the markup
    } else if (l.kind === 'named') {
      b = h('button', { ...props, class: 'tile' }, HEX.test(o.hex) ? h('i', { class: 'thumb' }) : icon(l.first && o.n === 1 ? 'none' : 'paint'), h('span', { class: 'name' }, o.name));
      if (HEX.test(o.hex)) b.firstChild.style.backgroundColor = o.hex;
    } else b = h('button', { ...props, class: 'tile' }, icon(l.first && o.n === 1 ? 'none' : drawer.icon), h('span', { class: 'name' }, o.name));
    b.line = l;
    return b;
  }
  const slide = h('i', { class: 'slide' });
  const SET = { named: 'tiles named', tones: 'tones', tiles: 'tiles', chips: 'set', steps: 'steps' };

  function draw() {
    const key = `${drawer.id} ${line?.id} ${tag}`;
    for (const b of rail.children) if (b.dataset.id) b.setAttribute('aria-current', String(b.dataset.id === drawer.id));
    if (key !== drawn) {
      drawn = key;
      put($('title').firstChild, str(drawer.label));
      const ls = linesOf(drawer.id);
      $('tabs').replaceChildren(...(ls.length < 2 ? [] : ls.map((l) => h('button', { class: 'chip', role: 'tab', tabindex: -1, 'data-line': l.i, 'aria-selected': String(l === line), onclick: () => show(drawer.id, l) }, str(l.label))).concat(slide)));
      const groups = line ? [...new Set(line.options.map((o) => o.group).filter(Boolean))] : [];
      $('chips').replaceChildren(...(groups.length < 2 ? [] : [null, ...groups].map((g) => h('button', { class: 'chip', tabindex: -1, 'aria-pressed': String(g === tag), onclick: () => { tag = g; draw(); } },
        g ?? word('all'), h('small', {}, String(g ? line.options.filter((o) => o.group === g).length : line.options.length))))));
      const box = $('scroll');
      box.style.setProperty('--dir', dir);
      if (drawer.id === 'repair') {
        box.replaceChildren(h('div', { class: 'rows m-swap' }, sheet.repairPrice ? h('button', { class: 'row', id: 'fix', tabindex: -1, onclick: repair }, icon('repair'), h('span', {}, word('repairAll')), h('strong', {}, str(sheet.repairPrice)))
          : h('p', { class: 'empty' }, word(typeof sheet.body === 'number' ? 'whole' : 'unread')), !sheet.readable && h('p', { class: 'empty' }, word('noLooks'))));
      } else if (!line) box.replaceChildren(h('p', { class: 'empty' }, word('noLooks')));
      else box.replaceChildren(h('div', { class: `${SET[line.kind]} m-swap` }, line.options.filter((o) => !tag || o.group === tag || (line.first && o.n === 1)).map((o) => choice(line, o))));
      const more = under(line);
      $('extras').replaceChildren(...(more ? [h('h3', {}, h('span', {}, str(more.label)), h('b'), h('strong', {}, str(more.price))), h('div', { class: SET[more.kind] }, more.options.map((o) => choice(more, o)))] : []));
      const on = box.querySelector(line ? `[data-n="${at(line)}"]` : '#none');
      // What is chosen about the middle, with a whole row at the top.
      const wanted = on ? on.offsetTop - box.clientHeight / 2 : 0, top = on && [...on.parentNode.children].find((b) => b.offsetTop >= wanted);
      box.scrollTop = top && top.offsetTop > on.parentNode.offsetTop ? top.offsetTop - box.offsetTop - 6 : 0;
      marks();
    }
    sync();
  }

  // What changes without the list being made again.
  function sync() {
    for (const b of document.querySelectorAll('[data-n]')) { b.setAttribute('aria-pressed', String(Number(b.dataset.n) === at(b.line))); if (b.line.kind === 'steps') b.toggleAttribute('data-on', Number(b.dataset.n) < at(b.line)); }
    for (const b of $('tabs').children) if (b.dataset.line) b.toggleAttribute('data-changed', changed(sheet.lines[b.dataset.line]) || Boolean(under(sheet.lines[b.dataset.line]) && changed(under(sheet.lines[b.dataset.line]))));
    for (const b of rail.children) if (b.dataset.id) b.toggleAttribute('data-changed', b.dataset.id === 'repair' ? state.repair === true : sheet.lines.some((l) => l.drawer === b.dataset.id && changed(l)));
    $('fix')?.setAttribute('aria-pressed', String(state.repair === true));
    compare();
    const more = under(line), told = $('extras').querySelector('h3 b');
    if (more && told) told.textContent = more.options[at(more) - 1]?.name ?? '';
    shop.toggleAttribute('data-waiting', state.waiting === true); $('left').inert = state.waiting === true; shop.toggleAttribute('data-fitting', state.fitting === true || Boolean(late));
    foot();
  }

  // What the vehicle came with, what it would get, and the price of that.
  function compare() {
    const box = $('chosen');
    box.hidden = !line;
    if (!line) return;
    const part = (n) => { const o = line.options[n - 1] ?? {}, c = h('i', { hidden: !HEX.test(o.hex) }); if (HEX.test(o.hex)) c.style.backgroundColor = o.hex; return [c, h('b', {}, str(o.name))]; };
    const what = `${line.id} ${at(line)}`, moved = box.dataset.what && box.dataset.what !== what;
    if (box.dataset.what === what && !box.dataset.stale) return;
    box.dataset.what = what; delete box.dataset.stale;
    box.toggleAttribute('data-changed', changed(line));
    const own = part(line.own), title = word('own');
    box.replaceChildren(h('span', {}, own[1].textContent !== title && h('small', {}, title), ...own), changed(line) ? h('span', { class: moved && 'm-swap' }, icon('arrow'), ...part(at(line))) : '', h('strong', {}, str(line.price)));
  }

  // The number in a sum such as "$1,550" runs to the new one; at its end stands the server's own text.
  function run(el, text) {
    const [, a, digits, b] = /^(\D*)([\d.,\s]*)(.*)$/.exec(text), n = Number(digits.replace(/\D/g, ''));
    el.title = text;
    Motion.count(el, n, (v) => (v === n ? el.title : a + v.toLocaleString('en-US') + b));
  }

  // Built once for a sheet; afterwards only words and numbers change.
  function build() {
    const has = typeof sheet.body === 'number', fact = (label, value, bad) => h('li', { class: bad && 'bad' }, h('span', {}, label), h('b', {}, value));
    const bar = h('i');
    Motion.bar(bar, sheet.body / 100 || 0);
    $('state').replaceChildren(...(has ? [fact(word('body'), `${sheet.body} %`, sheet.body < 100), h('li', { class: 'bar' }, bar), fact(word('windows'), str(sheet.windows), sheet.windows > 0), fact(word('doors'), str(sheet.doors), sheet.doors > 0)] : [h('li', {}, word('unread'))]));
    $('labour').replaceChildren(h('span', {}, word('labour')), h('button', { tabindex: -1, onclick: () => labour(-1) }, '\u2212'), h('b'), h('button', { tabindex: -1, onclick: () => labour(1) }, '+'));
    $('sum').firstChild.textContent = word('total');
    $('ways').replaceChildren(h('button', { class: 'btn btn-ghost', tabindex: -1, onclick: () => tell('fold') }, word('fold')), h('button', { class: 'btn btn-danger', tabindex: -1, onclick: end }));
    $('bill').replaceChildren(); $('chosen').dataset.stale = 1; hinted = '';
  }

  function foot() {
    const bill = list(state.bill), rows = $('bill');
    while (rows.children.length > bill.length) rows.lastChild.remove();
    bill.forEach((b, i) => {
      if (!rows.children[i]) rows.append(Motion.item(h('li', {}, h('button', { tabindex: -1 }, h('span'), h('b'))), i));
      const [name, price] = rows.children[i].firstChild.children;
      put(name, str(b.label)); put(price, str(b.price));
      name.parentNode.onclick = () => { const l = sheet.lines[b.line - 1]; if (l) show(l.drawer, l.under ? sheet.lines.find((x) => x.id === l.under) : l); else show('repair'); };
    });
    put($('labour').children[2], str(state.labourText));
    run($('sum').lastChild, str(state.total));
    $('note').toggleAttribute('data-told', Boolean(state.told) && !state.waiting);
    put($('note'), state.waiting ? word('waiting') : str(state.told) || str(state.wheel));
    put($('done'), word(state.waiting ? 'withdraw' : 'send'));
    $('done').disabled = !state.waiting && (!state.ready || state.fitting === true);
    $('ways').lastChild.toggleAttribute('data-sure', sure); put($('ways').lastChild, word(sure ? 'sure' : 'end'));
    const keys = [...(pad ? [['category', 'LB RB'], ['turn', 'A']] : [['turn', word('drag')], ['zoom', word('wheelKey')], ['category', 'Tab']]), [state.waiting ? 'withdraw' : 'hintSend', pad ? 'Y' : 'Enter'], ['hintFold', pad ? 'B' : 'Esc']];
    if (hinted !== (hinted = String(keys))) $('hints').replaceChildren(...keys.map(([what, k]) => h('span', {}, word(what), h('b', { class: 'kbd' }, k))));
  }

  // ---------------------------------------------------------------- the camera, keys, the controller

  let held = null, by = [0, 0], queued = false;
  stage.addEventListener('pointerdown', (e) => { held = [e.clientX, e.clientY]; stage.setPointerCapture(e.pointerId); stage.classList.add('turning'); });
  stage.addEventListener('pointermove', (e) => {
    if (!held) return;
    by[0] -= (e.clientX - held[0]) / innerHeight * 240; by[1] += (e.clientY - held[1]) / innerHeight * 120; // degrees
    held = [e.clientX, e.clientY];
    if (!queued) { queued = true; setTimeout(() => { queued = false; tell('turn', by[0], by[1]); by = [0, 0]; }, 33); }
  });
  for (const stop of ['pointerup', 'pointercancel']) stage.addEventListener(stop, () => { held = null; stage.classList.remove('turning'); });
  stage.addEventListener('wheel', (e) => tell('zoom', Math.sign(e.deltaY)), { passive: true });

  // Along what is shown, from what is chosen.
  function move(step) {
    if (drawer.id === 'repair') return repair();
    if (!line) return;
    const shown = [...$('scroll').querySelectorAll('[data-n]')], now = shown.findIndex((b) => Number(b.dataset.n) === at(line));
    const b = shown[now < 0 ? 0 : Math.max(0, Math.min(shown.length - 1, now + step))];
    if (b) { pick(line, Number(b.dataset.n)); b.scrollIntoView({ block: 'nearest' }); }
  }
  function next(step, all, now, go) { if (all.length) go(all[(all.indexOf(now) + step + all.length) % all.length]); }
  function press(k) {
    if (k === 'fold') return tell('fold');
    if (k === 'send') return send();
    if (state.waiting) return;
    const columns = line ? COLUMNS[line.kind] ?? 1 : 1;
    if (k === 'left' || k === 'right') move(k === 'right' ? 1 : -1);
    else if (k === 'up' || k === 'down') move(k === 'down' ? columns : -columns);
    else if (k === 'before' || k === 'after') next(k === 'after' ? 1 : -1, list(sheet.drawers), drawer, (d) => show(d.id));
    else if (k === 'line' || k === 'back') next(k === 'line' ? 1 : -1, linesOf(drawer.id), line, (l) => show(drawer.id, l));
    else if (k === 'do') { if (drawer.id === 'repair') repair(); else tell('turn', 45, 0); }
    else if (k === 'end') end();
  }
  const KEYS = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down', KeyQ: 'back', KeyE: 'line', PageUp: 'back', PageDown: 'line', Tab: 'after', Enter: 'send', NumpadEnter: 'send', Escape: 'fold', Space: 'do', Delete: 'end' };
  const TURN = { KeyA: ['turn', -8, 0], KeyD: ['turn', 8, 0], KeyW: ['turn', 0, 5], KeyS: ['turn', 0, -5], NumpadAdd: ['zoom', -1], NumpadSubtract: ['zoom', 1] };
  const PAD = { a: 'do', b: 'fold', x: 'line', y: 'send', lb: 'before', rb: 'after', up: 'up', down: 'down', left: 'left', right: 'right' };
  // What the platform tells the page that has the focus: {type: "sixm-controller", action}.
  const CONTROLLER = { accept: 'a', back: 'b', secondary: 'x', tertiary: 'y', page_up: 'lb', page_down: 'rb', up: 'up', down: 'down', left: 'left', right: 'right' };
  addEventListener('keydown', (e) => {
    if (!sheet || e.ctrlKey || e.altKey) return;
    if (TURN[e.code]) { e.preventDefault(); return tell(...TURN[e.code]); }
    if (e.key === '-' || e.key === '+') { e.preventDefault(); return labour(e.key === '+' ? 1 : -1); }
    const k = e.code === 'Tab' && e.shiftKey ? 'before' : KEYS[e.code];
    if (!k) return;
    e.preventDefault();
    if (e.repeat && !/^Arrow/.test(e.code)) return;
    if (pad) { pad = false; foot(); }
    press(k);
  });

  // ---------------------------------------------------------------- messages

  function start(m) {
    const before = sheet?.id ?? shop.dataset.id;
    sheet = { ...m.sheet };
    for (const name of ['accent', 'surface']) if (HEX.test(sheet.theme?.[name])) document.documentElement.style.setProperty(`--${name}`, sheet.theme[name]);
    const s = sheet.swatches ?? {}, groups = list(s.groups);
    sheet.names = str(s.names).split('|'); sheet.hexes = str(s.hexes).split('|').map((x) => x && `#${x}`);
    sheet.groupOf = sheet.names.map((_, i) => (i < s.paints ? groups.findLast((g) => g.from <= i + 1)?.label : null));
    sheet.lines = list(sheet.lines).map(unpack);
    sheet.lines.forEach((l, i) => { l.i = i; });
    state = m.state ?? {}; state.at = list(state.at);
    Motion.configure(sheet.theme);
    $('who').firstChild.textContent = str(sheet.vehicle) || word('title'); $('sub').textContent = str(sheet.papers); $('client').textContent = str(sheet.client);
    rail.replaceChildren(h('i', { class: 'm-select' }), ...list(sheet.drawers).map((d) => h('button', { class: 'm-item', 'data-id': d.id, tabindex: -1, onclick: () => show(d.id) }, icon(d.icon), h('span', {}, str(d.label)))));
    sure = false;
    build();
    Motion.open();
    const same = String(before) === String(sheet.id) && drawer;
    shop.dataset.id = sheet.id;
    show(same ? drawer.id : list(sheet.drawers)[0].id, same && line ? sheet.lines.find((l) => l.id === line.id) : null);
  }
  addEventListener('message', (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object') return;
    if (m.close) { flush(); sheet = null; Motion.close(); return; }
    if (m.sheet) return start(m);
    if (!sheet) return;
    if (m.state) { state = m.state; state.at = list(state.at); if (late) state.at[late[0]] = late[1]; draw(); }
    const button = m.type === 'sixm-controller' ? Object.hasOwn(CONTROLLER, m.action) && CONTROLLER[m.action] : m.pad;
    if (button && Object.hasOwn(PAD, button)) { if (!pad) pad = true; press(PAD[button]); if (sheet) foot(); }
  });
  fetch('/ready', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {});
})();
