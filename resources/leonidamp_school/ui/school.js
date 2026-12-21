// The test as the server runs it: one question at a time, then how it went. What is right is only said after the answer.
// {question: {...}}, {verdict: {right, chosen}}, {result: {...}}, {close: true}. Every word comes with them.
'use strict';
(() => {
  const tablet = document.getElementById('tablet'), screen = document.getElementById('screen');
  const str = (v) => (typeof v === 'string' || typeof v === 'number' ? String(v) : '');
  const list = (v) => (Array.isArray(v) ? v : []);
  const h = (tag, attrs, ...children) => {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (v === null || v === undefined || v === false) continue;
      if (k === 'onclick') el.addEventListener('click', v); else if (k === 'style') el.style.cssText = v; else el.setAttribute(k, v === true ? '' : v);
    }
    el.append(...children.flat().filter((c) => c !== null && c !== undefined && c !== false));
    return el;
  };
  const draw = (box, shapes) => {
    const make = (tag, attrs, inner) => {
      const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
      for (const [k, v] of Object.entries(attrs)) el.setAttribute(k, v);
      if (typeof inner === 'string') el.textContent = inner; else for (const s of inner || []) el.append(make(...s));
      return el;
    };
    return make('svg', { viewBox: box, 'aria-hidden': 'true' }, shapes);
  };
  const post = (name, body) => {
    if (typeof GetParentResourceName !== 'function') return;
    fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).catch(() => {});
  };

  let q = null, verdict = null, result = null, marks = [], answered = false;

  const car = () => draw('0 0 84 36', [
    ['path', { d: 'M2 25V12l11-1 12-8h19q5 0 8 3l10 8 15 3q5 1 5 6v4H2Z' }],
    ['path', { fill: 'var(--bg)', d: 'M19 12l8-6h9v7ZM40 6h5q3 0 5 2l7 6-17-1ZM74 19l7 1v3h-5Z' }],
    ['path', { fill: 'var(--accent)', d: 'M2 15h10l-2 4H2ZM24 23h34v4H24Z' }],
    ...[16, 66].map(cx => ['circle', { cx, cy: 27, r: 6, fill: 'var(--bg)', stroke: 'currentColor', 'stroke-width': 4 }]),
  ]);
  const road = (count) => h('div', { class: 'road' },
    Array.from({ length: count }, (_, i) => h('i', { class: marks[i] === true ? 'good' : marks[i] === false ? 'bad' : '' })),
    car());
  function drive(n, count) {
    const track = screen.querySelector('.road');
    track.querySelectorAll('i').forEach((el, i) => el.toggleAttribute('data-current', i === n));
    // Position by completed answers. The next question starts where the last verdict left the car.
    track.style.setProperty('--progress', count > 0 ? Math.max(0, Math.min(n / count, 1)) : 0);
  }

  function answer(i) {
    if (!q || answered || i < 0 || i >= list(q.answers).length) return;
    answered = true;
    for (const b of screen.querySelectorAll('.answer')) b.disabled = true;
    post('answer', { id: q.id, at: i + 1 });
  }

  function drawQuestion() {
    const words = q.words || {}, picture = window.PICTURES && Object.hasOwn(PICTURES, str(q.picture)) ? PICTURES[q.picture] : PICTURES.four;
    screen.className = verdict ? 'told' : '';
    screen.replaceChildren(
      h('header', {}, h('h1', { class:'plate' }, str(words.title)), h('span', { class: 'count' }, str(words.count)), h('button', { class: 'leave', onclick: () => post('leave') }, str(words.leave))),
      h('div', { class: 'time' }, h('i', { style: `animation-duration:${Math.max(1, Number(q.seconds) || 30)}s` })),
      h('section', { class: 'ask' },
        h('div', { class: 'sign' }, draw('0 0 100 100', picture)),
        h('div', {}, h('h2', {}, str(q.text)),
          h('div', { class: 'answers' }, list(q.answers).slice(0, 5).map((a, i) => h('button', { class: 'answer', onclick: () => answer(i) }, h('b', {}, 'ABCDE'[i]), h('span', {}, str(a))))))),
      road(q.count));
    screen.querySelectorAll('.answer').forEach(Motion.item);
    drive(q.n - 1, q.count);
  }
  function drawVerdict() {
    screen.classList.add('told');
    screen.querySelectorAll('.answer').forEach((b, i) => { b.disabled = true; if (i + 1 === verdict.right) b.classList.add('good'); else if (i + 1 === verdict.chosen) b.classList.add('bad'); });
    screen.querySelectorAll('.road i')[q.n - 1]?.classList.add(marks[q.n - 1] ? 'good' : 'bad');
    drive(q.n, q.count);
  }
  function drawResult() {
    const words = result.words || {}, wrong = list(result.wrong);
    screen.className = '';
    screen.replaceChildren(
      h('header', {}, h('h1', { class:'plate' }, str(words.title))),
      h('section', { class: 'end' },
        h('div', { class: result.passed ? 'score good' : 'score' }, h('strong', {}, `${Number(result.right) || 0}/${Number(result.count) || 0}`), h('span', {}, str(words.verdict))),
        h('div', { class: 'review' }, h('h2', {}, str(wrong.length ? words.review : words.perfect)),
          h('ul', {}, wrong.map((w) => h('li', {}, h('p', {}, str(w[0])), h('strong', {}, str(w[1]))))),
          h('button', { class: 'go', onclick: () => post('leave') }, str(words.done)))),
      road(result.count));
    drive(result.count, result.count);
  }

  addEventListener('message', (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object') return;
    if (m.question) {
      if (m.question.n === 1) marks = [];
      [q, verdict, result, answered] = [m.question, null, null, false]; tablet.hidden = false; drawQuestion();
    } else if (m.verdict && q) {
      verdict = m.verdict; marks[q.n - 1] = verdict.right === verdict.chosen; drawVerdict();
    } else if (m.result) {
      [result, q] = [m.result, null]; tablet.hidden = false; drawResult();
    } else if (m.close) { [q, verdict, result] = [null, null, null]; tablet.hidden = true; screen.replaceChildren(); }
  });
  addEventListener('keydown', (e) => {
    if (tablet.hidden || e.repeat) return;
    const k = e.key.toLowerCase();
    if (q) {
      const i = 'abcde'.includes(k) && k.length === 1 ? 'abcde'.indexOf(k) : /^[1-5]$/.test(k) ? Number(k) - 1 : -1;
      if (i >= 0) { answer(i); e.preventDefault(); return; }
      const all = [...screen.querySelectorAll('.answer')], now = all.indexOf(document.activeElement);
      if (k === 'arrowdown' || k === 'arrowup') { all[(now + (k === 'arrowdown' ? 1 : all.length - (now < 0 ? 0 : 1))) % all.length]?.focus(); e.preventDefault(); }
    } else if (result && (k === 'enter' || k === 'escape')) { post('leave'); e.preventDefault(); }
  });
  post('ready');
})();
