// The highlight for keys and controller, and the phone's own keyboard. In the hand there is no mouse: the game sends nav
// (up, down, left, right, enter, back, home), pad (x, y, lb, rb), scroll and typed text. Over the game the page holds the input and
// hears keys and controller itself; in a call, at the wheel and with the camera out the game's side reads them and sends nav as in the hand.
// Where parts of this come from: NOTICE.md at the root of the project.
'use strict';
OS.focus = (() => {
  const html = document.documentElement, KINDS = 'button:not(:disabled):not([data-skip]), input, textarea, [tabindex="0"], [data-focus]';
  let cur = null, shown = false;
  const memory = [];
  const visible = (e) => { const r = e.getBoundingClientRect(); return r.width > 0 && r.height > 0 && !e.closest('[hidden], .gone, .under, .leaving') && getComputedStyle(e).visibility !== 'hidden'; };
  // The layer on top, and what belongs to it (the tabs under a screen).
  function layer() {
    const all = [...document.querySelectorAll('[data-layer]')].filter((l) => (l.id === 'home' ? !OS.front() : l.classList.contains('on') || !['lock', 'keys'].includes(l.id)) && visible(l) && !(l.classList.contains('scr') && l.closest('.app')?.dataset.id !== OS.front()));
    return all.sort((a, b) => b.dataset.layer - a.dataset.layer)[0] ?? null;
  }
  function things() {
    const l = layer();
    if (!l) return [];
    const roots = [l];
    if (l.classList.contains('scr')) { const t = l.closest('.app').querySelector('.tabs'); if (t) roots.push(t); const run = OS.running.get(OS.front()); if (run?.panes && run.stack.length > 1) roots.push(run.stack[0].el); for (const id of OS.pair() ?? []) if (id !== OS.front()) { const o = OS.running.get(id); roots.push(o.stack.at(-1).el, ...(o.bar ? [o.bar] : [])); } }
    const all = roots.flatMap((r) => [...r.querySelectorAll(KINDS)]);
    if (OS.pair() && l.classList.contains('scr')) all.push(document.getElementById('divider'));
    return all.filter(visible);
  }
  function mark(e, see = true) {
    cur?.classList.remove('focus');
    cur = e ?? null;
    if (!cur) return;
    if (shown) cur.classList.add('focus');
    if (see && shown) cur.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: 'auto' });
  }
  const near = () => { const l = things(); return cur && l.includes(cur) ? cur : null; };
  function first() { requestAnimationFrame(() => { if (cur?.isConnected) memory.push(cur); if (memory.length > 12) memory.shift(); const l = things(); mark(l.find((e) => e.dataset.first !== undefined) ?? l.find((e) => !e.closest('.scr-head, .tabs, .sheet > header')) ?? l[0], false); }); }
  function last() { requestAnimationFrame(() => { const l = things(); let m; while ((m = memory.pop())) if (l.includes(m)) return mark(m); if (!near()) first(); }); }
  function keep() { const k = cur?.dataset.k; if (cur?.isConnected) return; requestAnimationFrame(() => { const l = things(); mark((k && l.find((e) => e.dataset.k === k)) ?? l.find((e) => !e.closest('.scr-head, .tabs')) ?? l[0], false); }); }
  function step(dir) {
    const l = things(), from = near();
    if (!from) return mark(l.find((e) => !e.closest('.scr-head')) ?? l[0]);
    if (from.dataset.slide !== undefined && (dir === 'left' || dir === 'right')) return from.step(dir === 'right' ? 1 : -1);
    const a = from.getBoundingClientRect(), cx = a.left + a.width / 2, cy = a.top + a.height / 2, flat = dir === 'left' || dir === 'right', s = dir === 'right' || dir === 'down' ? 1 : -1;
    // In a long list the next row is out of sight, and the buttons over it look nearer: the list goes first while there is more.
    let best = null, least = Infinity;
    const page = flat ? null : from.closest('.scr-body, .sheet-body'), rest = page && (s < 0 ? page.scrollTop : page.scrollHeight - page.clientHeight - page.scrollTop) > 4;
    for (const e of l) {
      if (e === from) continue;
      const r = e.getBoundingClientRect(), x = r.left + r.width / 2, y = r.top + r.height / 2;
      const ahead = flat ? (s > 0 ? r.left - a.right : a.left - r.right) : s > 0 ? r.top - a.bottom : a.top - r.bottom, mid = flat ? (x - cx) * s : (y - cy) * s;
      // A button that lies on a card is reached sideways, from the card and back to it.
      const on = (p, q) => p.left >= q.left - 1 && p.right <= q.right + 1 && p.top >= q.top - 1 && p.bottom <= q.bottom + 1;
      if (mid <= 1 || !(flat && (on(r, a) || on(a, r))) && ahead < -Math.min(flat ? a.width : a.height, flat ? r.width : r.height) * 0.6) continue;
      const side = flat ? Math.max(0, r.top - a.bottom, a.top - r.bottom) : Math.max(0, r.left - a.right, a.left - r.right), off = flat ? Math.abs(y - cy) : Math.abs(x - cx);
      // Up and down stay in their pane; left and right change it.
      const mine = from.closest('.scr'), its = e.closest('.scr');
      const cost = (rest && !page.contains(e) ? 4000 : 0) + (!flat && mine && its && mine !== its ? 9000 : 0) + Math.max(0, ahead) + side * (flat ? 6 : 2.5) + off * 0.35;
      if (flat && side > 4) continue;
      if (cost < least) { least = cost; best = e; }
    }
    if (best) { mark(best); const id = best.closest('.app')?.dataset.id; if (id && OS.pair()?.includes(id) && id !== OS.front()) OS.open(id); } else if (!flat) scroll(s * 220);
  }
  function box() { let e = near() ?? layer(); while (e && e !== document.body) { if (e.scrollHeight > e.clientHeight + 4 && /auto|scroll/.test(getComputedStyle(e).overflowY)) return e; e = e.parentElement; } return layer()?.querySelector('.scr-body, .sheet-body, .scroll') ?? null; }
  function scroll(n) { box()?.scrollBy({ top: n, behavior: 'auto' }); }
  const isField = (e) => e instanceof HTMLInputElement || e instanceof HTMLTextAreaElement;
  function show() { if (!shown) { shown = true; html.toggleAttribute('data-keys', true); near()?.classList.add('focus'); } }
  let typing = null;
  function type(e) { typing?.classList.remove('typing'); typing = e; if (e) { e.classList.add('typing'); e.focus(); e.setSelectionRange?.(e.value.length, e.value.length); } OS.post('typing', { on: !!e }); }
  function put(t) {
    const e = typing;
    if (!e) return;
    const a = e.selectionStart ?? e.value.length, b = e.selectionEnd ?? a;
    let v = e.value, at = a;
    if (t === '\b') { if (a === b && a > 0) { const n = [...v.slice(0, a)].at(-1).length; v = v.slice(0, a - n) + v.slice(b); at = a - n; } else v = v.slice(0, a) + v.slice(b); } else { v = v.slice(0, a) + t + v.slice(b); at = a + t.length; }
    if (e.maxLength > 0 && v.length > e.maxLength) return;
    e.value = v; try { e.setSelectionRange(at, at); } catch { /* not a text field */ }
    e.dispatchEvent(new Event('input', { bubbles: true }));
  }
  function enter() { const e = typing; e?.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true })); if (!(e instanceof HTMLTextAreaElement) && typing === e) stop(); }
  function stop() { const e = typing; type(null); e?.blur(); OS.keyboard.hide(); }
  // A screen may take keys for itself: onNav('up' | 'down' | 'left' | 'right' | 'enter') answers true.
  const taken = (d) => { const run = OS.front() && !OS.overOpen() && OS.running.get(OS.front()); return !!run && OS.safe(run.stack.at(-1)?.screen.onNav, d) === true; };
  function nav(d) {
    show();
    if (taken(d)) return;
    if (OS.state.locked && d === 'enter' && !layer()?.contains(cur)) return OS.fire('unlock?');
    if (d === 'home') return OS.home();
    if (d === 'back') { if (typing) return stop(); return OS.back(); }
    if (d === 'enter') { const e = near(); if (!e) return OS.state.locked ? OS.fire('unlock?') : first(); if (isField(e)) { if (html.dataset.device === 'pad') OS.keyboard.show(e); else if (typing) enter(); type(e); return; } return e.click(); }
    if (typing && !OS.keyboard.up()) { type(null); }
    step(d);
  }
  function pad({ k }) {
    show();
    if (OS.keyboard.up()) return OS.keyboard.pad(k);
    if (k === 'x') return OS.home();
    if (k === 'y') return OS.fire('pad:y');
    const run = OS.front() && OS.running.get(OS.front()), d = k === 'rb' ? 1 : -1;
    const seg = layer()?.querySelectorAll('.segment button');
    const list = run?.tabs && !OS.overOpen() ? [...run.bar.querySelectorAll('.tab')] : seg?.length ? [...seg] : null;
    if (list) { const at = list.findIndex((b) => b.getAttribute('aria-selected') === 'true'); list[(at + d + list.length) % list.length]?.click(); } else if (OS.front()) scroll(d * 500); else OS.fire('pad:side', d);
  }
  function typed(t) { for (const c of String(t ?? '')) { if (c === '\r' || c === '\n') { if (typing instanceof HTMLTextAreaElement) put('\n'); else enter(); } else if (c === '\b') put('\b'); else if (c === '\x1b') stop(); else if (c >= ' ') put(c); } }

  // Over the game: the real keys, and the controller, which the runtime tells a page that holds the keys. `mine`: this page does.
  let mine = true;
  const device = (k) => { if ((html.dataset.device ?? 'keys') === k) return; html.dataset.device = k; OS.post('device', { k }); };
  const PAD = { up: ['nav', 'up'], down: ['nav', 'down'], left: ['nav', 'left'], right: ['nav', 'right'], accept: ['nav', 'enter'], back: ['nav', 'back'], secondary: ['pad', { k: 'x' }], tertiary: ['pad', { k: 'y' }], page_up: ['pad', { k: 'lb' }], page_down: ['pad', { k: 'rb' }] };
  addEventListener('message', ({ data }) => {
    if (data?.action === 'keys') mine = data.data?.page !== false;
    if (data?.type !== 'sixm-controller' || !mine || !OS.state.open || OS.state.inHand || !Object.hasOwn(PAD, data.action)) return;
    device(data.input === 'keyboard' ? 'keys' : 'pad');
    const [action, d] = PAD[data.action];
    dispatchEvent(new MessageEvent('message', { data: { action, data: d } })); // the way the game's own presses come (core.js)
  });
  // The core's key for the phone, by its letter; where the keyboard has no Latin letters, by its place.
  const isM = (e) => !e.ctrlKey && !e.altKey && !e.metaKey && (e.key === 'm' || e.key === 'M' || (e.code === 'KeyM' && e.key.length === 1 && e.key > '\x7f'));
  // Read by the game's side now, or driving a car: a clicked page may hear them as well. And a key that is held answers once: it opened the
  // phone, answered a call or went a step back before this page had the keys.
  addEventListener('keydown', (e) => {
    if (!OS.state.open || OS.state.inHand || isField(document.activeElement)) return;
    if (!mine || (e.repeat && (e.key === 'Enter' || isM(e)))) { e.preventDefault(); e.stopImmediatePropagation(); }
  }, true);
  addEventListener('keydown', (e) => {
    if (!OS.state.open || OS.state.inHand) return;
    device('keys');
    const inField = isField(document.activeElement);
    if (isM(e) && !inField) { e.preventDefault(); return OS.shut(); }
    if (e.key === 'Escape' && e.repeat) return e.preventDefault();
    if (e.key === 'Escape') { e.preventDefault(); if (inField) return document.activeElement.blur(); if (!OS.front() && !OS.overOpen()) return OS.shut(); return OS.back(); }
    if (inField && !(e.key === 'ArrowUp' || e.key === 'ArrowDown')) return;
    if (inField && document.activeElement instanceof HTMLTextAreaElement) return;
    const d = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right' }[e.key];
    if ((d || e.key === 'Enter' || e.key === ' ') && !inField && taken(d ?? 'enter')) { e.preventDefault(); return; }
    if (d) { e.preventDefault(); if (inField) document.activeElement.blur(); show(); step(d); const c = near(); if (c && !isField(c)) c.focus({ preventScroll: true }); return; }
    if (e.key === 'Enter' && !(near() && document.activeElement === cur)) { e.preventDefault(); if (near() && isField(cur)) cur.focus(); else OS.focus.nav('enter'); }
    if (e.key === 'Backspace') { e.preventDefault(); if (!e.repeat) OS.back(); }
  });
  addEventListener('pointerdown', () => { if (OS.state.open && !OS.state.inHand) device('keys'); if (shown) { shown = false; html.toggleAttribute('data-keys', false); cur?.classList.remove('focus'); } }, true);
  addEventListener('focusin', (e) => { if (isField(e.target)) { cur = e.target; if (!OS.state.inHand) OS.post('typing', { on: true }); } });
  addEventListener('focusout', (e) => { if (isField(e.target) && !OS.state.inHand) OS.post('typing', { on: false }); });
  return { first, last, keep, nav, pad, scroll, typed, mark, put, enter, stop, type, current: () => near(), typing: () => typing, mine: () => mine };
})();

