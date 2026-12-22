// LeonidaMP Staff (resource: leonidamp_staff, Roleplay)
// Modified by LeonidaMP on 2026-12-22: the page's layout, markup and motion rebuilt. Licence and credits: LICENSE.txt, NOTICE.txt.
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => Array.from(el.querySelectorAll(s));
const esc = v => String(v == null ? '' : v).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const S = { open: false, data: null, perms: {}, tab: 'dash', sel: null, detailTab: 'warnings', tools: {}, badges: { reports: 0 }, cache: {}, load: null };
const can = p => !!S.perms[p];

// Luau sends an empty list as {} in JSON. An empty {} reads the same as [] for every use here,
// so turn them all into [] (.map, .length and .forEach then work).
function lists(v) {
  if (Array.isArray(v)) return v.map(lists);
  if (v && typeof v === 'object') {
    const keys = Object.keys(v);
    if (keys.length === 0) return [];
    for (const k of keys) v[k] = lists(v[k]);
  }
  return v;
}
async function post(path, body) {
  try {
    const r = await fetch(`/${path}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) });
    return lists(await r.json());
  } catch (e) { return { ok: false, message: 'No answer from the game.' }; }
}
const call = (name, args) => post('call', { name, args });
const tool = (name, args) => post('tool', { name, args });
async function run(promise, okToast = true) {
  const r = await promise;
  if (r && r.message && (okToast || !r.ok)) toast(r.message, r.ok ? 'success' : 'error');
  return r || { ok: false };
}
const rowsOf = r => (Array.isArray(r.data) ? r.data : []);

// ── drawing in place ──
// paint() makes `box` look like `html` and keeps every node that is still the same: what is typed, hovered, focused
// or scrolled stays. data-k names a row; data-keep is left alone once it is there.
function same(a, b) {
  if (a.nodeType !== 1) { if (a.data !== b.data) a.data = b.data; return; }
  if (b.hasAttribute('data-keep')) return;
  for (const { name, value } of [...b.attributes]) if (name !== 'class' && a.getAttribute(name) !== value) a.setAttribute(name, value);
  for (const { name } of [...a.attributes]) if (!['class', 'style'].includes(name) && !b.hasAttribute(name)) a.removeAttribute(name);
  const cls = (b.getAttribute('class') || '') + (a.classList.contains('m-item') ? ' m-item' : '');
  if ((a.getAttribute('class') || '') !== cls) a.setAttribute('class', cls);
  if (!b.hasAttribute('data-count')) kids(a, b);
}
function kids(a, b) {
  const old = new Map(), now = new Set(Array.from(b.children, n => n.dataset.k));
  // What is gone goes first: a row that only moves up need not be moved, and keeps the focus.
  for (const n of [...a.children]) if (n.dataset.k) { if (now.has(n.dataset.k)) old.set(n.dataset.k, n); else n.remove(); }
  let at = a.firstChild;
  for (const n of [...b.childNodes]) {
    const k = n.nodeType === 1 ? n.getAttribute('data-k') : null;
    const m = k ? old.get(k) : at && !(at.nodeType === 1 && at.dataset.k) ? at : null;
    if (m && m.nodeName === n.nodeName) {
      if (m === at) at = at.nextSibling; else a.insertBefore(m, at);
      same(m, n);
    } else a.insertBefore(n, at);
  }
  while (at) { const n = at; at = at.nextSibling; n.remove(); }
}
function paint(box, html, enter) {
  const t = document.createElement('template');
  t.innerHTML = html;
  kids(box, t.content);
  $$('[data-count]', box).forEach(el => Motion.count(el, Number(el.dataset.count) || 0, n => (el.dataset.pre || '') + n.toLocaleString()));
  $$('[data-bar]', box).forEach(el => Motion.bar(el, Number(el.dataset.bar) || 0));
  if (enter) $$(':scope > :not(.m-select)', box).forEach(Motion.item);
}
// One mark for each list of tabs or rows: it slides to what is chosen. stay: without scrolling there.
function mark(box, on, stay) {
  const m = box && $(':scope > .m-select, :scope > .slide', box);
  if (!m) return;
  const first = !m.dataset.set;
  m.hidden = !on;
  if (!on) { delete m.dataset.set; return; }
  m.dataset.set = '1';
  m.classList.toggle('still', first);
  if (m.matches('.slide')) { m.style.setProperty('--w', on.offsetWidth); m.style.setProperty('--x', on.offsetLeft + 'px'); }
  else if (stay) { m.style.setProperty('--row-h', on.offsetHeight + 'px'); m.style.setProperty('--sel-y', on.offsetTop + 'px'); } else Motion.select(box, on);
  if (first) requestAnimationFrame(() => m.classList.remove('still'));
}
addEventListener('resize', () => requestAnimationFrame(() => $$('[data-marks]').forEach(b => mark(b, $(':scope > .on', b)))));
const pick = (box, on) => { $$(':scope > .on', box).forEach(x => x.classList.toggle('on', x === on)); if (on) on.classList.add('on'); mark(box, on); };

// The kit's Motion plays the first .ui-root of a page; this page has two.
function play(el, how) {
  const rest = $$('.ui-root').filter(x => x !== el);
  rest.forEach(x => x.classList.remove('ui-root'));
  how();
  rest.forEach(x => x.classList.add('ui-root'));
}
function leave(el) {
  if (!el || el.classList.contains('is-leaving')) return;
  if (Motion.reduced()) return el.remove();
  el.classList.add('is-leaving');
  el.addEventListener('animationend', e => { if (e.target === el) el.remove(); });
  setTimeout(() => el.remove(), 300);
}

// ── what stands in for a list ──
const empty = (text, icon) => `<div class="empty">${icon ? ic(icon) : ''}<p>${esc(text)}</p></div>`;
const wait = n => `<div class="skel" role="status" aria-label="Loading">${'<i></i>'.repeat(n)}</div>`;
const failed = r => `<div class="empty is-bad" role="alert">${ic('triangle-exclamation')}<p>${esc((r && r.message) || 'No answer from the game.')}</p><button class="btn btn-ghost sm" data-act="refresh">${ic('rotate')}Refresh</button></div>`;

// ── time helpers ──
const ago = t => { if (!t) return ''; const s = Math.max(0, Math.floor(Date.now() / 1000 - t)); if (s < 60) return 'just now'; if (s < 3600) return Math.floor(s / 60) + 'm ago'; if (s < 86400) return Math.floor(s / 3600) + 'h ago'; return Math.floor(s / 86400) + 'd ago'; };
const dur = s => { s = Math.max(0, s | 0); const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60); return d ? `${d}d ${h}h` : h ? `${h}h ${m}m` : `${m}m`; };
const when = t => { const d = new Date(t * 1000); return d.toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) + ' ' + d.toLocaleTimeString(undefined, { hour: '2-digit', minute: '2-digit' }); };
const hoursLabel = h => { if (h === 0) return 'Permanent'; if (h === 168) return '1 week'; if (h % 24 === 0) { const d = h / 24; return d + (d === 1 ? ' day' : ' days'); } return h + (h === 1 ? ' hour' : ' hours'); };

// ── layout ──
const NAV = [
  { id: 'dash', icon: 'gauge-high', label: 'Overview', perm: 'panel', sec: 'Monitor' },
  { id: 'players', icon: 'users', label: 'Players', perm: 'players.view', sec: 'Monitor' },
  { id: 'reports', icon: 'flag', label: 'Reports', perm: 'reports.handle', sec: 'Monitor', badge: 'reports' },
  { id: 'bans', icon: 'gavel', label: 'Bans', perm: 'bans.view', sec: 'Enforce' },
  { id: 'audit', icon: 'magnifying-glass-dollar', label: 'Economy', perm: 'audit.view', sec: 'Enforce' },
  { id: 'tools', icon: 'wand-magic-sparkles', label: 'Tools', any: ['tools.noclip', 'tools.godmode', 'tools.teleport', 'tools.vehicles', 'server.cleanup', 'server.announce'], sec: 'System' },
  { id: 'server', icon: 'server', label: 'Server', any: ['server.resources', 'server.world', 'server.bringall'], sec: 'System' },
  { id: 'logs', icon: 'clock-rotate-left', label: 'Logs', perm: 'logs.view', sec: 'System' },
  { id: 'access', icon: 'key', label: 'Access', perm: 'access.manage', sec: 'System' },
];
const TITLES = { dash: ['Overview', 'Live state of the city'], reports: ['Reports', 'What players sent staff'], players: ['Players', 'Everyone online right now'], bans: ['Bans', 'Active and past bans'], tools: ['Tools', 'Your staff tools and server actions'], server: ['Server', 'Resources, the world and events'], logs: ['Logs', 'Every staff action, newest first'], audit: ['Economy', 'Money movements of a player'], access: ['Access', 'LeonidaMP staff groups and what they can do'] };
// A look is a place for the pages and one of the kit's two themes. mono: no red but for danger.
const THEMES = [
  { id: 'crimson', name: 'Crimson', sub: 'Icon rail, red accent', theme: 'dark' },
  { id: 'command', name: 'Light', sub: 'Top navigation', theme: 'light' },
  { id: 'mono', name: 'Mono', sub: 'Dark sidebar', theme: 'dark' },
];
const look = id => THEMES.find(x => x.id === id);
const saved = () => { try { return look(localStorage.getItem('lmstaff.theme')); } catch (e) {} };
const getTheme = () => (saved() || look(S.data && S.data.theme) || THEMES[0]).id;
function applyTheme(t) {
  const html = document.documentElement;
  html.dataset.look = t;
  // config.luau may also say "auto": the player's own system decides between dark and light.
  html.dataset.theme = !saved() && S.data && S.data.theme === 'auto' ? 'auto' : look(t).theme;
}
const navAllowed = n => (n.any ? n.any.some(can) : can(n.perm));
const badgeHtml = n => n.badge && S.badges[n.badge] ? `<span class="badge">${S.badges[n.badge]}</span>` : '';
const lockup = size => `<div class="lockup">${LMSTAFF_MARK(size)}<div><b>${LMSTAFF_WORD}</b><small>${LMSTAFF_SUB}</small></div></div>`;
const iconbtn = (act, tip, icon) => `<button class="btn btn-ghost iconbtn" data-act="${act}" data-tip="${tip}" aria-label="${tip}">${ic(icon)}</button>`;
function shell() {
  const me = S.data.me, t = getTheme(), items = NAV.filter(navAllowed), T = TITLES[S.tab];
  const btn = n => `<button class="tn m-item ${S.tab === n.id ? 'on' : ''}" data-nav="${n.id}" ${S.tab === n.id ? 'aria-current="page"' : ''}>${ic(n.icon)}<span>${n.label}</span>${badgeHtml(n)}</button>`;
  const title = `<div class="title"><h1 class="plate display"><span id="pt">${T[0]}</span></h1><p id="ps">${T[1]}</p></div>`;
  const acts = `<div class="acts">${iconbtn('refresh', 'Refresh', 'rotate')}${iconbtn('theme', 'Panel theme', 'sliders')}${iconbtn('rp', 'LeonidaMP menus (places, blips, world)', 'layer-group')}
    <span class="status"><i class="dot-live"></i>Live</span>${iconbtn('close', 'Close (Esc)', 'xmark')}</div>`;
  const page = '<div class="page" id="page"></div>';
  if (t === 'command') return `<header class="top">${lockup(36)}<nav class="tnav" data-marks>${items.map(btn).join('')}<i class="slide"></i></nav></header><div class="sub">${title}${acts}</div>${page}`;
  let sec = '';
  const nav = items.map(n => { const head = t === 'mono' && n.sec !== sec ? `<div class="sec">${n.sec}</div>` : ''; sec = n.sec; return head + btn(n); }).join('');
  return `<aside class="rail">${lockup(40)}<nav data-marks>${nav}<i class="m-select"></i></nav>
      <div class="me" data-tip="${esc(me.name)} · ${esc(me.rank)}"><b class="av display">${esc((me.name || '?').slice(0, 1).toUpperCase())}</b><div><b>${esc(me.name)}</b><small>${esc(me.rank)} · ID ${me.id}</small></div></div></aside>
    <section class="main"><header class="top">${title}${acts}</header>${page}</section>`;
}
function render() {
  const p = $('#panel');
  applyTheme(getTheme());
  p.innerHTML = shell();
  $$('[data-nav]', p).forEach(b => b.onclick = () => go(b.dataset.nav));
  $('[data-act="close"]', p).onclick = close;
  $('[data-act="theme"]', p).onclick = themePicker;
  $('[data-act="rp"]', p).onclick = () => run(call('rp.menu'), false);
  p.onclick = e => { if (e.target.closest('[data-act="refresh"]')) go(S.tab); };
}
function themePicker() {
  const cur = getTheme();
  const el = modal({ title: 'Panel theme', wide: true, text: 'Saved for you on this PC. Every page works the same in each theme.', cancel: 'Done',
    body: `<div class="themes">${THEMES.map(x => `<button class="th ${x.id === cur ? 'on' : ''}" data-th="${x.id}"><span class="pv" data-theme="${x.theme}" data-pv="${x.id}"><i></i><i></i><i></i><i></i></span><b>${x.name}</b><small>${x.sub}</small></button>`).join('')}</div>` });
  $$('[data-th]', el).forEach(b => b.onclick = () => { try { localStorage.setItem('lmstaff.theme', b.dataset.th); } catch (e) {} pick(b.parentNode, b); render(); go(S.tab); });
}
function refreshNav() {
  NAV.filter(n => n.badge).forEach(n => {
    const b = $(`#panel [data-nav="${n.id}"]`), old = b && $('.badge', b);
    if (!b || (old ? old.textContent : '') === String(S.badges[n.badge] || '')) return;
    if (old) old.remove();
    b.insertAdjacentHTML('beforeend', badgeHtml(n));
    Motion.flash($('.badge', b), 'm-bump');
  });
}

