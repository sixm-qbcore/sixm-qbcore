// The panel of the furniture: shop, what stands and what is stored, lamps, the game's own things, the cleaner; and what is
// on the screen while somebody walks about with a piece. Nothing is decided here: what is pressed goes to interior_client.luau.
//
// To the page:    {interior: {open, view, state, busy, note, carry, live, house, rates, device, close ...}}: the table in
//                 residence-contract.md. From the page: POST /deco {what, a, b}. Its own root, #interior; nothing of kit.js.
'use strict';

// ---------------------------------------------------------------- drawings of the furniture, ours, in lines of numbers
// Seen from the front right above. A piece is a list of solids in decimetres, x to the right, y to the front, z up.
const Furniture = (() => {
  const NS = 'http://www.w3.org/2000/svg', C = Math.cos(Math.PI / 6), S = 0.52, TAU = Math.PI * 2;
  const X = (x, y) => (x - y) * C, Y = (x, y, z) => (x + y) * S - z;
  const bounds = (pts) => [0, 1, 2].flatMap((i) => [Math.min(...pts.map((p) => p[i])), Math.max(...pts.map((p) => p[i]))]);
  const solid = (m, box, faces) => ({ m, box, faces });

  // A solid between two outlines, one above the other. Only the sides that are seen.
  function between(m, low, z0, high, z1, top = m) {
    const n = low.length, faces = [];
    for (let i = 0; i < n; i++) {
      const a = low[i], b = low[(i + 1) % n], c = high[(i + 1) % n], d = high[i], nx = (b[1] - a[1]) || (c[1] - d[1]), ny = (a[0] - b[0]) || (d[0] - c[0]);
      const long = Math.hypot(nx, ny) || 1, near = (nx + ny) / long;
      // Of round things also those a little behind: they may lean this way.
      if (near > (n > 4 ? -0.6 : 0.01)) faces.push({ near, pts: [[...a, z0], [...b, z0], [...c, z1], [...d, z1]], dark: Math.max(0, Math.round(14 + 22 * (nx / long) - 2 * (ny / long))) });
    }
    if (n > 4) faces.sort((a, b) => a.near - b.near);
    faces.push({ pts: high.map((p) => [...p, z1]), dark: 0, m: top });
    return solid(m, bounds([...low.map((p) => [...p, z0]), ...high.map((p) => [...p, z1])]), faces);
  }
  const rect = (x, y, w, d, i = 0) => [[x + i, y + i], [x + w - i, y + i], [x + w - i, y + d - i], [x + i, y + d - i]];
  const round = (x, y, r, ry = r) => Array.from({ length: 20 }, (_, i) => [x + r * Math.cos(i / 20 * TAU), y + ry * Math.sin(i / 20 * TAU)]);
  const b = (m, x, y, z, w, d, h, inset = 0) => between(m, rect(x, y, w, d), z, rect(x, y, w, d, inset), z + h);
  const c = (m, x, y, z, r, h, r2 = r, top) => between(m, round(x, y, r), z, round(x, y, r2), z + h, top);
  const oval = (m, x, y, z, r, ry, h, k = 1) => between(m, round(x, y, r, ry), z, round(x, y, r * k, ry * k), z + h);
  const lathe = (m, x, y, line) => line.slice(1).map(([r, z], i) => c(m, x, y, line[i][1], line[i][0], z - line[i][1], r));
  // Flat, looking to the front (y) or to the side (x).
  const flat = (m, pts, dark = 6) => solid(m, bounds(pts), [{ pts, dark }]);
  const disc = (m, x, y, z, r, dark) => flat(m, round(0, 0, r).map(([u, v]) => [x + u, y, z + v]), dark);
  const plate = (m, x, y, z, r, dark) => flat(m, round(0, 0, r).map(([u, v]) => [x, y + u, z + v]), dark);
  const face = (m, y, pts, dark) => flat(m, pts.map(([x, z]) => [x, y, z]), dark);
  const line = (m, wide, ...pts) => ({ m, box: bounds(pts), faces: [], line: { pts, wide } });
  const ball = (m, x, y, z, r) => ({ m, box: [x - r, x + r, y - r, y + r, z - r, z + r], faces: [], ball: { at: [x, y, z], r } });
  const legs = (m, x, y, w, d, h, t = 0.5) => [[0, 0], [w - t, 0], [0, d - t], [w - t, d - t]].map(([i, j]) => b(m, x + i, y + j, 0, t, t, h));
  const row = (n, f) => Array.from({ length: n }, (_, i) => f(i));
  const pane = (y, x0, z0, x1, z1) => [face('screen', y, [[x0, z0], [x1, z0], [x1, z1], [x0, z1]], 0), face('shine', y + 0.02, [[x0, z0 + (z1 - z0) * 0.5], [x0 + (x1 - x0) * 0.4, z1], [x0 + (x1 - x0) * 0.18, z1], [x0, z0 + (z1 - z0) * 0.78]], 0)];

  // --- Kinds that come more than once
  const sofa = (f, w, seats, { back = 4.6, arm = 2.4, foot = 1, thick = 1.5, deep = 8.5 } = {}) => {
    const one = (w - 2 * thick) / seats;
    return [...legs('wood', 0.4, 0.4, w - 0.8, deep - 0.8, foot, 0.6), b(f, 0, 0, foot, w, deep, 2.4), b(f, 0, 0, foot + 2.4, w, 2, back, 0.15),
      b(f, 0, 2, foot + 2.4, thick, deep - 2, arm, 0.1), b(f, w - thick, 2, foot + 2.4, thick, deep - 2, arm, 0.1),
      ...row(seats, (i) => b(f + '2', thick + i * one + 0.08, 2.9, foot + 2.4, one - 0.16, deep - 2.8, 1.3, 0.12)),
      ...row(seats, (i) => b(f + '2', thick + i * one + 0.12, 2, foot + 2.4, one - 0.24, 0.88, back - 0.4, 0.1))];
  };
  const table = (m, w, d, h, { top = 0.5, leg = m, t = 0.6, shelf } = {}) => [...legs(leg, 0.4, 0.4, w - 0.8, d - 0.8, h - top, t), shelf && b(m, 1.05, 1.05, shelf, w - 2.1, d - 2.1, 0.3), b(m, 0, 0, h - top, w, d, top)];
  const pedestal = (m, r, h, foot = 'steel') => [c(foot, r, r, 0, r * 0.55, 0.3, r * 0.45), c(foot, r, r, 0.3, 0.45, h - 0.8), c(m, r, r, h - 0.5, r, 0.5)];
  const chest = (m, w, d, h, rows, cols = 1, knob = 'brass') => {
    const one = (h - 0.8) / rows, wide = (w - 0.4) / cols;
    return [b(m, 0, 0, 0, w, d, h - 0.4), b(m, -0.2, -0.1, h - 0.4, w + 0.4, d + 0.5, 0.4), ...row(rows * cols, (i) => {
      const x = 0.2 + (i % cols) * wide, z = 0.4 + Math.floor(i / cols) * one;
      return [b(m + '2', x + 0.1, d, z, wide - 0.2, 0.18, one - 0.2), b(knob, x + wide / 2 - 0.45, d + 0.18, z + one / 2 - 0.2, 0.9, 0.15, 0.22)];
    }).flat()];
  };
  const shelf = (m, w, h, n, seed) => {
    const BOOK = ['red', 'blue', 'paper', 'leaf', 'brass', 'cloth'], one = (h - 0.4) / n;
    const out = [b(m, 0, 0, 0, w, 0.3, h), b(m, 0, 0.3, 0, 0.4, 2.4, h), b(m, w - 0.4, 0.3, 0, 0.4, 2.4, h), b(m, 0, 0, h, w, 2.7, 0.35)];
    for (let i = 0; i < n; i++) {
      out.push(b(m, 0.4, 0.3, 0.1 + i * one, w - 0.8, 2.4, 0.3));
      let x = 0.6;
      for (let j = seed + i * 3; x < w - 1.5 - (i % 2) * 1.6; j++) { const t = 0.45 + (j * 7 % 5) * 0.09; out.push(b(BOOK[j % 6], x, 0.5, 0.4 + i * one, t, 1.8, one * (0.6 + (j * 5 % 4) * 0.07))); x += t + 0.05; }
    }
    return out;
  };
  const chair = (m, { h = 4.6, back = 5, slats = 3, seat = m, w = 4.4 } = {}) => [...legs(m, 0, 0, w, w, h, 0.45), b(seat, -0.1, -0.1, h, w + 0.2, w + 0.3, 0.5), b(m, 0, 0, h + 0.5, 0.45, 0.4, back), b(m, w - 0.45, 0, h + 0.5, 0.45, 0.4, back), b(m, 0, 0, h + 0.5 + back, w, 0.4, 0.8), ...row(slats, (i) => b(m, 0.45, 0.1, h + 1 + i * (back - 0.6) / slats, w - 0.9, 0.22, 0.6))];
  const lamp = (x, y, z, r, h, r2) => [c('shade', x, y, z, r, h, r2, 'glow')];
  const washer = (ring) => [b('white', 0, 0, 0, 6, 6, 7.2), b('white', 0, 0, 7.2, 6, 6, 1.3), face('steel', 6.02, [[0.3, 7.5], [2, 7.5], [2, 8.2], [0.3, 8.2]]), disc('red', 4.9, 6.03, 7.85, 0.28), disc('steel', 3.9, 6.03, 7.85, 0.28), disc('steel', 3, 6.03, 3.7, 2.15), disc(ring, 3, 6.05, 3.7, 1.65, 0), disc('shine', 2.4, 6.07, 4.3, 0.42, 0)];
  const frame = (m, w, h, ...inner) => [b(m, 0, 0, 0, w, 0.5, h), face('paper', 0.52, [[0.4, 0.4], [w - 0.4, 0.4], [w - 0.4, h - 0.4], [0.4, h - 0.4]], 0), ...inner];
  const office = (f, arms) => [b('dark', 0, 2, 0.4, 5.2, 0.6, 0.4), b('dark', 2.3, 0, 0.4, 0.6, 2, 0.4), b('dark', 2.3, 2.6, 0.4, 0.6, 2.2, 0.4), ...[[0.2, 2.3], [5, 2.3], [2.6, 0.2], [2.6, 4.6]].map(([x, y]) => c('dark', x, y, 0, 0.35, 0.4)), c('steel', 2.6, 2.3, 0.8, 0.35, 3.2), b(f, 0.3, 0.5, 4, 4.6, 4.3, 0.9, 0.12), b(f, 0.5, -0.3, 4.6, 4.2, 0.8, 6.2, 0.12),
    ...(arms ? [-0.3, 4.9].flatMap((x) => [b('dark', x, 1.8, 4.4, 0.3, 0.6, 2.2), b('dark', x - 0.1, 0.9, 6.6, 0.6, 3, 0.35)]) : [])];
  const desk = (m, side) => [b(m, 0, 0, 6.6, 14, 6.5, 0.5), ...(side ? [b(m, 0.2, 0.2, 0, 0.5, 6, 6.6)] : [b('dark', 0.3, 0.3, 0, 0.4, 0.4, 6.6), b('dark', 0.3, 5.7, 0, 0.4, 0.4, 6.6)]), b(m, 9.6, 0.3, 0, 4, 5.8, 6.6), b(m, 0.8, 0.3, 3, 8.8, 0.3, 3.6),
    ...row(3, (i) => [b(m + '2', 9.8, 6.1, 0.4 + i * 2.05, 3.6, 0.16, 1.85), b('brass', 11.1, 6.26, 1.2 + i * 2.05, 1, 0.12, 0.2)]).flat()];
  const cushion = (m) => [[0.5, 0, 0.1, 0.5], [0.1, 0.5, 0, 0.5], [0, 1, 0.45, 0.45], [0.45, 1.45, 1.2, 0.3]].map(([i, z, j, tall]) => between(m, rect(0, 0, 4.8, 4.8, i), z, rect(0, 0, 4.8, 4.8, j), z + tall));
  const blob = (m, list) => list.map(([x, y, z, r]) => ball(m, x, y, z, r));
  const flame = (x, y, z, k = 1) => [c('flame', x, y, z, 0.24 * k, 0.4 * k, 0.32 * k), c('glow', x, y, z + 0.4 * k, 0.32 * k, 0.9 * k, 0.03)];
  const spread = (m, wide, r, h, k, feet) => feet.map(([x, y]) => line(m, wide, [x, y, 0], [r + (x - r) * k, r + (y - r) * k, h]));
  const square = (a, z) => [[a, a], [z, a], [a, z], [z, z]];
  const GUITAR = [[0.2, 1], [1, 0.2], [3, 0.2], [3.9, 1.1], [3.7, 2.4], [3.2, 3], [3.5, 4.4], [2.7, 4.9], [2.4, 4], [1.7, 4], [1.2, 5.2], [0.3, 4.6], [0.7, 3], [0.2, 2.2]];

  const ART = {
    sofa_a: () => sofa('cloth', 20, 3),
    sofa_b: () => sofa('blue', 21, 3, { back: 3.6, arm: 1.6, thick: 1.9 }),
    sofa_c: () => sofa('red', 21, 3, { foot: 1.7, thick: 1, arm: 2.9 }),
    sofa_c1: () => sofa('red', 8.4, 1, { foot: 1.7, thick: 1, arm: 2.9 }),
    sofa_d: () => sofa('sand', 15, 2, { back: 4.2, thick: 1.3 }),
    sofa_d1: () => sofa('sand', 8.6, 1, { back: 4.2, thick: 1.3 }),
    sofa_corner: () => [b('cloth', 0, 0, 0.6, 8.5, 21, 2.6), b('cloth', 8.5, 0, 0.6, 15, 8.5, 2.6), b('cloth', 0, 0, 3.2, 23.5, 2, 4.2, 0.15), b('cloth', 0, 2, 3.2, 2, 19, 4.2, 0.15), b('cloth', 21.8, 2, 3.2, 1.7, 6.5, 2.2, 0.1), b('cloth2', 2.1, 2.1, 3.2, 6.3, 6.3, 1.2, 0.12), ...row(2, (i) => b('cloth2', 2.1, 8.6 + i * 6.2, 3.2, 6.3, 6, 1.2, 0.12)), ...row(2, (i) => b('cloth2', 8.6 + i * 6.6, 2.1, 3.2, 6.4, 6.3, 1.2, 0.12)), b('red', 2.4, 15.5, 4.4, 1.2, 3.6, 3, 0.2)],
    armchair_a: () => sofa('leaf', 8.6, 1, { back: 5.4, arm: 2.6, thick: 1.7 }),
    armchair_b: () => sofa('sand', 7.6, 1, { foot: 2.2, back: 5.6, arm: 1.8, thick: 0.8 }),
    rocking_chair: () => [...[0.3, 5].flatMap((x) => [line('wood', 0.5, [x, -1.2, 1.5], [x, 0.4, 0.6], [x, 2.6, 0.25], [x, 5, 0.5], [x, 7, 1.4]), line('wood', 0.42, [x, 0.6, 0.6], [x, 0.5, 4]), line('wood', 0.42, [x, 4.8, 0.5], [x, 4.8, 6.4]), line('wood', 0.5, [x, 0.2, 6.6], [x, 5.2, 6.4])]), b('wood2', 0, 0.4, 3.8, 5.3, 4.7, 0.5), ...row(5, (i) => line('wood', 0.36, [0.5 + i * 1.08, 0.4, 4.3], [0.5 + i * 1.08, -1, 10.4])), b('wood', 0, -1.3, 10.2, 5.3, 0.5, 1)],
    coffee_table_a: () => table('wood', 11, 6, 3.8),
    coffee_table_b: () => pedestal('white', 4.2, 3.8, 'brass'),
    coffee_table_c: () => table('wood', 12, 6.5, 3.8, { shelf: 1, leg: 'dark', t: 0.4 }),
    side_table_a: () => table('wood', 4.6, 4.6, 5.4, { shelf: 1.4 }),
    side_table_b: () => pedestal('wood', 2.1, 5.2, 'dark'),
    console_table: () => [...legs('wood', 0.2, 0.2, 12.6, 3.2, 5.8, 0.5), b('wood', 0, 0, 5.8, 13, 3.6, 1.8), ...row(3, (i) => [b('wood2', 0.4 + i * 4.1, 3.6, 6.05, 3.9, 0.14, 1.2), b('brass', 2 + i * 4.1, 3.74, 6.5, 0.7, 0.12, 0.22)]).flat(), b('wood', -0.2, -0.1, 7.6, 13.4, 4, 0.35)],
    tv_a: () => [b('dark', 3.5, 0, 0, 5, 3, 0.3), b('dark', 5.4, 1, 0.3, 1.2, 0.6, 1.2), b('dark', 0, 0.9, 1.5, 12, 0.7, 7), ...pane(1.62, 0.3, 1.8, 11.7, 8.2)],
    tv_b: () => [b('dark', 2, 0, 0, 0.5, 3, 1), b('dark', 13.5, 0, 0, 0.5, 3, 1), b('dark', 0, 1, 1, 16, 0.45, 9), ...pane(1.47, 0.15, 1.2, 15.85, 9.85)],
    speaker_a: () => [b('dark', 0, 0, 0, 3, 3.2, 6), disc('steel', 1.5, 3.22, 2, 1.15), disc('dark2', 1.5, 3.24, 2, 0.8), disc('steel', 1.5, 3.22, 4.5, 0.75), disc('dark2', 1.5, 3.24, 4.5, 0.45)],
    speaker_b: () => [b('dark', 0.2, 0.2, 0, 2.6, 3, 0.4), b('wood', 0, 0, 0.4, 3, 3.4, 10), face('dark', 3.42, [[0.25, 0.7], [2.75, 0.7], [2.75, 10.1], [0.25, 10.1]], 0), ...[2.2, 4.9].flatMap((z) => [disc('steel', 1.5, 3.44, z, 1.05), disc('dark2', 1.5, 3.46, z, 0.72)]), disc('steel', 1.5, 3.44, 7.4, 0.7), disc('dark2', 1.5, 3.46, 7.4, 0.42), disc('red', 1.5, 3.44, 9.2, 0.22)],
    bookshelf_a: () => shelf('wood', 8, 17, 5, 0),
    bookshelf_b: () => shelf('white', 10.5, 14, 4, 3),
    bed_queen: () => [b('wood', 0, 0, 0, 16, 1, 10.5), b('wood', 0, 1, 0.6, 16, 20, 2.2), b('paper', 0.3, 1, 2.8, 15.4, 5.9, 2.2, 0.15), b('blue', 0.1, 9.4, 2.8, 15.8, 11.4, 2.7, 0.15), b('blue2', 0.1, 6.9, 2.8, 15.8, 2.5, 2.9, 0.12), b('white', 1.2, 1.4, 5, 6.2, 4, 1.3, 0.45), b('white', 8.6, 1.4, 5, 6.2, 4, 1.3, 0.45)],
    mattress: () => [b('paper', 0, 0, 0, 14, 19, 0.9), b('sand', 0, 0, 0.9, 14, 19, 0.35), b('white', 0, 0, 1.25, 14, 19, 1.1, 0.25)],
    dressing_table: () => [...legs('white', 0.2, 0.2, 10.6, 4, 5.2, 0.5), b('white', 0, 0, 5.2, 11, 4.4, 1.9), ...row(2, (i) => [b('white2', 0.3 + i * 5.3, 4.4, 5.5, 5, 0.15, 1.3), b('brass', 2.5 + i * 5.3, 4.55, 6, 0.7, 0.14, 0.25)]).flat(), b('white', 2, 0.2, 7.1, 7, 0.5, 7.4), ...pane(0.72, 2.5, 7.6, 8.5, 14), c('red', 9.6, 2.4, 7.1, 0.4, 0.9)],
    drawers_a: () => chest('wood', 8, 4.4, 9, 4),
    drawers_b: () => chest('white', 12.5, 4.6, 8, 3, 2),
    coat_rack: () => [c('wood', 3, 3, 0, 2.2, 0.4, 1.9), c('wood', 3, 3, 0.4, 0.3, 15.6), ...[[1.2, 3], [4.8, 3], [3, 1.2], [3, 4.8]].map(([x, y]) => line('wood', 0.34, [3, 3, 13.4], [x, y, 14.6], [x, y, 15.3])), ball('wood', 3, 3, 16.4, 0.5), b('blue', 3.4, 3.4, 8, 2.3, 1.4, 6, 0.4)],
    cushion_a: () => cushion('red'),
    cushion_b: () => [...cushion('sand'), b('blue', 1.6, 1.2, 1.75, 0.4, 2.4, 0.03), b('blue', 2.7, 1.2, 1.75, 0.4, 2.4, 0.03)],
    fridge_a: () => [b('white', 0, 0, 0, 6.4, 6, 17), b('white2', 0.1, 6, 0.4, 6.2, 0.4, 10.4), b('white2', 0.1, 6, 11, 6.2, 0.4, 5.8), b('steel', 5.3, 6.4, 7.6, 0.35, 0.35, 2.8), b('steel', 5.3, 6.4, 11.5, 0.35, 0.35, 2.2)],
    fridge_b: () => [b('steel', 0, 0, 0, 9.4, 6.6, 17.6), b('steel2', 0.1, 6.6, 6, 4.5, 0.4, 11.4), b('steel2', 4.8, 6.6, 6, 4.5, 0.4, 11.4), b('steel2', 0.1, 6.6, 0.4, 9.2, 0.4, 5.4), b('dark', 4, 7, 7, 0.3, 0.3, 6), b('dark', 5.1, 7, 7, 0.3, 0.3, 6), b('dark', 2.4, 7, 4.8, 4.6, 0.3, 0.35), face('dark', 7.02, [[1.4, 11], [3, 11], [3, 14], [1.4, 14]], 0)],
    fridge_small: () => [b('dark', 0.3, 0.3, 0, 4.8, 4.6, 0.3), b('white', 0, 0, 0.3, 5.4, 5.2, 7.7), b('white2', 0.1, 5.2, 0.5, 5.2, 0.4, 7.3), b('steel', 4.4, 5.6, 4.4, 0.32, 0.3, 2.4)],
    microwave: () => [b('steel', 0, 0, 0.2, 5.2, 3.6, 2.9), ...pane(3.62, 0.25, 0.5, 3.6, 2.85), face('leaf', 3.63, [[4.05, 2.2], [4.95, 2.2], [4.95, 2.75], [4.05, 2.75]], 0), disc('dark', 4.5, 3.63, 1.4, 0.36), b('steel2', 3.7, 3.6, 0.6, 0.18, 0.3, 2.1)],
    coffee_machine: () => [b('dark', 0, 0, 0, 3, 3.6, 0.5), b('dark', 0, 0, 0.5, 3, 1.4, 2.7), b('red', 0, 0, 3.2, 3, 3.4, 1.2, 0.1), c('steel', 1.5, 2.5, 2.75, 0.3, 0.45), c('white', 1.5, 2.5, 0.5, 0.45, 1, 0.6, 'wood'), disc('steel', 0.7, 3.42, 3.8, 0.22), disc('steel', 1.5, 3.42, 3.8, 0.22)],
    kettle: () => [c('dark', 1.5, 1.5, 0, 1.35, 0.25), c('steel', 1.5, 1.5, 0.25, 1.3, 2.2, 0.95), c('dark', 1.5, 1.5, 2.45, 0.95, 0.2, 0.7), ball('dark', 1.5, 1.5, 2.85, 0.24), line('dark', 0.34, [2.5, 1.2, 2.3], [3.6, 1, 2.2], [3.6, 1, 0.9], [2.8, 1.2, 0.6]), line('steel', 0.42, [0.7, 2.6, 1.6], [0, 3.1, 2.4])],
    sandwich_grill: () => [b('dark', 0, 0, 0, 3.4, 3, 0.7, 0.08), b('sand', 0.3, 0.3, 0.7, 2.8, 2.5, 0.3), b('steel', 0, 0, 1, 3.4, 3, 0.7, 0.2), b('dark', 1.1, 3, 0.95, 1.2, 0.7, 0.35), disc('red', 0.6, 3.02, 0.35, 0.14)],
    storage_cabinet: () => [b('white', 0, 0, 0, 8, 4, 17.5), b('white2', 0.1, 4, 0.5, 3.8, 0.25, 16.7), b('white2', 4.1, 4, 0.5, 3.8, 0.25, 16.7), b('brass', 3.3, 4.25, 8, 0.25, 0.25, 1.6), b('brass', 4.5, 4.25, 8, 0.25, 0.25, 1.6)],
    dining_table_a: () => table('wood', 15, 8.5, 7.4, { t: 0.8 }),
    dining_table_b: () => [c('wood', 5.5, 5.5, 0, 3, 0.5, 2.6), c('wood', 5.5, 5.5, 0.5, 0.8, 6.3, 0.6), c('wood2', 5.5, 5.5, 6.8, 5.5, 0.6), ...lathe('white', 5.5, 5.5, [[0.4, 7.4], [0.7, 8.2], [0.3, 9]]), ball('leaf', 5.5, 5.5, 9.9, 0.9)],
    dining_table_c: () => [b('dark', 2, 1.5, 0, 0.7, 6, 6.8), b('dark', 15.3, 1.5, 0, 0.7, 6, 6.8), b('dark', 2.7, 4.2, 1.6, 12.6, 0.5, 0.6), b('wood', 0, 0, 6.8, 18, 9, 0.7), c('white', 9, 4.5, 7.5, 1, 0.5, 1.4, 'white2')],
    chair_wood_a: () => chair('wood'),
    chair_wood_b: () => [...chair('wood', { slats: 0, back: 5.6, seat: 'sand' }), ...row(4, (i) => b('wood', 0.8 + i * 0.8, 0.1, 5.1, 0.3, 0.2, 5.6))],
    chair_modern_a: () => [...spread('wood', 0.4, 2.2, 4.2, 0.55, square(0.4, 4)), b('white', 0, 0.2, 4.2, 4.5, 4.2, 0.6, 0.1), b('white', 0, -0.4, 4.4, 4.5, 0.6, 5, 0.3)],
    chair_modern_b: () => [...[0.3, 4.2].map((x) => line('steel', 0.3, [x, 4.2, 4.4], [x, 4.2, 0.2], [x, 0.2, 0.2])), line('steel', 0.3, [0.3, 0.2, 0.2], [4.2, 0.2, 0.2]), b('dark', 0, 0.3, 4.4, 4.5, 4.2, 0.7, 0.1), b('dark', 0, -0.2, 5.1, 4.5, 0.5, 5, 0.12)],
    stool_a: () => [...spread('wood', 0.42, 1.8, 4.6, 0.6, square(0.4, 3.2)), c('wood2', 1.8, 1.8, 4.6, 1.7, 0.45)],
    stool_b: () => [c('steel', 1.8, 1.8, 0, 1.7, 0.25, 1.5), c('steel', 1.8, 1.8, 0.25, 0.25, 6.15), line('steel', 0.24, [1.8, 2.1, 2.4], [0.8, 3.2, 2.4], [2.6, 3.4, 2.4], [1.8, 2.1, 2.4]), c('red', 1.8, 1.8, 6.4, 1.7, 0.9, 1.6)],
    washing_machine: () => washer('screen'),
    dryer: () => washer('dark'),
    bath_shelf: () => [...legs('steel', 0, 0, 6, 3, 13, 0.25), ...[1, 5, 9, 13].map((z) => b('steel2', 0.26, 0.26, z, 5.48, 2.48, 0.25)), b('blue', 0.6, 0.4, 5.25, 3, 2.3, 0.6), b('white', 0.6, 0.4, 5.85, 3, 2.3, 0.6), c('leaf', 4.8, 1.5, 5.25, 0.5, 1.6, 0.4), b('red', 1, 0.4, 9.25, 3.6, 2.2, 0.7), b('white', 0.6, 0.4, 1.25, 4.8, 2.3, 1.6)],
    laundry_basket: () => [c('sand', 2.4, 2.4, 0, 1.7, 1.6, 2), c('sand2', 2.4, 2.4, 1.6, 2, 0.4, 2.05), c('sand', 2.4, 2.4, 2, 2.05, 2.4, 2.35, 'dark'), c('white', 2.4, 2.4, 4.4, 2, 0.6, 1.1), b('blue', 1.7, 1.9, 5, 1.6, 1.3, 0.6, 0.3)],
    clothes_horse: () => [...[0, 9].flatMap((x) => [line('steel', 0.26, [x, 0.2, 0], [x, 4.8, 8]), line('steel', 0.26, [x, 4.8, 0], [x, 0.2, 8])]), ...row(4, (i) => line('steel', 0.2, [0, 0.2 + i * 1.53, 8], [9, 0.2 + i * 1.53, 8])), b('red', 5.4, 1.6, 4.4, 2.6, 0.3, 3.5), b('blue', 1, 4.6, 4.2, 2.6, 0.3, 3.7), b('white', 4.2, 4.6, 5, 3, 0.3, 2.9)],
    kitchen_counter: () => [b('white', 0, 0, 0.6, 16, 6, 7), b('dark', 0.3, 0.3, 0, 15.4, 5.2, 0.6), ...row(4, (i) => [b('white2', 0.15 + i * 4, 6, 0.8, 3.7, 0.18, 6.6), b('brass', 1.4 + i * 4, 6.18, 6.4, 1.2, 0.14, 0.24)]).flat(), b('wood', -0.2, -0.2, 7.6, 16.4, 6.6, 0.5), b('steel2', 9.5, 1.4, 8.1, 4.6, 3.4, 0.05), line('steel', 0.3, [11.8, 0.9, 8.2], [11.8, 0.9, 10.2], [11.8, 2.2, 10.2], [11.8, 2.2, 9.7]), b('wood2', 2, 1.6, 8.1, 3.6, 2.6, 0.25), ball('red', 3.2, 2.8, 8.8, 0.45), ball('leaf', 4.4, 3, 8.8, 0.45)],
    workbench_a: () => [...legs('dark', 0.3, 0.3, 14.4, 5.8, 7.6, 0.7), b('dark', 1, 1, 2, 13, 4.6, 0.4), b('red', 1.6, 1.4, 2.4, 4, 3, 2.2, 0.1), b('steel', 0, 0, 7.6, 15, 6.4, 0.6), b('steel2', 0, 0, 8.2, 15, 0.3, 5.4), ...[[2, 1.8], [4, 2.4], [6, 1.4]].map(([x, z]) => line('wood', 0.4, [x, 0.5, 12.6], [x, 0.5, 12.6 - z])), b('dark', 10.6, 3.6, 8.2, 2.2, 1.6, 1.3), b('steel', 10.4, 5.2, 8.6, 2.6, 0.5, 0.9), line('steel', 0.24, [11.7, 5.7, 9], [11.7, 7, 9])],
    workbench_b: () => [...legs('wood', 0.3, 0.3, 14.4, 5.8, 7.4, 1), b('wood', 1.35, 0.8, 1.8, 12.3, 4.8, 0.4), b('wood2', 0, 0, 7.4, 15, 6.4, 0.9), b('wood', 9.4, 6.4, 7, 3.4, 0.9, 1.2), line('steel', 0.3, [11.1, 7.3, 7.5], [11.1, 8.4, 7.5]), b('sand', 2, 1.4, 8.3, 7, 1.2, 0.3), line('red', 0.5, [4, 4.4, 8.5], [6.4, 4, 8.5]), line('steel', 0.4, [6.4, 4, 8.5], [8.6, 3.6, 8.5])],
    sewing_table: () => [...legs('wood', 0.3, 0.3, 10.4, 5.4, 6.8, 0.6), b('wood', 0, 0, 6.8, 11, 6, 0.6), b('blue', 0.6, 3.6, 7.4, 4.4, 2, 0.3), b('white', 4, 1, 7.4, 5.4, 2, 0.6), b('white', 7.8, 1.1, 8, 1.5, 1.8, 2.6), b('white', 4, 1.1, 10.6, 5.3, 1.8, 1, 0.1), b('white', 4.2, 1.3, 9, 1, 1.4, 1.6), line('steel', 0.14, [4.7, 2, 9], [4.7, 2, 8.1]), plate('steel', 9.36, 2, 10.6, 0.75, 6), c('red', 6.6, 2, 11.6, 0.3, 0.8)],
    made_lantern: () => [c('dark', 1.4, 1.4, 0, 1.2, 0.4, 1.1), c('glow', 1.4, 1.4, 0.4, 0.85, 1.9), ...square(0.55, 2.25).map(([x, y]) => line('dark', 0.16, [x, y, 0.4], [x, y, 2.3])), c('dark', 1.4, 1.4, 2.3, 1.15, 0.6, 0.45), line('steel', 0.16, [0.5, 1.4, 2.6], [0.7, 1.4, 4], [1.4, 1.4, 4.4], [2.1, 1.4, 4], [2.3, 1.4, 2.6])],
    desk_a: () => desk('wood', true),
    desk_b: () => desk('white', false),
    office_chair_a: () => office('blue', false),
    office_chair_b: () => office('dark', true),
    filing_cabinet: () => [b('steel', 0, 0, 0, 4.6, 6, 13), ...row(4, (i) => [b('steel2', 0.15, 6, 0.3 + i * 3.15, 4.3, 0.2, 2.95), b('paper', 1.6, 6.2, 2 + i * 3.15, 1.4, 0.05, 0.6), b('dark', 1.6, 6.2, 1.2 + i * 3.15, 1.4, 0.2, 0.25)]).flat()],
    laptop: () => [b('steel', 0, 0, 0, 3.6, 2.5, 0.16), b('dark', 0, -0.1, 0.16, 3.6, 0.1, 2.36), ...pane(0.02, 0.12, 0.3, 3.48, 2.38), b('dark', 0.25, 0.25, 0.16, 3.1, 1.2, 0.02), b('steel2', 1.2, 1.6, 0.16, 1.2, 0.7, 0.02)],
    monitor: () => [b('dark', 1.6, 0.2, 0, 2.4, 1.8, 0.2), b('dark', 2.5, 0.8, 0.2, 0.6, 0.4, 1.1), b('dark', 0, 0.9, 1.3, 5.6, 0.4, 3.4), ...pane(1.32, 0.15, 1.5, 5.45, 4.55)],
    globe: () => [c('wood', 1.7, 1.7, 0, 1.1, 0.3, 0.9), c('wood', 1.7, 1.7, 0.3, 0.18, 0.7), ball('blue', 1.7, 1.7, 2.5, 1.45), face('leaf', 3.2, [[2.1, 2.9], [2.8, 2.6], [3.2, 3.4], [2.9, 4.1], [2.2, 3.9]], 0), face('leaf', 3.2, [[3.4, 4.3], [4, 4.1], [4.1, 4.9], [3.6, 5.2]], 0), line('brass', 0.18, [1.7, 1.7, 0.85], [3.1, 0.3, 1.3], [3.6, -0.2, 2.6], [3, 0.4, 3.9], [1.7, 1.7, 4.15])],
    pool_table: () => [...legs('wood', 0.6, 0.6, 22.8, 11.8, 5.6, 1.5), b('wood', 0, 0, 5.6, 24, 13, 2), b('felt', 1.2, 1.2, 7.6, 21.6, 10.6, 0.04), ...[1.1, 12, 22.9].flatMap((x) => [c('dark', x, 1.1, 7.64, 0.6, 0.03), c('dark', x, 11.9, 7.64, 0.6, 0.03)]), ...blob('red', [[17, 6, 8.05, 0.36], [17.9, 5.4, 8.05, 0.36], [17.9, 6.6, 8.05, 0.36]]), ball('white', 7, 7, 8.05, 0.36), line('sand', 0.2, [2, 10, 8.1], [6.3, 7.4, 8])],
    table_tennis: () => [...legs('steel', 2, 1.5, 23, 12, 7, 0.5), b('blue', 0, 0, 7, 27.4, 15.2, 0.4), b('white', 0, 7.5, 7.4, 27.4, 0.2, 0.02), b('white', 0, 0, 7.4, 27.4, 0.25, 0.02), b('white', 0, 14.95, 7.4, 27.4, 0.25, 0.02), b('white', 0, 0.3, 7.4, 0.25, 14.6, 0.02), b('white', 27.15, 0.3, 7.4, 0.25, 14.6, 0.02), b('dark', 13.6, -0.6, 7.45, 0.15, 16.4, 1.5), ball('white', 6, 10, 8.1, 0.4)],
    treadmill: () => [b('dark', 0, 0, 0.3, 7, 17, 1.2), b('steel', 1, 2, 1.5, 5, 14.6, 0.05), b('red', 0, 4, 1.5, 0.7, 12, 0.12), b('red', 6.3, 4, 1.5, 0.7, 12, 0.12), b('steel', 0, 1, 1.5, 0.6, 0.8, 9.3), b('steel', 6.4, 1, 1.5, 0.6, 0.8, 9.3), b('dark', 0, 0.8, 10.8, 7, 1.2, 2.6), ...pane(2.02, 1.6, 11.3, 5.4, 13), b('dark', 0, 2.1, 9.9, 0.5, 4, 0.5), b('dark', 6.5, 2.1, 9.9, 0.5, 4, 0.5)],
    weight_bench: () => [b('dark', 4, 2.4, 3.4, 3, 11.1, 0.9, 0.1), b('steel', 5.2, 3, 0.3, 0.6, 8.5, 0.5), b('steel', 4, 11.6, 0, 3, 0.6, 0.5), b('steel', 5.2, 11.6, 0.5, 0.6, 0.6, 2.9), b('steel', 3, 1.4, 0, 0.5, 0.6, 8), b('steel', 7.5, 1.4, 0, 0.5, 0.6, 8), line('steel', 0.3, [-3, 1.7, 8.4], [14, 1.7, 8.4]), ...[-1.6, 12.1].flatMap((x) => [plate('dark', x, 1.7, 8.4, 2.1, 20), plate('red', x + 0.5, 1.7, 8.4, 2.1), plate('dark', x + 0.55, 1.7, 8.4, 0.6)])],
    yoga_mat: () => [b('leaf', 0, 0, 0, 6, 12, 0.14), ...[-0.62, -0.31, 0, 0.31, 0.62].map((u) => b('leaf2', 0, 13 + u * 1.3 - 0.21, 0.9 - Math.sqrt(0.81 - u * u), 6, 0.42, 2 * Math.sqrt(0.81 - u * u))), plate('leaf', 6.03, 13, 0.9, 0.95, 26), plate('leaf2', 6.05, 13, 0.9, 0.62, 10), plate('leaf', 6.07, 13, 0.9, 0.32, 30)],
    electric_guitar: () => [line('dark', 0.26, [0.4, 2.6, 0], [2, 0.6, 1.4], [3.7, 2.6, 0]), face('dark', 1.1, GUITAR, 0), face('dark', 1.25, GUITAR, 0), face('red', 1.4, GUITAR, 0), face('white', 1.42, [[2.1, 1.2], [3.1, 1.3], [2.9, 3], [2.3, 3.7]], 0), b('wood', 1.8, 1.44, 2.4, 0.5, 0.14, 7.6), face('dark', 1.6, [[1.6, 2.1], [2.5, 2.1], [2.5, 2.4], [1.6, 2.4]], 0), face('wood2', 1.6, [[1.6, 10], [2.4, 10], [2.7, 11.6], [1.4, 11.2]], 0), ...row(3, (i) => line('steel', 0.05, [1.92 + i * 0.13, 1.62, 2.4], [1.92 + i * 0.13, 1.62, 10.4]))],
    keyboard_piano: () => [line('dark', 0.36, [1.5, 0.6, 0], [10.5, 0.6, 6.4]), line('dark', 0.36, [10.5, 2.4, 0], [1.5, 2.4, 6.4]), b('dark', 0, 0, 6.4, 13, 3.4, 0.8), b('white', 0.6, 1.5, 7.2, 11.8, 1.8, 0.14), ...row(13, (i) => (i % 7 === 2 || i % 7 === 6 ? null : b('dark', 1.2 + i * 0.86, 1.5, 7.34, 0.42, 1.05, 0.14))), b('screen', 5, 0.4, 7.2, 3, 0.8, 0.04), disc('red', 1.4, 3.42, 6.8, 0.2)],
    floor_lamp_a: () => [c('dark', 3, 3, 0, 1.7, 0.3, 1.5), c('dark', 3, 3, 0.3, 0.16, 11.7), ...lamp(3, 3, 12, 2.6, 3, 1.8)],
    floor_lamp_b: () => [c('white', 2, 2, 0, 1.8, 0.6, 1.6), line('steel', 0.3, [2, 2, 0.6], [2, 2, 11], [2.6, 1.8, 13.6], [4.2, 1.6, 15], [6.4, 1.3, 15.2], [8.4, 1, 14.2], [9, 1, 12.6]), c('steel', 9, 1, 10.6, 2.1, 1.6, 0.6), c('glow', 9, 1, 10.3, 1.7, 0.3)],
    floor_lamp_c: () => [c('brass', 2.5, 2.5, 0, 1.6, 0.3, 1.4), c('brass', 2.5, 2.5, 0.3, 0.17, 14), c('brass', 2.5, 2.5, 14.3, 0.4, 1.3, 2.3, 'glow')],
    table_lamp_a: () => [...lathe('blue', 2, 2, [[0.8, 0], [0.7, 0.3], [1.3, 1.4], [0.9, 2.5], [0.35, 3]]), c('brass', 2, 2, 3, 0.12, 0.4), ...lamp(2, 2, 3.4, 1.9, 2.2, 1.3)],
    table_lamp_b: () => [c('wood', 1.6, 1.6, 0, 1.2, 0.4), ...lamp(1.6, 1.6, 0.4, 1.15, 3.8, 1.15)],
    desk_lamp: () => [c('dark', 1.4, 1.4, 0, 1.2, 0.3, 1.1), line('steel', 0.24, [1.4, 1.4, 0.3], [0.2, 1.4, 3], [3.4, 1.4, 4.9]), ball('dark', 0.2, 1.4, 3, 0.2), c('glow', 3.6, 1.4, 3.55, 0.85, 0.15), c('red', 3.6, 1.4, 3.7, 1.05, 1.1, 0.4)],
    salt_lamp: () => [c('wood', 1.3, 1.3, 0, 1.3, 0.4), ...lathe('flame', 1.3, 1.3, [[1.05, 0.4], [1.2, 1.1], [0.95, 2.2], [0.6, 3], [0.15, 3.5]])],
    ceiling_lamp_a: () => [...lamp(3, 3, 1.6, 3, 2.4, 3), line('dark', 0.16, [3, 3, 4], [3, 3, 8.4]), c('dark', 3, 3, 8.4, 0.7, 0.3)],
    ceiling_lamp_b: () => [c('glow', 3, 3, 1.7, 2.3, 0.3), c('steel', 3, 3, 2, 2.7, 1.8, 0.9), c('steel', 3, 3, 3.8, 0.9, 0.6, 0.3), line('dark', 0.16, [3, 3, 4.4], [3, 3, 8.4]), c('dark', 3, 3, 8.4, 0.7, 0.3)],
    wall_lamp: () => [b('wood', 1.6, 0, 0, 1.8, 0.3, 4.4, 0), c('brass', 2.5, 1.5, 1.4, 0.6, 0.3), c('brass', 2.5, 1.5, 1.7, 0.14, 0.7), ...lamp(2.5, 1.9, 2.4, 1.5, 2.3, 1)],
    light_point: () => [...row(8, (i) => { const u = Math.cos(i / 8 * TAU) * 0.6, v = Math.sin(i / 8 * TAU); return line('glow', 0.26, [2 + 2.2 * u, 2 - 2.2 * u, 2 + 2.2 * v], [2 + 3.1 * u, 2 - 3.1 * u, 2 + 3.1 * v]); }), ball('glow', 2, 2, 2, 1.45)],
    grandfather_clock: () => [b('wood', 0, 0, 0, 5, 3, 3.4), b('wood', 0.5, 0.2, 3.4, 4, 2.6, 9.4), b('wood', 0, 0, 12.8, 5, 3, 4.6), b('wood', -0.3, -0.2, 17.4, 5.6, 3.5, 0.5), face('dark', 2.82, [[1.1, 4], [3.9, 4], [3.9, 12.2], [1.1, 12.2]], 0), line('brass', 0.14, [2.5, 2.9, 11.6], [2.9, 2.9, 6.4]), disc('brass', 2.9, 2.92, 6, 0.7), disc('paper', 2.5, 3.02, 15.1, 1.85, 0), line('dark', 0.2, [2.5, 3.05, 16.4], [2.5, 3.05, 15.1], [3.4, 3.05, 14.7]), face('wood2', 3.02, [[0.5, 0.6], [4.5, 0.6], [4.5, 2.8], [0.5, 2.8]], 0)],
    wall_clock: () => [disc('dark', 2, 0, 2, 2, 30), disc('dark', 2, 0.3, 2, 2, 0), disc('paper', 2, 0.32, 2, 1.65, 0), ...row(12, (i) => { const u = Math.cos(i / 12 * TAU), v = Math.sin(i / 12 * TAU); return line('dark', 0.1, [2 + 1.3 * u, 0.35, 2 + 1.3 * v], [2 + 1.5 * u, 0.35, 2 + 1.5 * v]); }), line('dark', 0.17, [2, 0.36, 3.2], [2, 0.36, 2], [2.8, 0.36, 2.4]), line('red', 0.08, [2, 0.38, 2], [1.3, 0.38, 0.9])],
    wall_art_a: () => frame('dark', 7, 9, face('sand', 0.53, [[0.4, 0.4], [6.6, 0.4], [6.6, 4], [4.4, 5.4], [2, 3.6], [0.4, 4.4]], 0), face('leaf', 0.55, [[0.4, 0.4], [6.6, 0.4], [6.6, 2.2], [3.4, 3], [0.4, 1.9]], 0), disc('red', 4.7, 0.55, 6.6, 0.95, 0)),
    wall_art_b: () => row(3, (i) => { const x = i * 3.4, z = 2.6 + i, t = 3.4 + (i === 1 ? 1.4 : 0); return [b('blue', x, 0, 0, 3, 0.4, 8), face('blue2', 0.42, [[x, 0], [x + 3, 0], [x + 3, t], [x, z]], 0), face('white', 0.44, [[x, z], [x + 3, t], [x + 3, t + 0.5], [x, z + 0.4]], 0)]; }).flat(),
    wall_art_c: () => frame('brass', 8, 8, face('dark', 0.54, [[1, 1], [7, 1], [7, 7], [1, 7]], 0), disc('red', 3.4, 0.56, 4.4, 1.7, 0), disc('paper', 4.8, 0.58, 3.4, 1.3, 0), face('brass', 0.6, [[4.6, 5.4], [6.4, 4.4], [6.4, 6.4]], 0)),
    sculpture: () => [b('white', 0, 0, 0, 4, 4, 5), b('white2', -0.2, -0.2, 5, 4.4, 4.4, 0.4), ...lathe('brass', 2, 2, [[0.9, 5.4], [0.4, 6], [0.5, 6.8], [1.3, 8], [1.1, 9.2], [0.35, 9.8]]), ball('brass', 2, 2, 10.75, 0.95)],
    vase_a: () => lathe('blue', 1.5, 1.5, [[0.7, 0], [1.4, 1.3], [1.2, 2.4], [0.5, 3.3], [0.8, 3.8]]),
    vase_b: () => [...lathe('sand', 1.5, 1.5, [[0.9, 0], [1.1, 1.6], [0.8, 3.4], [0.9, 3.7]]), ...[[1.1, 1.9, 7], [1.5, 1.5, 8], [2.2, 1.1, 6.8]].flatMap(([x, y, z]) => [line('leaf', 0.14, [1.5, 1.5, 3.7], [x, y, z - 0.4]), ball('red', x, y, z, 0.42)])],
    figurine: () => [c('wood', 1, 1, 0, 0.9, 0.4), ...lathe('white', 1, 1, [[0.65, 0.4], [0.3, 1.5], [0.45, 2.2], [0.15, 2.5]]), ball('white', 1, 1, 2.85, 0.36), line('white', 0.2, [0.6, 1.2, 2.1], [0, 1.6, 1.5]), line('white', 0.2, [1.4, 0.9, 2.1], [2.1, 0.6, 2.9])],
    candles: () => [oval('wood', 2, 1.6, 0, 2, 1.5, 0.25), c('paper', 0.9, 1.5, 0.25, 0.42, 1.5), c('paper', 2, 1.2, 0.25, 0.46, 2.5), c('red', 3, 1.8, 0.25, 0.42, 1), ...flame(0.9, 1.5, 1.75, 0.8), ...flame(2, 1.2, 2.75, 0.8), ...flame(3, 1.8, 1.25, 0.8)],
    dog_bed: () => [oval('cloth', 3.4, 2.8, 0, 3.4, 2.8, 0.9, 1.02), oval('cloth2', 3.4, 2.8, 0.9, 3.46, 2.86, 0.7, 0.9), oval('sand', 3.4, 2.8, 1.6, 2.5, 1.95, 0.05), line('paper', 0.3, [2.6, 3, 1.75], [3.8, 2.6, 1.75]), ball('paper', 2.6, 3, 1.95, 0.28), ball('paper', 3.8, 2.6, 1.95, 0.28)],
    standing_fan: () => [c('white', 2.4, 2.4, 0, 1.9, 0.35, 1.7), c('white', 2.4, 2.4, 0.35, 0.18, 7.8), b('white', 2, 1.4, 8.2, 0.9, 1.2, 0.9), disc('steel', 2.4, 2.7, 9, 2.4), disc('white', 2.4, 2.72, 9, 2.15, 0), ...row(4, (i) => { const a = i / 4 * TAU + 0.4; return face('blue', 2.74, [[2.4, 9], [2.4 + 1.9 * Math.cos(a), 9 + 1.9 * Math.sin(a)], [2.4 + 1.8 * Math.cos(a + 0.75), 9 + 1.8 * Math.sin(a + 0.75)]], 0); }), disc('red', 2.4, 2.76, 9, 0.42, 0)],
    garden_bench: () => [...legs('dark', 0.4, 0.4, 13.2, 4.4, 4.2, 0.5), ...row(4, (i) => b('wood', 0, 0.4 + i * 1.2, 4.2, 14, 1, 0.4)), b('dark', 0.4, 0, 4.2, 0.5, 0.4, 4.8), b('dark', 13.1, 0, 4.2, 0.5, 0.4, 4.8), ...row(3, (i) => b('wood', 0, 0.4, 5.3 + i * 1.3, 14, 0.25, 0.95)), ...[0.3, 13.1].flatMap((x) => [b('dark', x, 4.4, 4.6, 0.6, 0.5, 1.8), b('dark', x, 0.7, 6.4, 0.6, 4.3, 0.35)])],
    patio_table: () => [...[[1.4, 1.4], [6, 1.4], [1.4, 6], [6, 6]].map(([x, y]) => line('dark', 0.3, [x, y, 0], [3.7 + (x - 3.7) * 0.5, 3.7 + (y - 3.7) * 0.5, 3.4], [x, y, 6.9])), c('dark', 3.7, 3.7, 6.9, 3.7, 0.3), c('steel', 3.7, 3.7, 7.2, 3.3, 0.04)],
    patio_chair: () => [...square(0.2, 4.2).map(([x, y]) => line('dark', 0.26, [x, y, 0], [x, y, y > 1 ? 6.6 : 10])), b('steel', 0.3, 0.3, 4.4, 3.8, 3.8, 0.25), ...row(5, (i) => line('dark', 0.16, [0.2 + i, 0.2, 4.6], [0.2 + i, 0.2, 9.8])), line('dark', 0.3, [0.2, 0.2, 10], [4.2, 0.2, 10]), line('dark', 0.3, [0.2, 0.2, 6.7], [0.2, 4.2, 6.6]), line('dark', 0.3, [4.2, 0.2, 6.7], [4.2, 4.2, 6.6])],
    wicker_chair: () => [...row(4, (i) => b(i % 2 ? 'sand2' : 'sand', 0, 0, 0.5 + i * 0.9, 6.4, 6, 0.9)), b('sand', 0, 0, 4.1, 6.4, 1.1, 5, 0.1), b('sand', 0, 1.1, 4.1, 1, 4.9, 2.2, 0.1), b('sand', 5.4, 1.1, 4.1, 1, 4.9, 2.2, 0.1), b('white', 1.05, 1.15, 4.1, 4.3, 4.8, 1, 0.12), b('leaf', 1.6, 1.2, 5.1, 3.2, 0.9, 2.8, 0.2)],
    picnic_table: () => [...[2.4, 14].flatMap((x) => [line('wood', 0.6, [x, 1.6, 0], [x, 5.4, 7]), line('wood', 0.6, [x, 11.4, 0], [x, 7.6, 7]), line('wood', 0.5, [x, 0.6, 4], [x, 12.4, 4])]), ...row(2, (i) => b('wood', 0, i * 1.3, 4.2, 17, 1.15, 0.4)), ...row(2, (i) => b('wood', 0, 10.6 + i * 1.3, 4.2, 17, 1.15, 0.4)), ...row(4, (i) => b('wood2', 0, 3.4 + i * 1.6, 7, 17, 1.45, 0.45))],
    fire_pit: () => [...spread('dark', 0.4, 3.5, 1.8, 0.6, [[1.2, 3.6], [5.8, 3.6], [3.5, 5.8]]), c('dark', 3.5, 3.5, 1.2, 1.8, 1.7, 3.5, 'dark2'), line('wood', 0.8, [1.9, 3, 3.1], [5, 4.2, 3.3]), line('wood', 0.8, [4.8, 2.6, 3.2], [2.4, 4.8, 3.4]), c('flame', 3.5, 3.5, 3.2, 1.2, 1, 1.5), c('flame', 3.5, 3.5, 4.2, 1.5, 2.6, 0.05), c('glow', 5.1, 5.1, 3.4, 0.7, 2.2, 0.04)],
    barbecue: () => [...legs('steel', 3, 0.6, 6, 4, 5.4, 0.4), b('steel2', 3.45, 1.05, 1.4, 5.1, 3.1, 0.3), b('dark', 2.4, 0, 5.4, 7.2, 5, 1.8), b('dark', 2.4, 0, 7.2, 7.2, 5, 2.2, 0.9), b('steel', 4, 5, 7.3, 4, 0.4, 0.35), b('wood', -0.6, 0.6, 6.7, 3, 3.8, 0.35), b('wood', 9.6, 0.6, 6.7, 3, 3.8, 0.35), ...row(3, (i) => disc('red', 4 + i * 2, 5.03, 6.2, 0.4)), c('red', 6, 2.4, 1.7, 1.2, 2, 1)],
    flower_pot: () => [...lathe('clay', 2, 2, [[1.1, 0], [1.4, 1.6], [1.9, 2.6]]), c('clay', 2, 2, 2.6, 2.1, 0.6, 2.1, 'dark'), ...blob('leaf', [[1, 1.6, 4.4, 1.1], [3, 2, 4.4, 1.1], [2, 3, 4.3, 1.1], [2, 2, 5.6, 1.3]]), ...blob('red', [[1.6, 3.6, 5.2, 0.4], [3.6, 3, 5.4, 0.4], [3.2, 3.2, 6.8, 0.4]])],
  };

  // Who stands behind whom: along x, y or z there is a gap, and the one on the near side covers the other.
  const E = 0.011;
  const behind = (a, b) => a[1] <= b[0] + E || a[3] <= b[2] + E || a[5] <= b[4] + E;
  function sorted(list) {
    const left = list.map((it) => ({ it, wait: 0, next: [] }));
    for (let i = 0; i < left.length; i++) for (let j = i + 1; j < left.length; j++) {
      const ab = behind(left[i].it.box, left[j].it.box), ba = behind(left[j].it.box, left[i].it.box);
      if (ab === ba) continue;
      const [x, y] = ab ? [left[i], left[j]] : [left[j], left[i]];
      x.next.push(y); y.wait++;
    }
    const out = [];
    while (left.length) {
      const [n] = left.splice(Math.max(0, left.findIndex((m) => !m.wait)), 1);
      n.next.forEach((m) => m.wait--); out.push(n.it);
    }
    return out;
  }
  const n2 = (v) => +v.toFixed(2);
  function el(tag, props) { const e = document.createElementNS(NS, tag); for (const k in props) e.setAttribute(k, props[k]); return e; }
  const made = new Map();
  function draw(id) {
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    const at = (p, r = 0) => { const x = X(p[0], p[1]), y = Y(...p); x0 = Math.min(x0, x - r); x1 = Math.max(x1, x + r); y0 = Math.min(y0, y - r); y1 = Math.max(y1, y + r); return `${n2(x)} ${n2(y)}`; };
    const svg = el('svg', { class: 'i-art', 'aria-hidden': 'true' });
    for (const it of sorted(ART[id]().flat(2).filter(Boolean))) {
      if (it.ball) {
        const { at: p, r } = it.ball, cx = X(p[0], p[1]), cy = Y(...p);
        at(p, r);
        for (const [k, dark] of [[1, 24], [0.82, 12], [0.55, 0]]) svg.append(el('circle', { class: `m-${it.m}`, cx: n2(cx - r * (1 - k) * 0.7), cy: n2(cy - r * (1 - k) * 0.8), r: n2(r * k), style: `--s:${dark}%` }));
      } else if (it.line) svg.append(el('polyline', { class: `m-${it.m} line`, points: it.line.pts.map((p) => at(p, it.line.wide / 2)).join(' '), 'stroke-width': it.line.wide, style: '--s:10%' }));
      else for (const f of it.faces) svg.append(el('polygon', { class: `m-${f.m ?? it.m}`, points: f.pts.map((p) => at(p)).join(' '), style: `--s:${f.dark}%` }));
    }
    // Small things stay smaller than large ones, but never tiny.
    const w = x1 - x0, h = y1 - y0, side = Math.max(w / 1.25, h, 5.5) * 1.1;
    svg.setAttribute('viewBox', [x0 + w / 2 - side * 0.625, y0 + h / 2 - side / 2, side * 1.25, side].map(n2).join(' '));
    return svg;
  }
  // nil for an item that is newer than these drawings: its room stands for it then.
  return { ids: Object.keys(ART), art(id) { if (!Object.hasOwn(ART, id)) return null; if (!made.has(id)) made.set(id, draw(id)); return made.get(id).cloneNode(true); } };
})();