// The phone's own keyboard, for the controller.
OS.keyboard = (() => {
  const el = document.getElementById('keys'), K = OS.kit;
  const SETS = { low: ['1234567890', 'qwertyuiop', 'asdfghjkl', 'zxcvbnm'], up: ['1234567890', 'QWERTYUIOP', 'ASDFGHJKL', 'ZXCVBNM'], more: ['1234567890', '-/:;()$&@"', '.,?!\'+*=%', 'éèàçùêôïñü'] };
  let set = 'low', on = false;
  const key = (c, cls, run) => K.h('button', { class: `key ${cls ?? ''}`, 'data-k': `key-${c}`, onclick: run ?? (() => { OS.focus.put(c); if (set === 'up') draw('low'); }) }, OS.icons?.[c] ? K.icon(c) : c);
  function draw(to) {
    set = to;
    el.replaceChildren(...SETS[set].map((line, i) => K.h('div', { class: 'keyline' }, i === 3 && key('shift', `act${set === 'up' ? ' on' : ''}`, () => draw(set === 'up' ? 'low' : 'up')), ...[...line].map((c) => key(c)), i === 3 && key('erase', 'act', () => OS.focus.put('\b')))),
      K.h('div', { class: 'keyline' }, key(set === 'more' ? 'abc' : '#+=', 'act', () => draw(set === 'more' ? 'low' : 'more')), key(OS.say('space'), 'space', () => OS.focus.put(' ')), key('enter', 'act main', () => OS.focus.enter())));
    OS.focus.keep();
  }
  function show() { if (on) return; on = true; el.classList.add('on'); draw('low'); OS.screen.classList.add('typing'); OS.move(el, { transform: 'translateY(0)' }, { from: { transform: 'translateY(100%)' }, ms: 360 }); requestAnimationFrame(() => OS.focus.mark(el.querySelector('[data-k="key-g"]'))); }
  function hide() { if (!on) return; on = false; OS.screen.classList.remove('typing'); OS.move(el, { transform: 'translateY(100%)' }, { ms: 240 }).then(() => { if (!on) el.classList.remove('on'); }); if (OS.focus.typing()) { const e = OS.focus.typing(); OS.focus.type(null); e.blur(); OS.focus.mark(e); } }
  const pad = (k) => (k === 'x' ? OS.focus.put('\b') : k === 'y' ? OS.focus.put(' ') : k === 'lb' ? draw(set === 'up' ? 'low' : 'up') : draw(set === 'more' ? 'low' : 'more'));
  return { show, hide, pad, up: () => on };
})();