// A view draws its frame, then S.load() fills it. The page that is open is only filled again, in place; another one
// slides in from its side of the list. What comes after a page was left is dropped.
async function go(tab) {
  const page = $('#page');
  if (page.dataset.tab === tab && S.load) return S.load();
  const all = $$('#panel [data-nav]'), on = all.find(b => b.dataset.nav === tab), from = all.findIndex(b => b.dataset.nav === page.dataset.tab);
  all.forEach(b => b.removeAttribute('aria-current')); if (on) { on.setAttribute('aria-current', 'page'); pick(on.parentNode, on); }
  S.tab = tab; S.load = null;
  $('#pt').textContent = TITLES[tab][0]; $('#ps').textContent = TITLES[tab][1];
  const next = document.createElement('div');
  next.className = 'page' + (from < 0 ? '' : ' m-swap'); next.id = 'page'; next.dataset.tab = tab;
  next.style.setProperty('--dir', (all.indexOf(on) < from ? -1 : 1) * (document.dir === 'rtl' ? -1 : 1));
  next.innerHTML = wait(6);
  page.replaceWith(next);
  if (VIEWS[tab]) await VIEWS[tab](next);
}

// ── modals ──
const scrims = () => $$('#modal-root > .scrim:not(.is-leaving)');
function layers() { const all = scrims(); $('#stage').inert = all.length > 0; all.forEach((x, i) => { x.inert = i < all.length - 1; }); }
function modal({ title, icon = 'pen', text, fields = [], confirm = 'Confirm', danger = false, wide = false, body = '', onOk, cancel = 'Cancel' }) {
  const back = document.activeElement, el = document.createElement('div');
  el.className = 'scrim';
  el.innerHTML = `<div class="modal panel m-pop ${danger ? 'danger' : ''} ${wide ? 'wide' : ''}">
    <h2 class="plate display"><span>${esc(title)}</span></h2>${text ? `<p class="lead">${text}</p>` : ''}
    <div class="mbody">${fields.map(fieldHtml).join('')}${body}</div>
    <div class="foot"><button class="btn btn-ghost" data-m="cancel">${cancel}</button>${onOk ? `<button class="btn ${danger ? 'btn-accent' : 'btn-primary'}" data-m="ok">${ic(icon)}${confirm}</button>` : ''}</div></div>`;
  $('#modal-root').append(el);
  layers();
  const shut = el.shut = () => { leave(el); layers(); if (back && back.isConnected && S.open) back.focus({ preventScroll: true }); };
  el.onclick = e => { if (e.target === el) shut(); };
  $('[data-m="cancel"]', el).onclick = shut;
  $$('.chips[data-field]', el).forEach(oneOf);
  const ok = $('[data-m="ok"]', el);
  if (ok) ok.onclick = async () => {
    const v = {};
    fields.forEach(f => {
      if (f.type === 'chips') { const on = $(`.chips[data-field="${f.key}"] .chip.on`, el); v[f.key] = on ? on.dataset.v : null; }
      else { const inp = $(`[data-field="${f.key}"]`, el); v[f.key] = inp ? inp.value : null; }
    });
    ok.disabled = true;
    const keep = await onOk(v, el);
    ok.disabled = false;
    if (keep !== true) shut(); else Motion.flash($('.chips', el), 'm-error');
  };
  const first = $('input, textarea, select', el) || ok || $('.btn', el);
  setTimeout(() => { if (el.isConnected) first.focus(); }, 30);
  return el;
}
const oneOf = box => $$('.chip', box).forEach(ch => ch.onclick = () => pick(box, ch));
// What can't be taken back is asked for once more, in the button's own words.
const sure = (label, icon, onOk, text) => modal({ title: label + '?', icon, danger: true, text, confirm: label, onOk });
function fieldHtml(f) {
  const lab = f.label ? `<label class="label">${esc(f.label)}</label>` : '';
  const is = `data-field="${f.key}" aria-label="${esc(f.label || f.placeholder || f.key)}"`;
  if (f.type === 'textarea') return lab + `<textarea class="input" ${is} maxlength="${f.max || 300}" placeholder="${esc(f.placeholder || '')}">${esc(f.value || '')}</textarea>`;
  if (f.type === 'select') return lab + `<select class="input" ${is}>${(f.options || []).map(o => `<option value="${esc(o.v)}" ${String(o.v) === String(f.value) ? 'selected' : ''}>${esc(o.l)}</option>`).join('')}</select>`;
  if (f.type === 'chips') return lab + `<div class="chips" data-field="${f.key}">${(f.options || []).map(o => `<button class="chip ${String(o.v) === String(f.value) ? 'on' : ''}" data-v="${esc(o.v)}">${esc(o.l)}</button>`).join('')}</div>`;
  return lab + `<input class="input" ${is} type="${f.type || 'text'}" value="${esc(f.value == null ? '' : f.value)}" placeholder="${esc(f.placeholder || '')}" ${f.min != null ? `min="${f.min}"` : ''} ${f.max != null ? `max="${f.max}"` : ''} maxlength="${f.maxlength || 200}">`;
}
const durationOptions = () => (S.data.durations || []).map(h => ({ v: h, l: hoursLabel(h) })).concat(can('bans.perm') ? [{ v: 0, l: 'Permanent' }] : []);

