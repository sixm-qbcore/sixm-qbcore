// What is on the yellow sign beside a question, by its name in questions.luau. 100 by 100. Each entry is a list of
// shapes: "kind: attributes", or a path alone. Class f is filled, y the colour of the sign, r red.
'use strict';
const CAR = [['path', { d: 'M18 62l6-18q2-6 9-6h34q7 0 9 6l6 18v16H18z', class: 'f' }], ['path', { d: 'M29 56l4-11h34l4 11z', class: 'y' }], ['path', { d: 'M22 78v7h11v-7M67 78v7h11v-7', class: 'f' }], ['circle', { cx: 28, cy: 67, r: 4, class: 'y' }], ['circle', { cx: 72, cy: 67, r: 4, class: 'y' }]];
const at = (x, y, k, shapes) => ['g', { transform: `translate(${x} ${y}) scale(${k})` }, shapes];
const MAN = [['circle', { cx: 50, cy: 18, r: 9, class: 'f' }], ['path', { d: 'M50 32v26M50 58l-14 30M50 58l15 28M50 38l-17 14M50 38l18 10', 'stroke-width': 9 }]];
window.PICTURES = {
  light: [['rect', { x: 32, y: 4, width: 36, height: 92, rx: 10, class: 'f' }], ['circle', { cx: 50, cy: 22, r: 10, fill: '#5b2a27', stroke: 'none' }], ['circle', { cx: 50, cy: 50, r: 11, class: 'y' }], ['circle', { cx: 50, cy: 78, r: 10, fill: '#24493a', stroke: 'none' }]],
  stop: [['path', { d: 'M34 6h32l22 22v32L66 82H34L12 60V28z', class: 'r' }], ['path', { d: 'M50 82v16', 'stroke-width': 7 }], ['text', { x: 50, y: 53, 'text-anchor': 'middle', fill: '#fff', stroke: 'none', 'font-size': 25, 'font-weight': 700 }, 'STOP']],
  ambulance: [['path', { d: 'M4 30h58v46H4zM62 44h18l14 16v16H62z', class: 'f' }], ['path', { d: 'M68 49h10l8 10H68z', class: 'y' }], ['path', { d: 'M33 38v26M20 51h26', stroke: '#f6c328', 'stroke-width': 8 }], ['circle', { cx: 24, cy: 78, r: 9, class: 'f' }], ['circle', { cx: 74, cy: 78, r: 9, class: 'f' }], ['path', { d: 'M70 36v-8M58 22l5 5M84 22l-5 5' }]],
  crossing: [...MAN, ['path', { d: 'M6 96h14M30 96h14M54 96h14M78 96h14', 'stroke-width': 7 }]],
  rain: [at(14, 30, .72, CAR), ['path', { d: 'M20 6l-6 14M40 4l-6 14M60 6l-6 14M80 4l-6 14M30 24l-4 10M72 22l-4 10' }]],
  parked: [at(-4, 26, .62, CAR), at(44, 26, .62, CAR), ['path', { d: 'M50 12v14M38 18l6 10M62 18l-6 10' }]],
  distance: [at(-2, 38, .5, CAR), at(52, 38, .5, CAR), ['path', { d: 'M26 22h48M34 14l-9 8 9 8M66 14l9 8-9 8' }]],
  drink: [['path', { d: 'M28 10h44l-5 34a17 17 0 0 1-34 0z', class: 'f' }], ['path', { d: 'M50 58v30M34 90h32', 'stroke-width': 7 }], ['path', { d: 'M14 92L88 8', stroke: '#c2352b', 'stroke-width': 9 }]],
  left: [['path', { d: 'M66 94V50q0-14-14-14H24', 'stroke-width': 11 }], ['path', { d: 'M36 16L10 36l26 20z', class: 'f' }]],
  phone: [['rect', { x: 30, y: 6, width: 40, height: 76, rx: 8, class: 'f' }], ['rect', { x: 36, y: 16, width: 28, height: 50, class: 'y' }], ['path', { d: 'M12 94L90 4', stroke: '#c2352b', 'stroke-width': 9 }]],
  indicator: [['path', { d: 'M40 50V26L6 50l34 24V58h8V42h-8zM60 50V26l34 24-34 24V58h-8V42h8z', class: 'f' }]],
  line: [['path', { d: 'M12 96L34 4M88 96L66 4' }], ['path', { d: 'M50 96V4', 'stroke-width': 8 }]],
  bus: [['rect', { x: 12, y: 12, width: 76, height: 68, rx: 9, class: 'f' }], ['rect', { x: 22, y: 26, width: 56, height: 24, class: 'y' }], ['circle', { cx: 26, cy: 66, r: 6, class: 'r' }], ['circle', { cx: 74, cy: 66, r: 6, class: 'r' }], ['path', { d: 'M22 80v12h12V80M66 80v12h12V80', class: 'f' }]],
  four: [['path', { d: 'M38 4v34H4M62 4v34h34M38 96V62H4M62 96V62h34' }], ['path', { d: 'M50 12v18M50 88V70M12 50h18M88 50H70', 'stroke-width': 8 }]],
  brakes: [['circle', { cx: 50, cy: 50, r: 30 }], ['path', { d: 'M22 14a46 46 0 0 0 0 72M78 14a46 46 0 0 1 0 72M50 32v22' }], ['circle', { cx: 50, cy: 67, r: 4, class: 'f' }]],
  tired: [['path', { d: 'M64 10a40 40 0 1 0 26 58A34 34 0 0 1 64 10z', class: 'f' }], ['path', { d: 'M68 34h16L68 52h16M88 12h10L88 24h10' }]],
  helmet: [['path', { d: 'M10 62q0-44 42-44 38 0 38 38v22q0 6-6 6H58l-8-18H10z', class: 'f' }], ['path', { d: 'M54 42h36v16H58z', class: 'y' }]],
  hill: [['path', { d: 'M4 30l92 46v16H4z', class: 'f' }], ['g', { transform: 'rotate(26.5 50 50) translate(16 14)' }, [['path', { d: 'M4 8h34v22H4zM40 14h12l8 9v7H40z', class: 'f' }], ['circle', { cx: 16, cy: 32, r: 5, class: 'f' }], ['circle', { cx: 48, cy: 32, r: 5, class: 'f' }]]]],
  load: [['path', { d: 'M4 52h50v22H4zM56 44h18l12 14v16H56z', class: 'f' }], ['circle', { cx: 20, cy: 78, r: 8, class: 'f' }], ['circle', { cx: 72, cy: 78, r: 8, class: 'f' }], ['path', { d: 'M8 18l18-8 8 18-18 8z', class: 'f' }], ['path', { d: 'M40 14q6 8 4 18M4 42q-4-8 0-16' }]],
  overtake: [['g', { transform: 'translate(100 0) scale(-1 1)' }, [at(2, 46, .5, CAR), at(48, 10, .5, CAR), ['path', { d: 'M24 46V30q0-12 12-12h6', 'stroke-width': 6 }], ['path', { d: 'M38 8l12 10-12 10z', class: 'f' }]]]],
  fog: [at(20, 4, .6, CAR), ['path', { d: 'M8 66h60M78 66h14M18 79h74M8 92h38M56 92h30', 'stroke-width': 6 }]],
  merge: [['path', { d: 'M40 94V22M72 94q0-22-16-32-14-8-14-20', 'stroke-width': 10 }], ['path', { d: 'M20 28L40 4l20 24z', class: 'f' }]],
  bend: [['path', { d: 'M34 94V66q0-10 10-14l14-6q10-4 10-14v-6', 'stroke-width': 11 }], ['path', { d: 'M48 30L68 4l20 26z', class: 'f' }]],
};
