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
    if (cls) { el.setAttribute('class', cls); el.setAttribute('preserveAspectRatio', 'none'); }
    for (const d of paths) { const p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); p.setAttribute('d', d); el.append(p); }
    return el;
  };
  // The fine lines of a banknote: waves that cross, and a rose for the seal.
  const waves = (() => {
    const out = [];
    for (let k = 0; k < 26; k++) {
      let d = '';
      for (let x = 0; x <= 672; x += 12) {
        const y = 76 + k * 14 + Math.sin(x / 46 + k * .42) * 13 + Math.sin(x / 19 - k * .7) * 4;
        d += `${x ? 'L' : 'M'}${x} ${y.toFixed(1)}`;
      }
      out.push(d);
    }
    return out;
  })();
  const rose = (petals, big, small) => {
    let d = '';
    for (let i = 0; i <= 360; i++) {
      const a = i / 180 * Math.PI, r = big + small * Math.cos(petals * a);
      d += `${i ? 'L' : 'M'}${(26 + r * Math.cos(a)).toFixed(2)} ${(26 + r * Math.sin(a)).toFixed(2)}`;
    }
    return d + 'Z';
  };
  const SEAL = [rose(12, 20, 4), rose(12, 14, -5), rose(8, 7, 3)];
  const NOBODY = ['M52 22a22 24 0 1 1 0 48a22 24 0 1 1 0-48zM8 122c2-30 20-44 44-44s42 14 44 44z'];

  const face = (photo) => {
    const at = photo && Number.isInteger(photo.at) && photo.at >= 0 ? photo.at : -1;
    if (at < 0 || !/^[mf]$/.test(photo.sex)) return '';
    const rows = photo.sex === 'm' ? 12 : 10;
    const col = at % 10, row = Math.floor(at / 10);
    if (row >= rows) return '';
    return `background-image:url(${photo.sex}_face.webp);background-size:1000% ${rows * 100}%;background-position:${col / 9 * 100}% ${row / (rows - 1) * 100}%`;
  };

  function paper(card, p) {
    const look = face(card.photo);
    const field = ([label, value], i) => h('div', i === 0 ? { class: 'wide' } : {}, h('dt', {}, str(label)), h('dd', {}, str(value)));
    const kind = /^[a-z]+$/.test(str(p.kind)) ? p.kind : 'id';
    return h('article', { class: `card ${kind}` },
      svg('0 0 672 424', waves, 'net'),
      h('header', {}, svg('0 0 52 52', SEAL), h('h1', { class:'plate' }, str(p.title)), h('p', {}, str(p.issuer))),
      look ? h('div', { class: 'photo', style: look }) : h('div', { class: 'photo' }, svg('0 0 104 120', NOBODY)),
      look ? h('div', { class: 'ghost', style: look }) : null,
      h('dl', {}, (Array.isArray(p.fields) ? p.fields : []).slice(0, 7).map(field)),
      h('div', { class: 'sign' }, str(card.sign)),
      h('div', { class: 'code' }, str(p.code)));
  }

  let shown = null, front = 0;
  function draw() {
    if (!shown) { root.hidden = true; root.replaceChildren(); return; }
    const { card, mine, hints } = shown;
    const papers = Array.isArray(card.papers) ? card.papers.slice(0, 4) : [];
    const rest = papers.map((p, i) => [p, i]).filter(([, i]) => i !== front);
    root.replaceChildren(...[
      rest.length ? h('div', { class: 'others' }, rest.map(([p, i]) => h('button', { 'aria-label': str(p.title), onclick: () => { front = i; draw(); } }, paper(card, p)))) : null,
      papers[front] ? paper(card, papers[front]) : null,
      mine && hints ? h('div', { class: 'hint' }, hints.map(([key, words]) => h('span', {}, h('kbd', {}, str(key)), str(words)))) : null,
    ].filter(Boolean));
    root.hidden = false;
  }
  const post = (name, body) => {
    if (typeof GetParentResourceName !== 'function') return;
    fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).catch(() => {});
  };
  addEventListener('message', (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object' || !('card' in m)) return;
    shown = m.card && typeof m.card === 'object' ? m : null; front = 0; draw();
  });
  addEventListener('keydown', (e) => {
    if (!shown || !shown.mine) return;
    const n = shown.card.papers.length;
    if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') { front = (front + (e.key === 'ArrowRight' ? 1 : n - 1)) % n; draw(); }
    else if (e.key === 'Escape' || e.key === 'Enter' || e.key === 'Backspace') post('close');
    else return;
    e.preventDefault();
  });
  post('ready');
})();