// ── parts of pages ──
const VIEWS = {};
const pill = (text, tone = '', tip = '') => `<span class="pill ${tone}" ${tip ? `data-tip="${esc(tip)}"` : ''}>${text}</span>`;
const search = (id, hint) => `<label class="search">${ic('magnifying-glass')}<input class="input" id="${id}" placeholder="${hint}" aria-label="${hint}"></label>`;
const block = (icon, title, body, aside = '') => `<section class="box"><h3>${ic(icon)}${title}${aside === '' ? '' : `<span class="aside">${aside}</span>`}</h3>${body}</section>`;
const act = (attr, icon, label, cls = '', tip = '') => `<button class="btn act ${cls === 'danger' ? 'btn-danger' : 'btn-ghost'} ${cls}" ${attr} ${tip ? `data-tip="${esc(tip)}"` : ''}>${ic(icon)}${label}</button>`;
const logRow = e => `<div class="row"><div class="grow"><b>${esc(e.actor)} <span>${esc(e.action)}</span>${e.target ? ' ' + esc(e.target) : ''}</b>${e.detail ? `<small>${esc(e.detail)}</small>` : ''}</div><time>${ago(e.t)}</time></div>`;
const staffList = (r, d) => block('user-shield', 'Staff online', `<div class="rows">${r.ok ? (d.staff || []).map(s => `<div class="row" data-k="${s.id}"><span class="no">${s.id}</span><div class="grow"><b>${esc(s.name)}</b></div><small>${esc(s.rank || '')}</small></div>`).join('') || empty('No staff online') : failed(r)}</div>`, (d.staff || []).length);
const recent = (r, d) => block('clock-rotate-left', 'Recent staff actions', `<div class="rows">${r.ok ? (d.logs || []).map(logRow).join('') || empty('Nothing yet') : failed(r)}</div>`);
const MARK = '<i class="m-select" data-k="mark" data-keep></i>';
// Rows that are pressed: the keyboard may do it too.
const press = on => `class="row press ${on ? 'on' : ''}" role="button" tabindex="0"`;
document.addEventListener('keydown', e => {
  const row = e.target;
  if (!row.matches || !row.matches('.row.press')) return;
  if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); row.click(); }
  const to = e.key === 'ArrowDown' ? row.nextElementSibling : e.key === 'ArrowUp' ? row.previousElementSibling : null;
  if (to && to.matches('.press')) { e.preventDefault(); to.focus(); }
});

// ── OVERVIEW ──
function chart(b) {
  const W = 690, H = 150, max = Math.max(4, ...b), y = v => (H - v / max * (H - 8)).toFixed(1);
  const line = b.map((v, i) => (i ? 'L' : 'M') + (i * W / (b.length - 1)).toFixed(1) + ' ' + y(v)).join('');
  return `<div class="chart" dir="ltr"><div class="ys"><span>${max}</span><span>0</span></div><svg viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" aria-hidden="true">${[1, .75, .5, .25].map(f => `<path class="gl" d="M0 ${y(f * max)}H${W}"/>`).join('')}<path class="area" d="${line}V${H}H0Z"/><path class="ln" d="${line}"/></svg>
    <div class="xs"><span>-23h</span><span>-17h</span><span>-11h</span><span>-5h</span><b>now</b></div></div>`;
}
function playerSeries(samples) {
  const now = Date.now() / 1000, b = new Array(24).fill(null);
  (samples || []).forEach(x => { const h = Math.floor((now - x.t) / 3600); if (h >= 0 && h < 24) b[23 - h] = Math.max(b[23 - h] || 0, x.n); });
  let last = 0; return b.map(v => (v == null ? last : (last = v)));
}
const count = n => `<span data-count="${Number(n) || 0}"></span>`;
VIEWS.dash = page => {
  let first = true;
  return (S.load = async () => {
    const r = await call('dash');
    if (!page.isConnected) return;
    const d = r.data || {}, staff = d.staff || [];
    if (!r.ok) { first = true; return paint(page, failed(r)); }
    paint(page, `<div class="kpis" data-k="k">
        <div class="kpi"><small>Players online</small><b class="display">${count(d.players)}<i>/ ${d.maxPlayers || 0}</i></b><div class="bar"><i data-bar="${(d.players || 0) / Math.max(1, d.maxPlayers || 1)}"></i></div></div>
        <div class="kpi"><small>Warnings · 24h</small><b class="display">${count(d.warnings)}</b><em class="${d.warnings ? 'warn' : ''}">${d.warnings ? 'Given today' : 'None today'}</em></div>
        <div class="kpi"><small>Active bans</small><b class="display">${count(d.bans)}</b><em>Linked identities</em></div>
        <div class="kpi"><small>Uptime</small><b class="display">${dur(d.uptime)}</b><em>${staff.length} staff online</em></div>
      </div>
      <div class="cols wide-first" data-k="c"><div class="stack">${block('chart', 'Players', chart(playerSeries(d.samples)), 'Last 24 hours')}${recent(r, d)}</div>
        <div class="stack"><section class="box city"><b class="display">${esc((S.data && S.data.serverName) || 'The city')} is live</b><small>LeonidaMP · ${esc((S.data && S.data.framework) || 'Roleplay')}<br>${d.players || 0} in the city right now</small></section>${staffList(r, d)}</div></div>`, first);
    first = false;
  })();
};

// ── REPORTS ──
// LeonidaMP Staff's own reports, or leonidamp_staff_reports's when it runs (the same list, chat and states here,
// plus a button for its full menu).
const RSTATE = { new: ['New', 'warn'], progress: ['In progress', 'info'], solved: ['Solved', 'ok'] };
const rpill = st => pill(...(RSTATE[st] || [esc(st), '']));
const chatHtml = chat => chat.map(m => m.from === 'system' ? `<div class="rsys">${esc(m.text)}</div>` : `<div class="rmsg ${m.from === 'staff' ? 'st' : ''}"><small>${esc(m.name)} · ${ago(m.at)}</small>${esc(m.text)}</div>`).join('');
const toEnd = (c, before) => { if (c && c.childElementCount !== before) c.scrollTop = c.scrollHeight; };
VIEWS.reports = page => {
  const R = S.rep = S.rep || { filter: 'active', sel: null, draft: '' };
  let first = true;
  page.classList.add('fixed');
  paint(page, `<div class="tools"><div class="chips">${[['active', 'Active'], ['solved', 'Solved'], ['all', 'All']].map(([k, l]) => `<button class="chip ${R.filter === k ? 'on' : ''}" data-rf="${k}">${l}</button>`).join('')}</div>
    <span class="grow"></span><span class="muted" id="rsrc"></span><button class="btn btn-ghost" id="rfull" hidden>${ic('up-right-from-square')}Open the full report menu</button></div>
    <div class="split"><div class="rows scroll" id="rlist" data-marks>${wait(6)}</div><div class="box rdet" id="rdet"></div></div>`);
  const det = $('#rdet', page), rows = $('#rlist', page);
  $$('[data-rf]', page).forEach(b => b.onclick = () => { R.filter = b.dataset.rf; R.sel = null; pick(b.parentNode, b); first = true; S.load(); });
  $('#rfull', page).onclick = () => run(call('reports.open'), false);
  const loadDetail = async () => {
    const id = R.sel;
    if (!id) { delete det.dataset.id; return paint(det, empty('Pick a report', 'flag')); }
    if (det.dataset.id !== String(id)) { det.dataset.id = id; det.replaceChildren(); paint(det, wait(4)); }
    const r = await call('reports.detail', { id });
    if (!page.isConnected || R.sel !== id) return;
    if (!r.ok) return paint(det, empty(r.message || 'Gone.', 'flag'));
    const d = r.data, by = d.by || {}, T = by.online ? { target: by.online } : null, was = $('#rchat', det), n = was ? was.childElementCount : -1;
    const answer = `Answer ${esc(by.name || 'them')}`;
    paint(det, `<div class="rhead"><div class="grow"><small>#${d.id} · ${ago(d.at)}</small><h2 class="display">${esc(d.title)}</h2></div>${rpill(d.state)}</div>
      <div class="who"><i class="dot ${by.online ? 'ok' : ''}"></i><b>${esc(by.name || '?')}</b><span class="muted">${by.online ? '#' + by.online : 'offline'}${d.staff ? ` · ${esc(d.staff)}` : ''}</span></div>
      <div class="btns">${['new', 'progress', 'solved'].filter(st => st !== d.state).map(st => act(`data-rs="${st}"`, st === 'solved' ? 'circle-check' : st === 'progress' ? 'hand' : 'rotate-left', st === 'progress' ? 'Take it' : st === 'solved' ? 'Solve' : 'Back to new')).join('')}</div>
      ${T ? `<div class="btns">${can('players.teleport') ? act('data-ra="players.goto"', 'person-walking-arrow-right', 'Go to') + act('data-ra="players.bring"', 'person-walking-arrow-loop-left', 'Bring') : ''}${can('players.revive') ? act('data-ra="players.heal"', 'bandage', 'Heal') + act('data-ra="players.revive"', 'heart-pulse', 'Revive') : ''}${can('players.view') ? act('data-rp', 'user', 'Player page') : ''}</div>` : ''}
      <div class="rchat" id="rchat">${chatHtml((d.chat || []).filter(m => !m.hidden)) || empty('No messages')}</div>
      ${d.state === 'solved' ? '' : `<div class="send"><input class="input" id="rmsg" placeholder="${answer}" aria-label="${answer}"><button class="btn btn-primary" id="rsend">${ic('paper-plane')}Send</button></div>`}`);
    toEnd($('#rchat', det), n);
    $$('[data-rs]', det).forEach(b => b.onclick = async () => { const x = await run(call('reports.state', { id: d.id, state: b.dataset.rs }), false); if (x.ok) go('reports'); });
    $$('[data-ra]', det).forEach(b => b.onclick = () => run(call(b.dataset.ra, T)));
    const pp = $('[data-rp]', det); if (pp) pp.onclick = () => { S.sel = by.online; go('players'); };
    const inp = $('#rmsg', det); if (!inp) return;
    const send = async () => { const t = inp.value.trim(); if (!t) return; const x = await run(call('reports.reply', { id: d.id, text: t }), false); if (x.ok) { R.draft = ''; loadDetail(); } };
    if (inp.value !== R.draft) inp.value = R.draft;
    inp.oninput = () => { R.draft = inp.value; }; inp.onkeydown = e => { if (e.key === 'Enter') send(); }; $('#rsend', det).onclick = send;
  };
  return (S.load = async () => {
    const r = await call('reports.list', { filter: R.filter });
    if (!page.isConnected) return;
    const list = (r.data && r.data.list) || [];
    if (r.data && r.data.ext) { $('#rsrc', page).textContent = 'From leonidamp_staff_reports'; $('#rfull', page).hidden = false; }
    if (!R.sel && list.length) R.sel = list[0].id;
    paint(rows, MARK + (list.map(x => `<div ${press(R.sel === x.id)} data-k="${x.id}" data-rid="${x.id}"><div class="grow"><b>#${x.id} · ${esc(x.title)}</b><small>${esc((x.by && x.by.name) || '?')} · ${ago(x.at)} · ${x.msgs || 0} msg${x.staff ? ' · ' + esc(x.staff) : ''}</small></div>${rpill(x.state)}</div>`).join('') || (r.ok ? empty('Nothing here', 'circle-check') : failed(r))), first);
    mark(rows, $('.row.on', rows), !first);
    first = false;
    $$('[data-rid]', rows).forEach(el => el.onclick = () => { if (R.sel !== +el.dataset.rid) R.draft = ''; R.sel = +el.dataset.rid; pick(rows, el); loadDetail(); });
    await loadDetail();
  })();
};

