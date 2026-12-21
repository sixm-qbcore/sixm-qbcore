// The slot machine. Where the reels stop comes from the server with the turn; the reels only take the time to get there.
'use strict';
GAMES.slots = (() => {
  const { h, svg, list, num, word, tell, chip, button, calm, run } = C;
  // Our own pictures, in a box of 100.
  const ART = {
    sun: [['circle', { cx: 50, cy: 50, r: 46, fill: '#2a2b42' }], ['g', { fill: '#ffd36b' }, Array.from({ length: 12 }, (_, i) => ['path', { d: 'M50 4l5 14H45z', transform: `rotate(${i * 30} 50 50)` }])],
      ['circle', { cx: 50, cy: 50, r: 27, fill: 'url(#s-glow)' }], ['g', { fill: '#2a2b42' }, [['rect', { x: 20, y: 54, width: 60, height: 3.5 }], ['rect', { x: 20, y: 62, width: 60, height: 4.5 }], ['rect', { x: 20, y: 70.5, width: 60, height: 6 }]]]],
    flamingo: [['path', { d: 'M47 88V62M55 88l-2-26M47 74l-7 6', stroke: '#2b2d52', 'stroke-width': 3, fill: 'none', 'stroke-linecap': 'round' }],
      ['path', { d: 'M30 40c-6 10 0 24 16 24h12c14 0 22-8 22-17-8 4-16 2-21-5-6-8-13-11-21-9z', fill: '#f29cbd' }], ['path', { d: 'M52 48c7 6 15 7 22 4-4 7-13 10-22 6z', fill: '#e06f9a' }],
      ['path', { d: 'M38 44C26 30 34 22 38 14c3-6 10-8 15-5', stroke: '#f29cbd', 'stroke-width': 7, fill: 'none', 'stroke-linecap': 'round' }],
      ['circle', { cx: 53, cy: 12, r: 7.5, fill: '#f29cbd' }], ['path', { d: 'M58 9l12 5-3 9-6-7z', fill: '#2b2d52' }], ['circle', { cx: 54, cy: 10.5, r: 1.6, fill: '#2b2d52' }]],
    drink: [['path', { d: 'M24 18h52L54 52v26h12v6H34v-6h12V52z', fill: '#e9e6f2' }], ['path', { d: 'M30 24h40L50 48z', fill: '#f5a36b' }], ['path', { d: 'M38 30h24l-12 12z', fill: '#f2678f' }],
      ['path', { d: 'M56 30L70 4', stroke: '#2b2d52', 'stroke-width': 3, 'stroke-linecap': 'round' }], ['circle', { cx: 72, cy: 20, r: 10, fill: '#ffd36b' }], ['circle', { cx: 72, cy: 20, r: 6.5, fill: '#fff2b8' }], ['path', { d: 'M72 13v14M65 20h14M67 15l10 10M77 15L67 25', stroke: '#ffd36b', 'stroke-width': 1.3 }]],
    palm: [['path', { d: 'M14 86c10-8 62-8 72 0z', fill: '#f0c861' }], ['path', { d: 'M46 84c2-22 0-40-6-52l6-2c7 14 8 32 6 54z', fill: '#9a6a4f' }],
      ['g', { fill: '#2f9c7a' }, [['path', { d: 'M44 30C34 16 18 16 8 26c12-4 24-2 36 4z' }], ['path', { d: 'M44 30C40 14 46 6 58 4c-8 6-12 14-14 26z' }], ['path', { d: 'M44 30c10-12 28-12 40 0-12-4-26-4-40 0z' }],
        ['path', { d: 'M44 30C30 28 20 38 20 52c6-10 14-18 24-22z' }], ['path', { d: 'M44 30c14-2 26 8 28 22-6-10-16-18-28-22z' }]]], ['circle', { cx: 42, cy: 32, r: 3.5, fill: '#6b4a37' }], ['circle', { cx: 48, cy: 33, r: 3.5, fill: '#6b4a37' }]],
    cherry: [['path', { d: 'M36 60C40 40 48 24 62 14M66 62C64 44 62 28 62 14', stroke: '#2f6b4f', 'stroke-width': 3.5, fill: 'none', 'stroke-linecap': 'round' }], ['path', { d: 'M62 14c10-8 22-6 28 2-10 4-20 4-28-2z', fill: '#2f9c7a' }],
      ['circle', { cx: 33, cy: 70, r: 17, fill: '#c2304e' }], ['circle', { cx: 67, cy: 72, r: 17, fill: '#d8486a' }], ['circle', { cx: 27, cy: 64, r: 4.5, fill: '#fff', opacity: .5 }], ['circle', { cx: 61, cy: 66, r: 4.5, fill: '#fff', opacity: .5 }]],
    shell: [['path', { d: 'M50 84L14 44C16 22 32 12 50 12s34 10 36 32z', fill: '#7fd0f2' }], ['path', { d: 'M50 84V14M50 84L28 20M50 84L72 20M50 84L18 34M50 84L82 34', stroke: '#2b6f9a', 'stroke-width': 2.6, 'stroke-linecap': 'round' }],
      ['path', { d: 'M40 84h20l-4 8H44z', fill: '#5fb7de' }]],
  };
  const build = ([tag, attrs, kids]) => svg(tag, attrs, list(kids).map(build));
  const defs = () => svg('svg', { width: 0, height: 0, style: 'position:absolute', 'aria-hidden': 'true' }, svg('defs', {},
    svg('linearGradient', { id: 's-glow', x1: 0, y1: 0, x2: 0, y2: 1 }, svg('stop', { offset: 0, 'stop-color': '#ffd36b' }), svg('stop', { offset: 1, 'stop-color': '#f2678f' })),
    Object.entries(ART).map(([name, parts]) => svg('symbol', { id: `s-${name}`, viewBox: '0 0 100 100' }, parts.map(build)))));
  const pic = (name) => (ART[name] ? svg('svg', { class: 'sym', 'aria-hidden': 'true' }, svg('use', { href: `#s-${name}` })) : h('i', { class: 'any' }));

  let ui = null, setup = {}, bet = 0, round = null, busy = false, stops = [1, 1, 1], ends = [];
  const reels = () => list(setup.reels);
  const at = (r, i) => reels()[r][((i % reels()[r].length) + reels()[r].length) % reels()[r].length];

  function strip(r, mid) { ui.reels[r].replaceChildren(...[-1, 0, 1].map((k) => h('div', { class: 'stop' }, pic(at(r, mid - 1 + k))))); ui.reels[r].style.transform = 'none'; }
  function spin(to, left, after) {
    ui.machine.setAttribute('data-spinning', ''); ui.machine.removeAttribute('data-won');
    for (const el of ui.machine.querySelectorAll('[data-hit]')) el.removeAttribute('data-hit');
    band(null);
    const whole = setup.spin * 1000, cell = ui.reels[0].parentNode.getBoundingClientRect().height / 3;
    ends = [];
    to.forEach((stop, r) => {
      const length = reels()[r].length, from = stops[r];
      const d = ((from - stop) % length + length) % length + length * (2 + r);
      const cells = [];
      for (let k = 0; k < d + 3; k++) cells.push(h('div', { class: 'stop' }, pic(at(r, stop - 2 + k))));
      ui.reels[r].replaceChildren(...cells);
      const ms = Math.max(300, (whole * (.55 + r * .2)) - (whole - left));
      if (calm.matches || left <= 0) { strip(r, stop); return; }
      const a = ui.reels[r].animate([{ transform: `translateY(${-d * cell}px)`, easing: 'cubic-bezier(.32,.02,.3,1)' }, { offset: .94, transform: `translateY(${cell * .09}px)`, easing: 'ease-in-out' }, { transform: 'translateY(0)' }], { duration: ms });
      ui.reels[r].classList.add('fast');
      setTimeout(() => ui.reels[r].classList.remove('fast'), ms * .62);
      ends.push(a.finished.then(() => strip(r, stop), () => {}));
    });
    stops = [...to];
    Promise.all(ends).then(after);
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
    if (showing && s?.win > 0) {
      ui.word.textContent = word(s.win > s.bet ? 'youWin' : 'returned');
      ui.say.setAttribute('data-won', '');
      ui.total.replaceChildren(h('b'));
      run(ui.total.firstChild, 0); run(ui.total.firstChild, s.win);
    } else {
      ui.say.removeAttribute('data-won');
      ui.word.textContent = showing ? word('placeBets') : word('turning');
      ui.total.replaceChildren(word('bet'), h('b', {}, num(bet)));
    }
  }
  function choose(i) { bet = setup.bets[Math.max(0, Math.min(setup.bets.length - 1, i))]; [...ui.bets.children].forEach((b) => b.setAttribute('aria-pressed', String(Number(b.dataset.bet) === bet))); if (!busy) band(null); foot(); }
  function foot() { ui.spin.disabled = busy || bet > (Number(C.state?.purse?.chips) || 0); }
  const go = () => { if (!busy && !ui.spin.disabled) { busy = true; foot(); tell('spin', bet); ui.machine.setAttribute('data-pressed', ''); setTimeout(() => ui.machine.removeAttribute('data-pressed'), 140); } };

  return {
    start(box, s) {
      setup = { ...s, bets: list(s.bets), pays: list(s.pays), reels: list(s.reels).map(list), chance: list(s.chance) };
      [round, busy] = [null, false];
      ui = { reels: [0, 1, 2].map(() => h('div', { class: 'strip' })), word: h('strong'), total: h('span'), bets: h('div', { class: 'rail' }) };
      setup.bets.forEach((n, i) => ui.bets.append(h('button', { tabindex: -1, 'data-go': true, 'data-bet': n, onclick: () => choose(i) }, chip(n))));
      ui.spin = button('main', word('spin'), go, 'Space');
      ui.spin.dataset.go = 'first';
      ui.say = h('div', { class: 'say' }, h('div', {}, ui.word, ui.total));
      ui.machine = h('div', { class: 'machine' }, h('div', { class: 'lamps' }, Array.from({ length: 22 }, () => h('i'))),
        h('div', { class: 'window' }, ui.reels.map((r) => h('div', { class: 'reel' }, r)), h('i', { class: 'line' })), ui.say, h('div', { class: 'bets' }, ui.bets, ui.spin));
      ui.pays = h('ul', { class: 'pays' }, setup.pays.map((p, i) => h('li', {}, h('span', { class: 'three' }, [0, 1, 2].map((k) => pic(p[k]))), setup.chance[i] ? h('small', {}, `${(setup.chance[i] * 100).toFixed(setup.chance[i] < .001 ? 3 : 2)} %`) : null, h('b', {}, `×${num(p[3])}`))));
      box.replaceChildren(defs(), h('div', { class: 'slots' }, ui.machine, h('div', { class: 'table' }, h('h2', {}, word('line')), ui.pays)));
      choose(Math.min(1, setup.bets.length - 1));
    },
    state(s, old) {
      if (round === null) { round = s.round; stops = list(s.stops).map(Number); stops.forEach((n, r) => strip(r, n)); band(null); foot(); return; }
      if (s.round !== round) {
        round = s.round;
        busy = true;
        spin(list(s.stops).map(Number), s.phase === 'spin' ? setup.spin * 1000 : 0, () => { busy = C.state?.phase === 'spin' && C.state.round !== round; won(s); foot(); });
      } else if (s.phase === 'open' && !ends.length) busy = false;
      if (old?.phase === 'spin' && s.phase === 'open' && s.round === round) Promise.all(ends).then(() => { busy = false; foot(); });
      foot();
    },
    refused() { busy = false; foot(); },
    key(k) {
      if (k === 'main' || k === 'ready' || k === 'do' && !document.querySelector('[data-at]')) { go(); return true; }
      if (k === 'less' || k === 'more') { choose(setup.bets.indexOf(bet) + (k === 'more' ? 1 : -1)); return true; }
      if (/^[1-9]$/.test(k)) { choose(Number(k) - 1); return true; }
      return false;
    },
    hints: () => [[word('spin'), 'Space', 'Y'], [word('bet'), `1 - ${setup.bets.length}`, 'LB RB']],
    stop() {},
  };
})();
