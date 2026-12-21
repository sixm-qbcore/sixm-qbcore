// Blackjack. The cards on the table are kept from one state to the next: what is new comes out of the shoe, what moves slides, and the
// dealer's hidden card turns when the server says what it is. Until then it isn't known here.
'use strict';
GAMES.blackjack = (() => {
  const { h, svg, str, list, num, word, tell, stack, rail, button, clock, calm } = C;
  const SUITS = [ // hearts, clubs, diamonds, spades, in a box of 24
    ['M12 21.5C5 16 1.5 12 1.5 7.9 1.5 4.8 3.9 2.5 6.9 2.5c2 0 3.9 1 5.1 2.9 1.2-1.9 3.1-2.9 5.1-2.9 3 0 5.4 2.3 5.4 5.4 0 4.1-3.5 8.1-10.5 13.6z', 'warm'],
    ['M12 1.5a5 5 0 0 0-4.3 7.6A5 5 0 1 0 10.9 16c-.1 2.6-.9 4.6-2.7 6.500h7.600c-1.8-1.9-2.6-3.9-2.7-6.500A5 5 0 1 0 16.3 9.1 5 5 0 0 0 12 1.500z', 'cold'],
    ['M12 1L20.5 12 12 23 3.5 12z', 'warm'],
    ['M12 1.500C9.5 6 2 9.5 2 14.200c0 2.9 2.2 4.8 4.8 4.8 1.6 0 3-.7 4-1.9-.2 2.2-.9 3.9-2.6 5.400h7.600c-1.7-1.5-2.4-3.2-2.6-5.4 1 1.2 2.4 1.9 4 1.9 2.6 0 4.8-1.9 4.8-4.800C22 9.5 14.5 6 12 1.500z', 'cold'],
  ];
  const NAMES = ['A', '2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K'];
  // What stands in the middle of the faces: a feather, a crown for her, a crown for him.
  const FACES = {
    J: 'M25 74c2-22 8-38 24-50 2 18-3 34-17 43l9 1c-5 4-9 6-13 6l-2 8h-4z',
    Q: 'M16 68l-5-30 12 11 12-21 12 21 12-11-5 30zM16 72h38v7H16zM35 20a4 4 0 1 0 .1 0zM9 30a3.5 3.5 0 1 0 .1 0zM61 30a3.5 3.5 0 1 0 .1 0z',
    K: 'M13 70V40l11 8 11-14 11 14 11-8v30zM13 74h44v7H13zM32 14h6v6h6v6h-6v7h-6v-7h-6v-6h6z',
  };
  const suit = (n, cls) => svg('svg', { viewBox: '0 0 24 24', class: `suit ${cls ?? ''}` }, svg('path', { d: SUITS[n][0] }));

  function face(card) {
    const r = (card - 1) % 13, s = Math.floor((card - 1) / 13) % 4, name = NAMES[r];
    const corner = () => h('span', { class: 'corner' }, h('b', {}, name), suit(s));
    return h('span', { class: `front ${SUITS[s][1]}` }, corner(), FACES[name] ? svg('svg', { viewBox: '0 0 70 96', class: 'figure' }, svg('path', { d: FACES[name] })) : suit(s, 'big'), corner());
  }
  function makeCard(value) {
    const inner = h('span', { class: 'turn' }, h('span', { class: 'rear' }, svg('svg', { viewBox: '0 0 60 84' }, svg('path', { d: 'M18 22l24 40M42 22L18 62', class: 'x' }), svg('path', { d: 'M30 8L52 42 30 76 8 42z', class: 'd' }))));
    const el = h('span', { class: 'card' }, inner);
    el.value = 0;
    if (value) show(el, value);
    return el;
  }
  function show(el, value) { el.value = value; el.firstChild.querySelector('.front')?.remove(); el.firstChild.append(face(value)); el.classList.add('up'); }

  let ui = null, setup = {}, hand = null, bet = 0, steps = [], before = 0, timer = 0, sent = 0, cards = new Map(), first = true, sums = new Map();

  // ---------------------------------------------------------------- the cards

  const FLY = 420;
  function lay(s) {
    const want = [], seen = {};
    list(s.seats).forEach((seat, i) => list(seat && seat.hands).forEach((hd, k) => list(hd.cards).forEach((c, j) => {
      const twin = seen[`${i}:${c}`] = (seen[`${i}:${c}`] ?? 0) + 1;
      want.push({ key: `${i}:${c}:${twin}`, value: c, box: ui.seats[i].hands[k], order: j * 10 + i, j });
    })));
    list(s.dealer).forEach((c, j) => want.push({ key: `d:${j}`, value: c, box: ui.dealer, order: j * 10 + 9, j }));
    const was = new Map([...cards].map(([key, el]) => [key, el.getBoundingClientRect()]));
    const keys = new Set(want.map((w) => w.key));
    const fresh = [];
    for (const [key, el] of [...cards]) if (!keys.has(key)) { cards.delete(key); leave(el, was.get(key)); }
    for (const w of want.sort((a, b) => a.order - b.order)) {
      let el = cards.get(w.key);
      if (!el) { el = makeCard(w.value); cards.set(w.key, el); fresh.push(el); } else if (w.value && !el.value) { show(el, w.value); turnOver(el, 0); }
      el.style.setProperty('--j', w.j);
      if (w.box.children[w.j] !== el) w.box.insertBefore(el, w.box.children[w.j] ?? null);
    }
    const unit = parseFloat(getComputedStyle(document.documentElement).fontSize), shoe = ui.shoe.getBoundingClientRect();
    const late = new Map();
    for (const [key, el] of cards) {
      const now = el.getBoundingClientRect(), old = was.get(key);
      if (old && !calm.matches && (Math.abs(old.left - now.left) > 1 || Math.abs(old.top - now.top) > 1)) el.animate([{ transform: `translate(${old.left - now.left}px, ${old.top - now.top}px)` }, { transform: 'none' }], { duration: 260, easing: 'cubic-bezier(.2,.75,.25,1)' });
      if (fresh.includes(el) && !first) {
        const delay = fresh.length > 2 ? fresh.indexOf(el) * setup.deal : 0;
        late.set(el.parentNode, delay + FLY);
        if (calm.matches) continue;
        el.animate([{ transform: `translate(${shoe.left - now.left + unit}px, ${shoe.top - now.top}px) rotate(14deg)`, opacity: 1 }, { transform: 'none', opacity: 1 }], { duration: FLY, delay, easing: 'cubic-bezier(.2,.75,.25,1)', fill: 'backwards' });
        if (el.value) turnOver(el, delay + 130);
      }
    }
    first = false;
    return late;
  }
  function turnOver(el, delay) {
    if (!calm.matches) el.firstChild.animate([{ transform: 'rotateY(0deg)' }, { transform: 'rotateY(180deg)' }], { duration: 300, delay, easing: 'ease-in-out', fill: 'backwards' });
  }
  function leave(el, r) {
    if (!r || calm.matches) return el.remove();
    const on = ui.box.getBoundingClientRect();
    el.style.cssText = `position:absolute;margin:0;left:${r.left - on.left}px;top:${r.top - on.top}px`;
    ui.box.append(el);
    el.animate([{ transform: 'none', opacity: 1 }, { transform: 'translateY(-3rem)', opacity: 0 }], { duration: 280, easing: 'ease-in' }).finished.then(() => el.remove(), () => el.remove());
  }

  // A total, once its last card lies there.
  function total(el, text, wait) {
    clearTimeout(sums.get(el));
    if (!text) { el.textContent = ''; return; }
    if (wait) sums.set(el, setTimeout(() => { el.textContent = text; }, wait)); else el.textContent = text;
  }

  // ---------------------------------------------------------------- one's own bet

  const mine = () => list(C.state?.seats)[C.state.seat - 1];
  const open = () => C.state?.phase === 'open' && Boolean(C.state.seat);
  const purse = () => (Number(C.state?.purse?.chips) || 0) + (mine()?.bet ?? 0) - bet;
  function put(n, keep = true) {
    if (!open() || n === bet) return;
    if (n > setup.max) return C.told(`${word('max')} ${num(setup.max)}`);
    if (n - bet > purse()) return C.told(`${word('chips')}: ${num(Math.max(0, purse()))}`);
    if (keep) steps.push(bet);
    bet = n;
    clearTimeout(timer); timer = setTimeout(() => { timer = 0; sent = performance.now(); tell('bet', bet); }, 160);
    seatsOf(C.state); foot();
  }
  const add = () => put(bet + hand.value);
  const undo = () => { if (steps.length) put(steps.pop(), false); };
  const clear = () => put(0);
  const again = () => { if (!bet && before) put(Math.min(before, setup.max)); };
  const twice = () => { if (bet) put(Math.min(bet * 2, setup.max)); };
  const ready = () => { if (C.state?.running) tell('go'); else if (open() && bet >= setup.min) tell('ready'); };
  const play = (what) => { if (list(Object.keys(C.state?.moves ?? {})).length && C.state.moves[what]) { tell(what, C.state.step); C.state.moves = null; foot(); } };

  // ---------------------------------------------------------------- drawing

  function seatsOf(s) {
    for (let i = 0; i < 5; i++) {
      const seat = list(s.seats)[i], u = ui.seats[i], n = seat ? (seat.me && open() ? bet : list(seat.hands).length ? list(seat.hands).reduce((a, x) => a + x.bet, 0) : seat.bet) : 0;
      u.el.hidden = i >= list(s.seats).length;
      u.el.toggleAttribute('data-me', Boolean(seat && seat.me)); u.el.toggleAttribute('data-turn', s.turn?.seat === i + 1);
      const net = seat && s.phase === 'paid' && list(seat.hands).length ? (Number(seat.won) || 0) - n : null;
      u.el.toggleAttribute('data-won', net > 0);
      u.name.textContent = seat ? str(seat.name) : '';
      u.sum.textContent = net === null ? (n ? num(n) : '') : `${net > 0 ? '+' : net < 0 ? '−' : ''}${num(Math.abs(net))}`;
      u.plate.toggleAttribute('data-ready', Boolean(seat && seat.ready && s.phase === 'open'));
      u.sit.hidden = Boolean(seat) || s.running || Boolean(s.seat && s.phase !== 'open');
      u.plate.hidden = !seat;
      if (u.n !== n || u.net !== net) {
        u.n = n; u.net = net;
        const out = [];
        if (n && !(net !== null && !seat.won)) out.push(stack(n, 5));
        if (net > 0) out.push(h('span', { class: 'gain' }, stack(net, 5)));
        u.spot.replaceChildren(...out);
      }
    }
  }
  function handsOf(s) {
    for (let i = 0; i < 5; i++) {
      const all = list(list(s.seats)[i] && list(s.seats)[i].hands), u = ui.seats[i];
      while (u.hands.length < Math.max(1, all.length)) {
        const c = h('span', { class: 'cards' }), t = h('b', { class: 'sum' }), r = h('em');
        u.hands.push(c); u.sums.push(t); u.ends.push(r);
        u.table.append(h('div', { class: 'hand' }, c, t, r));
      }
      [...u.table.children].forEach((el, k) => { el.hidden = k > 0 && k >= all.length; el.toggleAttribute('data-turn', s.turn?.seat === i + 1 && s.turn.hand === k + 1); });
      u.table.dataset.count = all.length;
    }
  }
  function badges(s, late) {
    for (let i = 0; i < 5; i++) {
      list(list(s.seats)[i] && list(s.seats)[i].hands).forEach((hd, k) => {
        const u = ui.seats[i];
        total(u.sums[k], hd.blackjack ? 'BJ' : hd.soft ? `${hd.sum - 10} / ${hd.sum}` : String(hd.sum), late.get(u.hands[k]) ?? 0);
        u.ends[k].textContent = hd.result ? word(hd.result) : ''; u.ends[k].className = hd.result ? `end ${hd.result}` : 'end';
      });
      for (let k = list(list(s.seats)[i] && list(s.seats)[i].hands).length; k < ui.seats[i].sums.length; k++) { total(ui.seats[i].sums[k], ''); ui.seats[i].ends[k].textContent = ''; ui.seats[i].ends[k].className = 'end'; }
    }
    total(ui.dealerSum, list(s.dealer).length ? String(s.dealerSum) : '', late.get(ui.dealer) ?? 0);
  }

  function foot() {
    const s = C.state ?? {}, me = mine();
    const mode = s.running ? 'none' : s.phase === 'turn' && s.turn?.seat === s.seat && s.seat ? 'play' : open() ? 'bet' : s.seat ? 'none' : 'seat';
    ui.foot.dataset.mode = mode;
    for (const [name, b] of Object.entries(ui.moves)) b.disabled = !s.moves?.[name];
    ui.undo.disabled = !steps.length; ui.clear.disabled = !bet; ui.again.disabled = bet > 0 || !before; ui.twice.disabled = !bet || bet * 2 > setup.max || bet > purse();
    ui.ready.disabled = bet < setup.min || Boolean(s.croupier); ui.ready.setAttribute('aria-pressed', String(Boolean(me?.ready)));
    ui.go.hidden = !s.running; ui.go.disabled = !(s.phase === 'dealer' || s.phase === 'open' && list(s.seats).some((x) => x && x.bet));
    ui.go.firstChild.textContent = word(s.phase === 'dealer' ? 'next' : 'deal');
    ui.up.hidden = !(open() && !bet);
    ui.staff.replaceChildren(...[s.croupier && h('span', {}, word('croupier'), h('b', {}, str(s.croupier))), (s.running || s.mayRun) && button('', word(s.running ? 'handBack' : 'run'), () => tell('run'))].filter(Boolean));
    const turn = s.turn && list(s.seats)[s.turn.seat - 1], won = s.phase === 'paid' && me && list(me.hands).length ? (Number(me.won) || 0) - list(me.hands).reduce((a, x) => a + x.bet, 0) : null;
    ui.say.toggleAttribute('data-won', won > 0);
    ui.word.textContent = won !== null ? word(won > 0 ? 'youWin' : me.won > 0 ? 'returned' : 'nothing')
      : s.phase === 'turn' ? (turn?.me ? word('turn') : word('turnOf').replace('{name}', str(turn?.name))) : s.phase === 'deal' ? word('dealing') : s.phase === 'dealer' ? word('dealerPlays')
        : s.phase === 'paid' ? word('result') : !s.seat && !s.running ? word('takeSeat') : word(bet || s.running ? 'placeBets' : 'betFirst');
    ui.total.replaceChildren(...(won !== null ? (me.won > 0 ? [h('b', {}, won > 0 ? `+${num(won)}` : num(me.won))] : []) : open() ? [word('bet'), h('b', {}, num(bet))] : []));
  }

  return {
    start(box, s) {
      setup = { deal: 280, ...s, chips: list(s.chips) };
      [bet, steps, before, sent, first] = [0, [], 0, 0, true];
      cards = new Map(); sums = new Map();
      hand = rail(setup.chips);
      const arc = svg('svg', { viewBox: '0 0 1000 150', class: 'arc', 'aria-hidden': 'true' }, svg('path', { id: 'bj-arc', d: 'M70 24Q500 168 930 24', fill: 'none' }), svg('path', { d: 'M40 52Q500 206 960 52', class: 'line' }));
      const text = svg('text', { 'text-anchor': 'middle', dy: 5 }), path = svg('textPath', { href: '#bj-arc', startOffset: '50%' });
      path.textContent = `${word('pays')} ${str(setup.pays)}  •  ${word(setup.soft17 ? 'rule17h' : 'rule17')}`;
      text.append(path); arc.append(text);
      ui = { box, dealer: h('span', { class: 'cards' }), dealerSum: h('b', { class: 'sum' }), shoe: h('div', { class: 'shoe' }, h('i'), h('i'), h('i')), word: h('strong'), total: h('span'), bar: h('i'), staff: h('div', { class: 'croupier' }),
        moves: { hit: button('', word('hit'), () => play('hit'), '1'), stand: button('', word('stand'), () => play('stand'), '2'), double: button('', word('double'), () => play('double'), '3'), split: button('', word('split'), () => play('split'), '4') },
        undo: button('', word('undo'), undo, '⌫'), clear: button('', word('clear'), clear), again: button('', word('rebet'), again, 'R'), twice: button('', word('double'), twice, 'D'), ready: button('main', word('ready'), ready, 'F'), up: button('', word('standUp'), () => tell('up')), go: button('main', word('deal'), ready, 'F') };
      ui.moves.hit.dataset.go = 'first';
      ui.seats = Array.from({ length: 5 }, (_, i) => {
        const u = { hands: [], sums: [], ends: [], table: h('div', { class: 'hands' }), spot: h('div', { class: 'spot' }), name: h('span'), sum: h('b'), sit: h('button', { class: 'sit', tabindex: -1, 'data-go': i === 2 ? 'first' : true, onclick: () => tell('sit', i + 1) }, word('sit')) };
        u.plate = h('div', { class: 'plate' }, u.name, u.sum);
        u.el = h('div', { class: 'seat' }, u.table, h('button', { class: 'ring', tabindex: -1, onclick: () => { if (C.state?.seat === i + 1) add(); } }, u.spot), u.plate, u.sit);
        return u;
      });
      ui.say = h('div', { class: 'say' }, h('div', {}, ui.word, ui.total), h('p', { class: 'clock' }, ui.bar));
      ui.foot = h('div', { class: 'foot' }, h('div', { class: 'moves play' }, Object.values(ui.moves)), h('div', { class: 'moves bet' }, hand.el, ui.undo, ui.clear, ui.again, ui.twice, ui.up, ui.ready), h('div', { class: 'moves none' }, ui.go));
      // A press on a chip puts it down: there is one place to bet.
      hand.el.addEventListener('click', add);
      box.replaceChildren(h('div', { class: 'cards21' }, h('div', { class: 'felt' }), h('div', { class: 'top' }, ui.staff, h('div', { class: 'bank' }, ui.dealer, ui.dealerSum, h('small', {}, word('dealer'))), ui.shoe), arc, h('div', { class: 'seats' }, ui.seats.map((u) => u.el)), ui.say, ui.foot));
    },
    state(s, old) {
      const me = list(s.seats)[s.seat - 1];
      if (me?.before) before = me.before;
      if (!me) { bet = 0; steps = []; } else if (s.phase !== 'open' || !timer && (me.bet === bet || performance.now() - sent > 900)) bet = me.bet;
      if (old?.phase !== s.phase) steps = [];
      handsOf(s); seatsOf(s);
      const late = lay(s);
      badges(s, late); foot();
      ui.shoe.style.setProperty('--full', Math.max(.12, Math.min(1, Number(s.shoe) || 0)));
      const changed = old?.phase !== s.phase || old?.step !== s.step || Math.abs((old?.left ?? 0) - (s.left ?? 0)) > 4000;
      if (!(s.left > 0)) clock(ui.bar, 0); else if (changed || !ui.bar.getAnimations().length) clock(ui.bar, s.left, s.whole);
      if (s.moves && !old?.moves && C.state.turn.seat === s.seat) C.point(null);
    },
    refused() { if (C.state && !timer) { sent = 0; const me = mine(); if (me && C.state.phase === 'open') { bet = me.bet; seatsOf(C.state); } foot(); } },
    key(k) {
      const turn = ui.foot.dataset.mode === 'play', betting = ui.foot.dataset.mode === 'bet';
      if (turn) {
        const what = C.pad ? { do: 'hit', undo: 'stand', ready: 'double', more: 'split' }[k] : { 1: 'hit', 2: 'stand', 3: 'double', 4: 'split' }[k];
        if (what) { play(what); return true; }
        return false;
      }
      if (betting && /^[1-9]$/.test(k)) { if (setup.chips[k - 1]) { hand.set(Number(k) - 1); add(); } return true; }
      const does = { undo, clear, again, double: twice, main: ready, ready: () => (C.pad && betting && !bet && before ? again() : ready()), less: () => hand.step(-1), more: () => hand.step(1) };
      if (does[k] && (betting || C.state?.running)) { does[k](); return true; }
      return false;
    },
    hints() {
      const mode = ui?.foot.dataset.mode;
      if (mode === 'play') return [[word('hit'), '1', 'A'], [word('stand'), '2', 'X'], [word('double'), '3', 'Y'], [word('split'), '4', 'RB']];
      if (mode === 'bet') return [[word('bet'), `1 - ${setup.chips.length}`, 'A'], [word('chipSize'), null, 'LB RB'], [word('undo'), null, 'X'], [`${word('rebet')} / ${word('ready')}`, null, 'Y']];
      return [[word('move'), '← →', '✚'], [word('select'), 'Enter', 'A']];
    },
    stop() { clearTimeout(timer); timer = 0; for (const t of sums.values()) clearTimeout(t); },
  };
})();