// ── PLAYERS' REPORT MENU (/staffreport, LeonidaMP Staff's own) ──
const PM = { open: false, cats: [], mine: [], cat: null, text: '', sel: null, reply: '' };
function pmDraw() {
  if (!PM.open) return;
  const box = $('#pmenu'), r = PM.mine.find(x => x.id === PM.sel), was = $('#pmchat'), n = was ? was.childElementCount : -1;
  paint(box, `<div class="pm panel m-pop"><header class="top"><div class="title"><h1 class="plate display"><span>Reports</span></h1><p>Tell staff what's going on</p></div><button class="btn btn-ghost iconbtn" id="pmx" aria-label="Esc">${ic('xmark')}</button></header>
    <div class="pmb"><div class="pmc">
      <h3>New report</h3><div class="chips">${PM.cats.map(c => `<button class="chip ${PM.cat === c ? 'on' : ''}" data-pc="${esc(c)}">${esc(c)}</button>`).join('')}</div>
      <textarea class="input" id="pmt" aria-label="New report" placeholder="What happened, where and who. Where you stand is sent with it."></textarea>
      <button class="btn btn-primary" id="pms">${ic('paper-plane')}Send report</button>
      <h3>My reports</h3><div class="rows" data-marks>${MARK}${PM.mine.map(x => `<div ${press(PM.sel === x.id)} data-k="${x.id}" data-pr="${x.id}"><div class="grow"><b>#${x.id} · ${esc(x.title)}</b><small>${ago(x.at)}${x.staff ? ' · ' + esc(x.staff) : ''}</small></div>${rpill(x.state)}</div>`).join('') || empty('None yet')}</div>
    </div><div class="pmc">${r ? `<h3>#${r.id} · ${esc(r.title)}</h3><div class="rchat" id="pmchat">${chatHtml(r.chat || [])}</div>
      ${r.state === 'solved' ? '<p class="muted">Solved. Make a new report if you need more help.</p>' : '<div class="send"><input class="input" id="pmr" aria-label="Add something for staff" placeholder="Add something for staff"><button class="btn btn-ghost" id="pmrs">Send</button></div>'}` : empty('Your reports and staff answers show here', 'flag')}</div></div></div>`);
  const text = $('#pmt'), rr = $('#pmr');
  if (text.value !== PM.text) text.value = PM.text;
  $('#pmx').onclick = pmClose;
  $$('[data-pc]', box).forEach(b => b.onclick = () => { PM.cat = b.dataset.pc; pmDraw(); });
  $$('[data-pr]', box).forEach(b => b.onclick = () => { PM.sel = +b.dataset.pr; pmDraw(); });
  text.oninput = () => { PM.text = text.value; };
  $('#pms').onclick = async () => { const x = await post('p', { op: 'create', args: { cat: PM.cat, text: PM.text } }); toast(x.message || (x.ok ? 'Sent.' : 'Not sent.'), x.ok ? 'success' : 'error'); if (x.ok) { PM.text = ''; PM.sel = null; pmDraw(); } else Motion.flash($('#pmt'), 'm-error'); };
  if (rr) {
    if (rr.value !== PM.reply) rr.value = PM.reply;
    const send = async () => { const x = await post('p', { op: 'reply', args: { id: r.id, text: PM.reply } }); if (x.ok) PM.reply = rr.value = ''; else toast(x.message || 'Not sent.', 'error'); };
    rr.oninput = () => { PM.reply = rr.value; }; rr.onkeydown = e => { if (e.key === 'Enter') send(); }; $('#pmrs').onclick = send;
  }
  toEnd($('#pmchat'), n);
  mark($('[data-marks]', box), $('.row.on', box));
}
function pmClose() {
  if (!PM.open) return;
  PM.open = false; post('pclose');
  play($('#pmenu'), () => Motion.close(() => { if (!PM.open) $('#pmenu').replaceChildren(); }));
}
document.addEventListener('keydown', e => { if (e.key === 'Escape' && PM.open && !S.open) pmClose(); });

// ── TOOLS ──
const showTools = () => $$('#page [data-toggle]').forEach(b => { const on = !!S.tools[b.dataset.toggle]; b.classList.toggle('on', on); b.setAttribute('aria-pressed', on); });
VIEWS.tools = page => {
  const T = (id, icon, label, sub, perm) => can(perm) ? `<button class="toggle" data-toggle="${id}">${ic(icon)}<span class="grow"><b>${label}</b><small>${sub}</small></span><i class="sw"></i></button>` : '';
  const q = (id, icon, label, tip, cls) => act(`data-q="${id}"`, icon, label, cls, tip);
  paint(page, `<div class="cols three">
    ${block('wand-magic-sparkles', 'Your tools', `<p class="lead">Only you are affected. God mode tells the server's god-mode check to leave you alone.</p>
      <div class="toggles">${T('noclip', 'feather', 'Noclip', 'Fly through walls', 'tools.noclip')}${T('godmode', 'heart-pulse', 'God mode', 'Cannot be hurt', 'tools.godmode')}</div>
      <div class="btns">${can('tools.teleport') ? q('waypoint', 'location-crosshairs', 'To waypoint', 'Teleport to the waypoint on your map') + q('coords', 'map-pin', 'To coords', 'Teleport to exact coordinates') + q('back', 'rotate-left', 'Back', 'Go back to where you were before your last goto') : ''}
        ${q('myCoords', 'copy', 'Copy my coords', 'Copy your position as vector3 / vector4')}${can('players.revive') ? q('reviveMe', 'kit-medical', 'Revive me') : ''}</div>`)}
    ${can('server.cleanup') ? block('broom', 'Clear vehicles', `<p class="lead">Takes away empty cars around you: the city's traffic and parked cars, and spawned ones. Owned cars go back to their garage.</p>
      <span class="label">How far</span><div class="chips" id="cr">${(S.data.radii || [25, 50, 100, 250, 500]).map(x => `<button class="chip ${x === 50 ? 'on' : ''}" data-v="${x}">${x} m</button>`).join('')}</div>
      <button class="btn btn-primary full" id="clean">${ic('broom')}Clear</button>`) : ''}
    <div class="stack">
      ${can('tools.vehicles') ? block('car-side', 'Vehicle', `<div class="send"><input class="input" id="vmodel" aria-label="Vehicle" placeholder="Model, e.g. thrax or maverick"><button class="btn btn-primary" id="vspawn">Spawn</button></div>
        <div class="btns">${q('fixVehicle', 'screwdriver-wrench', 'Repair')}${q('deleteVehicle', 'trash', 'Delete', '', 'danger')}</div>`) : ''}
      ${can('server.announce') ? block('bullhorn', 'Announcement', '<textarea class="input" id="ann" maxlength="300" aria-label="Announcement" placeholder="Shown to everyone at the top of the screen"></textarea><button class="btn btn-ghost full" id="annsend">Send to everyone</button>') : ''}
    </div></div>
    <h2 class="sect">Team</h2><div class="cols two" id="team">${block('user-shield', 'Staff online', wait(2))}${block('clock-rotate-left', 'Recent staff actions', wait(2))}</div>`, true);
  showTools();
  $$('[data-toggle]', page).forEach(b => b.onclick = async () => { const r = await tool('toggle', { tool: b.dataset.toggle }); if (r && r.ok && r.data) { S.tools[b.dataset.toggle] = r.data.on; showTools(); } else if (r && r.message) toast(r.message, 'error'); });
  $$('[data-q]', page).forEach(b => b.onclick = () => quick(b.dataset.q));
  const g = $('#cr', page), clean = $('#clean', page);
  if (g) oneOf(g);
  if (clean) clean.onclick = () => {
    const chosen = $('.chip.on', g); if (!chosen) return Motion.flash(g, 'm-error');
    const radius = +chosen.dataset.v;
    const go2 = async () => { clean.disabled = true; await run(tool('cleanup', { radius })); clean.disabled = false; };
    if (radius >= 250) modal({ title: `Clear every car within ${radius} m?`, icon: 'broom', danger: true, text: 'Empty cars only. People sitting in a car keep it.', confirm: 'Clear', onOk: go2 });
    else go2();
  };
  const vs = $('#vspawn', page); if (vs) { const m = $('#vmodel', page); const f = () => m.value.trim() ? run(tool('spawnVehicle', { model: m.value.trim() })) : Motion.flash(m, 'm-error'); vs.onclick = f; m.onkeydown = e => { if (e.key === 'Enter') f(); }; }
  const an = $('#annsend', page); if (an) an.onclick = async () => { const t = $('#ann', page); if (t.value.trim().length < 3) { Motion.flash(t, 'm-error'); return toast('Write the announcement first.', 'error'); } const r = await run(call('server.announce', { text: t.value.trim() })); if (r.ok) t.value = ''; };
  return (S.load = async () => { const r = await call('dash'), d = r.data || {}; if (page.isConnected) paint($('#team', page), staffList(r, d) + recent(r, d)); })();
};
async function quick(q) {
  if (q === 'coords') return modal({ title: 'Teleport to coordinates', icon: 'map-pin', fields: [{ key: 'x', label: 'X', type: 'number' }, { key: 'y', label: 'Y', type: 'number' }, { key: 'z', label: 'Z', type: 'number' }], confirm: 'Teleport', onOk: v => run(tool('coords', v)) });
  if (q === 'myCoords') {
    const r = await tool('myCoords');
    if (!r.ok) return;
    const c = r.data, f = n => Number(n).toFixed(2);
    const line = (id, label, v) => `<label class="label" for="${id}">${label}</label><div class="send"><input class="input mono" readonly value="${v}" id="${id}"><button class="btn btn-ghost" data-copy="${id}">Copy</button></div>`;
    const el = modal({ title: 'Your position', body: line('cv3', 'vector3', `vector3(${f(c.x)}, ${f(c.y)}, ${f(c.z)})`) + line('cv4', 'vector4 (with heading)', `vector4(${f(c.x)}, ${f(c.y)}, ${f(c.z)}, ${f(c.h)})`), cancel: 'Done' });
    return $$('[data-copy]', el).forEach(b => b.onclick = () => copy($('#' + b.dataset.copy, el).value));
  }
  if (q === 'reviveMe') return run(call('players.revive', { target: S.data.me.id }));
  if (q === 'deleteVehicle') return sure('Delete', 'trash', () => run(tool(q)));
  return run(tool(q), true);
}
function copy(text) {
  const t = document.createElement('textarea'); t.value = text; ($$('#modal-root > .scrim').pop() || document.body).append(t); t.select();
  try { document.execCommand('copy'); toast('Copied.', 'success'); } catch (e) { toast('Copy did not work.', 'error'); }
  t.remove();
}

// ── PLAYERS ──
VIEWS.players = page => {
  let first = true;
  const pickOne = empty('Pick a player on the left', 'user');
  page.classList.add('fixed');
  paint(page, `<div class="split players"><div class="plist">${search('pq', 'Search name or ID')}<div class="rows scroll" id="plist" data-marks>${wait(9)}</div></div><div class="scroll" id="pdetail">${pickOne}</div></div>`);
  $('#pq', page).oninput = () => drawPlayerList();
  return (S.load = async () => {
    const r = await call('players.list');
    if (!page.isConnected) return;
    S.cache.players = r.ok ? rowsOf(r) : [];
    if (!r.ok) { first = true; return paint($('#plist', page), failed(r)); }
    drawPlayerList(first); first = false;
    if (S.sel && S.cache.players.find(p => p.id === S.sel)) return openPlayer(S.sel);
    delete $('#pdetail', page).dataset.id; paint($('#pdetail', page), pickOne);
  })();
};
function drawPlayerList(enter) {
  const rows = $('#plist'), q = $('#pq').value.toLowerCase().trim();
  const list = (S.cache.players || []).filter(p => !q || String(p.id) === q || p.name.toLowerCase().includes(q));
  paint(rows, MARK + (list.map(p => `<div ${press(S.sel === p.id)} data-k="${p.id}" data-p="${p.id}"><span class="no">${p.id}</span><div class="grow"><b>${esc(p.name)}</b><small>${esc(p.job || 'No job')} · ${p.ping} ms</small></div>
    ${p.frozen ? `<span class="state" data-tip="Frozen">${ic('snowflake')}</span>` : ''}${p.muted ? `<span class="state" data-tip="Muted">${ic('microphone-slash')}</span>` : ''}${p.warnings ? pill(p.warnings, 'warn', 'Warnings in the last 7 days') : ''}${p.rank ? pill(esc(p.rank), 'info') : ''}</div>`).join('') || empty('Nobody matches')), enter);
  $$('[data-p]', rows).forEach(el => el.onclick = () => openPlayer(+el.dataset.p));
  mark(rows, $('.row.on', rows), !enter);
}
async function openPlayer(id) {
  const box = $('#pdetail'), rows = $('#plist'), other = box.dataset.id !== String(id);
  S.sel = id;
  if (other) pick(rows, $(`[data-p="${id}"]`, rows));
  if (other) { box.dataset.id = id; box.scrollTop = 0; box.replaceChildren(); paint(box, wait(7)); }
  const r = await call('players.detail', { target: id });
  if (!box.isConnected || S.sel !== id) return;
  if (!r.ok) { delete box.dataset.id; return paint(box, empty(r.message || 'They left.', 'user-slash')); }
  const p = r.data; S.cache.detail = p;
  const lock = !p.canTarget && id !== S.data.me.id;
  const free = ['goto', 'spectate', 'note', 'message', 'revive', 'heal', 'money', 'item'];
  const A = (key, icon, label, perm, cls = '', tip = '') => can(perm) ? act(`data-a="${key}" ${lock && !free.includes(key) ? 'disabled' : ''}`, icon, label, cls, tip) : '';
  const group = (icon, name, inner) => inner.includes('<button') ? `<div class="group"><h4>${ic(icon)}${name}</h4><div class="btns">${inner}</div></div>` : '';
  const tabs = [['warnings', `Warnings (${p.warnings.length})`], ['notes', `Notes (${p.notes.length})`], p.rp && ['money', 'Money and items'], p.ids && ['ids', 'Identifiers']].filter(Boolean);
  if (!tabs.some(t => t[0] === S.detailTab)) S.detailTab = 'warnings';
  paint(box, `<div class="phead"><span class="no display">${p.id}</span><div class="grow"><h2 class="display">${esc(p.name)}</h2>
      ${p.account ? `<p class="muted">LeonidaMP name <b>${esc(p.account)}</b>${p.rp && p.rp.citizenid ? ` · citizen ID <b>${esc(p.rp.citizenid)}</b>` : ''}</p>` : ''}</div></div>
    <div class="pills">${p.rank ? pill(esc(p.rank), 'info') : ''}${pill(`${p.ping} ms`)}${p.rp ? pill(`${esc(p.rp.job)}${p.rp.gradeLabel ? ' · ' + esc(p.rp.gradeLabel) : ''}`) : ''}${p.frozen ? pill('Frozen', 'warn') : ''}${p.joined ? pill(`Joined ${ago(p.joined)}`) : ''}${p.bucket ? pill(`Bucket ${p.bucket}`, 'warn', 'Routing bucket (instance)') : ''}${lock ? pill('Your rank or above', 'bad') : ''}</div>
    <div class="groups">
      ${group('gavel', 'Moderate', A('message', 'comment', 'Message', 'players.message') + A('warn', 'triangle-exclamation', 'Warn', 'players.warn')
    + A('freeze', 'snowflake', p.frozen ? 'Unfreeze' : 'Freeze', 'players.freeze', p.frozen ? 'on' : '') + A('mute', 'microphone-slash', p.muted ? 'Unmute' : 'Mute', 'players.mute', p.muted ? 'on' : '')
    + A('slap', 'hand', 'Slap', 'players.slap') + A('kick', 'right-from-bracket', 'Kick', 'players.kick', 'danger') + (can('bans.temp') || can('bans.perm') ? A('ban', 'ban', 'Ban', 'bans.view', 'danger') : ''))}
      ${group('location-arrow', 'Move', A('goto', 'person-walking-arrow-right', 'Go to', 'players.teleport') + A('bring', 'person-walking-arrow-loop-left', 'Bring', 'players.teleport')
    + A('return', 'rotate-left', 'Send back', 'players.teleport', '', 'Return them to where they were before you brought them') + A('spectate', 'eye', 'Spectate', 'players.spectate', '', 'Watch them unseen. /spectate on its own stops it.'))}
      ${group('kit-medical', 'Care', A('revive', 'heart-pulse', 'Revive', 'players.revive') + A('heal', 'bandage', 'Heal', 'players.revive') + A('note', 'note-sticky', 'Add note', 'players.notes'))}
      ${p.rp ? group('id-card', 'Character', A('money', 'sack-dollar', 'Money', 'rp.money') + A('item', 'box', 'Items', 'rp.items') + A('job', 'briefcase', 'Set job', 'rp.job')) : ''}
      ${group('puzzle-piece', 'More', (p.extra || []).map(x => act(`data-x="${esc(x.key)}"`, String(x.icon || '').replace(/^fa-/, ''), esc(x.label))).join(''))}
    </div>
    <div class="tabs" data-marks>${tabs.map(t => `<button class="tab ${S.detailTab === t[0] ? 'on' : ''}" aria-selected="${S.detailTab === t[0]}" data-dt="${t[0]}">${t[1]}</button>`).join('')}<i class="slide" data-k="mark" data-keep></i></div>
    <div id="dt" data-keep data-k="dt"></div>`, other);
  $$('[data-dt]', box).forEach(b => b.onclick = () => { S.detailTab = b.dataset.dt; $$('[data-dt]', box).forEach(x => x.setAttribute('aria-selected', x === b)); pick(b.parentNode, b); drawDetailTab(); });
  $$('[data-a]', box).forEach(b => b.onclick = () => playerAction(b.dataset.a, p));
  $$('[data-x]', box).forEach(b => b.onclick = async () => { const r = await run(call('players.extra', { key: b.dataset.x, target: p.id })); if (r.ok && box.isConnected) openPlayer(p.id); });
  mark($('.tabs', box), $('.tab.on', box));
  drawDetailTab();
}
function drawDetailTab() {
  const p = S.cache.detail, el = $('#dt');
  if (!p || !el) return;
  const t = S.detailTab, rows = html => `<div class="rows">${html}</div>`;
  const row = (text, sub) => `<div class="row"><div class="grow"><b>${esc(text)}</b><small>${sub}</small></div></div>`;
  let html = '';
  if (t === 'warnings') html = p.warnings.length ? rows(p.warnings.map(w => row(w.reason, `By ${esc(w.by)} · ${ago(w.t)}`)).join('')) + (can('bans.edit') ? '<div class="foot"><button class="btn btn-danger" id="clw">Clear warnings</button></div>' : '') : empty('No warnings');
  if (t === 'notes') html = p.notes.length ? rows(p.notes.map(n => row(n.text, `${esc(n.by)} · ${ago(n.t)}`)).join('')) : empty('No notes. Staff notes stay with the player across sessions.');
  if (t === 'money' && p.rp) html = `<div class="cols two">${block('wallet', 'Accounts', rows(p.rp.accounts.map(a => `<div class="row"><span class="grow">${esc(a.label)}</span><b><span data-count="${Number(a.money) || 0}" data-pre="$"></span></b></div>`).join('')))}
    ${block('box', 'Inventory', rows(p.rp.items.map(i => `<div class="row"><span class="grow">${esc(i.label)}</span><b>${i.count}</b></div>`).join('') || empty('Empty')))}</div>`;
  if (t === 'ids') html = rows((p.ids || []).map(i => `<div class="row"><span class="grow mono">${esc(i)}</span><button class="btn btn-ghost sm" data-cp="${esc(i)}">Copy</button></div>`).join(''));
  paint(el, `<div class="m-swap" data-k="${t}">${html}</div>`);
  $$('[data-cp]', el).forEach(b => b.onclick = () => copy(b.dataset.cp));
  const clw = $('#clw', el); if (clw) clw.onclick = () => sure('Clear warnings', 'trash', async () => { const r = await run(call('players.clearWarnings', { target: p.id })); if (r.ok) openPlayer(p.id); });
}
async function playerAction(a, p) {
  const T = { target: p.id };
  const refresh = () => { if ($('#pdetail')) openPlayer(p.id); };
  const away = () => { S.sel = null; go('players'); };
  switch (a) {
    case 'message': return modal({ title: 'Message ' + p.name, icon: 'comment', text: 'Shown in the middle of their screen.', fields: [{ key: 'text', type: 'textarea', placeholder: 'Your message' }], confirm: 'Send', onOk: v => run(call('players.message', { ...T, text: v.text })) });
    case 'warn': return modal({ title: 'Warn ' + p.name, icon: 'triangle-exclamation', text: `They see it on screen. ${S.data.warnLimit} warnings in 7 days kicks them automatically.`, fields: [{ key: 'reason', type: 'textarea', placeholder: 'Reason' }], confirm: 'Warn', onOk: async v => { const r = await run(call('players.warn', { ...T, reason: v.reason })); if (r.ok) refresh(); } });
    case 'kick': return modal({ title: 'Kick ' + p.name, icon: 'right-from-bracket', danger: true, fields: [{ key: 'reason', type: 'textarea', placeholder: 'Reason (they will see this)' }], confirm: 'Kick', onOk: async v => { const r = await run(call('players.kick', { ...T, reason: v.reason })); if (r.ok) away(); } });
    case 'ban': return modal({ title: 'Ban ' + p.name, icon: 'ban', danger: true, text: 'Bans cover their LeonidaMP license and, when they sign in with it, their linked account.', fields: [{ key: 'reason', type: 'textarea', placeholder: 'Reason (shown when they try to join)' }, { key: 'hours', label: 'Length', type: 'chips', options: durationOptions(), value: 24 }], confirm: 'Ban', onOk: async v => { if (v.hours == null) { toast('Pick a length.', 'error'); return true; } const r = await run(call('bans.player', { ...T, reason: v.reason, hours: +v.hours })); if (r.ok) away(); } });
    case 'freeze': case 'mute': { const r = await run(call('players.' + a, T)); if (r.ok) refresh(); return; }
    case 'slap': case 'goto': case 'bring': case 'return': case 'revive': case 'heal': return run(call('players.' + a, T));
    case 'spectate': return run(tool('spectate', T), false);
    case 'note': return modal({ title: 'Note about ' + p.name, icon: 'note-sticky', text: 'Only staff see notes. They stay with this player.', fields: [{ key: 'text', type: 'textarea', placeholder: 'What happened' }], confirm: 'Save note', onOk: async v => { const r = await run(call('players.note', { ...T, text: v.text })); if (r.ok) { S.detailTab = 'notes'; refresh(); } } });
    case 'money': {
      const accts = (p.rp.accounts || []).map(x => ({ v: x.name, l: `${x.label} ($${Number(x.money).toLocaleString()})` }));
      return modal({ title: 'Money for ' + p.name, icon: 'sack-dollar', text: 'Whole dollars only. Cash and marked bills are items in their pockets, so they need room for them.', fields: [{ key: 'account', label: 'Account', type: 'select', options: accts }, { key: 'mode', label: 'Change', type: 'chips', value: 'add', options: [{ v: 'add', l: 'Add' }, { v: 'remove', l: 'Remove' }, { v: 'set', l: 'Set to' }] }, { key: 'amount', label: 'Amount', type: 'number', min: 0, placeholder: '0' }], confirm: 'Apply', onOk: async v => { const r = await run(call('rp.money', { ...T, account: v.account, mode: v.mode, amount: Math.floor(+v.amount) })); if (r.ok) { S.detailTab = 'money'; refresh(); } } });
    }
    case 'item': { const il = await call('rp.items'); const el = modal({ title: 'Items for ' + p.name, icon: 'box', body: `<datalist id="xitems">${(il.data || []).map(i => `<option value="${esc(i.name)}">${esc(i.label)}</option>`).join('')}</datalist>`, fields: [{ key: 'item', label: 'Item name', placeholder: 'Start typing, e.g. water' }, { key: 'count', label: 'Amount', type: 'number', min: 1, value: 1 }, { key: 'mode', label: 'Change', type: 'chips', value: 'add', options: [{ v: 'add', l: 'Give' }, { v: 'remove', l: 'Take' }] }], confirm: 'Apply', onOk: async v => { const r = await run(call('rp.item', { ...T, item: v.item.trim(), count: Math.floor(+v.count), mode: v.mode })); if (r.ok) { S.detailTab = 'money'; refresh(); } } });
      $('[data-field="item"]', el).setAttribute('list', 'xitems'); return; }
    case 'job': {
      const r = await call('rp.jobs'); const jobs = r.data || [];
      const el = modal({ title: 'Set job for ' + p.name, icon: 'briefcase', fields: [{ key: 'job', label: 'Job', type: 'select', value: p.rp.jobName, options: jobs.map(j => ({ v: j.name, l: j.label })) }, { key: 'grade', label: 'Rank', type: 'select', options: [] }], confirm: 'Set job', onOk: async v => { const x = await run(call('rp.job', { ...T, job: v.job, grade: +v.grade })); if (x.ok) refresh(); } });
      const js = $('[data-field="job"]', el), gs = $('[data-field="grade"]', el);
      const fill = () => { const j = jobs.find(x => x.name === js.value); gs.innerHTML = (j ? j.grades : []).map(g => `<option value="${g.grade}" ${js.value === p.rp.jobName && g.grade === p.rp.grade ? 'selected' : ''}>${g.grade} · ${esc(g.label)}</option>`).join(''); };
      js.onchange = fill; fill();
    }
  }
}

// ── BANS ──
const table = (cls, heads, rows) => `<table class="table ${cls}"><thead><tr>${heads.map(h => `<th>${h}</th>`).join('')}</tr></thead><tbody>${rows}</tbody></table>`;
VIEWS.bans = page => {
  page.classList.add('fixed');
  paint(page, `<div class="tools">${search('bq', 'Search name, reason, staff, ban ID or identifier')}<button class="chip" id="ball">Show expired</button><span class="grow"></span>${can('bans.offline') ? `<button class="btn btn-danger" id="boff">${ic('user-clock')}Ban someone offline</button>` : ''}</div><div class="scroll" id="blist">${wait(5)}</div>`);
  const out = $('#blist', page);
  let all = false, first = true, timer;
  const load = S.load = async () => {
    const r = await call('bans.list', { q: $('#bq', page).value.trim(), all });
    if (!page.isConnected) return;
    const list = rowsOf(r);
    paint(out, list.length ? table('bans', ['ID', 'Player', 'Reason', 'By', 'Expires', ''], list.map(b => `<tr data-k="${b.id}" class="${b.active ? '' : 'off'}">
      <td>${b.id}</td><td><b>${esc(b.name)}</b><small>${b.idCount} identifier${b.idCount === 1 ? '' : 's'}${b.source ? ' · ' + esc(b.source) : ''}</small></td>
      <td><div class="clip" data-tip="${esc(b.reason)}">${esc(b.reason)}</div></td><td>${esc(b.by)}<small>${ago(b.created)}</small></td>
      <td>${!b.active ? pill('Expired or lifted') : b.expires === 0 ? pill('Permanent', 'bad') : pill(when(b.expires), 'warn')}</td>
      <td class="do">${can('bans.edit') && b.active ? `<button class="btn btn-ghost sm" data-b="edit" data-id="${b.id}">Edit</button>` : ''}${can('bans.remove') && b.active ? `<button class="btn btn-ghost sm" data-b="lift" data-id="${b.id}" data-n="${esc(b.name)}">Unban</button>` : ''}</td></tr>`).join('')) : r.ok ? empty('No bans match', 'gavel') : failed(r));
    if (first) $$('tbody tr', out).forEach(Motion.item);
    first = false;
    $$('[data-b]', out).forEach(btn => btn.onclick = () => {
      const id = +btn.dataset.id, b = list.find(x => x.id === id);
      if (btn.dataset.b === 'lift') return modal({ title: 'Unban ' + btn.dataset.n + '?', icon: 'unlock', text: 'They can join again straight away. The ban stays in the list as lifted.', confirm: 'Unban', onOk: async () => { await run(call('bans.remove', { id })); load(); } });
      modal({ title: 'Edit ban #' + id, icon: 'pen', fields: [{ key: 'reason', label: 'Reason', type: 'textarea', value: b.reason }, { key: 'hours', label: 'New length from now (leave unselected to keep)', type: 'chips', options: durationOptions() }], confirm: 'Save', onOk: async v => { const args = { id, reason: v.reason }; if (v.hours != null) args.hours = +v.hours; await run(call('bans.edit', args)); load(); } });
    });
  };
  $('#bq', page).oninput = () => { clearTimeout(timer); timer = setTimeout(load, 250); };
  $('#ball', page).onclick = e => { all = !all; e.currentTarget.classList.toggle('on', all); load(); };
  const off = $('#boff', page); if (off) off.onclick = offlineBan;
  return load();
};
async function offlineBan() {
  const r = await call('players.offline'), list = rowsOf(r);
  const el = modal({ title: 'Ban someone who left', wide: true, text: 'Players seen recently. Pick one, then give a reason and length.', body: `${search('oq', 'Search name')}<div class="rows scroll" id="ol"></div>`, cancel: 'Close' });
  const draw = () => {
    const q = $('#oq', el).value.toLowerCase();
    paint($('#ol', el), list.filter(x => !q || (x.name || '').toLowerCase().includes(q)).map(x => `<div class="row" data-k="${esc(x.key)}"><div class="grow"><b>${esc(x.name)}</b><small>Last seen ${ago(x.seen)}</small></div><button class="btn btn-danger sm" data-key="${esc(x.key)}" data-n="${esc(x.name)}">Ban</button></div>`).join('') || (r.ok ? empty('Nobody matches') : empty(r.message, 'triangle-exclamation')));
    $$('[data-key]', el).forEach(b => b.onclick = () => modal({ title: 'Ban ' + b.dataset.n, icon: 'ban', danger: true, fields: [{ key: 'reason', type: 'textarea', placeholder: 'Reason' }, { key: 'hours', label: 'Length', type: 'chips', options: durationOptions(), value: 24 }], confirm: 'Ban', onOk: async v => { if (v.hours == null) { toast('Pick a length.', 'error'); return true; } const x = await run(call('bans.offline', { key: b.dataset.key, reason: v.reason, hours: +v.hours })); if (x.ok) { el.shut(); if (S.tab === 'bans') go('bans'); } } }));
  };
  $('#oq', el).oninput = draw; draw();
}

// ── SERVER ──
const WEATHERS = ['cycle', 'sunny', 'clear', 'clouds', 'overcast', 'fog', 'drizzle', 'rain', 'thunder', 'hurricane'];
VIEWS.server = page => {
  const res = can('server.resources'), world = can('server.world');
  paint(page, `<div class="cols wide-first">
    ${res ? block('cubes', 'Resources', `<p class="lead">Running resources. Stop and start take effect at once; restart reloads one without restarting the server.</p><div class="tools">${search('rq', 'Search resources')}<button class="chip" id="rstopped">Stopped only</button></div><div class="rows" id="rl">${wait(5)}</div>`) : `<div class="box">${empty('No resource access')}</div>`}
    <div class="stack">
      ${world ? block('clock', 'World', `<p class="lead">For everyone, until the server restarts.</p><div id="world">${wait(4)}</div>`) : ''}
      ${can('server.bringall') ? block('people-arrows', 'Bring everyone', '<p class="lead">Teleports every player below your rank to you. Use it for events.</p><button class="btn btn-danger full" id="ball2">Bring everyone</button>') : ''}
    </div></div>`, true);
  let list = [], stoppedOnly = false, bad = null;
  const draw = () => {
    const typed = $('#rq', page).value.trim(), q = typed.toLowerCase(), out = $('#rl', page);
    const b = (op, n, label, cls = 'btn-ghost') => `<button class="btn ${cls} sm" data-ro="${op}" data-n="${esc(n)}">${label}</button>`;
    paint(out, bad ? failed(bad) : list.filter(x => (!q || x.name.toLowerCase().includes(q)) && (!stoppedOnly || x.state !== 'started')).slice(0, 250).map(x => `<div class="row" data-k="${esc(x.name)}"><i class="dot ${x.state === 'started' ? 'ok' : ''}"></i><div class="grow"><b>${esc(x.name)}</b><small>${x.state === 'started' ? 'Running' : 'Stopped from the panel'}${x.protected ? ' · protected' : ''}</small></div>
      ${x.state === 'started' ? b('restart', x.name, 'Restart') + (x.protected ? '' : b('stop', x.name, 'Stop', 'btn-danger')) : b('start', x.name, 'Start', 'btn-primary')}</div>`).join('') + (typed && !list.some(x => x.name.toLowerCase() === q) ? `<div class="row"><i class="dot"></i><div class="grow"><b>${esc(typed)}</b><small>Not in the list: LeonidaMP lists only resources with commands</small></div>${b('restart', typed, 'Restart')}${b('start', typed, 'Start')}</div>` : '') || empty('Nothing matches'));
    $$('[data-ro]', out).forEach(b => b.onclick = () => {
      const op = b.dataset.ro, n = b.dataset.n;
      const doIt = async () => { const x = await run(call('server.resource', { name: n, op })); if (x.ok) { const it = list.find(i => i.name === n); if (it) it.state = op === 'stop' ? 'stopped' : 'started'; draw(); } };
      if (op === 'start') doIt(); else modal({ title: `${op === 'stop' ? 'Stop' : 'Restart'} ${n}?`, icon: 'cube', danger: op === 'stop', text: 'Players using it may lose what they were doing.', confirm: op === 'stop' ? 'Stop' : 'Restart', onOk: doIt });
    });
  };
  if (res) { $('#rq', page).oninput = draw; $('#rstopped', page).onclick = e => { stoppedOnly = !stoppedOnly; e.currentTarget.classList.toggle('on', stoppedOnly); draw(); }; }
  const ba = $('#ball2', page); if (ba) ba.onclick = () => modal({ title: 'Bring everyone to you?', icon: 'people-arrows', danger: true, confirm: 'Bring everyone', onOk: () => run(call('server.bringall')) });
  const loadRes = async () => { const r = await call('server.resources'); if (!page.isConnected) return; bad = r.ok ? null : r; list = rowsOf(r); draw(); };
  const loadWorld = async () => {
    const r = await call('server.world'), w = r.data || {}, out = $('#world', page);
    if (!page.isConnected) return;
    if (!r.ok) return paint(out, failed(r));
    const pad = n => String(n == null ? 0 : n).padStart(2, '0'), pc = v => Math.round((v == null ? 1 : v) * 100);
    const time = w.hour != null ? `${pad(w.hour)}:${pad(w.minute)}` : '12:00';
    const range = (id, label, v) => `<label class="label" for="${id}">${label} <span id="${id}v">${pc(v)}%</span></label><input type="range" min="0" max="100" value="${pc(v)}" id="${id}">`;
    paint(out, `<label class="label" for="wt">Time of day</label><div class="send"><input class="input" id="wt" type="time" value="${time}"><button class="btn btn-ghost" id="wts">Set</button></div>
      <span class="label">Weather</span><div class="chips" id="ww">${WEATHERS.map(x => `<button class="chip ${w.cycle && x === 'cycle' || (!w.cycle && w.weather === x) ? 'on' : ''}" data-v="${x}">${x === 'cycle' ? 'Changing' : x[0].toUpperCase() + x.slice(1)}</button>`).join('')}</div>
      ${range('wtr', 'Traffic', w.traffic)}${range('wp', 'People on foot', w.people)}`);
    $('#wt', out).value = time;
    $('#wts', out).onclick = () => run(call('server.world', { set: 'time', value: $('#wt', out).value }));
    $$('#ww .chip', out).forEach(c => c.onclick = async () => { const x = await run(call('server.world', { set: 'weather', value: c.dataset.v })); if (x.ok) pick(c.parentNode, c); });
    [['wtr', 'traffic'], ['wp', 'people']].forEach(([id, k]) => { const el = $('#' + id, out); el.value = pc(w[k]); el.oninput = () => { $(`#${id}v`, out).textContent = el.value + '%'; }; el.onchange = () => run(call('server.world', { set: k, value: el.value / 100 })); });
  };
  return (S.load = () => Promise.all([res && loadRes(), world && loadWorld()]))();
};

