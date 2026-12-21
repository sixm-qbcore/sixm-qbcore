// Roulette. One's own bets are laid here at once and sent as a whole; the server's word replaces them when it says otherwise.
'use strict';
GAMES.roulette = (() => {
  const { h, svg, str, list, map, num, word, tell, stack, rail, button, clock, calm } = C;
  const ORDER = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26];
  const RED = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]);
  const TONES = ['#f29cbd', '#7fd0f2', '#f0c861', '#8fe0a4', '#b79af5', '#f5a36b', '#e9e6f2', '#6fd6cb'];
  const FILL = { red: '#c2304e', black: '#1b1c2d', green: '#1f8463' };
  const tone = (n) => (n === 0 ? 'green' : RED.has(n) ? 'red' : 'black');
  const PART = 360 / 37;

  // ---------------------------------------------------------------- the wheel

  const on = (r, d) => { const a = (d - 90) * Math.PI / 180; return [200 + r * Math.cos(a), 200 + r * Math.sin(a)]; };
  const ring = (r1, r2, a, b) => { const [p, q, r, s] = [on(r2, a), on(r2, b), on(r1, b), on(r1, a)]; return `M${p}A${r2} ${r2} 0 0 1 ${q}L${r}A${r1} ${r1} 0 0 0 ${s}z`; };
  const stops = (...all) => all.map(([o, c, a]) => svg('stop', { offset: o, 'stop-color': c, 'stop-opacity': a ?? 1 }));

  function wheel() {
    const view = { viewBox: '0 0 400 400', 'aria-hidden': 'true' }, mid = { cx: 200, cy: 200 };
    const still = svg('svg', view,
      svg('defs', {},
        svg('radialGradient', { id: 'w-rim' }, stops(['.86', '#15162a'], ['.885', '#4b4d78'], ['.93', '#34365a'], ['.985', '#23243c'], ['1', '#5a5c88'])),
        svg('radialGradient', { id: 'w-track' }, stops(['.78', '#0d0e1a'], ['.86', '#26273f'], ['1', '#12131f'])),
        svg('radialGradient', { id: 'w-cone', cx: .42, cy: .36 }, stops(['0', '#5d5f8e'], ['.5', '#383a5e'], ['1', '#202137'])),
        svg('radialGradient', { id: 'w-cap', cx: .36, cy: .3 }, stops(['0', '#fff'], ['.35', 'var(--accent)'], ['1', '#a2567a'])),
        svg('radialGradient', { id: 'w-ball', cx: .36, cy: .3 }, stops(['0', '#fff'], ['.6', '#e8e6f0'], ['1', '#9a97ad'])),
        svg('linearGradient', { id: 'w-light', x1: 0, y1: 0, x2: 1, y2: 1 }, stops(['0', '#fff', .16], ['.45', '#fff', 0], ['1', '#000', .25]))),
      svg('circle', { ...mid, r: 198, fill: 'url(#w-rim)' }), svg('circle', { ...mid, r: 172, fill: 'url(#w-track)' }),
      Array.from({ length: 8 }, (_, i) => svg('path', { d: i % 2 ? 'M0-6.5L2.7 0 0 6.5-2.7 0z' : 'M-6.5 0L0-2.7 6.5 0 0 2.7z', fill: '#d9d6e6', transform: `translate(${on(163, i * 45 + 22.5)}) rotate(${i * 45 + 22.5})` })));
    const line = { stroke: '#cfcbdc', fill: 'none' };
    const rotor = svg('svg', { ...view, class: 'rotor' },
      ORDER.map((n, i) => {
        const a = (i - .5) * PART, b = a + PART, [x, y] = on(135.5, i * PART);
        const text = svg('text', { x, y, transform: `rotate(${i * PART} ${x} ${y})` });
        text.textContent = n;
        return [svg('path', { d: ring(96, 148, a, b), fill: FILL[tone(n)] }), svg('path', { d: ring(96, 123, a, b), fill: '#000', opacity: .36 }), text];
      }).flat(),
      ORDER.map((_, i) => { const [[x1, y1], [x2, y2]] = [on(96, (i - .5) * PART), on(148, (i - .5) * PART)]; return svg('line', { ...line, x1, y1, x2, y2, 'stroke-width': 1.1, opacity: .75 }); }),
      svg('circle', { ...mid, ...line, r: 148, 'stroke-width': 1.6 }), svg('circle', { ...mid, ...line, r: 123, 'stroke-width': 1, opacity: .6 }),
      svg('circle', { ...mid, ...line, r: 96, fill: 'url(#w-cone)', 'stroke-width': 1.6 }),
      Array.from({ length: 8 }, (_, i) => { const [x2, y2] = on(94, i * 45 + 22.5); return svg('line', { x1: 200, y1: 200, x2, y2, stroke: '#fff', opacity: .08, 'stroke-width': 1.4 }); }),
      [0, 90].map((a) => svg('g', { transform: `rotate(${a} 200 200)` }, svg('rect', { x: 148, y: 196.4, width: 104, height: 7.2, fill: '#c9c5d8' }), svg('rect', { x: 148, y: 200.6, width: 104, height: 3, fill: '#000', opacity: .22 }),
        [148, 252].map((cx) => svg('circle', { cx, cy: 200, r: 6.4, fill: 'url(#w-cap)' })))),
      svg('circle', { ...mid, r: 21, fill: '#2a2b42', stroke: '#c9c5d8', 'stroke-width': 2.4 }), svg('circle', { ...mid, r: 12, fill: 'url(#w-cap)' }));
    const light = svg('svg', view, svg('circle', { ...mid, r: 148, fill: 'url(#w-light)' }));
    const ball = svg('svg', { ...view, class: 'ball' }, svg('ellipse', { cx: 201.5, cy: 203, rx: 7, ry: 6.4, fill: '#000', opacity: .45 }), svg('circle', { ...mid, r: 6.6, fill: 'url(#w-ball)' }));
    const hub = h('div', { class: 'hub' });
    return { wheel: h('div', { class: 'wheel' }, still, rotor, light, ball, hub), rotor, ball, hub };
  }

  // Where rotor and ball are, `t` ms into a turn of `whole` ms that ends on `number`. The rotor goes one way and never quite stops; the
  // ball goes the other way along the rim, loses speed, falls across the numbers, and hops into its pocket.
  function where(t, whole, number, from) {
    const k = Math.min(1, t / (whole * .86)), s = t / 1000;
    const rotor = from + 52 * s - 1.6 * s * s * Math.min(1, 9000 / whole);
    let out = 160;
    if (k > .6) {
      const f = (k - .6) / .4, down = Math.min(1, f / .5);
      out = 160 - 51 * down * down * (3 - 2 * down);
      if (f > .5) { const g = (f - .5) / .5; out += Math.abs(Math.sin(g * Math.PI * 3)) * 15 * (1 - g) ** 1.7; }
    }
    return [rotor, rotor + ORDER.indexOf(number) * PART - (360 * 7 + 137) * (1 - k) ** 2.1, out];
  }

  // ---------------------------------------------------------------- every place to bet: id -> {x, y: where, in cells; w, h; numbers}

  const col = (n) => Math.ceil(n / 3), row = (n) => 3 - (n - 1) % 3; // column from 1 to 12, row from the top
  const SPOTS = {};
  {
    const add = (id, x, y, w, hh, numbers) => { SPOTS[id] = { x, y, w, h: hh, numbers }; };
    const all = Array.from({ length: 36 }, (_, i) => i + 1), T = .3;
    add('n0', 0, 2, 1, 3, [0]);
    for (const n of all) {
      const c = col(n), r = row(n);
      add(`n${n}`, c, r, 1, 1, [n]);
      if (n <= 33) add(`h${n}`, c + .5, r, T, .7, [n, n + 3]);
      if (n % 3) add(`v${n}`, c, r - .5, .7, T, [n, n + 1]);
      if (n % 3 && n <= 33) add(`c${n}`, c + .5, r - .5, T, T, [n, n + 1, n + 3, n + 4]);
      if (n % 3 === 1) add(`t${n}`, c, 3.5, .7, T, [n, n + 1, n + 2]);
      if (n % 3 === 1 && n <= 33) add(`x${n}`, c + .5, 3.5, T, T, [0, 1, 2, 3, 4, 5].map((k) => n + k));
    }
    for (const n of [1, 2, 3]) {
      add(`z${n}`, .5, row(n), T, .7, [0, n]);
      add(`k${n}`, 13, 4 - n, 1, 1, all.filter((k) => (k - 1) % 3 + 1 === n));
      add(`d${n}`, 4 * n - 1.5, 4, 4, 1, all.filter((k) => Math.ceil(k / 12) === n));
    }
    add('z12', .5, 2.5, T, T, [0, 1, 2]); add('z23', .5, 1.5, T, T, [0, 2, 3]); add('z123', .5, 3.5, T, T, [0, 1, 2, 3]);
    const half = { low: (n) => n < 19, even: (n) => n % 2 === 0, red: (n) => RED.has(n), black: (n) => !RED.has(n), odd: (n) => n % 2, high: (n) => n > 18 };
    Object.entries(half).forEach(([id, f], i) => add(id, 2 * i + 1.5, 5, 2, 1, all.filter(f)));
  }
  // From cells to rem: the columns and rows of .board in the style sheet.
  const GAP = .1875, HIGH = [0, 5.5, 5.5, 5.5, 4, 4];
  let grid = null;
  function measure(el) {
    const wide = el.getBoundingClientRect().width / parseFloat(getComputedStyle(document.documentElement).fontSize);
    const width = [4.75, ...Array(12).fill((wide - GAP * 15 - 9.75) / 12), 5], left = [GAP], top = [0, GAP];
    for (let i = 0; i < 13; i++) left.push(left[i] + width[i] + GAP);
    for (let i = 1; i < 5; i++) top.push(top[i] + HIGH[i] + GAP);
    grid = { left, width, top };
  }
  // Its middle and its size, in rem.
  function box(id) {
    const s = SPOTS[id], { left, width, top } = grid;
    const a = Math.ceil(s.x - s.w / 2 + .01), b = Math.round(s.x + s.w / 2 - .5);
    const x = s.w >= 1 ? (left[a] + left[b] + width[b]) / 2 : s.x % 1 ? left[s.x + .5] - GAP / 2 : left[s.x] + width[s.x] / 2;
    const y = id === 'n0' ? top[2] + HIGH[2] / 2 : s.y === .5 ? top[1] : s.y % 1 ? top[s.y + .5] - GAP / 2 : top[s.y] + HIGH[s.y] / 2;
    return { x, y, w: s.w >= 1 ? left[b] + width[b] - left[a] : s.w * width[1], h: id === 'n0' ? top[3] + HIGH[3] - top[1] : s.h < 1 ? s.h * HIGH[1] : HIGH[s.y] };
  }

  let ui = null, mine = {}, steps = [], last = null, seq = 0, sent = 0, timer = 0, round = null, hand = null, setup = {};
  const sum = (m) => Object.values(m).reduce((a, b) => a + b, 0);

  function board() {
    const cell = (id, cls, area, inside) => h('div', { class: `cell ${cls}`, 'data-cell': id, style: `grid-area:${area}` }, inside);
    return h('div', { class: 'board' }, cell('n0', 'r-green', '1/1/4/2', '0'),
      Array.from({ length: 36 }, (_, i) => cell(`n${i + 1}`, `r-${tone(i + 1)}`, `${row(i + 1)}/${col(i + 1) + 1}`, String(i + 1))),
      [1, 2, 3].map((k) => [cell(`k${k}`, 'out', `${4 - k}/14`, word('column')), cell(`d${k}`, 'out', `4/${4 * k - 2}/5/${4 * k + 2}`, word(`d${k}`))]).flat(),
      ['low', 'even', 'red', 'black', 'odd', 'high'].map((id, i) => cell(id, 'out', `5/${2 * i + 2}/6/${2 * i + 4}`, id === 'red' || id === 'black' ? h('i', { class: `lozenge r-${id}` }) : word(id))),
      h('i', { class: 'blank' }), h('i', { class: 'blank' }));
  }
  function lit(id, yes) {
    for (const n of SPOTS[id].numbers) ui.cells[`n${n}`].toggleAttribute('data-lit', yes);
    ui.cells[id]?.toggleAttribute('data-lit', yes);
  }
  // Again when the window changes: the middle of the board grows with it, its edges don't.
  function fit() {
    measure(ui.board);
    for (const el of ui.spots) {
      const b = box(el.dataset.spot);
      el.style.cssText = `left:${b.x}rem;top:${b.y}rem;width:${b.w}rem;height:${b.h}rem;${SPOTS[el.dataset.spot].w < 1 ? 'z-index:3' : ''}`;
    }
    chips();
  }
  addEventListener('resize', () => { if (ui?.board.isConnected) fit(); });
  function spots() {
    ui.board.append(...ui.spots = Object.keys(SPOTS).map((id) => {
      return h('button', { class: 'spot', tabindex: -1, 'data-go': id === 'n17' ? 'first' : true, 'data-spot': id,
        onclick: () => put(id), onmouseenter: () => lit(id, true), onmouseleave: () => lit(id, false), oncontextmenu: (e) => { e.preventDefault(); lift(id); } });
    }));
    fit();
  }

  // ---------------------------------------------------------------- one's own bets

  const open = () => C.state?.phase === 'open' && !C.state.running;
  // What is left in the pockets once all that is laid here has been taken.
  const purse = () => (Number(C.state?.purse?.chips) || 0) + sum(map(C.state?.spots)) - sum(mine);
  function lay(next, keep = true) {
    if (!open()) return;
    if (keep) { steps.push(mine); if (steps.length > 60) steps.shift(); }
    mine = next;
    clearTimeout(timer); timer = setTimeout(() => { timer = 0; sent = ++seq; tell('bets', mine, seq); }, 140);
    chips(); foot();
  }
  function put(id) {
    if (!open()) return;
    if (sum(mine) + hand.value > setup.max) C.told(`${word('max')} ${num(setup.max)}`);
    else if (hand.value > purse()) C.told(`${word('chips')}: ${num(Math.max(0, purse()))}`);
    else lay({ ...mine, [id]: (mine[id] ?? 0) + hand.value });
  }
  const lift = (id) => { if (mine[id]) { const { [id]: _, ...rest } = mine; lay(rest); } };
  const undo = () => { if (open() && steps.length) lay(steps.pop(), false); };
  const clear = () => { if (sum(mine)) lay({}); };
  const again = () => { if (last && !sum(mine) && sum(last) <= purse()) lay({ ...last }); };
  const twice = () => { const n = sum(mine); if (n && n * 2 <= setup.max && n <= purse()) lay(Object.fromEntries(Object.entries(mine).map(([k, v]) => [k, v * 2]))); };
  const ready = () => { if (C.state?.running) tell('go'); else if (open() && sum(mine) && !C.state.croupier) tell('ready'); };

  const drawn = new Map(); // what lies on the board: key -> {el, id, n}
  const away = (key, d) => { drawn.delete(key); d.el.classList.add('gone'); setTimeout(() => d.el.remove(), 380); };
  function chips() {
    const want = new Map();
    for (const b of list(C.state?.bets)) if (!b.me) for (const [id, n] of Object.entries(map(b.spots))) if (SPOTS[id]) want.set(`${b.tone}:${id}`, { id, n, tone: b.tone });
    for (const [id, n] of Object.entries(mine)) if (SPOTS[id]) want.set(`me:${id}`, { id, n });
    for (const [key, d] of [...drawn]) if (!want.has(key)) away(key, d);
    const crowd = {};
    for (const [key, w] of want) {
      // Beside what is written on the large ones.
      const at = box(w.id), large = SPOTS[w.id].numbers.length >= 12;
      if (large && w.id[0] === 'k') at.y += 1.375; else if (large) at.x += at.w * .3;
      let d = drawn.get(key);
      if (!d) {
        d = { id: w.id, el: h('div', { class: w.tone ? 'laid other' : 'laid' }) };
        if (w.tone) d.el.style.setProperty('--tone', TONES[(w.tone - 1) % 8]);
        drawn.set(key, d); ui.board.append(d.el);
      }
      // The others around it: never under one's own.
      const k = w.tone ? crowd[w.id] = (crowd[w.id] ?? 0) + 1 : 0, [dx, dy] = k ? [[1.5, -1.3], [-1.5, -1.3], [1.5, 1.3], [-1.5, 1.3]].map((d) => (large ? [d[0], d[1] * .7] : d))[(k - 1) % 4] : [0, 0];
      d.el.style.setProperty('--x', `${at.x + dx}rem`); d.el.style.setProperty('--y', `${at.y + dy}rem`);
      if (d.n !== w.n) { d.n = w.n; d.el.replaceChildren(stack(w.n, w.tone ? 2 : 5)); }
    }
  }

  // ---------------------------------------------------------------- a round

  let raf = 0, angle = 0; // the rotor
  function turn(r, b, out) {
    angle = r;
    ui.rotor.style.transform = `rotate(${r}deg)`;
    ui.ball.style.opacity = out ? 1 : 0;
    if (out) { const a = (b - 90) * Math.PI / 180; ui.ball.style.transform = `translate(${out * Math.cos(a) / 4}%, ${out * Math.sin(a) / 4}%)`; }
  }
  // Between two turns it goes on, slowly, with the ball where it fell.
  function rest(number) {
    cancelAnimationFrame(raf);
    const home = number === null ? 0 : ORDER.indexOf(number) * PART, out = number === null ? 0 : 109;
    if (calm.matches) return turn(angle, angle + home, out);
    let before = performance.now(), speed = number === null ? 7 : 24;
    const step = (t) => {
      const d = Math.min(60, Math.max(0, t - before)) / 1000;
      before = t; speed += (7 - speed) * Math.min(1, d * .9);
      turn(angle + speed * d, angle + speed * d + home, out);
      raf = requestAnimationFrame(step);
    };
    raf = requestAnimationFrame(step);
  }
  function roll(number, left, whole) {
    cancelAnimationFrame(raf);
    if (calm.matches) return turn(0, 0, 0);
    const began = performance.now() - Math.max(0, whole - left), from = angle % 360;
    const step = (t) => {
      const past = Math.max(0, t - began);
      turn(...where(past, whole, number, from));
      if (past < whole) raf = requestAnimationFrame(step); else rest(number);
    };
    raf = requestAnimationFrame(step);
  }
  function result(s) {
    const n = s.number;
    ui.hub.textContent = n; ui.hub.className = `hub r-${tone(n)}`; ui.hub.setAttribute('data-on', '');
    for (const [id, p] of Object.entries(SPOTS)) if (p.numbers.includes(n)) ui.cells[id]?.setAttribute('data-win', '');
    for (const [key, d] of [...drawn]) {
      if (!SPOTS[d.id].numbers.includes(n)) { away(key, d); continue; }
      d.el.classList.add('paid');
      if (key.startsWith('me')) d.el.append(h('div', { class: 'gain' }, stack(d.n * (36 / SPOTS[d.id].numbers.length - 1))));
    }
  }

  function foot() {
    const s = C.state ?? {}, o = open(), n = sum(mine);
    ui.undo.disabled = !o || !steps.length; ui.clear.disabled = !o || !n;
    ui.again.disabled = !o || n > 0 || !last || sum(last) > purse(); ui.twice.disabled = !o || !n || n * 2 > setup.max || n > purse();
    ui.ready.disabled = s.running ? s.phase !== 'open' || !list(s.bets).length : !o || !n || Boolean(s.croupier);
    ui.ready.firstChild.textContent = word(s.running ? 'spin' : 'ready');
    ui.ready.setAttribute('aria-pressed', String(s.ready === true && !s.running));
    if (s.phase === 'open' && !s.running) ui.total.replaceChildren(word('yourBets'), h('b', {}, num(n)));
  }
  function say(s) {
    const bet = list(s.bets).find((b) => b.me), won = bet ? bet.won - bet.total : null, key = { open: 'placeBets', close: 'noMore', spin: 'spinning' }[s.phase];
    ui.say.toggleAttribute('data-won', s.phase === 'paid' && won > 0);
    ui.word.textContent = key ? word(key) : won > 0 ? word('youWin') : bet?.won > 0 ? word('returned') : bet ? word('nothing') : word('result');
    if (s.phase === 'paid') ui.total.replaceChildren(h('b', {}, won > 0 ? `+${num(won)}` : bet?.won > 0 ? num(bet.won) : String(s.number)));
  }

  return {
    start(where_, s) {
      setup = { ...s, chips: list(s.chips) };
      [mine, steps, last, round, sent, angle] = [{}, [], null, null, 0, 0];
      drawn.clear();
      hand = rail(setup.chips);
      ui = { ...wheel(), board: board(), past: h('div', { class: 'past' }), word: h('strong'), total: h('span'), bar: h('i'), folk: h('ul', { class: 'folk' }), staff: h('div', { class: 'croupier' }),
        undo: button('', word('undo'), undo, '⌫'), clear: button('', word('clear'), clear), again: button('', word('rebet'), again, 'R'), twice: button('', word('double'), twice, 'D'), ready: button('main', word('ready'), ready, 'F') };
      ui.say = h('div', { class: 'say' }, h('div', {}, ui.word, ui.total), h('p', { class: 'clock' }, ui.bar));
      ui.cells = Object.fromEntries([...ui.board.children].map((el) => [el.dataset.cell, el]));
      where_.replaceChildren(h('div', { class: 'roulette' }, h('div', {}, ui.wheel, ui.past, ui.staff),
        h('div', { class: 'side' }, ui.say, ui.board, h('div', { class: 'bets' }, hand.el, ui.undo, ui.clear, ui.again, ui.twice, ui.ready), ui.folk)));
      spots();
      rest(null);
    },
    state(s, old) {
      const fresh = round !== s.round, changed = fresh || old?.phase !== s.phase;
      if (round === null) seq = sent = Number(s.seq) || 0;
      if (fresh) {
        if (round !== null && sum(mine)) last = mine;
        [round, steps] = [s.round, []];
        mine = { ...map(s.spots) }; clearTimeout(timer); timer = 0;
        for (const el of ui.board.querySelectorAll('[data-win]')) el.removeAttribute('data-win');
        ui.hub.removeAttribute('data-on');
      } else if (!timer && (s.phase !== 'open' || (Number(s.seq) || 0) >= sent)) mine = { ...map(s.spots) };
      ui.board.toggleAttribute('data-closed', s.phase !== 'open');
      if (s.phase !== 'paid' || changed) chips();
      if (changed && s.phase === 'spin') roll(s.number, s.left, setup.spin * 1000);
      if (changed && s.phase === 'paid') { rest(s.number); result(s); }
      if (s.phase === 'open' && s.left > 0) { if (!ui.bar.getAnimations().length || Math.abs(s.left - (old?.left ?? 0)) > 4000) clock(ui.bar, s.left, Math.max(s.left, setup.seconds * 1000)); } else if (changed || old?.left) clock(ui.bar, 0);
      if (String(old?.last) !== String(s.last) || !ui.past.children.length) {
        ui.past.replaceChildren(...list(s.last).map((n) => h('b', { class: `r-${tone(n)}` }, String(n))));
        ui.past.classList.toggle('new', s.phase === 'paid');
      }
      say(s); foot();
      const bets = list(s.bets);
      ui.folk.replaceChildren(...(bets.length ? bets.map((b) => {
        const net = s.phase === 'paid' ? (Number(b.won) || 0) - b.total : null, el = h('li', { 'data-won': net > 0, 'data-ready': b.ready === true }, h('span', {}, str(b.name)), h('b', {}, net === null ? num(b.total) : `${net > 0 ? '+' : net < 0 ? '\u2212' : ''}${num(Math.abs(net))}`));
        el.style.setProperty('--tone', TONES[(b.tone - 1) % 8]);
        return el;
      }) : [h('li', { class: 'none' }, word('nobody'))]));
      ui.staff.replaceChildren(...[s.croupier && h('span', {}, word('croupier'), h('b', {}, str(s.croupier))), (s.running || s.mayRun) && button('', word(s.running ? 'handBack' : 'run'), () => tell('run'))].filter(Boolean));
    },
    key(k) {
      const does = { undo, clear, again, double: twice, main: ready, ready: () => (C.pad && !sum(mine) && last && !C.state?.running ? again() : ready()), less: () => hand.step(-1), more: () => hand.step(1) };
      if (/^[1-9]$/.test(k)) hand.set(Number(k) - 1); else if (does[k]) does[k](); else return false;
      return true;
    },
    hints: () => [[word('move'), '← ↑ ↓ →', '✚'], [word('select'), 'Enter', 'A'], [word('chipSize'), `1 - ${setup.chips.length}`, 'LB RB'], [word('undo'), null, 'X'], [`${word('rebet')} / ${word('ready')}`, null, 'Y']],
    stop() { cancelAnimationFrame(raf); clearTimeout(timer); timer = 0; },
  };
})();
