// The chat as it is drawn. The Luau side reads the keyboard and sends what to show; this page never takes
// the focus and sends nothing but `ready`.
'use strict';

// `init.locale` replaces these by key. {name} is filled in here.
const DEFAULT_STRINGS = {
  "placeholder_chat": "Say something to those nearby",
  "placeholder_command": "Type a command",
  "paste_again": "once more to paste",
  "copy_again": "once more to copy",
  "ooc": "OOC",
  "whisper_from": "From {name}",
  "whisper_to": "To {name}",
  "server": "Announcement"
};

const KEEP = 100; // lines
const SUGGESTIONS = 6;
const KINDS = ['near', 'say', 'me', 'do', 'whisper', 'system', 'server'];

(() => {
  const log = document.getElementById('log');
  const entry = document.getElementById('entry');
  const typed = document.getElementById('typed');
  const [before, caret, after] = typed.children;
  const placeholder = document.getElementById('placeholder');
  const suggest = document.getElementById('suggest');

  let strings = { ...DEFAULT_STRINGS };
  let fade = 8000;
  let open = false;
  let command = false;
  let back = 0; // how many lines the log is scrolled up
  let shift = 0; // how far the typed text is pushed left
  const lines = []; // Oldest first. Keep the original tint to repaint on a palette change.

  // ---------------------------------------------------------------- values from Luau

  const text = (value) => (value === null || value === undefined || typeof value === 'object' ? '' : String(value));
  // An empty table may arrive as {}: anything that isn't an array is an empty list.
  const list = (value) => (Array.isArray(value) ? value : []);
  const number = (value, fallback) => (Number.isFinite(Number(value ?? NaN)) ? Number(value) : fallback);
  const within = (value, low, high) => Math.max(low, Math.min(high, value));
  const t = (key, vars = {}) => strings[key].replace(/\{(\w+)\}/g, (all, name) => (Object.hasOwn(vars, name) ? vars[name] : all));

  function h(tag, className, ...children) {
    const el = document.createElement(tag);
    if (className) el.className = className;
    el.append(...children);
    return el;
  }

  // ---------------------------------------------------------------- RP theme and script colours

  const black = [0, 0, 0], white = [255, 255, 255];
  const hex = (value) => typeof value === 'string' && /^#[0-9a-f]{6}$/i.test(value);
  const rgb = (value) => [1, 3, 5].map((i) => parseInt(value.slice(i, i + 2), 16));
  const css = (c, alpha = 1) => 'rgb(' + c.join(' ') + ' / ' + alpha + ')';
  const mix = (a, b, f) => a.map((v, i) => Math.round(v + (b[i] - v) * f));
  function tint(value) {
    if (!Array.isArray(value) || value.length !== 3 || ![0, 1, 2].every((i) => Number.isFinite(value[i]))) return null;
    return value.map((v) => within(Math.round(v), 0, 255));
  }
  function luminance(color) {
    const [r, g, b] = color.map((v) => v / 255 <= 0.04045 ? v / 3294.6 : ((v / 255 + 0.055) / 1.055) ** 2.4);
    return r * 0.2126 + g * 0.7152 + b * 0.0722 + 0.05;
  }
  const foreground = (surface) => luminance(surface) > Math.sqrt(0.0525) ? black : white;
  function contrast(a, b) {
    const ratio = luminance(a) / luminance(b);
    return Math.max(ratio, 1 / ratio);
  }
  const root = document.documentElement;
  const defaultMode = root.dataset.theme;
  const overrides = new Set();
  let palette, readable;

  function applyTheme(given) {
    palette = given;
    const theme = given && typeof given === 'object' ? given : {};
    const mode = typeof given === 'string' ? given : theme.style;
    root.dataset.theme = ['dark', 'light', 'auto'].includes(mode) ? mode : defaultMode;
    const glass = mode === 'glass';
    root.dataset.style = glass ? 'glass' : 'game';
    for (const key of overrides) root.style.removeProperty(key);
    overrides.clear();
    const set = (key, value) => {
      overrides.add(key);
      root.style.setProperty(key, value);
    };
    const own = getComputedStyle(root);
    const pick = (value, key) => rgb(hex(value) ? value : own.getPropertyValue(key).trim());
    const surface = pick(theme.surface, '--bg');
    const ink = pick(theme.text, '--fg');
    const accent = pick(theme.accent, '--accent');
    const radius = Number.isFinite(theme.radius) && theme.radius >= 0 && theme.radius <= 40 ? theme.radius : glass ? 26 : 0;
    if (radius) set('--radius', radius / 16 + 'rem');
    if (typeof theme.font === 'string' && /^[\p{L}\p{N} ,'"_-]{1,200}$/u.test(theme.font) && CSS.supports('font-family', theme.font + ', sans-serif')) {
      set('--font-sans', theme.font + ', ' + own.getPropertyValue('--font-sans'));
    }
    if (hex(theme.accent)) set('--accent', theme.accent);
    set('--on-accent', css(foreground(accent)));

    // Game scenery ranges from black to white. Test the least favourable end
    // of that range and add backing only when even pure black or white fails.
    const target = foreground(surface);
    const opacity = Number.isFinite(theme.glass) && theme.glass >= 0 && theme.glass <= 1 ? theme.glass : 0.72;
    let alpha = glass ? opacity : target === white ? 0.92 : 0.94;
    while (alpha < 1 && contrast(target, mix(target, surface, alpha)) < 4.5) alpha = Math.min(1, alpha + 0.01);
    const limit = luminance(mix(target, surface, alpha));
    const fits = (color) => target === white ? luminance(color) >= 4.5 * limit : luminance(color) * 4.5 <= limit;
    readable = (color) => {
      for (let step = 0; step < 20; step++) {
        const candidate = mix(color, target, step / 20);
        if (fits(candidate)) return css(candidate);
      }
      return css(target);
    };
    if (hex(theme.accent) || hex(theme.surface) || glass) set('--caret', readable(accent));
    if (glass || hex(theme.surface) || hex(theme.text)) {
      const text = fits(ink) ? ink : target;
      const muted = mix(text, surface, 0.28);
      const highlight = mix(surface, text, 0.09);
      const raised = contrast(text, highlight) >= 4.5 ? highlight : surface;
      set('--fg', css(text));
      set('--bg', css(surface));
      set('--panel', css(surface, glass ? alpha : 1));
      set('--overlay', css(surface, alpha));
      set('--muted', css(fits(muted) && contrast(muted, raised) >= 4.5 ? muted : text));
      set('--raised', css(raised));
      set('--line', css(text, 0.12));
      set('--line-strong', css(text, 0.24));
    }
    for (const line of lines) paint(line);
  }

  function paint(line) {
    if (line.color) line.label.style.color = readable(line.color);
  }

  function build(message) {
    const kind = KINDS.includes(message.kind) ? message.kind : 'system';
    const words = text(message.text);
    const author = text(message.author);
    const parts = [];

    const tag = text(message.tag?.text);
    if (tag) {
      const el = h('span', 'tag', tag);
      const back = tint(message.tag.color);
      if (back) {
        el.style.backgroundColor = css(back);
        el.style.color = css(foreground(back));
      }
      parts.push(el);
    }
    if (kind === 'say') parts.push(h('span', 'mark', t('ooc')));
    if (kind === 'server') parts.push(h('span', 'mark', t('server')));

    const to = kind === 'whisper' ? text(message.to) : '';
    let label;
    if (!author && !to) {
      label = h('span', '', words);
      parts.push(label);
    } else if (kind === 'do') {
      label = h('small', '', `(${author})`);
      parts.push(words, ' ', label);
    } else {
      const name = kind === 'whisper' ? t(to ? 'whisper_to' : 'whisper_from', { name: to || author }) : author;
      label = h('b', 'name', name);
      parts.push(label, ' ', h('span', '', words));
    }

    const el = h('div', 'line', h('div', 'fold', h('p', '', ...parts)));
    el.dataset.kind = kind;
    return { el, color: tint(message.color), label };
  }

  function addLine(message) {
    const line = { ...build(message), born: performance.now() };
    paint(line);
    lines.push(line);
    log.append(line.el);
    while (lines.length > KEEP) {
      const old = lines.shift();
      clearTimeout(old.timer);
      old.el.remove();
    }
    if (open) { if (back) back += 1; } else expire(line);
    place();
  }

  // Closed, a line goes once it has been up for its time. Open, they all stay.
  function expire(line) {
    clearTimeout(line.timer);
    line.timer = setTimeout(() => { line.el.dataset.gone = ''; }, Math.max(0, line.born + fade - performance.now()));
  }

  // Keeps the right line at the bottom: the newest, or the one scrolled to.
  function place() {
    const top = (i) => lines[i].el.offsetTop + lines[i].el.offsetHeight - log.clientHeight;
    back = within(back, 0, Math.max(0, lines.length - 1));
    while (back > 0 && top(lines.length - back) <= 0) back -= 1; // already at the very first line
    log.scrollTop = lines.length ? top(lines.length - 1 - back) : 0;
    log.toggleAttribute('data-above', open && log.scrollTop > 1);
    log.toggleAttribute('data-below', open && back > 0);
  }

  // ---------------------------------------------------------------- the line being typed

  function type(message) {
    const letters = [...text(message.text)];
    const at = within(Math.round(number(message.caret, letters.length)), 0, letters.length);
    // The chosen part ends or begins at the caret.
    const from = within(Math.round(number(message.from, at)), 0, letters.length);
    const to = within(Math.round(number(message.to, at)), from, letters.length);
    const part = (start, end) => {
      const words = letters.slice(start, end).join('');
      const marked = start < to && end > from;
      const cut = [Math.max(start, from), Math.min(end, to)];
      if (!marked) return [words];
      return [letters.slice(start, cut[0]).join(''), h('mark', '', letters.slice(cut[0], cut[1]).join('')), letters.slice(cut[1], end).join('')];
    };
    before.replaceChildren(...part(0, at));
    after.replaceChildren(...part(at, letters.length));
    placeholder.hidden = letters.length > 0;
    caret.getAnimations().forEach((blink) => { blink.currentTime = 0; }); // solid while typing
    follow();
  }

  function follow() {
    const room = entry.clientWidth - 2 * typed.offsetLeft;
    const x = caret.offsetLeft;
    const ahead = room * 0.12;
    if (x - shift > room) shift = x - room + (after.textContent ? ahead : 0);
    if (x - shift < ahead) shift = x - ahead;
    shift = Math.max(0, Math.min(shift, typed.scrollWidth - room + 2));
    typed.style.transform = `translateX(${-shift}px)`;
  }

  // ---------------------------------------------------------------- messages

  const handlers = {
    init(message) {
      applyTheme(message.theme);
      strings = { ...DEFAULT_STRINGS };
      for (const [key, value] of Object.entries(message.locale ?? {})) if (Object.hasOwn(strings, key) && typeof value === 'string') strings[key] = value;
      fade = within(number(message.fadeSeconds, 8), 1, 600) * 1000;
      document.documentElement.style.setProperty('--safe', `${within(number(message.safeZone, 0), 0, 1) * 10}vh`);
      prompt();
      place();
    },
    line: addLine,
    open(message) {
      const was = open;
      open = message.open === true;
      command = message.command === true;
      document.documentElement.toggleAttribute('data-open', open);
      entry.hidden = !open;
      prompt();
      if (open && !was) {
        shift = 0;
        type({ text: '' });
        for (const line of lines) { clearTimeout(line.timer); delete line.el.dataset.gone; }
      }
      if (!open) {
        back = 0;
        showSuggestions({});
        for (const line of lines) expire(line);
      }
      place();
    },
    typing: type,
    suggest: showSuggestions,
    // The keyboard is ours for a moment, so that the browser takes the next Ctrl+V (a held one comes by itself).
    paste(message) {
      box.hidden = message.on !== true;
      if (box.hidden) { box.blur(); return; }
      copying = text(message.copy);
      box.value = copying;
      for (const ms of [0, 30, 100, 250]) setTimeout(() => { if (!box.hidden) { window.focus(); box.focus({ preventScroll: true }); if (copying) copy(); } }, ms);
      showSuggestions({ items: [copying ? { name: 'Ctrl+C', usage: t('copy_again') } : { name: 'Ctrl+V', usage: t('paste_again') }] });
    },
    scroll(message) {
      if (!open) return;
      back += Math.round(number(message.by, 0));
      place();
    },
    clear() {
      for (const line of lines.splice(0)) { clearTimeout(line.timer); line.el.remove(); }
      back = 0;
      place();
    },
  };

  const box = document.getElementById('paste');
  let copying = ''; // what goes in the clipboard; empty while pasting
  // The browser may want the keys pressed while it has them: then the second Ctrl+C does it.
  function copy() {
    box.select();
    let done = false;
    try { done = document.execCommand('copy'); } catch { /* not allowed without the keys */ }
    if (done) give('');
  }
  const give = (words) => {
    if (box.hidden) return;
    box.hidden = true;
    fetch('/pasted', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ text: String(words ?? '').slice(0, 1000) }) }).catch(() => {});
  };
  box.addEventListener('paste', (e) => { e.preventDefault(); give(e.clipboardData?.getData('text/plain')); });
  box.addEventListener('copy', () => setTimeout(() => give(''), 0));
  box.addEventListener('input', () => give(box.value)); // they went on typing instead
  box.addEventListener('keydown', (e) => { if (['Escape', 'Enter', 'Backspace'].includes(e.key)) { e.preventDefault(); give(''); } });

  function prompt() { placeholder.textContent = t(command ? 'placeholder_command' : 'placeholder_chat'); }

  function showSuggestions(message) {
    const items = list(message.items).slice(0, SUGGESTIONS);
    suggest.hidden = !open || items.length === 0;
    suggest.replaceChildren(...items.map((item, i) => {
      const row = h('div', 'row', h('p', '', h('b', '', text(item.name)), ' ', h('span', '', text(item.usage))));
      if (text(item.help)) row.append(h('small', '', text(item.help)));
      row.toggleAttribute('data-cur', i + 1 === message.at);
      return row;
    }));
    suggest.querySelector('[data-cur]')?.scrollIntoView({ block: 'nearest' });
    place();
  }

  function start() {
    applyTheme();
    matchMedia('(prefers-color-scheme: light)').addEventListener('change', () => {
      if (root.dataset.theme === 'auto') applyTheme(palette);
    });
    window.addEventListener('message', ({ data }) => {
      if (data && typeof data === 'object' && Object.hasOwn(handlers, data.action)) handlers[data.action](data);
    });
    for (const [target, event] of [[window, 'resize'], [document.fonts, 'loadingdone']]) target.addEventListener(event, () => { place(); follow(); });
    fetch('/ready', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: '{}' }).catch(() => {});
  }

  // index.html?demo shows the page in an ordinary browser. The game never asks for it.
  document.addEventListener('DOMContentLoaded', () => {
    if (!new URLSearchParams(location.search).has('demo')) { start(); return; }
    const script = h('script');
    script.src = 'demo.js';
    script.onload = start;
    document.head.append(script);
  });
})();