// ── LOGS ──
VIEWS.logs = page => {
  page.classList.add('fixed');
  paint(page, `<div class="tools">${search('lq', 'Search staff, player, action or detail')}</div><div class="rows scroll" id="ll">${wait(9)}</div>`);
  let timer, first = true;
  const load = S.load = async () => {
    const r = await call('logs.list', { q: $('#lq', page).value.trim() });
    if (!page.isConnected) return;
    paint($('#ll', page), r.ok ? rowsOf(r).map(e => `<div class="row log"><b>${esc(e.actor)}</b><span>${esc(e.action)}</span><b>${esc(e.target || '')}</b><small>${esc(e.detail || '')}</small><time>${when(e.t)}</time></div>`).join('') || empty('Nothing logged') : failed(r), first);
    first = false;
  };
  $('#lq', page).oninput = () => { clearTimeout(timer); timer = setTimeout(load, 250); };
  return load();
};

// ── ECONOMY ──
VIEWS.audit = page => {
  page.classList.add('fixed');
  paint(page, `<div class="box"><p class="lead">LeonidaMP keeps every money movement of a character: pay, shops, banks, staff changes. Look someone up to spot duped money.</p>
    <div class="form"><div><label class="label" for="ac2">Player ID (online)</label><input class="input" id="ac2" placeholder="e.g. 4"></div>
      <div><label class="label" for="ac1">Account</label><select class="input" id="ac1"><option value="all">All</option><option value="cash">Cash</option><option value="bank">Bank</option><option value="dirty">Marked bills</option></select></div>
      <button class="btn btn-primary" id="ago">${ic('magnifying-glass')}Search</button></div></div>
    <pre class="out scroll" id="aout" tabindex="0">Search to see records.</pre>`);
  let asked = false;
  const goSearch = async () => {
    const out = $('#aout', page), r = await call('audit.search', { category: $('#ac1', page).value, player: $('#ac2', page).value.trim() });
    asked = true;
    out.classList.toggle('is-bad', !r.ok);
    out.textContent = r.ok ? (r.message ? r.message + '\n\n' : '') + ((r.data && r.data.text) || '') : r.message;
  };
  $('#ago', page).onclick = goSearch; $('#ac2', page).onkeydown = e => { if (e.key === 'Enter') goSearch(); };
  S.load = () => asked && goSearch();
};

