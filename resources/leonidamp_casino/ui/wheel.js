// The wheel of fortune: one free turn a day. Where it stops comes from the server; a part is as wide as it is likely.
'use strict';
GAMES.wheel = (() => {
  const { h, svg, str, list, word, tell, num, button, sayer, calm } = C;
  const on = (r, d) => { const a = (d - 90) * Math.PI / 180; return [200 + r * Math.cos(a), 200 + r * Math.sin(a)]; };
  // [the part, what is written on it]
  const COLOURS = { chips: ['var(--accent)', '#fff'], money: ['#fff', '#0b0b0c'], item: ['#0b0b0c', '#fff'], nothing: ['var(--raised)', 'var(--fg)'] };
  let ui = null, setup = {}, parts = [], round = null, angle = 0, moving = [], asked = false;

  function wheel() {
    const all = parts.reduce((a, p) => a + p.share, 0);
    let at = 0;
    const slices = parts.map((p) => {
      const wide = p.share / all * 360, a = at, b = at + wide;
      at = b;
      p.from = a; p.to = b;
      const [x1, y1] = on(184, a), [x2, y2] = on(184, b), [fill, ink] = COLOURS[p.give] ?? COLOURS.nothing;
      const thin = wide < 8, label = str(p.label), mid = a + wide / 2, [tx, ty] = on(thin ? 142 : 124, mid), text = svg('text', { x: tx, y: ty, transform: `rotate(${mid - 90} ${tx} ${ty})`, fill: ink, 'font-size': Math.max(8, Math.min(19, wide * 2.8, (thin ? 100 : 220) / (label.length || 1))).toFixed(1) });
      text.textContent = label;
      // The rare ones: two marks at the rim.
      const rare = p.share < 1 && p.give !== 'nothing' && [on(176, mid - wide * .18), on(176, mid + wide * .18)].map(([x, y]) => svg('path', { d: 'M-2-5h3L1 5h-3z', fill: ink, transform: `translate(${x} ${y}) rotate(${mid})` }));
      return [svg('path', { d: wide > 359.9 ? 'M16 200a184 184 0 1 0 368 0a184 184 0 1 0-368 0z' : `M200 200L${x1} ${y1}A184 184 0 ${wide > 180 ? 1 : 0} 1 ${x2} ${y2}z`, fill, class: 'part' }), text, rare];
    }).flat(2);
    const pegs = parts.map((p) => { const [x, y] = on(191, p.from); return svg('path', { d: 'M-3-3h6v6h-6z', class: 'peg', transform: `translate(${x} ${y}) rotate(${p.from})` }); });
    const face = svg('svg', { viewBox: '0 0 400 400', class: 'face' }, svg('circle', { cx: 200, cy: 200, r: 199, class: 'rim' }), ...slices, ...pegs,
      svg('circle', { cx: 200, cy: 200, r: 46, class: 'rim' }), svg('path', { d: 'M178 226l17-52h12l-17 52zM200 226l17-52h12l-17 52z', fill: 'var(--accent)' }));
    const flap = svg('svg', { viewBox: '0 0 40 56', class: 'flap' }, svg('path', { d: 'M2 2h36v26L20 54 2 28z', class: 'tip' }), svg('path', { d: 'M16 10h12l-4 13H12z', fill: 'var(--accent)' }));
    return { el: h('div', { class: 'fortune m-item' }, face, flap), face, flap };
  }

  // Where it ends: inside its part, at a place every viewer works out the same way from the round.
  function end(part, n) {
    const p = parts[part - 1], k = ((n * 9301 + 49297) % 233280) / 233280;
    return p.from + (p.to - p.from) * (.18 + .64 * k);
  }
  // The part is the server's, from the first moment on. This takes as long as the server's turn: it is the game itself.
  function roll(part, left) {
    const whole = setup.spin * 1000, goal = -end(part, round), from = angle % 360, distance = ((from - goal) % 360 + 360) % 360 + 360 * 5;
    set(goal);
    if (calm()) return;
    const at = (k) => goal + distance * (1 - k) ** 3.4;
    // The flap catches on each peg it passes, and falls back.
    let edge = null, up = 0;
    const flap = Array.from({ length: 241 }, (_, i) => {
      const under = ((-at(i / 240)) % 360 + 360) % 360, peg = parts.findIndex((p) => under >= p.from && under < p.to);
      up = edge !== null && peg !== edge ? 1 : up * .6; edge = peg;
      return { transform: `rotate(${i === 240 ? 0 : (up * 20).toFixed(2)}deg)` };
    });
    moving = [[ui.face, Array.from({ length: 101 }, (_, i) => ({ transform: `rotate(${at(i / 100)}deg)` }))], [ui.flap, flap]].map(([el, steps]) => {
      const a = el.animate(steps, { duration: whole });
      a.currentTime = Math.max(0, whole - left);
      return a;
    });
  }
  // Still, exactly there.
  function set(a) { for (const m of moving) m.cancel(); moving = []; angle = a; ui.face.style.transform = `rotate(${a}deg)`; }

  function say(s) {
    const p = parts[s.part - 1], free = C.state?.purse?.turn !== false, paid = s.phase === 'paid' && p;
    const text = s.phase === 'spin' ? str(s.who) : s.phase === 'paid' ? (p?.give === 'nothing' ? word('noPrize') : s.me ? word('prize') : str(s.who)) : free ? word('free') : word('tomorrow');
    if (paid && p.give !== 'nothing') {
      // Counted up where it is a number; what stands there in the end is the server's own text.
      const label = str(p.label), end = p.give === 'chips' ? `${label} ${word('chips').toLowerCase()}` : label, n = p.give === 'item' ? 0 : Number(label.replace(/\D/g, '')) || 0;
      ui.say.set(text, '', '', n || 1, (k) => (k === n || !n ? end : end.replace(/\d(?:.*\d)?/, num(k))));
    } else ui.say.set(text);
    ui.spin.disabled = asked || s.phase !== 'open' || !free;
  }

  return {
    start(box, s) {
      setup = { spin: 7, ...s };
      parts = list(s.parts).map((p) => ({ ...p, share: Number(p.share) || 1 }));
      round = null; angle = 0; moving = []; asked = false;
      ui = { ...wheel(), say: sayer(), spin: button('main', word('spin'), () => { asked = true; ui.spin.disabled = true; tell('spin'); }, 'Space') };
      ui.spin.dataset.go = 'first';
      const odds = list(C.table.rows).slice(0, 12);
      box.replaceChildren(h('div', { class: 'house wheelgame' }, h('div', { class: 'felt' }, ui.el, odds.length > 0 && h('div', { class: 'table m-item' }, h('h3', {}, word('info')), h('ul', { class: 'pays' }, odds.map((r) => h('li', {}, h('span', {}, str(r[0])), h('b', {}, str(r[1]))))))), h('div', { class: 'dock m-item' }, ui.say.el, h('div', { class: 'bets' }, ui.spin))));
      set(-end(1, 0));
    },
    state(s, old) {
      // The first word of the server: where the wheel is, or a turn already on its way.
      const fresh = round === null;
      if (fresh) { round = s.round; if (s.part && s.phase !== 'spin') set(-end(s.part, s.round)); }
      if ((fresh || s.round !== round) && s.phase === 'spin' && s.part) { round = s.round; roll(s.part, s.left ?? setup.spin * 1000); }
      if (s.phase === 'paid' && s.part && moving.length) set(-end(s.part, round));
      asked = false;
      say(s);
    },
    key(k) { if (k === 'main' || k === 'ready') { ui.spin.click(); return true; } return false; },
    hints: () => [[word('spin'), 'Space', 'Y']],
    refused() { asked = false; if (C.state) say(C.state); },
    stop() { for (const a of moving) a.pause(); },
  };
})();
