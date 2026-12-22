// Roulette. One's own bets are laid here at once and sent as a whole; the server's word replaces them when it says otherwise.
'use strict';
GAMES.roulette = (() => {
  const { h, svg, str, list, map, num, word, tell, stack, rail, button, sayer, clock, calm } = C;
  const ORDER = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26];
  const RED = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]);
  const FILL = { red: 'var(--accent)', black: '#0b0b0c', zero: '#fff' };
  const tone = (n) => (n === 0 ? 'zero' : RED.has(n) ? 'red' : 'black');
  const PART = 360 / 37;

  // ---------------------------------------------------------------- the wheel

  const on = (r, d) => { const a = (d - 90) * Math.PI / 180; return [200 + r * Math.cos(a), 200 + r * Math.sin(a)]; };
  const ring = (r1, r2, a, b) => { const [p, q, r, s] = [on(r2, a), on(r2, b), on(r1, b), on(r1, a)]; return `M${p}A${r2} ${r2} 0 0 1 ${q}L${r}A${r1} ${r1} 0 0 0 ${s}z`; };

  // Flat and in our three colours: the rim, the numbers, and a hub with the house's slanted marks.
  function wheel() {
    const view = { viewBox: '0 0 400 400', 'aria-hidden': 'true' }, mid = { cx: 200, cy: 200 };
    const still = svg('svg', view, svg('circle', { ...mid, r: 199, class: 'rim' }), svg('circle', { ...mid, r: 176, class: 'track' }),
      Array.from({ length: 8 }, (_, i) => svg('path', { d: i % 2 ? 'M-1-7h4L1 7h-4z' : 'M-7-1h14v3H-7z', class: 'peg', transform: `translate(${on(163, i * 45 + 22.5)}) rotate(${i * 45 + 22.5})` })));
    const rotor = svg('svg', { ...view, class: 'rotor' },
      ORDER.map((n, i) => {
        const a = (i - .5) * PART, b = a + PART, [x, y] = on(135.5, i * PART), t = tone(n);
        const text = svg('text', { x, y, transform: `rotate(${i * PART} ${x} ${y})`, fill: t === 'zero' ? '#0b0b0c' : '#fff' });
        text.textContent = n;
        return [svg('path', { d: ring(96, 148, a, b), fill: FILL[t], class: 'pocket' }), svg('path', { d: ring(96, 123, a, b), opacity: .3 }), text];
      }).flat(),
      svg('circle', { ...mid, r: 96, class: 'rim' }), svg('circle', { ...mid, r: 58, class: 'track' }), svg('path', { d: 'M178 226l17-52h12l-17 52zM200 226l17-52h12l-17 52z', fill: 'var(--accent)' }));
    // The ball: how far out it is, on an arm that goes round.
    const ball = svg('svg', { ...view, class: 'ball' }, svg('circle', { ...mid, r: 6.6, fill: '#fff', stroke: '#0b0b0c', 'stroke-width': 2 }));
    const arm = h('div', { class: 'arm' }, ball), hub = h('div', { class: 'hub' });
    return { wheel: h('div', { class: 'wheel m-item' }, still, rotor, arm, hub), rotor, arm, ball, hub };
  }

  // Where rotor, arm and ball are when the part `k` of a turn that ends on `number` is over. The rotor slows down and stands still at the
  // end; the ball goes the other way along the rim, loses speed, falls across the numbers, and hops into its pocket. At 1 it lies there.
  const ROUND = 300, RIM = 160, POCKET = 109;
  const rotorAt = (k, from) => from + ROUND * (1 - (1 - k) ** 2);
  const armAt = (k, from, number) => rotorAt(k, from) + ORDER.indexOf(number) * PART - (360 * 7 + 137) * (1 - Math.min(1, k / .86)) ** 2.1;
  function ballAt(k) {
    const f = (Math.min(1, k / .86) - .6) / .4, down = Math.max(0, Math.min(1, f / .5)), g = (f - .5) / .5;
    return RIM - (RIM - POCKET) * down * down * (3 - 2 * down) + (g > 0 && g < 1 ? Math.abs(Math.sin(g * Math.PI * 3)) * 15 * (1 - g) ** 1.7 : 0);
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
  const GAP = .125, HIGH = [0, 5.5, 5.5, 5.5, 4, 4];
  let grid = null;
  function measure(el) {
    const wide = el.offsetWidth / parseFloat(getComputedStyle(document.documentElement).fontSize);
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
    return h('div', { class: 'board m-item', dir: 'ltr' }, cell('n0', 'r-zero', '1/1/4/2', '0'),
      Array.from({ length: 36 }, (_, i) => cell(`n${i + 1}`, `r-${tone(i + 1)}`, `${row(i + 1)}/${col(i + 1) + 1}`, String(i + 1))),
      [1, 2, 3].map((k) => [cell(`k${k}`, 'out', `${4 - k}/14`, word('column')), cell(`d${k}`, 'out', `4/${4 * k - 2}/5/${4 * k + 2}`, word(`d${k}`))]).flat(),
      ['low', 'even', 'red', 'black', 'odd', 'high'].map((id, i) => cell(id, id === 'red' || id === 'black' ? `out half r-${id}` : 'out half', `5/${2 * i + 2}/6/${2 * i + 4}`, word(id))),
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
  const away = (key, d) => { drawn.delete(key); d.el.classList.add('gone'); setTimeout(() => d.el.remove(), 160); };
  function chips() {
    const want = new Map();
    for (const b of list(C.state?.bets)) if (!b.me) for (const [id, n] of Object.entries(map(b.spots))) if (SPOTS[id]) want.set(`${b.tone}:${id}`, { id, n, tone: b.tone });
    for (const [id, n] of Object.entries(mine)) if (SPOTS[id]) want.set(`me:${id}`, { id, n });
    for (const [key, d] of [...drawn]) if (!want.has(key)) away(key, d);
    const crowd = {};
    for (const [key, w] of want) {
      // Beside what is written on the large ones.
      const at = box(w.id), large = SPOTS[w.id].numbers.length >= 12;
      const column = w.id[0] === 'k';
      if (column) at.y += 1.125; else if (large) at.x += at.w * (w.id[0] === 'd' ? .3 : .32);
      let d = drawn.get(key);
      if (!d) {
        d = { id: w.id, el: h('div', { class: w.tone ? 'laid other' : 'laid' }) };
        drawn.set(key, d); ui.board.append(d.el);
      }
      // The others around it: never under one's own.
      const k = w.tone ? crowd[w.id] = (crowd[w.id] ?? 0) + 1 : 0, [dx, dy] = k ? [[1.3, -1.8], [-1.3, -1.8], [1.3, 1.7], [-1.3, 1.7]].map(([x, y]) => [column ? x * .9 : x, column ? y * .3 + .2 : large ? y * .5 : y])[(k - 1) % 4] : [0, 0];
      d.el.style.setProperty('--x', `${at.x + dx}rem`); d.el.style.setProperty('--y', `${at.y + dy}rem`);
      if (d.n !== w.n) { d.n = w.n; d.el.replaceChildren(stack(w.n, w.tone ? 2 : 5), ...(w.tone ? [h('i', { class: 'who' }, num(w.tone))] : [])); }
    }
  }

  // ---------------------------------------------------------------- a round

  let angle = 0, moving = []; // the rotor; what moves
  const place = (rotor, arm, out) => { angle = rotor; ui.rotor.style.transform = `rotate(${rotor}deg)`; ui.arm.style.transform = `rotate(${arm}deg)`; ui.ball.style.opacity = out ? 1 : 0; ui.ball.style.transform = `translateY(${-out / 4}%)`; };
  // Still, with the ball in the pocket of `number`: exactly where a turn ends.
  function rest(number) {
    for (const a of moving) a.cancel();
    moving = [];
    if (number === null) place(angle, angle, 0); else place(angle, angle + ORDER.indexOf(number) * PART, POCKET);
  }
  // The number is the server's, from the first moment on. This takes as long as the server's turn: it is the game itself.
  function roll(number, left, whole) {
    rest(null);
    if (calm()) return;
    const from = angle % 360, frames = (n, f) => Array.from({ length: n + 1 }, (_, i) => ({ transform: f(i / n) }));
    place(from + ROUND, armAt(1, from, number), POCKET);
    moving = [[ui.rotor, frames(40, (k) => `rotate(${rotorAt(k, from)}deg)`)], [ui.arm, frames(100, (k) => `rotate(${armAt(k, from, number)}deg)`)], [ui.ball, frames(160, (k) => `translateY(${-ballAt(k) / 4}%)`)]].map(([el, steps]) => {
      const a = el.animate(steps, { duration: whole });
      a.currentTime = Math.max(0, whole - left);
      return a;
    });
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
    if (s.phase === 'open') say(s);
  }
  function say(s) {
    const bet = list(s.bets).find((b) => b.me), won = bet ? bet.won - bet.total : null, key = { open: 'placeBets', close: 'noMore', spin: 'spinning' }[s.phase];
    if (key) ui.say.set(word(key), s.running ? '' : word('yourBets'), s.running ? '' : num(sum(mine)));
    else ui.say.set(won > 0 ? word('youWin') : bet?.won > 0 ? word('returned') : bet ? word('nothing') : word('result'), '', bet?.won > 0 ? num(bet.won) : String(s.number), Math.max(0, won ?? 0));
  }

  return {
    start(where_, s) {
      moving = [];
      setup = { ...s, chips: list(s.chips) };
      [mine, steps, last, round, sent, angle] = [{}, [], null, null, 0, 0];
      drawn.clear();
      hand = rail(setup.chips);
      ui = { ...wheel(), board: board(), past: h('div', { class: 'past' }), say: sayer(true), folk: h('ul', { class: 'folk' }), staff: h('div', { class: 'croupier' }),
        undo: button('', word('undo'), undo, '⌫'), clear: button('', word('clear'), clear), again: button('', word('rebet'), again, 'R'), twice: button('', word('double'), twice, 'D'), ready: button('main', word('ready'), ready, 'F') };
      ui.cells = Object.fromEntries([...ui.board.children].map((el) => [el.dataset.cell, el]));
      where_.replaceChildren(h('div', { class: 'house roulette' }, h('div', { class: 'felt' }, h('div', { class: 'left' }, ui.wheel, ui.staff),
        h('div', { class: 'side' }, h('div', { class: 'm-item' }, h('h3', {}, word('last')), ui.past), ui.board, h('div', { class: 'm-item' }, h('h3', {}, word('players')), ui.folk))),
      h('div', { class: 'dock m-item' }, ui.say.el, h('div', { class: 'bets' }, hand.el, ui.undo, ui.clear, ui.again, ui.twice, ui.ready))));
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
      if (s.phase === 'open' && s.left > 0) { if (!ui.say.bar.getAnimations().length || Math.abs(s.left - (old?.left ?? 0)) > 4000) clock(ui.say.bar, s.left, Math.max(s.left, setup.seconds * 1000)); } else if (changed || old?.left) clock(ui.say.bar, 0);
      if (String(old?.last) !== String(s.last) || !ui.past.children.length) {
        ui.past.replaceChildren(...list(s.last).map((n) => h('b', { class: `r-${tone(n)}` }, String(n))));
        ui.past.classList.toggle('new', s.phase === 'paid');
      }
      say(s); foot();
      const bets = list(s.bets);
      ui.folk.replaceChildren(...(bets.length ? bets.map((b) => {
        const net = s.phase === 'paid' ? (Number(b.won) || 0) - b.total : null, el = h('li', { 'data-won': net > 0, 'data-me': b.me === true, 'data-ready': b.ready === true }, b.tone && h('i', {}, num(b.tone)), h('span', {}, str(b.name)), h('b', {}, net === null ? num(b.total) : `${net > 0 ? '+' : net < 0 ? '\u2212' : ''}${num(Math.abs(net))}`));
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
    stop() { for (const a of moving) a.pause(); clearTimeout(timer); timer = 0; },
  };
})();