// ── ACCESS ──
const PERM_LABELS = { 'panel': 'Open the panel', 'players.view': 'See players', 'players.teleport': 'Go to, bring, send back', 'players.revive': 'Revive and heal', 'players.message': 'Message players', 'players.notes': 'Staff notes', 'players.warn': 'Warn', 'logs.view': 'Staff log', 'tools.teleport': 'Teleport tools', 'players.freeze': 'Freeze', 'players.slap': 'Slap', 'players.kick': 'Kick', 'bans.view': 'See and give bans', 'bans.temp': 'Timed bans', 'bans.offline': 'Ban offline', 'rp.view': 'See money and items', 'tools.noclip': 'Noclip', 'tools.godmode': 'God mode', 'tools.vehicles': 'Spawn, fix, delete cars', 'server.announce': 'Announcements', 'server.cleanup': 'Clear cars', 'bans.perm': 'Permanent bans', 'bans.edit': 'Edit bans, clear warnings', 'bans.remove': 'Unban', 'rp.money': 'Change money', 'rp.items': 'Give and take items', 'rp.job': 'Set jobs', 'players.identifiers': 'See identifiers', 'server.world': 'Time, weather, traffic', 'server.bringall': 'Bring everyone', 'server.resources': 'Start, stop, restart resources', 'audit.view': 'Economy page', 'access.manage': 'Give staff groups', 'reports.handle': 'Handle reports' };
VIEWS.access = page => {
  let first = true;
  return (S.load = async () => {
    const sr = await call('access.staff');
    if (!page.isConnected) return;
    if (!sr.ok) { first = true; return paint(page, failed(sr)); }
    const st = { players: [], ranks: [], myLevel: 0, perms: {}, order: [], ...sr.data }, order = st.order || [];
    const rankOpts = st.ranks.filter(x => x.level <= st.myLevel || st.myLevel >= 1000).map(x => `<option value="${esc(x.group)}">${esc(x.label)}</option>`).join('');
    const label = g => (st.ranks.find(r => r.group === g) || {}).label || g;
    const has = order.flatMap((g, i) => ((st.perms || {})[g] || []).map(p => [p, i]));
    const field = (id, label, options) => `<div><label class="label" for="${id}">${label}</label><select class="input" id="${id}">${options}</select></div>`;
    paint(page, `${block('user-shield', 'Give a staff group', `<p class="lead">LeonidaMP's staff groups. It takes effect right away, in the panel and in every LeonidaMP command, and stays with their character. Up to your own group, to people below you. Server admin access is managed separately.</p>
      <div class="form">${field('rk_p', 'Player', st.players.map(p => `<option value="${p.id}">[${p.id}] ${esc(p.name)} · ${esc(p.rank || 'Player')}</option>`).join('') || '<option value="">Nobody with a character online</option>')}${field('rk_g', 'Group', rankOpts)}<button class="btn btn-primary" id="rk_go">Set group</button></div>`)}
      ${st.serverAdmin ? block('crown', 'Server admin (LeonidaMP)', `<p class="lead">The server's own admins (admins.txt): everything in LeonidaMP Staff, F9's tools and LeonidaMP's admin commands, on any character. It's saved for their account. Only server admins see this.</p>
      <div class="form">${field('sa_p', 'Player', (st.everyone || []).map(p => `<option value="${p.id}">[${p.id}] ${esc(p.name)}${p.admin ? ' · SERVER ADMIN' : ''}</option>`).join('') || '<option value="">Nobody online</option>')}<button class="btn btn-primary" id="sa_add">Make server admin</button><button class="btn btn-danger" id="sa_rm">Remove</button></div>`) : ''}
      ${block('layer-group', 'What each group can do', `<p class="lead">Each group has everything of the groups before it. Owners and the server's own admins (admins.txt) can do everything; spectating is for the server's admins only. Change these in leonidamp_staff/config.luau, or give one permission to a group as <span class="mono">lmstaff.&lt;name&gt;</span> in leonidamp_core's permissions.</p>
      ${has.length ? table('matrix', ['', '', ...order.map(g => esc(label(g)))], has.map(([p, i]) => `<tr><td>${esc(PERM_LABELS[p] || p)}</td><td class="mono">${esc(p)}</td>${order.map((_, j) => `<td>${j >= i ? ic('check', j === i ? 'now' : '') : ''}</td>`).join('')}</tr>`).join('')) : ''}`)}`, first);
    first = false;
    const sa = (on, label) => { const s = $('#sa_p', page); if (!s.value) return; sure(label, 'crown', async () => { const x = await run(call('access.serverAdmin', { target: +s.value, on })); if (x.ok) setTimeout(() => page.isConnected && S.load(), 600); }, esc(s.selectedOptions[0].textContent)); };
    if ($('#sa_add', page)) { $('#sa_add', page).onclick = () => sa(true, 'Make server admin'); $('#sa_rm', page).onclick = () => sa(false, 'Remove'); }
    $('#rk_go', page).onclick = async () => { const target = $('#rk_p', page).value, group = $('#rk_g', page).value; if (!target || !group) return; const x = await run(call('access.setRank', { target: +target, group })); if (x.ok && page.isConnected) S.load(); };
  })();
};