// ---------------------------------------------------------------- the panel and the strip
(() => {
  // The pictures of icons.js, and those that only this panel needs.
  const { h, str, list } = Kit;
  const PATHS = {
    shop: ICONS.cart, placed: ICONS.sofa, stored: ICONS.crate, lights: ICONS.lamp, game: ICONS.rubber, cleaner: ICONS.broom,
    undo: 'M9 4v4h5.500a6 6 0 0 1 0 12H7v-2.600h7.500a3.400 3.400 0 0 0 0-6.800H9v4L2.500 9.300z',
    up: 'M12 4l8 8-1.900 1.900-4.800-4.800V20h-2.600V9.100l-4.800 4.800L4 12z',
    left: 'M8 7.500V3L2 9l6 6v-4.500h5.500a4 4 0 0 1 0 8H6v3h7.500a7 7 0 0 0 0-14z',
    aim: 'M10.700 2h2.600v3.100a7 7 0 0 1 5.600 5.600H22v2.600h-3.100a7 7 0 0 1-5.600 5.600V22h-2.600v-3.100a7 7 0 0 1-5.600-5.600H2v-2.600h3.100a7 7 0 0 1 5.600-5.600zM12 7.600a4.400 4.400 0 1 0 .01 0zM12 10.400a1.600 1.600 0 1 1-.01 0z',
    ring: 'M12 9a3 3 0 1 1-.01 0zM10.700 2h2.600v4.200h-2.600zM10.700 17.800h2.600V22h-2.600zM2 10.700h4.200v2.600H2zM17.800 10.700H22v2.600h-4.200zM5.800 3.900l3 3-1.900 1.900-3-3zM17.100 15.200l3 3-1.900 1.900-3-3zM18.200 3.900l1.900 1.900-3 3-1.900-1.900zM6.900 15.200l1.900 1.900-3 3-1.900-1.900z',
    warn: 'M12 2.500L23 21.500H1zM10.700 9v6h2.600V9zM10.700 16.500V19h2.600v-2.500z',
  };
  const TABS = ['shop', 'placed', 'stored', 'lights', 'game', 'cleaner'];
  const FACE = { living: 'sofa_a', bedroom: 'bed_queen', kitchen: 'fridge_a', dining: 'dining_table_a', bath: 'washing_machine', study: 'desk_a', fun: 'pool_table', lights: 'floor_lamp_a', decor: 'vase_b', garden: 'garden_bench' };
  const html = document.documentElement, NS = 'http://www.w3.org/2000/svg', LAMP = 'light_point';
  const num = (v, or = 0) => (Number.isFinite(Number(v)) ? Number(v) : or);

  function svg(tag, props, ...kids) { const el = document.createElementNS(NS, tag); for (const k in props) el.setAttribute(k, props[k]); el.append(...kids); return el; }
  const icon = (name, cls = '') => svg('svg', { viewBox: '0 0 24 24', class: `icon ${cls}`, 'aria-hidden': 'true' }, svg('path', { d: PATHS[name] ?? ICONS[name], 'fill-rule': 'evenodd' }));

  let words = {}, sign = '$', lang = 'en', open = false, here = null, leaving = -9999, view = 'panel', trying = false, state = null, house = null, houseAt = 0, waits = 0;
  let rooms = [], items = [], byId = new Map(), rates = new Map(), can = {}, device = 'keys';
  let tab = 'shop', room = '', find = '', order = 'name', down = false, qty = 1, busy = false, pressed = 0, viewing = null, sure = null, dialog = null, plan = null;
  let picked = {}, pickedAt = -9999, carry = null, live = null, stepSize = 0.05, stepTurn = 15, noteTimer = 0, clockTimer = 0, sureTimer = 0;

  const root = h('div', { id: 'interior', hidden: true });
  document.body.append(root);
  const $ = (q) => root.querySelector(q);
  const w = (key, fields) => str(words[key] ?? key).replace(/\{(\w+)\}/g, (all, name) => (fields && name in fields ? str(fields[name]) : all));
  const amount = (n) => num(n).toLocaleString(lang);
  const money = (n) => `${sign}${amount(n)}`;
  const nameOf = (id) => str(words[`item_${id}`]) || str(id);
  const picture = (id) => Furniture.art(id) ?? Furniture.art(FACE[byId.get(id)?.room] ?? 'sofa_a');
  const rate = (id) => rates.get(id) ?? { state: 'on', rate: 0, lift: 0 };
  const byHand = (id) => byId.get(id)?.room === 'made'; // it isn't bought: it comes out of the pockets, and goes back
  const sale = (id) => byId.has(id) && !byHand(id) && rate(id).state === 'on';

  // ---------------------------------------------------------------- asking

  function post(what, a, b) {
    return fetch('/deco', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ what, a: a ?? null, b: b ?? null }) }).catch(() => null);
  }
  // What the server is asked for: one at a time, and a double click is one.
  function send(what, a, b) {
    const now = performance.now();
    if (busy || now - pressed < 350) return false;
    pressed = now;
    post(what, a, b);
    return true;
  }
  // Once, also for two quick presses: the second could reach what opened meanwhile.
  const leave = () => { if (performance.now() - leaving < 1500) return; leaving = performance.now(); endView(true); post('end'); };

  // ---------------------------------------------------------------- parts

  const button = (kind, text, onclick, { icon: i, k, cls = '', ...more } = {}) => h('button', { type: 'button', class: `btn btn-${kind} ${cls}`, onclick, 'data-k': k ?? text, ...more }, i && icon(i), h('span', {}, text));
  const choice = (on, text, onclick, more = {}) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(!!on), onclick, 'data-k': text, ...more }, h('span', {}, text));
  const segments = (label, ...all) => h('div', { class: 'i-seg', role: 'radiogroup', 'aria-label': label }, all);
  const meter = (text, n, most) => {
    const bar = h('div', { class: `bar${most && n / most >= 0.9 ? ' is-low' : ''}` }, h('i'));
    Motion.bar(bar, most ? n / most : 0);
    return h('div', { class: 'i-meter' }, h('span', {}, text), h('b', {}, `${n} / ${most}`), bar);
  };
  const empty = (i, text, ...more) => h('div', { class: 'i-empty' }, h('div', { class: 'i-faded' }, Furniture.art(i)), h('p', {}, text), ...more);
  const stepper = (label, value, less, more, { low, high, k }) => h('div', { class: 'i-stepper', role: 'group', 'aria-label': label },
    h('button', { type: 'button', 'aria-label': w('less'), 'data-k': `${k}-`, disabled: low, onclick: less }, icon('minus')), h('b', {}, value), h('button', { type: 'button', 'aria-label': w('more'), 'data-k': `${k}+`, disabled: high, onclick: more }, icon('plus')));

  // Drawing again keeps the place: what is scrolled, and where the focus is.
  function put(box, ...kids) {
    if (!box) return;
    const on = document.activeElement, key = box.contains(on) ? on.dataset.k : null, top = [...box.querySelectorAll('[data-scroll]')].map((e) => [e.dataset.scroll, e.scrollTop]);
    box.replaceChildren(...kids.flat(3).filter(Boolean));
    for (const [k, y] of top) { const e = box.querySelector(`[data-scroll="${k}"]`); if (e) e.scrollTop = y; }
    if (key) [...box.querySelectorAll('[data-k]')].find((e) => e.dataset.k === key && !e.disabled)?.focus({ preventScroll: true });
  }

  // ---------------------------------------------------------------- what is there

  const pieces = () => list(state?.pieces).map(([id, item, up, light, worth]) => ({ id, item, up: up === 1, light: num(light), worth: num(worth, -1) }));
  const have = (item) => pieces().filter((p) => p.item === item).length;
  const most = (i) => num(list(state?.most)[i]);
  const plain = (s) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  const fits = (id) => plain(nameOf(id)).includes(plain(find.trim()));
  const sorted = (all, price) => all.sort((a, b) => ((order === 'price' ? price(a) - price(b) : 0) || nameOf(a.item).localeCompare(nameOf(b.item), lang) || a.id - b.id) * (down ? -1 : 1));

  // The cards of the tab: {key, item, id, tag, price}
  function cards() {
    if (tab === 'shop') {
      return sorted(items.filter((i) => (trying ? !byHand(i.item) : sale(i.item)) && (!room || i.room === room) && fits(i.item)), (i) => i.price)
        .map((i) => ({ key: i.item, item: i.item, price: money(i.price), tag: trying ? (rate(i.item).rate ? w(`try_rate_${rate(i.item).rate}`) : '') : have(i.item) || '', mark: trying ? ['', 'ok', 'bad'][rate(i.item).rate] : 'own', off: trying && rate(i.item).state !== 'on' }));
    }
    const all = sorted(pieces().filter((p) => p.up === (tab === 'placed') && fits(p.item)), (p) => p.worth), seen = {};
    if (tab === 'placed') {
      const n = {}; all.forEach((p) => { n[p.item] = (n[p.item] ?? 0) + 1; });
      return all.map((p) => { seen[p.item] = (seen[p.item] ?? 0) + 1; return { key: p.id, item: p.item, piece: p, price: byHand(p.item) ? w('made') : p.worth < 0 ? '' : money(p.worth), tag: n[p.item] > 1 ? `${seen[p.item]} / ${n[p.item]}` : '', mark: 'nth' }; });
    }
    // In the store like things lie on one pile. The top one is meant.
    const out = [];
    for (const [item, n] of tab === 'stored' ? list(state?.made) : []) if (num(n) > 0 && fits(item)) out.push({ key: `hand ${item}`, item, hand: num(n), price: w('made'), tag: num(n), mark: 'own' });
    for (const p of all) { const pile = seen[p.item]; if (pile) { pile.tag = (pile.tag || 1) + 1; if (pile.piece.worth < 0 && p.worth >= 0) Object.assign(pile, { piece: p, price: money(p.worth) }); } else out.push(seen[p.item] = { key: `s${p.item}`, item: p.item, piece: p, price: byHand(p.item) ? w('made') : p.worth < 0 ? '' : money(p.worth), tag: '', mark: 'own' }); }
    return out;
  }
  const chosen = (all = cards()) => all.find((x) => x.key === picked[tab]) ?? null;

  // ---------------------------------------------------------------- the panel

  function build() {
    root.replaceChildren(
      h('div', { class: 'i-stage', hidden: true, onpointerdown: grab }, h('div', { class: 'i-turn' })),
      h('section', { class: 'panel i-panel', 'aria-label': w(trying ? 'title_try' : 'title') },
        h('nav', { class: 'rail', 'aria-label': w('title') }), h('div', { class: 'side' }, h('header', { class: 'top' }), h('div', { class: 'i-body' }), h('div', { class: 'i-detail' }), h('p', { class: 'i-note', role: 'status', hidden: true }), h('footer', { class: 'i-foot' }))),
      h('i', { class: 'i-dot', 'aria-hidden': 'true' }), h('div', { class: 'i-strip' }), h('aside', { class: 'i-fine', 'aria-label': w('fine_title') }));
    head(); rail(); body(); foot();
  }
  function head() {
    put($('.top'), h('div', { class: 'title' }, Kit.plate(w(trying ? 'title_try' : 'title')), state?.name && h('p', { class: 'eyebrow' }, Kit.name(state.name))),
      state && h('div', { class: 'i-money' }, h('span', { class: 'eyebrow' }, w(state.account === 'cash' ? 'cash' : 'bank')), $('.i-money strong') ?? h('strong', { class: 'display' })),
      h('button', { type: 'button', class: 'btn btn-ghost shut', 'aria-label': w('end'), title: w('end'), 'data-k': 'end', onclick: leave }, icon('cross')));
    if (state) Motion.count($('.i-money strong'), num(state.money), money);
  }
  const tabs = () => (trying ? ['shop'] : TABS.filter((t) => t !== 'cleaner' || house));
  function rail() {
    const n = { placed: state?.placed, stored: state?.stored, game: list(state?.parts).length }, box = $('.rail');
    put(box, box.querySelector('.m-select') ?? h('span', { class: 'm-select' }), h('span', { class: 'sign', 'aria-hidden': 'true' }, icon('placed')),
      tabs().map((t) => h('button', { type: 'button', 'aria-current': String(t === tab), 'data-k': `tab ${t}`, onclick: () => go(t) }, icon(t), h('span', {}, w(`tab_${t}`)), n[t] > 0 && h('em', { class: 'tag' }, n[t]), t === 'cleaner' && house?.debt > 0 && h('em', { class: 'tag bad' }, icon('warn')))));
    slide();
  }
  const slide = () => { if (view === 'panel') Kit.mark($('.rail')); };
  function go(to) {
    if (!tabs().includes(to) || to === tab) return;
    const back = TABS.indexOf(to) < TABS.indexOf(tab);
    tab = to; find = ''; qty = 1; endView(); unsure(); plan = null; note('');
    rail(); body();
    const box = $('.i-body');
    box.style.setProperty('--dir', (back ? -1 : 1) * (html.dir === 'rtl' ? -1 : 1));
    box.classList.remove('m-swap'); void box.offsetWidth; box.classList.add('m-swap');
  }

  function body() {
    clearInterval(clockTimer);
    ({ lights, game, cleaner })[tab]?.() ?? goods();
    if (tab === 'lights' || tab === 'game' || tab === 'cleaner') put($('.i-detail'));
  }

  // Shop, what stands, and the store: a search, the order, pictures, and below what one does with the chosen one.
  function goods() {
    const top = $(`.i-goods[data-scroll="${tab}"]`)?.scrollTop ?? 0, search = h('input', { class: 'input', type: 'text', placeholder: w('search'), 'aria-label': w('search'), 'data-k': 'search', maxlength: 40, spellcheck: 'false', autocomplete: 'off', oninput: (e) => { find = e.target.value; grid(); } });
    search.value = find;
    const by = (key) => choice(order === key, w(`sort_${key}`), () => { if (order === key) down = !down; else { order = key; down = false; } goods(); }, { 'data-down': order === key && down });
    put($('.i-body'), h('div', { class: 'i-tools' }, h('label', { class: 'i-search' }, icon('search'), search), segments(w('sort_name'), by('name'), by('price'))),
      tab === 'shop' && h('div', { class: 'i-rooms', role: 'radiogroup', 'aria-label': w('rooms'), onwheel: (e) => { if (e.deltaY) e.currentTarget.scrollLeft += e.deltaY * (html.dir === 'rtl' ? -1 : 1); } }, ['', ...rooms].map((r) => choice(room === r, w(r ? `room_${r}` : 'all_rooms'), () => { room = r; goods(); $('.i-goods').scrollTop = 0; $('.i-rooms [aria-checked="true"]').scrollIntoView({ block: 'nearest', inline: 'center' }); }, { 'data-k': `room ${r}` }))),
      tab !== 'shop' && state && h('div', { class: 'i-count' }, meter(w(tab === 'placed' ? 'tab_placed' : 'tab_stored'), num(state[tab]), most(tab === 'placed' ? 0 : 1)), state.own && pieces().some((p) => !byHand(p.item)) && h('button', { type: 'button', class: 'i-link', 'data-k': 'sell_all', onclick: sellAll }, w('sell_all'))),
      waits > 0 && h('p', { class: 'i-warn' }, icon('warn'), h('span', {}, w('waits', { n: waits }))),
      h('div', { class: 'i-goods', 'data-scroll': tab, tabindex: '-1' }));
    grid(); $('.i-goods').scrollTop = top; sized.disconnect(); sized.observe($('.i-goods'));
  }
  // The part below grows once its words have their type: the chosen card stays wholly in sight.
  const sized = new ResizeObserver(() => { if (performance.now() - pickedAt < 600) $('.i-card[aria-pressed="true"]')?.scrollIntoView({ block: 'nearest' }); });
  function grid() {
    const all = cards(), box = $('.i-goods');
    if (!box) return;
    if (!all.length) {
      const none = find.trim() || tab === 'shop';
      put(box, empty({ placed: 'sofa_a', stored: 'storage_cabinet' }[tab] ?? 'sofa_a', w(none ? 'none' : tab === 'placed' ? 'no_placed' : 'no_stored'), !none && tab === 'placed' && button('ghost', w('tab_shop'), () => go('shop'), { icon: 'shop' })));
      return detail(null);
    }
    if (!all.some((x) => x.key === picked[tab])) picked[tab] = null;
    put(box, h('div', { class: 'i-grid' }, all.map((x) => h('button', { type: 'button', class: `i-card${x.off ? ' off' : ''}`, 'aria-pressed': String(x.key === picked[tab]), 'data-k': `card ${x.key}`, 'data-card': x.key, onclick: () => pick(x.key), ondblclick: () => { if (tab === 'shop') take(); } },
      h('span', { class: 'i-pic' }, picture(x.item)), x.tag !== '' && h('em', { class: x.mark, title: x.mark === 'own' ? w('have', { n: x.tag }) : null }, x.mark === 'own' ? `×${x.tag}` : x.tag), Kit.name(nameOf(x.item), 'b'), h('span', { class: 'i-price' }, x.price)))));
    detail(chosen(all));
  }
  function pick(key) {
    if (picked[tab] !== key) { qty = 1; unsure(); }
    picked[tab] = key; pickedAt = performance.now();
    root.querySelectorAll('.i-card').forEach((e) => e.setAttribute('aria-pressed', String(e.dataset.card === String(key))));
    const x = chosen();
    detail(x);
    $('.i-card[aria-pressed="true"]')?.scrollIntoView({ block: 'nearest' });
    if (viewing && x) { if (byId.get(x.item)?.model) look(x.item); else endView(); }
  }

  function detail(x) {
    const box = $('.i-detail');
    if (!x) return put(box);
    const it = byId.get(x.item), buys = tab === 'shop' && !trying, p = x.piece, n = have(x.item);
    const viewer = it?.model && button('ghost', w(viewing === x.item ? 'view_end' : 'view'), () => (viewing === x.item ? endView() : look(x.item)), { icon: 'eye', k: 'view', 'aria-pressed': String(viewing === x.item) });
    const info = h('div', { class: 'i-info' }, h('p', { class: 'eyebrow' }, it && w(it.room === 'made' ? 'made' : `room_${it.room}`), !trying && n > 0 && h('span', {}, w('have', { n }))), Kit.name(nameOf(x.item), 'h2', { class: 'display' }),
      x.hand ? h('p', { class: 'i-worth' }, w('pockets', { n: x.hand })) : byHand(x.item) ? h('small', {}, w('goes_back')) : p ? h('p', { class: 'i-worth' }, w(p.worth < 0 ? 'foreign' : 'worth', { price: money(p.worth) })) : [h('p', { class: 'i-sum display' }, money(it.price)), h('small', {}, w(it.model ? 'drawing' : 'no_view'))]);
    const acts = [];
    if (x.hand) acts.push(h('div', { class: 'i-acts' }, viewer, button('primary', w('put_up'), take, { k: 'main', cls: 'i-main', icon: 'walk' })));
    else if (trying) {
      const r = rate(x.item), set = (more) => send('rate', x.item, more);
      acts.push(h('div', { class: 'i-acts' }, segments(w('key_state'), ['on', 'unsold', 'gone'].map((s) => choice(r.state === s, w(`try_state_${s}`), () => set({ state: s }))))),
        h('div', { class: 'i-acts' }, segments(w('try_rate_0'), choice(r.rate === 1, w('try_rate_1'), () => set({ rate: 1 })), choice(r.rate === 2, w('try_rate_2'), () => set({ rate: 2 }))),
          stepper(w('height'), `${Math.round(num(r.lift) * 100)} cm`, () => set({ lift: +(num(r.lift) - 0.05).toFixed(2) }), () => set({ lift: +(num(r.lift) + 0.05).toFixed(2) }), { low: r.lift <= -2.95, high: r.lift >= 2.95, k: 'lift' })),
        h('div', { class: 'i-acts' }, viewer, button('primary', w('try_here'), take, { k: 'main', cls: 'i-main' })));
    } else if (buys) {
      const free = Math.max(0, most(1) - num(state.stored)), max = Math.min(10, free);
      qty = Math.max(1, Math.min(qty, max));
      const lacks = it.price * qty - num(state.money);
      acts.push(h('div', { class: 'i-acts' }, stepper(w('quantity'), qty, () => { qty--; detail(x); }, () => { qty++; detail(x); }, { low: qty <= 1, high: qty >= max, k: 'n' }),
        button('ghost', w('to_store'), () => send('keep', x.item, qty), { icon: 'stored', k: 'keep', cls: 'i-main', disabled: !max || lacks > 0 }), h('b', { class: `i-total${lacks > 0 ? ' bad' : ''}` }, lacks > 0 ? w('short', { price: money(lacks) }) : money(it.price * qty))),
      h('div', { class: 'i-acts' }, viewer, button('primary', w('try_here'), take, { k: 'main', cls: 'i-main', icon: 'placed' })));
    } else {
      const again = sale(x.item) && button('ghost', w('copy'), () => { if (send('choose', x.item)) endView(true); }, { icon: 'plus', k: 'copy', title: money(it.price) });
      const sell = p.worth >= 0 && button(sure === p.id ? 'accent' : 'ghost', sure === p.id ? w('sure') : w(byHand(x.item) ? 'take_down' : 'sell'), () => ask(p), { icon: byHand(x.item) ? 'undo' : 'money', k: 'sell' });
      acts.push(h('div', { class: 'i-acts even' }, again, p.up && button('ghost', w('put_away'), () => send('store', p.id), { icon: 'stored', k: 'store' }), sell, !p.up && viewer),
        h('div', { class: 'i-acts' }, p.up && viewer, button('primary', w(p.up ? 'move' : 'place'), take, { k: 'main', cls: 'i-main', icon: 'walk' })));
    }
    put(box, h('div', { class: 'i-about' }, picture(x.item), info), acts);
  }
  function take() {
    const x = chosen();
    if (!x) return;
    if (tab === 'shop' || x.hand ? send('choose', x.item) : send('take', x.piece.id)) endView(true);
  }
  function unsure() { clearTimeout(sureTimer); sure = null; }
  function ask(p) {
    if (sure === p.id) { unsure(); send('sell', p.id, p.worth); return detail(chosen()); }
    unsure(); sure = p.id; detail(chosen());
    sureTimer = setTimeout(() => { sure = null; if (open && (tab === 'placed' || tab === 'stored')) detail(chosen()); }, 4000);
  }
  function sellAll() {
    const all = pieces().filter((p) => !byHand(p.item)), sum = all.reduce((n, p) => n + Math.max(0, p.worth), 0);
    confirm(w('sell_all'), w('ask_all', { n: all.length }), `${w('sell')} ${money(sum)}`, () => send('sell_all', null, sum));
  }

  // --- Lamps
  function lights() {
    const all = sorted(pieces().filter((p) => p.up && p.light > 0), (p) => p.light), price = byId.get(LAMP)?.price, points = all.filter((p) => p.item === LAMP).length;
    const on = all.filter((p) => p.light >= 100).length;
    put($('.i-body'), h('div', { class: 'i-all' }, button('ghost', w('all_on'), () => send('lights', true), { icon: 'lights', disabled: !all.length || on === all.length }), button('ghost', w('all_off'), () => send('lights', false), { disabled: !on })),
      h('div', { class: 'i-lamps', 'data-scroll': 'lights' }, all.length ? h('ul', {}, all.map((p) => {
        const lit = p.light >= 100, tone = Math.floor(p.light / 10) % 10, level = p.light % 10, set = (a, t, l) => send('light', p.id, (a ? 100 : 0) + t * 10 + l);
        return h('li', { class: lit ? 'on' : '' }, picture(p.item), Kit.name(nameOf(p.item), 'b'),
          h('button', { type: 'button', role: 'switch', class: 'i-switch', 'aria-checked': String(lit), 'aria-label': `${nameOf(p.item)} ${w('lamp')}`, 'data-k': `on ${p.id}`, onclick: () => set(!lit, tone, level) }, h('span', {}, w(lit ? 'lamp_on' : 'lamp_off')), h('i')),
          h('div', { class: 'i-tones' }, segments(w('tone'), [1, 2, 3].map((t) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(tone === t), 'data-k': `tone ${p.id} ${t}`, onclick: () => set(lit, t, level) }, h('i', { class: `t${t}` }), h('span', {}, w(`tone_${t}`))))),
            segments(w('level'), [1, 2, 3].map((l) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(level === l), 'aria-label': w(`level_${l}`), title: w(`level_${l}`), 'data-k': `level ${p.id} ${l}`, onclick: () => set(lit, tone, l) }, h('i', { class: `l${l}` }, h('u'), h('u'), h('u')))))));
      })) : empty('floor_lamp_a', w('no_lights'))),
      sale(LAMP) && h('div', { class: 'i-point' }, picture(LAMP), h('div', {}, h('b', {}, w('new_point')), h('small', {}, w('no_view'))), h('div', { class: 'i-buy' }, h('strong', { class: 'display' }, money(price)), h('small', {}, `${points} / ${most(3)}`)), button('primary', w('place'), () => send('choose', LAMP), { k: 'point', disabled: points >= most(3) })));
    return true;
  }

  // --- The game's own things
  // How far a cleared thing was from where the player stands, when the game says where that is.
  function far(spot) {
    const [, x, y, z] = str(spot).split('|').map(Number);
    return here && Number.isFinite(x + y + z) ? Math.hypot(x - here.x, y - here.y, z - here.z).toFixed(1) : '';
  }
  function game() {
    const kinds = new Map();
    list(state?.parts).forEach((spot, i) => { const kind = str(spot).split('|')[0]; if (!kinds.has(kind)) kinds.set(kind, []); kinds.get(kind).push([spot, i + 1]); });
    const n = list(state?.parts).length;
    const way = (i, title, text, fn, k) => h('button', { type: 'button', class: 'i-way', onclick: fn, 'data-k': k }, icon(i), h('span', {}, h('b', {}, title), text && h('small', {}, text)));
    put($('.i-body'), h('p', { class: 'i-help' }, w('clear_help')),
      h('div', { class: 'i-ways' }, way('aim', w('point'), w('point_help'), () => { endView(true); send('look'); }, 'point'), way('game', w('clear_small'), '', () => send('around', 'small'), 'small'), way('ring', w('clear_around'), '', () => send('around', 'all'), 'around')),
      h('div', { class: 'i-count' }, meter(w('cleared'), n, most(2)), n > 0 && h('button', { type: 'button', class: 'i-link', 'data-k': 'back_all', onclick: () => send('show') }, w('clear_all'))),
      h('div', { class: 'i-parts', 'data-scroll': 'game' }, n ? h('ul', {}, [...kinds].flatMap(([kind, all]) => [can.kinds && all.length > 1 && h('li', { class: 'kind' }, h('b', {}, w('key_kind')), h('em', {}, `×${all.length}`), h('button', { type: 'button', class: 'i-link', 'data-k': `kind ${kind}`, onclick: () => send('show', { kind }) }, w('clear_back'))),
        ...all.map(([spot, i]) => h('li', {}, h('span', {}, w('clear_part', { n: i }), far(spot) && h('small', {}, w('away', { n: far(spot) }))), h('button', { type: 'button', class: 'i-link', 'data-k': spot, onclick: () => send('show', spot) }, w('clear_back'))))])) : h('p', { class: 'i-none' }, w('no_parts'))));
    return true;
  }

  // --- The cleaner
  const since = () => Math.floor((performance.now() - houseAt) / 1000);
  const time = (s) => (s >= 172800 ? w('house_d', { n: Math.floor(s / 86400) }) : s >= 5400 ? w('house_h', { n: Math.round(s / 3600) }) : w('house_m', { n: Math.max(1, Math.ceil(s / 60)) }));
  const hour = (m) => `${String(Math.floor(m / 60) % 24).padStart(2, '0')}:${String(m % 60).padStart(2, '0')}`;
  // Others than the owner are told of a visit, and of nothing that is planned.
  function status() {
    const next = num(house.next, -1), visit = num(house.visit, -1);
    if (visit >= 0) return ['cleaner', w('house_visit', { time: time(Math.max(0, visit - since())) }), true];
    if (house.once) return ['walk', w('house_soon'), true];
    if (next >= 0) return ['clock', w('house_next', { time: time(Math.max(0, next - since())) }), false];
    return ['clock', w('house_idle'), false];
  }
  function cleaner() {
    const fees = house.fees ?? {}, tips = list(house.tips), clean = num(house.clean), fee = (n) => (num(n) > 0 ? money(n) : w('house_free'));
    plan ??= { plan: house.plan, hour: num(house.hour, 12), day: num(house.day, 2) };
    const set = (more) => { Object.assign(plan, more); body(); }, same = plan.plan === house.plan && (plan.plan === 'none' || (plan.hour === house.hour && (plan.plan === 'daily' || plan.day === house.day)));
    const [i, text, here] = status(), bar = h('div', { class: `i-blocks${clean < 50 ? ' low' : ''}`, 'aria-hidden': 'true' }, Array.from({ length: 20 }, (_, n) => h('i', { class: n < Math.round(clean / 5) ? 'on' : '' })));
    put($('.i-body'), h('div', { class: 'i-house', 'data-scroll': 'cleaner' },
      h('section', { class: 'i-clean' }, h('div', {}, h('span', { class: 'eyebrow' }, w('house_clean')), h('strong', { class: 'display' }, `${clean} %`)), bar, h('p', {}, num(house.dust, 100) >= 100 ? w('house_full') : w('house_dusty', { n: house.dust }))),
      num(house.debt) > 0 && h('section', { class: 'i-debt' }, icon('warn'), h('p', {}, w('house_debt', { price: money(house.debt) })), house.own && button('accent', w('house_settle'), () => send('house', 'debt', house.debt), { k: 'debt' })),
      (house.own || here) && h('section', { class: `i-now${here ? ' here' : ''}` }, icon(i), h('div', {}, h('b', { class: 'i-status' }, text), here && house.own && h('small', {}, w('house_away_help'))),
        here ? house.own && button('ghost', w('house_away'), () => send('house', 'away'), { k: 'away' }) : house.own && button('primary', w('house_once'), () => send('house', 'once'), { k: 'once', disabled: num(house.debt) > 0 }),
        !here && house.own && h('small', { class: 'i-each' }, num(fees.once) > 0 ? w('house_each', { price: money(fees.once) }) : w('house_free'))),
      num(house.visit, -1) >= 0 && tips.length > 0 && h('section', { class: 'i-tips' }, h('h3', {}, w(house.tipped ? 'house_tipped' : 'house_tip')), !house.tipped && h('div', {}, tips.map((t) => button('ghost', money(t), () => send('house', 'tip', t), { k: `tip ${t}` })))),
      house.own ? h('section', { class: 'i-plan' }, h('h3', {}, w('house_plan')), h('div', { class: 'i-kinds', role: 'radiogroup', 'aria-label': w('house_plan') }, ['none', 'daily', 'weekly'].map((k) => h('button', { type: 'button', role: 'radio', 'aria-checked': String(plan.plan === k), 'data-k': `plan ${k}`, onclick: () => set({ plan: k }) }, h('b', {}, w(`house_${k}`)), h('small', {}, k === 'none' ? '' : fee(fees[k]))))),
        plan.plan === 'weekly' && h('div', { class: 'i-days', role: 'radiogroup', 'aria-label': w('house_on') }, [2, 3, 4, 5, 6, 7, 1].map((d) => choice(plan.day === d, w(`house_day_${d}`).slice(0, 3), () => set({ day: d }), { 'aria-label': w(`house_day_${d}`), 'data-k': `day ${d}` }))),
        plan.plan !== 'none' && h('div', { class: 'i-hour' }, h('span', {}, w('house_at')), stepper(w('house_from'), hour(plan.hour * 60), () => set({ hour: (plan.hour + 23) % 24 }), () => set({ hour: (plan.hour + 1) % 24 }), { k: 'hour' }), h('small', { class: 'i-clock' }, clock())),
        !same && h('div', { class: 'i-acts' }, button('primary', w(plan.plan === 'none' && house.plan !== 'none' ? 'house_stop' : 'house_book'), () => send('house', 'plan', { plan: plan.plan, hour: plan.hour, day: plan.day }), { k: 'book', cls: 'i-main' })))
        : h('p', { class: 'i-none' }, w('house_owner'))));
    clockTimer = setInterval(() => { const s = $('.i-status'), c = $('.i-clock'); if (s) s.textContent = status()[1]; if (c) c.textContent = clock(); }, 1000);
    return true;
  }
  const clock = () => w('house_clock', { time: hour(Math.floor(num(house.clock) + since() / 60) % 1440) });

  function foot() {
    const n = num(state?.undo), key = (k) => h('kbd', { class: 'kbd' }, k), pad = device === 'pad';
    put($('.i-foot'), !trying && button('ghost', w('undo'), () => send('undo'), { icon: 'undo', k: 'undo', disabled: !n, title: n ? `${n}` : null }), h('span', { class: 'i-gap' }),
      button('ghost', w('look'), () => { endView(true); send('look'); }, { icon: 'walk', k: 'look' }), !pad && key(w('k_tab')), button('ghost', w('end'), leave, { k: 'done' }), key(pad ? 'B' : 'Esc'));
  }

  // ---------------------------------------------------------------- a closer look: the game turns the model in the free part of the screen

  function look(item) {
    if (busy) return;
    viewing = item;
    post('view', item).then(() => { if (viewing === item && Motion.reduced()) post('spin', 0); });
    const by = (deg, i, text) => h('button', { type: 'button', class: 'btn btn-ghost i-only', 'aria-label': text, title: text, 'data-k': `spin ${deg}`, onclick: () => post('spin', deg) }, icon(i, deg < 0 ? 'flip' : ''));
    put($('.i-turn'), by(30, 'left', w('turn_left')), h('div', {}, Kit.name(nameOf(item), 'b', { class: 'display' }), h('small', {}, w('drag'))), by(-30, 'left', w('turn_right')), h('button', { type: 'button', class: 'btn btn-ghost i-only', 'aria-label': w('view_end'), title: w('view_end'), 'data-k': 'unview', onclick: () => endView() }, icon('cross')));
    $('.i-stage').hidden = false;
    detail(chosen());
  }
  // quiet: the game ends it by itself.
  function endView(quiet) {
    if (!viewing) return;
    viewing = null; from = null;
    if (!quiet) post('view');
    const stage = $('.i-stage');
    if (stage) stage.hidden = true;
    if (view === 'panel' && $('.i-detail')?.firstChild) detail(chosen());
  }
  let from = null, dragged = 0;
  function grab(e) { if (viewing && !e.target.closest('button')) { from = e.clientX; root.dataset.drag = ''; } }
  addEventListener('pointermove', (e) => {
    if (from === null) return;
    const first = !dragged;
    dragged += e.clientX - from; from = e.clientX;
    if (first && dragged) requestAnimationFrame(() => { if (viewing) post('spin', Math.round(dragged * 3240 / innerHeight) / 10); dragged = 0; });
  });
  addEventListener('pointerup', () => { from = null; delete root.dataset.drag; });

  // ---------------------------------------------------------------- walking about: the strip, the fine steps

  const KEYS = {
    carry: [['mouse1', 'put'], ['wheel', 'turn'], ['mouse2', 'cancel'], ['tab', 'panel']],
    fine: [['arrows', 'fine'], ['height', 'height'], ['shift', 'exact'], ['G', 'snap'], ['home', 'follow']],
    piece: [['mouse1', 'take'], ['C', 'copy'], ['B', 'store'], ['delete', 'sell']], hand: [['mouse1', 'take'], ['B', 'store'], ['delete', 'down']],
    lamp: [['L', 'lamp'], ['K', 'tone'], ['J', 'level']],
    work: [['E', 'work']],
    look: [['R', 'clear'], ['O', 'next_part'], ['shift_h', 'kind'], ['Z', 'undo'], ['tab', 'panel'], ['back', 'end']],
    trying: [['mouse1', 'good'], ['mouse2', 'bad'], ['delete', 'state'], ['sides', 'next'], ['height', 'height'], ['wheel', 'turn'], ['tab', 'panel'], ['back', 'end']],
  };
  const PAD = {
    carry: [['A', 'put'], ['LT RT', 'turn'], ['B', 'cancel']], fine: [['dpad', 'fine'], ['X Y', 'height'], ['RS', 'follow']],
    piece: [['A', 'take'], ['Y', 'copy'], ['X', 'store']], hand: [['A', 'take'], ['X', 'store']], work: [], lamp: [['▲', 'lamp']], look: [['▼', 'clear'], ['▶', 'next_part'], ['◀', 'undo'], ['RB', 'panel'], ['B', 'end']],
    trying: [['A', 'good'], ['X', 'bad'], ['Y', 'state'], ['◀ ▶', 'next'], ['▲ ▼', 'height'], ['B', 'end']],
  };
  const keys = (set) => ((device === 'pad' ? PAD : KEYS)[set]).map(([k, does]) => h('span', { class: 'i-key' }, h('kbd', { class: 'kbd' }, /^[a-z]/.test(k) ? w(`k_${k}`) : k), w(`key_${does}`)));
  const group = (...sets) => h('div', { class: 'i-keys' }, sets.filter(Boolean).map((set) => h('div', {}, keys(set))));

  function strip() {
    const box = $('.i-strip');
    if (!box || view === 'panel') return;
    const says = h('p', { class: 'i-say', hidden: true }), l = live ?? {};
    if (view === 'look') {
      const lamp = l.item && num(l.light) > 0, on = l.light >= 100;
      put(box, says, h('div', { class: 'i-row' }, l.item && picture(l.item),
        h('div', { class: 'i-what' }, l.part ? [h('b', { class: 'display' }, w('part', { n: l.part, of: l.of })), h('small', {}, `${w('try_size')} ${str(l.size)}`)] : l.item ? [Kit.name(nameOf(l.item), 'b', { class: 'display' }), h('small', {}, byHand(l.item) ? w('made') : num(l.worth, -1) < 0 ? w('foreign') : w('worth', { price: money(l.worth) }))] : h('b', { class: 'display quiet' }, w('note_empty'))),
        lamp && h('span', { class: `i-chip${on ? ' ok' : ''}` }, w(on ? 'lamp_on' : 'lamp_off')), lamp && h('span', { class: 'i-chip' }, h('i', { class: `t${Math.floor(l.light / 10) % 10}` }), `${w(`tone_${Math.floor(l.light / 10) % 10}`)}, ${w(`level_${l.light % 10}`)}`)),
      group(l.item && (byHand(l.item) ? 'hand' : 'piece'), lamp && 'lamp', l.bench && device === 'keys' && 'work', 'look'));
      root.toggleAttribute('data-bad', false); root.toggleAttribute('data-aimed', !!(l.item || l.part));
    } else {
      const item = l.item ?? carry?.item, isNew = !num(l.id ?? carry?.id) && !trying, r = rate(item), lacks = isNew ? num(byId.get(item)?.price) - num(state?.money) : 0, short = lacks > 0 && w('short', { price: money(lacks) }), why = str(l.why) || short;
      put(box, says, item && h('div', { class: 'i-row' }, picture(item), h('div', { class: 'i-what' }, Kit.name(nameOf(item), 'b', { class: 'display' }),
        h('small', {}, trying ? [w(`try_state_${r.state}`), w(`try_rate_${r.rate}`), str(l.size)].filter(Boolean).join(', ') : isNew && byHand(item) ? w('made') : isNew ? w('pays', { price: money(byId.get(item)?.price) }) : `${w('height')} ${num(l.height)} cm, ${w('angle')} ${num(l.angle)}°`)),
        trying ? l.made && h('span', { class: `i-chip${l.made === 'ready' ? ' ok' : l.made === 'failed' ? ' bad' : ''}` }, w(`try_${l.made}`)) : [short && l.why && h('span', { class: 'i-chip bad' }, short), (live || short) && h('span', { class: `i-chip big ${why ? 'bad' : 'ok'}` }, icon(why ? 'cross' : 'check'), why || w('note_ok'))]),
      view === 'fine' ? null : group(trying ? 'trying' : 'carry'));
      root.toggleAttribute('data-bad', !!why); root.toggleAttribute('data-aimed', true);
    }
    saying();
  }

  // The numbers of what is in the hand, and its fine steps: by key, and with the mouse once the view is "fine".
  function fine() {
    const box = $('.i-fine');
    if (!box || trying || (view !== 'carry' && view !== 'fine')) return;
    const l = live ?? {}, by = view === 'fine', nudge = (more) => () => post('nudge', more);
    const arrow = (cls, text, more) => h('button', { type: 'button', class: `i-arrow ${cls}`, disabled: !by, 'aria-label': text, title: text, 'data-k': cls, onclick: nudge(more) }, icon(cls.startsWith('turn') ? 'left' : 'up'));
    const sizes = (label, all, now, unit, set) => h('div', { class: 'i-size' }, h('span', { class: 'label' }, label), segments(label, all.map((n) => choice(now === n, unit(n), () => { set(n); fine(); }, { 'data-k': `${label} ${n}` }))));
    const a = num(l.angle);
    put(box, h('header', {}, h('h2', { class: 'plate display' }, h('span', {}, w('fine_title'))), can.fine && !by && h('kbd', { class: 'kbd' }, device === 'pad' ? 'LS' : 'F')),
      h('div', { class: 'i-pads' }, h('div', { class: 'i-cross' }, arrow('ahead', w('ahead'), { ahead: stepSize }), arrow('west', w('left'), { side: -stepSize }), arrow('east', w('right'), { side: stepSize }), arrow('back', w('back'), { ahead: -stepSize }),
        svg('svg', { viewBox: '-50 -50 100 100', class: 'i-dial', role: 'img', 'aria-label': `${w('angle')} ${a}°` }, svg('g', { transform: `rotate(${-a})` }, svg('rect', { x: -24, y: -20, width: 48, height: 40, class: 'thing' }), svg('path', { d: 'M-15 -26L0 -46L15 -26z', class: 'nose' })))),
      h('div', { class: 'i-tall' }, arrow('higher', w('up'), { up: stepSize }), h('span', {}, h('small', {}, w('height')), h('b', {}, `${num(l.height)} cm`)), arrow('lower', w('down'), { up: -stepSize }))),
      h('div', { class: 'i-angle' }, arrow('turnleft', w('turn_left'), { turn: stepTurn }), h('span', {}, h('small', {}, w('angle')), h('b', {}, `${a}°`)), arrow('turnright', w('turn_right'), { turn: -stepTurn })),
      by && [sizes(w('step'), [0.01, 0.05, 0.25], stepSize, (n) => `${n * 100} cm`, (n) => { stepSize = n; }), sizes(w('key_turn'), [1, 5, 15, 90], stepTurn, (n) => `${n}°`, (n) => { stepTurn = n; })],
      h('button', { type: 'button', role: 'switch', class: 'i-switch wide', disabled: !by, 'aria-checked': String(!!l.snap), 'data-k': 'snap', onclick: () => post('snap') }, h('span', {}, w('snap')), h('small', {}, w(l.snap ? 'on' : 'off')), h('i')),
      l.still && !by && h('p', { class: 'i-still' }, w('note_fixed')),
      by ? h('div', { class: 'i-acts column' }, button('primary', w('key_put'), () => send('put'), { k: 'put', disabled: !!l.why || (!num(l.id ?? carry?.id) && num(byId.get(l.item ?? carry?.item)?.price) > num(state?.money)) }), button('ghost', w('by_hand'), () => post('back'), { k: 'walk', icon: 'walk' }), button('ghost', w('cancel'), () => post('drop'), { k: 'drop' })) : group('fine'));
  }

  // ---------------------------------------------------------------- what came of it

  let said = '', wrong = false;
  function note(text, bad) {
    clearTimeout(noteTimer);
    said = str(text); wrong = !!bad;
    saying(true);
    if (said) noteTimer = setTimeout(() => note(''), 5000);
  }
  function saying(fresh) {
    for (const el of root.querySelectorAll('.i-note, .i-say')) {
      el.textContent = said; el.hidden = !said; el.toggleAttribute('data-bad', wrong);
      if (fresh && said && wrong) Motion.flash(el, 'm-error');
    }
  }

  function confirm(title, text, yes, run) {
    drop();
    const before = document.activeElement, no = button('ghost', w('cancel'), drop, { k: 'no' });
    dialog = { before, el: h('div', { class: 'i-scrim' }, h('div', { class: 'panel m-pop i-ask' }, h('h2', { class: 'plate display' }, h('span', {}, title)), h('p', {}, text), h('footer', {}, no, button('accent', yes, () => { drop(); run(); }, { k: 'yes' })))) };
    $('.i-panel').append(dialog.el); no.focus();
  }
  function drop() {
    if (!dialog) return false;
    const { el, before } = dialog;
    dialog = null; el.remove();
    if (before?.isConnected) before.focus({ preventScroll: true });
    return true;
  }

  // ---------------------------------------------------------------- keys and the controller

  const scope = () => dialog?.el ?? (view === 'fine' ? $('.i-fine') : $('.i-panel'));
  const targets = () => [...scope().querySelectorAll('button:enabled, input')].filter((e) => e.checkVisibility());
  // To the nearest thing in that direction.
  function move(dir) {
    const all = targets(), on = document.activeElement;
    if (!scope().contains(on)) { const e = scope().querySelector('.i-card[aria-pressed="true"], .i-card') ?? all[0]; return e?.focus(); }
    const a = on.getBoundingClientRect(), side = dir === 'left' || dir === 'right', k = dir === 'right' || dir === 'down' ? 1 : -1;
    let best = null, least = Infinity;
    for (const e of all) {
      if (e === on) continue;
      const r = e.getBoundingClientRect();
      const gap = side ? (k > 0 ? r.left - a.right : a.left - r.right) : (k > 0 ? r.top - a.bottom : a.top - r.bottom);
      if (gap < -2) continue;
      const off = side ? Math.max(0, r.top - a.bottom, a.top - r.bottom) : Math.max(0, r.left - a.right, a.left - r.right), mid = side ? Math.abs(r.top + r.bottom - a.top - a.bottom) : Math.abs(r.left + r.right - a.left - a.right);
      const d = Math.max(0, gap) + off * 3 + mid * 0.25;
      if (d < least) { least = d; best = e; }
    }
    best?.focus({ preventScroll: true }); best?.scrollIntoView({ block: 'nearest' });
  }
  const turnTab = (by) => { const all = tabs(); go(all[(all.indexOf(tab) + by + all.length) % all.length]); };
  function back() { if (drop()) return; if (view === 'fine') post('back'); else if (viewing) endView(); else leave(); }
  function pad(b) {
    root.dataset.pad = '';
    if (view !== 'panel' && view !== 'fine') return;
    if (['up', 'down', 'left', 'right'].includes(b)) return move(b);
    if (b === 'b') return back();
    if (b === 'a') { const on = document.activeElement; return scope().contains(on) ? on.click() : move('down'); }
    if (dialog || view === 'fine') return;
    if (b === 'lb') turnTab(-1); else if (b === 'rb') turnTab(1);
    else if (b === 'x' || b === 'y') $(`.i-detail [data-k="${b === 'x' ? 'keep' : 'view'}"]:enabled, .i-detail [data-k="${b === 'x' ? 'store' : 'view'}"]:enabled`)?.click();
  }
  addEventListener('keydown', (e) => {
    if (!open || e.isComposing || (view !== 'panel' && view !== 'fine')) return;
    delete root.dataset.pad;
    if (device === 'pad') hold('keys');
    const typing = e.target.matches?.('input'), dir = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right' }[e.key];
    if (e.key === 'Escape') { e.preventDefault(); return back(); }
    if (e.key === 'Tab') { e.preventDefault(); if (dialog) move(e.shiftKey ? 'left' : 'right'); else if (view === 'panel' && !e.repeat) { endView(true); send('look'); } return; }
    if (dir && !(typing && (dir === 'left' || dir === 'right'))) { e.preventDefault(); return move(dir); }
    if (dialog || view === 'fine' || typing) return;
    if (e.key === 'PageUp' || e.key === 'PageDown') { e.preventDefault(); turnTab(e.key === 'PageUp' ? -1 : 1); } else if (e.key === '/') { e.preventDefault(); $('[data-k="search"]')?.focus(); } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'z') { e.preventDefault(); if (state?.undo) send('undo'); }
  });
  addEventListener('pointerdown', () => { delete root.dataset.pad; }, true);
  addEventListener('resize', () => { if (open) requestAnimationFrame(slide); });

  // ---------------------------------------------------------------- what the game says

  function show(next) {
    const same = next === view && root.dataset.view;
    view = ['panel', 'look', 'carry', 'fine'].includes(next) ? next : 'panel';
    root.dataset.view = view;
    if (view !== 'panel') { drop(); endView(true); unsure(); }
    if (same) return;
    if (view === 'look') { live = null; carry = null; }
    if (view === 'panel') requestAnimationFrame(slide); else { strip(); fine(); }
    if (view === 'fine') $('.i-arrow')?.focus();
  }
  function begin(m) {
    open = true; clearTimeout(shutting); root.classList.remove('is-closing');
    words = m.words ?? {}; sign = str(m.sign) || '$'; trying = m.trying === true;
    try { lang = new Intl.NumberFormat(str(m.lang) || undefined).resolvedOptions().locale; } catch { lang = 'en'; }
    if (m.lang) html.lang = lang;
    if (m.dir) html.dir = m.dir === 'rtl' ? 'rtl' : 'ltr';
    Motion.configure(m.theme, m.motion);
    can = { fine: m.fine === true, kinds: m.kinds === true };
    rooms = list(m.rooms).map(str); rates = new Map(); learn(m.rates);
    items = list(m.items).map(([item, r, price, lamp, model], id) => ({ id, item, room: r, price: num(price), lamp: lamp === 1, model: model === 1 }));
    byId = new Map(items.map((i) => [i.item, i]));
    state = m.state ?? null; house = m.house ?? null; houseAt = performance.now(); waits = num(m.waits); here = m.here ?? null; leaving = -9999;
    room = find = ''; order = 'name'; down = false; qty = 1; picked = {}; live = carry = plan = null; busy = false; pressed = -1000; viewing = null; said = '';
    tab = 'shop'; if (tabs().includes(m.tab)) tab = m.tab;
    unsure(); drop(); delete root.dataset.busy;
    root.toggleAttribute('data-script', /[^\u0000-\u024f\u1e00-\u1eff\u2000-\u20bf]/.test(w('title') + w('end')));
    root.hidden = false; delete root.dataset.view; root.dataset.trying = trying;
    build(); root.classList.add('is-open'); show('panel');
  }
  let shutting = 0;
  function end() {
    if (!open) return;
    open = false; clearInterval(clockTimer); clearTimeout(noteTimer); unsure(); drop(); viewing = null; from = null;
    root.classList.replace('is-open', 'is-closing');
    const gone = () => { root.hidden = true; root.classList.remove('is-closing'); root.replaceChildren(); };
    if (Motion.reduced()) gone(); else shutting = setTimeout(gone, 150);
  }
  const learn = (raw) => list(raw).forEach(([id, s, r, lift]) => rates.set(id, { state: s, rate: num(r), lift: num(lift) }));

  const PRESS = { up: 'up', down: 'down', left: 'left', right: 'right', accept: 'a', back: 'b', secondary: 'x', tertiary: 'y', page_up: 'lb', page_down: 'rb' };
  // What was used last: the hints name its buttons.
  function hold(what) { device = what; if (view === 'panel') foot(); else { strip(); fine(); } }
  addEventListener('message', ({ data }) => {
    // The runtime gives the controller to the page that has the focus.
    const by = data?.type === 'sixm-controller' && PRESS[data.action];
    if (by && open && (view === 'panel' || view === 'fine')) { if (device !== 'pad') hold('pad'); return pad(by); }
    const m = data?.interior;
    if (!m || typeof m !== 'object') return;
    if (m.close) return end();
    if (m.open) begin(m);
    if (!open) return;
    if (m.device) hold(m.device === 'pad' ? 'pad' : 'keys');
    if (!m.open) {
      if ('waits' in m) waits = num(m.waits);
      if (m.here) here = m.here;
      if (m.rates) learn(m.rates);
      if (m.state) state = m.state;
      if (m.house) { house = m.house; houseAt = performance.now(); plan = null; }
    }
    if ('busy' in m) { busy = m.busy === true; root.toggleAttribute('data-busy', busy); }
    if (!m.open && (m.state || m.rates || m.house)) { head(); rail(); foot(); body(); }
    if (m.carry) { carry = m.carry; live = null; }
    if (m.live) live = m.live;
    if (m.view) show(m.view);
    if (m.carry || m.live) { strip(); fine(); }
    if ('note' in m) note(m.note, m.bad);
    if (m.shake) Motion.flash($('.i-strip'), 'm-error');
  });

  // The drawings are worked out while nothing happens, so that the first opening doesn't wait for them.
  const ahead = [...Furniture.ids], idle = window.requestIdleCallback ?? ((fn) => setTimeout(() => fn({ timeRemaining: () => 4 }), 50));
  const prepare = (d) => { do Furniture.art(ahead.pop()); while (ahead.length && d.timeRemaining() > 3); if (ahead.length) idle(prepare); };
  addEventListener('load', () => idle(prepare));
})();
