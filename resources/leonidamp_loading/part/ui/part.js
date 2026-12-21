// One part of leonidamp_loading's clip. It shows only while it plays; a little before its end it says
// when, by the clock, so that the next part starts at that very moment; told to start at a
// time, it starts then and says so. All other parts are see-through meanwhile.
(() => {
  const clip = document.getElementById('clip');
  const post = (route, data = {}) => fetch(`/${route}`, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data) }).catch(() => {});
  const file = path => (typeof path === 'string' && /^[\w-]+(\/[\w-][\w.-]*)*$/.test(path) ? '/' + path : '');
  let told = false, timer = null, rescue = null, last = 0, going = false;

  function show() { clip.classList.remove('fading'); clip.classList.add('on'); }
  function start() {
    if (going) return; // dissolving for good: no part comes back over the game
    clearTimeout(timer);
    timer = null;
    told = false;
    show();
    clip.play().catch(() => {});
  }
  // As the video advances: once, a little before the end, when it will end.
  function watch() {
    if (clip.paused || !clip.classList.contains('on')) return;
    const left = clip.duration - clip.currentTime;
    if (clip.currentTime < last - 1) { told = false; clip.loop = false; } // went round by itself
    last = clip.currentTime;
    if (!told && Number.isFinite(left) && left < 1.2) {
      told = true;
      post('ending', { at: Date.now() + left * 1000 });
    }
  }
  clip.addEventListener('playing', watch);
  clip.addEventListener('timeupdate', watch);
  // Nobody took over at the end (the next part missing): from the start again, rather than a frozen picture.
  clip.addEventListener('ended', () => {
    clearTimeout(rescue);
    if (going) return;
    rescue = setTimeout(() => { if (clip.classList.contains('on') && clip.ended) { clip.currentTime = 0; start(); } }, 1500);
  });

  const on = {
    load(m) {
      if (!file(m.video)) return;
      going = false;
      clip.style.objectFit = m.fit === 'contain' ? 'contain' : 'cover';
      if (clip.getAttribute('src') !== file(m.video)) clip.src = file(m.video);
      clip.load();
    },
    play() { start(); },
    // Start at a time of the clock (a little ahead): from the first frame, shown then, and said.
    arm(m) {
      clearTimeout(timer);
      clip.pause();
      clip.currentTime = 0;
      const wait = Math.max(0, Number(m.at) - Date.now());
      timer = setTimeout(() => { start(); post('started'); }, wait);
    },
    // The next part starts at that time: this one gives way a moment after, whichever lies on top.
    leave(m) {
      clearTimeout(timer);
      timer = setTimeout(() => { timer = null; on.hide(); }, Math.max(0, Number(m.at) - Date.now()) + 40);
    },
    cancel() { clearTimeout(timer); timer = null; },
    pause() { clearTimeout(timer); timer = null; clip.pause(); },
    // Over: see-through, and back at the start for next time.
    hide() {
      clearTimeout(rescue);
      clip.classList.remove('on', 'fading');
      clip.pause();
      clip.currentTime = 0;
    },
    // The only part: round again by itself, without a seam.
    again() { clip.loop = true; },
    fade(m) {
      clearTimeout(timer);
      clearTimeout(rescue);
      going = told = true;
      clip.style.setProperty('--ms', `${Number(m.ms) || 0}ms`);
      clip.style.setProperty('--wait', `${Number(m.wait) || 0}ms`);
      clip.classList.add('fading');
    },
    stop() {
      clearTimeout(timer);
      clearTimeout(rescue);
      going = true;
      clip.loop = false;
      clip.classList.remove('on', 'fading');
      clip.pause();
      clip.removeAttribute('src');
      clip.load();
    },
  };
  window.addEventListener('message', ({ data }) => {
    if (data && typeof data.action === 'string' && Object.hasOwn(on, data.action)) on[data.action](data);
  });
})();