// ── open / close ──
function openPanel(data) {
  S.open = true; S.data = data; S.perms = data.perms || {}; S.tools = data.tools || {};
  S.badges.reports = data.reports ? (data.reports.open || 0) + (data.reports.claimed || 0) : 0;
  if (!navAllowed(NAV.find(n => n.id === S.tab) || NAV[0])) S.tab = 'dash';
  render();
  play($('#stage'), Motion.open);
  go(S.tab);
}
function shutPanel() {
  S.open = false; S.load = null; hideTip();
  $('#modal-root').replaceChildren(); layers();
  play($('#stage'), () => Motion.close(() => { if (!S.open) $('#panel').replaceChildren(); }));
}
function close() {
  if (!S.open) return;
  post('close'); // the game has its keys back before anything moves
  shutPanel();
}
document.addEventListener('keydown', e => {
  if (e.key !== 'Escape' || !S.open) return;
  const m = scrims(); if (m.length) m[m.length - 1].shut(); else close();
});

// ── overlays (work with the panel closed) ──
function card(box, cls, html, ms) {
  const el = document.createElement('div');
  el.className = 'toast ' + cls; el.setAttribute('role', 'status');
  el.innerHTML = html + '<i class="ttl"></i>';
  box.append(el);
  $$(':scope > :not(.is-leaving)', box).slice(0, -4).forEach(leave);
  setTimeout(leave, ms, el);
}
const toast = (text, kind = 'info') => card($('#toasts'), kind, `${ic(kind === 'success' ? 'circle-check' : kind === 'error' ? 'circle-exclamation' : 'circle-info')}<div>${esc(text)}</div>`, 4200);
const alertCard = d => card($('#alerts'), 'alert ' + (d.kind || ''), `<b>${ic(d.kind === 'detection' ? 'shield-halved' : d.kind === 'report' ? 'flag' : 'bell')}${esc(d.title)}</b><p>${esc(d.text)}</p><small>${LMSTAFF_MARK(14)}LeonidaMP Staff · open with /ssm or Home</small>`, 9000);
function over(box, html, ms) {
  box.innerHTML = html;
  clearTimeout(box.timer);
  box.timer = setTimeout(leave, ms, box.firstElementChild);
}
const announce = d => over($('#announce'), `<div class="ann"><span class="plate display">${ic('bullhorn')}Announcement</span><p>${esc(d.text)}</p><small>${esc(d.by)}, ${esc((S.data && S.data.serverName) || 'city')} staff</small></div>`, 11000);
const notice = (d, kind) => over($('#notice'), kind === 'warn'
  ? `<div class="notice"><h3 class="plate display"><span class="icw">${ic('triangle-exclamation')}</span>You have been warned</h3><p>${esc(d.reason)}</p><small>From ${esc(d.by)} · warning ${d.count} of ${d.limit} this week${d.count >= d.limit ? '' : '. Reaching the limit kicks you.'}</small></div>`
  : `<div class="notice msg"><h3 class="plate display"><span class="icw">${ic('comment')}</span>Message from staff</h3><p>${esc(d.text)}</p><small>${esc(d.by)}</small></div>`, kind === 'warn' ? 14000 : 10000);
