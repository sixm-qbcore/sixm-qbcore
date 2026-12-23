// The square and the list. client.luau says what to show; only what a pointer does is sent back.
'use strict';

// Letters other than Latin have no slanted capitals: `script` writes them upright, in the system's own type.
// Not among the core's pictures.
const MORE = { search: 'M10 2.5a7.5 7.5 0 1 1 0 15a7.5 7.5 0 0 1 0-15zM10 5.3a4.7 4.7 0 1 0 0 9.4a4.7 4.7 0 0 0 0-9.4zM17 14.9l5 5l-2.1 2.1l-5-5z' };
const post = (name, body) => fetch(`https://${window.GetParentResourceName?.() ?? location.hostname}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }).catch(() => {});
const focus = document.getElementById('focus');
const things = document.getElementById('things');
let now; // {el, rows, at, list, about, data}

function el(tag, cls, text) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) {
    e.textContent = text;
    e.dir = 'auto';
    if (/[^\u0000-\u024f\u1e00-\u20cf]/.test(text)) e.classList.add('script');
  }
  return e;
}

function icon(name) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  const path = document.createElementNS('http://www.w3.org/2000/svg', 'path');
  svg.setAttribute('viewBox', '0 0 24 24');
  svg.setAttribute('aria-hidden', 'true');
  path.setAttribute('d', Object.hasOwn(MORE, name) ? MORE[name] : Object.hasOwn(ICONS, name) ? ICONS[name] : ICONS.right);
  path.setAttribute('fill-rule', 'evenodd');
  svg.append(path);
  return svg;
}

// The list that is there goes, faster than it came.
function leave() {
  focus.classList.remove('answers');
  if (!now) return;
  const old = now.el;
  now = undefined;
  if (Motion.reduced()) return old.remove();
  old.classList.add('leaving');
  old.addEventListener('animationend', (e) => { if (e.target === old) old.remove(); });
  setTimeout(() => old.remove(), 300); // if animationend never comes
}

function choose(at) {
  if (!now?.rows[at - 1]) return;
  now.at = at;
  now.rows.forEach((r, i) => r.classList.toggle('on', i === at - 1));
  now.about.textContent = now.data[at - 1].off ?? now.data[at - 1].description ?? '';
  Motion.select(now.list, now.rows[at - 1]);
}

function show({ title, rows, at, serial }) {
  // One thing at a time: what was still leaving goes at once.
  things.querySelectorAll('.leaving').forEach((e) => e.remove());
  now?.el.remove();
  const box = el('section', 'thing' + (rows.length > 6 ? ' many' : ''));
  const plate = el('h1', 'display plate');
  const name = el('span', '', title);
  plate.append(name);
  plate.classList.toggle('script', name.classList.contains('script'));
  const list = el('div', 'rows');
  list.append(el('i', 'm-select'));
  const lines = rows.map((r, i) => {
    const line = Motion.item(el('div', r.off ? 'row off' : 'row'), i);
    if (r.off) line.setAttribute('aria-disabled', 'true');
    line.onpointerenter = () => { if (now?.serial === serial && now.at !== i + 1) { choose(i + 1); post('over', { serial, at: i + 1 }); } };
    line.onclick = () => post('choose', { serial, at: i + 1 });
    line.append(icon(r.icon), el('span', '', r.label));
    if (i < 9) line.append(el('b', 'kbd', i + 1));
    return line;
  });
  list.append(...lines);
  const about = el('p', 'about', '');
  box.append(plate, list, about);
  things.append(box);
  now = { el: box, rows: lines, list, about, data: rows, serial };
  focus.classList.add('answers');
  choose(at || 1);
}

// The letters are there before the first list, and the mark stands right when they or the screen change its lines.
const again = () => now && choose(now.at);
for (const f of ['italic 700 16px "Barlow Condensed"', 'italic 800 16px "Barlow Condensed"', '400 16px Barlow']) document.fonts.load(f).then(again, () => {});
document.fonts.addEventListener('loadingdone', again);
addEventListener('resize', again);

// A press beside the list sends it away.
addEventListener('pointerdown', (e) => { if (e.button === 0 && focus.classList.contains('pointer') && !e.target.closest?.('.thing')) post('aside', {}); });
addEventListener('contextmenu', (e) => e.preventDefault());

addEventListener('message', ({ data: m }) => {
  if (m?.action === 'open') {
    document.documentElement.lang = /^[a-z]{2,3}(-\w+)*$/i.test(m.lang) ? m.lang : 'en';
    document.documentElement.dir = m.dir === 'rtl' ? 'rtl' : 'ltr';
    Motion.open();
  } else if (m?.action === 'list') {
    // An empty table of Luau comes as {}.
    if (Array.isArray(m.rows) && m.rows.length) show(m); else leave();
  } else if (m?.action === 'at') choose(m.at);
  else if (m?.action === 'picked') now?.rows[m.at - 1]?.classList.add('picked');
  else if (m?.action === 'refused') {
    choose(m.at);
    const line = now?.rows[m.at - 1];
    line?.classList.remove('m-item'); // or its entrance would play again
    Motion.flash(line, 'm-error');
  }
  else if (m?.action === 'pointer') focus.classList.toggle('pointer', m.on === true);
  else if (m?.action === 'close') { leave(); Motion.close(); }
});
