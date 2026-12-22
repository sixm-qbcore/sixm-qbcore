// What the server says is on the papers, drawn. {card: {photo, name, fields, papers, ...}, mine} shows them, {card: null} takes them away.
'use strict';
(() => {
  const root = document.getElementById('cards');
  const h = (tag, attrs, ...children) => {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (k === 'onclick') el.addEventListener('click', v); else if (k === 'style') el.style.cssText = v; else el.setAttribute(k, v);
    }
    el.append(...children.flat().filter((c) => c !== null && c !== undefined));
    return el;
  };
  const str = (v) => (typeof v === 'string' || typeof v === 'number' ? String(v) : '');
  const svg = (box, paths, cls) => {
    const el = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    el.setAttribute('viewBox', box); el.setAttribute('aria-hidden', 'true');
    if (cls) { el.setAttribute('class', cls); el.setAttribute('preserveAspectRatio', 'xMidYMid slice'); }
    for (const d of paths) { const p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); p.setAttribute('d', d); el.append(p); }
    return el;
  };
  // Fine lines behind the print, others on each kind of paper: waves, a road to the horizon, rings.
  const many = (n, line) => Array.from({ length: n }, (_, k) => line(k));
  const waves = many(30, (k) => {
    let d = '';
    for (let x = 0; x <= 704; x += 16) d += `${x ? 'L' : 'M'}${x} ${(k * 16 - 12 + Math.sin(x / 52 + k * .4) * 12).toFixed(1)}`;
    return d;
  });
  const NETS = {
    driver: many(33, (k) => `M${480 + (k - 16) * 5} 60L${480 + (k - 16) * 70} 440`),
    weapon: many(22, (k) => `M${540 - k * 22 - 12} 240a${k * 22 + 12} ${k * 22 + 12} 0 1 0 ${k * 44 + 24} 0a${k * 22 + 12} ${k * 22 + 12} 0 1 0 ${-k * 44 - 24} 0`),
  };
  const NOBODY = ['M52 22a22 24 0 1 1 0 48a22 24 0 1 1 0-48zM8 122c2-30 20-44 44-44s42 14 44 44z'];

  const face = (photo) => {
    const at = photo && Number.isInteger(photo.at) && photo.at >= 0 ? photo.at : -1;
    if (at < 0 || !/^[mf]$/.test(photo.sex)) return '';
    const rows = photo.sex === 'm' ? 12 : 10;
    const col = at % 10, row = Math.floor(at / 10);
    if (row >= rows) return '';
    return `background-image:url(${photo.sex}_face.webp);background-size:1000% ${rows * 100}%;background-position:${col / 9 * 100}% ${row / (rows - 1) * 100}%`;
  };

  // Our type has Latin letters only: other scripts stand upright, in the type of the system.
  const LATIN = /^[\u0000-\u024f\u1e00-\u20cf\u2190-\u21ff]*$/;
  const say = (tag, cls, text) => h(tag, { class: LATIN.test(text) ? cls : `${cls} plain`, dir: 'auto' }, text);

  function paper(card, p, swapped) {
    const look = face(card.photo), code = str(p.code);
    const field = ([label, value], i) => h('div', i === 0 ? { class: 'name' } : {}, say('dt', '', str(label)), say('dd', /\d/.test(str(value)) && i ? 'mono' : '', str(value)));
    const kind = /^[a-z]+$/.test(str(p.kind)) ? p.kind : 'id', title = str(p.title);
    return h('article', { class: `card m-pop ${kind}${swapped ? ' m-swap' : ''}`, style: `--dir:${way}` },
      svg('0 0 704 440', Object.hasOwn(NETS, kind) ? NETS[kind] : waves, 'net'),
      h('header', {}, h('h1', { class: LATIN.test(title) ? 'plate' : 'plate plain' }, h('span', { dir: 'auto' }, title)), say('p', 'eyebrow', str(p.issuer)),
        /^[A-Z]{2}/.test(code) ? h('b', { class: 'letters', 'aria-hidden': 'true' }, code.slice(0, 2)) : null),
      h('div', { class: 'photo' }, look ? h('i', { style: look }) : svg('0 0 104 120', NOBODY)),
      h('dl', {}, (Array.isArray(p.fields) ? p.fields : []).slice(0, 7).filter(Array.isArray).map(field)),
      say('div', 'sign', str(card.sign)),
      h('div', { class: 'code' }, code));
  }

  let shown = null, front = 0, way = 1;
  const papers = () => (shown && Array.isArray(shown.card.papers) ? shown.card.papers.slice(0, 4) : []);
  function draw() {
    const { card, mine, hints } = shown, all = papers();
    root.classList.toggle('theirs', !mine);
    root.replaceChildren(...[
      all.length > 1 ? h('nav', { class: 'others', role: 'tablist', style: `--n:${all.length}` }, all.map((p, i) => h('button', { class: 'tab', role: 'tab', onclick: () => turn(i) }, say('span', '', str(p.title)))), h('i', {})) : null,
      all.length ? paper(card, all[front]) : null,
      mine && Array.isArray(hints) && hints.length ? h('div', { class: 'hint' }, hints.map(([key, words]) => h('span', {}, h('kbd', { class: 'kbd' }, str(key)), str(words)))) : null,
    ].filter(Boolean));
    mark();
  }
  function mark() {
    const tabs = root.querySelector('.others');
    if (!tabs) return;
    tabs.style.setProperty('--at', front);
    tabs.querySelectorAll('.tab').forEach((b, i) => b.setAttribute('aria-selected', String(i === front)));
  }
  // Another paper: only the card changes, the mark slides.
  function turn(i, dir = i < front ? -1 : 1) {
    if (!shown || i === front || !papers()[i]) return;
    front = i; way = dir;
    root.querySelector('.card').replaceWith(paper(shown.card, papers()[i], true));
    mark();
  }
  const post = (name, body) => {
    if (typeof GetParentResourceName !== 'function') return;
    fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).catch(() => {});
  };
  addEventListener('message', (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object' || !('card' in m)) return;
    const open = m.card && typeof m.card === 'object';
    front = 0; way = 1;
    if (!open) {
      shown = null;
      return Motion.close(() => { if (!shown) { root.hidden = true; root.replaceChildren(); } });
    }
    shown = m;
    draw();
    root.hidden = false;
    Motion.open();
  });
  addEventListener('keydown', (e) => {
    if (!shown || !shown.mine) return;
    const n = papers().length;
    if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') { const by = e.key === 'ArrowRight' ? 1 : -1; turn((front + by + n) % n, by); }
    else if (e.key === 'Escape' || e.key === 'Enter' || e.key === 'Backspace') post('close');
    else return;
    e.preventDefault();
  });
  post('ready');
})();
