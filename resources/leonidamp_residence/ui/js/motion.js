// Presentation only. The resource owns focus, routing and visibility.
const Motion = (() => {
  const html = document.documentElement;
  const root = () => document.querySelector('.ui-root');
  const reduced = () => html.dataset.motion === 'reduced' || matchMedia('(prefers-reduced-motion: reduce)').matches;

  // Theme and motion: from config.js at the start, then from any message that names them.
  function configure(theme, motion, fallback) {
    const mode = typeof theme === 'string' ? theme : theme?.style;
    const next = ['light', 'dark', 'auto'].includes(mode) ? mode : fallback;
    if (next && html.dataset.theme !== next) html.dataset.theme = next;
    if (['full', 'reduced'].includes(motion)) html.dataset.motion = motion;
  }
  configure(window.Config?.Theme, window.Config?.ReduceMotion ? 'reduced' : undefined);
  const first = html.dataset.theme;
  addEventListener('message', ({ data }) => configure(data?.theme, data?.motion, data?.action === 'init' ? first : undefined));

  // Nothing moves while the page is hidden.
  const visibility = () => html.toggleAttribute('data-paused', document.hidden);
  document.addEventListener('visibilitychange', visibility);
  visibility();

  // The place of an item in a staggered list. The tenth and later come together.
  function item(el, i) {
    el.style.setProperty('--i', Math.min(i, 10));
    el.classList.add('m-item');
    return el;
  }

  // Show .ui-root and play its entrance.
  function open() {
    const el = root();
    el.classList.remove('is-closing');
    el.querySelectorAll('.m-item').forEach((it, i) => it.style.setProperty('--i', i));
    el.classList.add('is-open');
  }

  // Play the exit, then hide. Safe in the middle of the entrance; opened again meanwhile it stays open.
  function close(done) {
    const el = root();
    if (!el?.classList.contains('is-open')) return done?.();
    el.classList.replace('is-open', 'is-closing');
    const panel = el.querySelector('.panel, .m-pop');
    let over = false;
    const ended = (e) => { if (e.target === panel) finish(); };
    const finish = () => {
      if (over) return;
      over = true;
      panel?.removeEventListener('animationend', ended); // the panel stays for the next opening
      el.classList.remove('is-closing');
      done?.();
    };
    if (reduced() || !panel) return finish();
    panel.addEventListener('animationend', ended);
    setTimeout(finish, 300); // if animationend never comes
  }

  // One selection mark slides between the rows of a list.
  function select(list, row) {
    const mark = list.querySelector('.m-select');
    const height = row.offsetHeight, top = row.offsetTop;
    mark.style.setProperty('--row-h', height + 'px');
    mark.style.setProperty('--sel-y', top + 'px');
    row.scrollIntoView({ block: 'nearest', behavior: reduced() ? 'auto' : 'smooth' });
  }

  // Play a class once (m-bump, m-error).
  function flash(el, cls) {
    if (!el || reduced()) return;
    el.classList.remove(cls);
    requestAnimationFrame(() => el.classList.add(cls));
    el.addEventListener('animationend', () => el.classList.remove(cls), { once: true });
  }

  // A number runs to its new value in 320 ms, then the loop stops by itself.
  const frames = new WeakMap(), values = new WeakMap();
  function count(el, to, format = (n) => n.toLocaleString()) {
    const from = values.get(el);
    if (from === to) return;
    values.set(el, to);
    cancelAnimationFrame(frames.get(el));
    if (from == null || reduced() || document.hidden) { el.textContent = format(to); return; }
    const start = performance.now();
    const step = (t) => {
      const p = Math.max(0, Math.min(1, (t - start) / 320));
      el.textContent = format(Math.round(to + (from - to) * (1 - p) ** 3));
      if (p < 1 && el.isConnected) frames.set(el, requestAnimationFrame(step));
    };
    flash(el, 'm-bump');
    frames.set(el, requestAnimationFrame(step));
  }

  // A bar's value, 0 to 1: one variable, no layout.
  const bar = (el, v) => el.style.setProperty('--v', Math.max(0, Math.min(1, v)));

  return { reduced, configure, item, open, close, select, flash, count, bar };
})();
