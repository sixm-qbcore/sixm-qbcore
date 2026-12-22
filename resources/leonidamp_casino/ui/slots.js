// The slot machine. Where the reels stop comes from the server with the turn; the reels only take the time to get there.
'use strict';
GAMES.slots = (() => {
  const { h, svg, list, num, word, tell, rail, button, sayer, calm } = C;
  // Our own pictures, in a box of 100: what one would write with, our red, and what lies behind.
  const F = 'var(--fg)', A = 'var(--accent)', B = 'var(--well)', M = 'var(--muted)';
  const p = (d, fill) => ['path', { d, fill }], l = (d, stroke, width) => ['path', { d, stroke, 'stroke-width': width, fill: 'none' }], c = (cx, cy, r, fill) => ['circle', { cx, cy, r, fill }];
  const ART = {
    sun: [['g', { fill: F }, Array.from({ length: 12 }, (_, i) => ['path', { d: 'M44 4h12l-3 13h-6z', transform: `rotate(${i * 30} 50 50)` }])], c(50, 50, 28, A), p('M20 52h60v4H20zM20 61h60v5H20zM20 71h60v7H20z', B)],
    flamingo: [l('M46 92V62M56 92l-2-28M46 77l-8 6', F, 4), p('M26 38c-6 14 4 28 20 28h10c16 0 26-9 26-20-9 4-18 2-24-5-8-9-22-12-32-3z', A), l('M36 44C24 30 32 22 37 15c4-6 11-6 15-3', A, 9), p('M53 5l14 6 4 15-7-2-5-8-7 1z', F), p('M50 48l30 2-6 8H58z', B)],
    drink: [p('M16 18h68L55 53v27h15v8H30v-8h15V53z', F), p('M29 25h42L50 47z', A), l('M56 34L72 2', M, 5), p('M66 12a14 14 0 1 1 20 20z', A)],
    palm: [p('M46 88c1-20 0-38-3-54l8-2c5 18 7 37 6 56z', M), p('M14 86h72l6 8H8z', A), p('M47 34C36 20 20 20 6 36c14-5 28-5 41-2zM47 34C40 14 26 6 12 10c16 4 27 12 35 24zM47 34C54 13 68 5 84 9 68 13 57 22 47 34zM47 34c12-13 30-13 45 3-15-6-30-6-45-3zM47 34C32 36 22 47 20 64c8-13 17-22 27-30zM47 34c15 2 25 13 27 30-8-13-17-22-27-30z', F)],
    cherry: [l('M34 62L60 12l8 50', F, 5), p('M58 14L70 4h24L82 18z', F), c(32, 72, 19, A), c(70, 74, 19, A), p('M20 66l8-8h7l-9 10zM58 68l8-8h7l-9 10z', B)],
    shell: [p('M50 84L10 46l8-24 20-12h24l20 12 8 24z', F), l('M50 82V12M48 82L28 18M52 82l20-64M45 80L15 38M55 80l30-42', B, 3.5), p('M36 82h28l-6 12H42z', A)],
  };
  const build = ([tag, attrs, kids]) => svg(tag, attrs, list(kids).map(build));
  const defs = () => svg('svg', { width: 0, height: 0, class: 'defs', 'aria-hidden': 'true' }, Object.entries(ART).map(([name, parts]) => svg('symbol', { id: `s-${name}`, viewBox: '0 0 100 100' }, parts.map(build))));
  const pic = (name) => (ART[name] ? svg('svg', { class: 'sym', 'aria-hidden': 'true' }, svg('use', { href: `#s-${name}` })) : h('i', { class: 'any' }));

  let ui = null, setup = {}, bet = 0, round = null, busy = false, asked = 0, stops = [1, 1, 1], turning = [], turn = 0, safety = 0;
  const reels = () => list(setup.reels);
  const at = (r, i) => reels()[r][((i % reels()[r].length) + reels()[r].length) % reels()[r].length];

  function strip(r, mid) { ui.reels[r].replaceChildren(...[-1, 0, 1].map((k) => h('div', { class: 'stop' }, pic(at(r, mid - 1 + k))))); }
  // Each reel runs over its own symbols, in their order, and stands where the server drew it; one after the other. That is the game
  // itself, so it takes the seconds of the config, not those of a menu.
  function spin(to, left, after) {
    const mine = ++turn, whole = setup.spin * 1000;
    ui.machine.setAttribute('data-spinning', ''); ui.machine.removeAttribute('data-won');
    for (const el of ui.box.querySelectorAll('[data-hit]')) el.removeAttribute('data-hit');
    band(null);
    turning = to.map((stop, r) => {
      const length = reels()[r].length, d = ((stops[r] - stop) % length + length) % length + length * Math.max(1, Math.round(20 * (1 + r) / length));
      if (calm() || left <= 0) { strip(r, stop); return null; }
      const cells = [];
      for (let k = 0; k < d + 3; k++) cells.push(h('div', { class: 'stop' }, pic(at(r, stop - 2 + k))));
      ui.reels[r].replaceChildren(...cells);
      return ui.reels[r].animate([{ transform: `translateY(${-d / (d + 3) * 100}%)` }, { transform: 'none' }], { duration: Math.max(300, whole * (.55 + r * .2) - (whole - left)), easing: 'cubic-bezier(.3,.05,.2,1)' });
    }).filter(Boolean);
    stops = [...to];
    // Another turn or a closed table meanwhile: this one has nothing more to say.
    Promise.all(turning.map((a) => a.finished)).then(() => { if (mine === turn) { turning = []; to.forEach((stop, r) => strip(r, stop)); after(); } }, () => {});
  }
  function won(s) {
    ui.machine.removeAttribute('data-spinning');
    const line = list(s.line ? setup.pays[s.line - 1] : null);
    if (s.win > 0) {
      ui.machine.setAttribute('data-won', '');
      ui.pays.children[s.line - 1]?.setAttribute('data-hit', '');
      ui.reels.forEach((reel, r) => { if (line[r] !== 'any') reel.children[1]?.setAttribute('data-hit', ''); });
    }
    band(s);
  }
  function band(s) {
    const showing = !ui.machine.hasAttribute('data-spinning');
    if (showing && s?.win > 0) ui.say.set(word(s.win > s.bet ? 'youWin' : 'returned'), '', '', s.win, num);
    else ui.say.set(showing ? word('placeBets') : word('turning'), word('bet'), num(bet));
  }
  function chosen(n) { bet = n; if (!ui) return; if (!busy) band(null); foot(); }
  // One turn at a time: not while one is asked for, turns here, or runs on the server.
  function foot() { ui.spin.disabled = busy || C.state?.phase === 'spin' || bet > (Number(C.state?.purse?.chips) || 0); }
  function free() { clearTimeout(safety); busy = false; foot(); }
  function go() {
    if (busy || ui.spin.disabled) return;
    busy = true; asked = performance.now(); foot(); tell('spin', bet);
    safety = setTimeout(() => { if (!turning.length) free(); }, 4000); // no answer at all
  }

  return {
    start(box, s) {
      setup = { ...s, bets: list(s.bets), pays: list(s.pays), reels: list(s.reels).map(list), chance: list(s.chance) };
      [round, busy, asked, turning] = [null, false, 0, []]; turn++; ui = null;
      const bets = rail(setup.bets, chosen, 1);
      ui = { box, bets, reels: [0, 1, 2].map(() => h('div', { class: 'strip' })), say: sayer(), spin: button('main', word('spin'), go, 'Space') };
      ui.spin.dataset.go = 'first';
      ui.machine = h('div', { class: 'machine m-item' }, h('div', { class: 'window' }, ui.reels.map((r) => h('div', { class: 'reel' }, r))));
      ui.pays = h('ul', { class: 'pays' }, setup.pays.map((p, i) => h('li', {}, h('span', { class: 'three' }, [0, 1, 2].map((k) => pic(p[k]))), setup.chance[i] ? h('small', {}, `${(setup.chance[i] * 100).toFixed(setup.chance[i] < .001 ? 3 : 2)} %`) : null, h('b', {}, `×${num(p[3])}`))));
      box.replaceChildren(defs(), h('div', { class: 'house slots' }, h('div', { class: 'felt' }, ui.machine, h('div', { class: 'table m-item' }, h('h3', {}, word('line')), ui.pays)), h('div', { class: 'dock m-item' }, ui.say.el, h('div', { class: 'bets' }, bets.el, ui.spin))));
      band(null); foot();
    },
    state(s, old) {
      if (round === null) { round = s.round; stops = list(s.stops).map(Number); stops.forEach((n, r) => strip(r, n)); band(null); foot(); return; }
      if (s.round !== round) {
        round = s.round;
        clearTimeout(safety);
        busy = true;
        spin(list(s.stops).map(Number), s.phase === 'spin' ? setup.spin * 1000 : 0, () => { won(s); free(); });
      } else if (s.phase === 'open' && !turning.length && performance.now() - asked > 1500) free();
      foot();
    },
    refused() { if (!turning.length) free(); },
    key(k) {
      if (k === 'main' || k === 'ready' || k === 'do' && !document.querySelector('[data-at]')) { go(); return true; }
      if (k === 'less' || k === 'more') { ui.bets.step(k === 'more' ? 1 : -1); return true; }
      if (/^[1-9]$/.test(k)) { ui.bets.set(Number(k) - 1); return true; }
      return false;
    },
    hints: () => [[word('spin'), 'Space', 'Y'], [word('bet'), `1 - ${setup.bets.length}`, 'LB RB']],
    stop() { turn++; clearTimeout(safety); for (const a of turning) a.pause(); },
  };
})();