function hint(d) {
  $('#hint').innerHTML = d ? `<div class="hint"><b class="display">${esc(d.title)}</b>${(d.keys || []).map(k => `<span><kbd class="kbd">${esc(k[0])}</kbd>${esc(k[1])}</span>`).join('')}</div>` : '';
}

// tooltips
const tip = $('#tip'); let tipT;
function hideTip() { clearTimeout(tipT); tip.classList.remove('show'); }
document.addEventListener('mouseover', e => {
  const el = e.target.closest && e.target.closest('[data-tip]');
  hideTip();
  if (!el || !S.open) return;
  tipT = setTimeout(() => {
    if (!el.isConnected) return;
    tip.textContent = el.dataset.tip;
    const r = el.getBoundingClientRect(), w = tip.offsetWidth, h = tip.offsetHeight, y = r.top - h - 8;
    tip.style.transform = `translate(${Math.round(Math.max(6, Math.min(innerWidth - w - 6, r.left + r.width / 2 - w / 2)))}px,${Math.round(y < 6 ? r.bottom + 8 : y)}px)`;
    tip.classList.add('show');
  }, 350);
});
document.addEventListener('mousedown', hideTip);

window.addEventListener('message', e => {
  const m = e.data || {};
  switch (m.action) {
    case 'open': openPanel(lists(m.data)); break;
    case 'close': if (S.open) shutPanel(); break;
    case 'toast': toast(m.data.text, m.data.kind); break;
    case 'alert': alertCard(m.data); break;
    case 'announce': announce(m.data); break;
    case 'warned': notice(m.data, 'warn'); break;
    case 'staffMessage': notice(m.data, 'msg'); break;
    case 'hint': hint(m.data); break;
    case 'pmenu': PM.open = true; PM.cats = (m.data && m.data.cats) || []; if (!PM.cat) PM.cat = PM.cats[0]; play($('#pmenu'), Motion.open); pmDraw(); break;
    case 'pmine': PM.mine = Array.isArray(m.data) ? m.data : Object.values(m.data || {}); if (PM.sel == null && PM.mine[0] && PM.mine[0].state !== 'solved') PM.sel = PM.mine[0].id; pmDraw(); break;
    case 'badge': if (m.data && m.data.reports) { S.badges.reports = (m.data.reports.open || 0) + (m.data.reports.claimed || 0); if (S.open) { refreshNav(); if (S.tab === 'reports' && S.load) S.load(); } } break;
    case 'tools': S.tools = m.data || {}; if (S.open && S.tab === 'tools') showTools(); break;
  }
});
