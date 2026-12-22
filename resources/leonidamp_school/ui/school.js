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

  let q = null, verdict = null, result = null, marks = [], answered = false, open = false, clock;

  const car = () => draw('0 0 84 36', [
    ['path', { d: 'M2 25V12l11-1 12-8h19q5 0 8 3l10 8 15 3q5 1 5 6v4H2Z' }],
    ['path', { fill: 'var(--bg)', d: 'M19 12l8-6h9v7ZM40 6h5q3 0 5 2l7 6-17-1ZM74 19l7 1v3h-5Z' }],
    ['path', { fill: 'var(--accent)', d: 'M2 15h10l-2 4H2ZM24 23h34v4H24Z' }],
    ...[16, 66].map(cx => ['circle', { cx, cy: 27, r: 6, fill: 'var(--bg)', stroke: 'currentColor', 'stroke-width': 4 }]),
  ]);
  const road = (count) => h('div', { class: 'road' },
    Array.from({ length: Math.min(60, Number(count) || 0) }, (_, i) => h('i', { class: marks[i] === true ? 'good' : marks[i] === false ? 'bad' : '' })),
    h('div', { class: 'lane' }, car()));
  function drive(n, count) {
    const track = screen.querySelector('.road');
    track.querySelectorAll('i').forEach((el, i) => el.toggleAttribute('data-current', i === n));
    // Position by completed answers. The next question starts where the last verdict left the car.
    track.querySelector('.lane').style.setProperty('--progress', count > 0 ? Math.max(0, Math.min(n / count, 1)) : 0);
  }
  const sign = (d) => draw('0 0 24 24', [['path', { d }]]);

  function show() {
    tablet.hidden = false;
    if (!open) Motion.open();
    open = true;
  }
  function hide() {
    clearInterval(clock);
    [q, verdict, result, open] = [null, null, null, false];
    Motion.close(() => { if (!open) { tablet.hidden = true; screen.replaceChildren(); } });
  }
  // The seconds in figures, beside the bar.
  function count(seconds) {
    clearInterval(clock);
    const el = screen.querySelector('.left'), end = performance.now() + seconds * 1000;
    const tick = () => { const n = Math.max(0, Math.ceil((end - performance.now()) / 1000)); el.textContent = n; if (!n) clearInterval(clock); };
    clock = setInterval(tick, 1000);
    tick();
  }

  function answer(i) {
    if (!q || answered || i < 0 || i >= list(q.answers).length) return;
    answered = true;
    for (const b of screen.querySelectorAll('.answer')) b.disabled = true;
    post('answer', { id: q.id, at: i + 1 });
  }

  // The head and the road stay from question to question; what is asked comes in from the side.
  function drawQuestion() {
    const words = q.words || {}, picture = window.PICTURES && Object.hasOwn(PICTURES, str(q.picture)) ? PICTURES[q.picture] : PICTURES.four;
    const seconds = Math.max(1, Number(q.seconds) || 30), going = open && screen.querySelector('.ask');
    screen.classList.remove('told');
    const time = h('div', { class: 'time' }, h('i', { style: `--time:${seconds}s` }));
    const ask = h('section', { class: going ? 'ask m-swap' : 'ask' },
      h('div', { class: 'sign' }, draw('0 0 100 100', picture)),
      h('div', {}, h('h2', { dir: 'auto' }, str(q.text)),
        h('div', { class: 'answers' }, list(q.answers).slice(0, 5).map((a, i) => h('button', { class: 'answer', onclick: () => answer(i) }, h('b', {}, 'ABCDE'[i]), h('span', { dir: 'auto' }, str(a)))),
          h('i', { class: 'm-select', hidden: true }))));
    if (going) {
      screen.querySelector('.plate span').textContent = str(words.title);
      screen.querySelector('.count').textContent = str(words.count);
      screen.querySelector('.leave').textContent = str(words.leave);
      screen.querySelector('.time').replaceWith(time);
      screen.querySelector('.ask').replaceWith(ask);
    } else {
      screen.replaceChildren(
        h('header', {}, h('h1', { class: 'plate' }, h('span', {}, str(words.title))), h('span', { class: 'count eyebrow' }, str(words.count)), h('span', { class: 'left', 'aria-hidden': 'true' }), h('button', { class: 'leave btn btn-ghost', onclick: () => post('leave') }, str(words.leave))),
        time, ask, road(q.count));
      screen.querySelectorAll('.answer').forEach(Motion.item);
    }
    const answers = screen.querySelector('.answers');
    for (const b of answers.querySelectorAll('.answer')) for (const on of ['pointerenter', 'focus']) b.addEventListener(on, () => {
      if (b.disabled) return;
      answers.lastChild.hidden = false;
      Motion.select(answers, b);
    });
    drive(q.n - 1, q.count);
    count(seconds);
  }
  function drawVerdict() {
    clearInterval(clock);
    screen.classList.add('told');
    screen.querySelectorAll('.answer').forEach((b, i) => {
      b.disabled = true;
      if (i + 1 === verdict.right) { b.classList.add('good'); b.append(sign('M3 13l6 6L21 5')); }
      else if (i + 1 === verdict.chosen) { b.classList.add('bad'); b.append(sign('M5 5l14 14M19 5L5 19')); Motion.flash(b, 'm-error'); }
    });
    screen.querySelectorAll('.road i')[q.n - 1]?.classList.add(marks[q.n - 1] ? 'good' : 'bad');
    drive(q.n, q.count);
  }
  function drawResult() {
    clearInterval(clock);
    const words = result.words || {}, wrong = list(result.wrong);
    screen.classList.remove('told');
    screen.replaceChildren(
      h('header', {}, h('h1', { class: 'plate' }, h('span', {}, str(words.title)))),
      h('div', { class: 'time' }),
      h('section', { class: open ? 'end m-swap' : 'end' },
        h('div', { class: result.passed ? 'score good' : 'score' }, h('strong', {}, String(Number(result.right) || 0), h('small', {}, `/${Number(result.count) || 0}`)), h('p', { dir: 'auto' }, str(words.verdict))),
        h('div', { class: 'review' }, h('h2', {}, str(wrong.length ? words.review : words.perfect)),
          h('ul', {}, wrong.map((w) => h('li', {}, h('p', { dir: 'auto' }, str(w[0])), h('strong', {}, str(w[1]))))),
          h('button', { class: 'go btn btn-primary', onclick: () => post('leave') }, str(words.done), h('span', { class: 'kbd' }, 'Enter')))),
      road(result.count));
    drive(result.count, result.count);
  }

  addEventListener('message', (e) => {
    const m = e.data;
    if (!m || typeof m !== 'object') return;
    if (m.question) {
      if (m.question.n === 1) marks = [];
      [q, verdict, result, answered] = [m.question, null, null, false]; drawQuestion(); show();
    } else if (m.verdict && q) {
      verdict = m.verdict; marks[q.n - 1] = verdict.right === verdict.chosen; drawVerdict();
    } else if (m.result) {
      [result, q] = [m.result, null]; drawResult(); show();
    } else if (m.close) hide();
  });
  addEventListener('keydown', (e) => {
    if (!open || e.repeat) return;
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
