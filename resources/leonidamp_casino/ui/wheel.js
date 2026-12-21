// The wheel of fortune: one free turn a day. Where it stops comes from the server; a part is as wide as it is likely.
'use strict';
GAMES.wheel = (() => {
  const { h, svg, str, list, word, tell, button, calm } = C;
  const on = (r, d) => { const a = (d - 90) * Math.PI / 180; return [200 + r * Math.cos(a), 200 + r * Math.sin(a)]; };
  const COLOURS = { chips: ['#f29cbd', '#3b1730'], money: ['#ffffff', '#2b2d52'], item: ['#7fd0f2', '#123349'], nothing: ['#1d1e31', '#8d8aa6'] };
  let ui = null, setup = {}, parts = [], round = null, angle = 0, raf = 0;

  function wheel() {
    const all = parts.reduce((a, p) => a + p.share, 0);
    let at = 0;
    const slices = parts.map((p, i) => {
      const wide = p.share / all * 360, a = at, b = at + wide;
      at = b;
      p.from = a; p.to = b;
      const [x1, y1] = on(184, a), [x2, y2] = on(184, b), big = wide > 180 ? 1 : 0;
      let [fill, ink] = COLOURS[p.give] ?? COLOURS.nothing;
      if (p.give !== 'nothing' && i % 2) fill = `color-mix(in srgb, ${fill} 82%, #2a2b42)`;
      if (p.share < 1 && p.give !== 'nothing') [fill, ink] = ['#f0c861', '#3a2a08'];
      const mid = a + wide / 2, [tx, ty] = on(118, mid), text = svg('text', { x: tx, y: ty, transform: `rotate(${mid - 90} ${tx} ${ty})`, fill: ink, 'font-size': wide < 8 ? 13 : 17 });
      text.textContent = str(p.label);
      return [svg('path', { d: `M200 200L${x1} ${y1}A184 184 0 ${big} 1 ${x2} ${y2}z`, fill }), text];
    }).flat();
    const lines = parts.map((p) => { const [x, y] = on(184, p.from); return svg('line', { x1: 200, y1: 200, x2: x, y2: y, stroke: '#15162a', 'stroke-width': 2 }); });
    const pegs = parts.map((p) => { const [x, y] = on(190, p.from); return svg('circle', { cx: x, cy: y, r: 4, fill: '#e9e6f2' }); });
    const face = svg('svg', { viewBox: '0 0 400 400', class: 'face' }, svg('circle', { cx: 200, cy: 200, r: 198, fill: '#15162a' }), svg('circle', { cx: 200, cy: 200, r: 196, fill: 'none', stroke: '#4b4d78', 'stroke-width': 3 }),
      ...slices, ...lines, ...pegs, svg('circle', { cx: 200, cy: 200, r: 44, fill: '#2a2b42', stroke: '#e9e6f2', 'stroke-width': 4 }), svg('circle', { cx: 200, cy: 200, r: 30, fill: 'var(--accent)' }),
      svg('path', { d: 'M200 180l5 13 14 1-11 9 4 14-12-8-12 8 4-14-11-9 14-1z', fill: '#2a2b42' }));
    const flap = svg('svg', { viewBox: '0 0 40 56', class: 'flap' }, svg('path', { d: 'M20 54L4 12A16 16 0 1 1 36 12z', fill: '#fff' }), svg('circle', { cx: 20, cy: 14, r: 6, fill: 'var(--accent)' }));
    const lamps = h('div', { class: 'bulbs' }, Array.from({ length: 24 }, (_, i) => { const el = h('i'); el.style.rotate = `${i * 15}deg`; return el; }));
    return { el: h('div', { class: 'fortune' }, lamps, face, flap), face, flap };
  }

  // Where it ends: inside its part, at a place every viewer works out the same way from the round.
  function end(part, n) {
    const p = parts[part - 1], k = ((n * 9301 + 49297) % 233280) / 233280;
    return p.from + (p.to - p.from) * (.18 + .64 * k);
  }
  function roll(part, left) {
    cancelAnimationFrame(raf);
    const whole = setup.spin * 1000, goal = -end(part, round), from = angle % 360;
    const distance = ((from - goal) % 360 + 360) % 360 + 360 * 5, began = performance.now() - (whole - left);
    if (calm.matches) { set(goal); return; }
    let edge = null;
    const step = (t) => {
      const k = Math.min(1, (t - began) / whole), a = from - distance * (1 - (1 - k) ** 3.4);
      set(a);
      // The flap catches on each peg it passes.
      const under = ((-a) % 360 + 360) % 360, peg = parts.findIndex((p) => under >= p.from && under < p.to);
      if (peg !== edge) { edge = peg; ui.flap.animate([{ rotate: '0deg' }, { rotate: '-22deg', offset: .25 }, { rotate: '0deg' }], { duration: 160 + 500 * k, easing: 'ease-out' }); }
      if (k < 1) raf = requestAnimationFrame(step);
    };
    raf = requestAnimationFrame(step);
  }
  const set = (a) => { angle = a; ui.face.style.transform = `rotate(${a}deg)`; };

  function say(s) {
    const p = parts[s.part - 1], mine = s.me, free = C.state?.purse?.turn !== false;
    ui.el.toggleAttribute('data-won', s.phase === 'paid' && p && p.give !== 'nothing');
    ui.word.textContent = s.phase === 'spin' ? str(s.who) : s.phase === 'paid' ? (p?.give === 'nothing' ? word('noPrize') : mine ? word('prize') : str(s.who)) : free ? word('free') : word('tomorrow');
    ui.prize.textContent = s.phase === 'paid' && p ? (p.give === 'chips' ? `${p.label} ${word('chips').toLowerCase()}` : p.give === 'nothing' ? '' : str(p.label)) : '';
    ui.spin.disabled = s.phase !== 'open' || !free;
  }

  return {
    start(box, s) {
      setup = { spin: 7, ...s };
      parts = list(s.parts).map((p) => ({ ...p, share: Number(p.share) || 1 }));
      round = null; angle = 0;
      const w = wheel();
      ui = { ...w, word: h('strong'), prize: h('b', { class: 'prize' }), spin: button('main', word('spin'), () => tell('spin'), 'Space') };
      ui.spin.dataset.go = 'first';
      ui.el = h('div', { class: 'side' }, h('div', { class: 'card' }, ui.word, ui.prize), ui.spin);
      box.replaceChildren(h('div', { class: 'wheelgame' }, w.el, ui.el));
      set(-end(1, 0));
    },
    state(s, old) {
      // The first word of the server: where the wheel is, or a turn already on its way.
      const fresh = round === null;
      if (fresh) { round = s.round; if (s.part && s.phase !== 'spin') set(-end(s.part, s.round)); }
      if ((fresh || s.round !== round) && s.phase === 'spin' && s.part) { round = s.round; roll(s.part, s.left ?? setup.spin * 1000); }
      say(s);
    },
    key(k) { if (k === 'main' || k === 'ready') { ui.spin.click(); return true; } return false; },
    hints: () => [[word('spin'), 'Space', 'Y']],
    stop() { cancelAnimationFrame(raf); },
  };
})();
