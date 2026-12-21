// Presentation only. The resource owns focus, routing and visibility.
const Motion = (() => {
  const root = document.documentElement;
  const reduced = () => root.dataset.motion === 'reduced' || matchMedia('(prefers-reduced-motion: reduce)').matches;
  function configure(theme, motion, fallback) {
    const mode = typeof theme === 'string' ? theme : theme?.style;
    const next = ['light', 'dark', 'auto'].includes(mode) ? mode : fallback;
    if (next && root.dataset.theme !== next) root.dataset.theme = next;
    if (['full', 'reduced'].includes(motion)) root.dataset.motion = motion;
  }
  configure(window.Config?.Theme, window.Config?.ReduceMotion ? 'reduced' : undefined);
  const initialTheme = root.dataset.theme;
  addEventListener('message', ({ data }) => {
    configure(data?.theme, data?.motion, data?.action === 'init' ? initialTheme : undefined);
  });
  function visibility() { root.toggleAttribute('data-paused', document.hidden); }
  document.addEventListener('visibilitychange', visibility);
  visibility();
  function item(el, i) {
    el.style.setProperty('--i', Math.min(i, 9));
    el.classList.add('m-item');
    return el;
  }
  function flash(el, cls) {
    if (reduced() || !el) return;
    el.classList.add(cls);
    el.addEventListener('animationend', () => el.classList.remove(cls), { once:true });
  }
  const bar = (el, v) => el.style.setProperty('--v', Math.max(0, Math.min(1, v)));
  const frames = new WeakMap();
  function count(el, to, format) {
    if (el.targetValue === to) return;
    cancelAnimationFrame(frames.get(el));
    const from = el.targetValue;
    el.targetValue = to;
    if (from == null || reduced() || document.hidden) { el.textContent = format(to); return; }
    const start = performance.now();
    function tick(t) {
      if (el.targetValue !== to) return;
      const p = Math.max(0, Math.min(1, (t - start) / 320));
      el.textContent = format(Math.round(to + (from - to) * (1 - p) ** 3));
      if (p < 1 && el.isConnected) frames.set(el, requestAnimationFrame(tick));
    }
    flash(el, 'm-bump');
    frames.set(el, requestAnimationFrame(tick));
  }
  return { reduced, item, flash, bar, count };
})();
