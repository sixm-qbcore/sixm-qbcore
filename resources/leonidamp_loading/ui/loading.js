// leonidamp_loading's page: the logo, the clip, the song and their controls. client.luau says when to open,
// when the game is ready and when to stop; this page says when the player goes in, and what
// they chose (volume, mute, keep watching) so that it is theirs next time. The steps are what
// client.luau has seen happen; nothing here counts by itself.
(() => {
  const $ = id => document.getElementById(id);
  const screen = $('screen'), clip = $('clip'), logo = $('logo'), song = new Audio();
  // To client.luau, as LeonidaMP's own pages do: a route of the page's own origin.
  const post = (route, data = {}) => fetch(`/${route}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(data),
  }).catch(() => {});

  const ICONS = {
    play: '<svg viewBox="0 0 24 24"><path d="M8 5.5v13l10.5-6.5z"/></svg>',
    pause: '<svg viewBox="0 0 24 24"><path d="M7 5h3.5v14H7zM13.5 5H17v14h-3.5z"/></svg>',
    sound: '<svg viewBox="0 0 24 24"><path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4zM15 8.6a4.8 4.8 0 0 1 0 6.8l1.3 1.3a6.6 6.6 0 0 0 0-9.4zM17.6 6a8.4 8.4 0 0 1 0 12l1.3 1.3a10.2 10.2 0 0 0 0-14.6z"/></svg>',
    muted: '<svg viewBox="0 0 24 24"><path d="M4 9.5h3.5L12 5.5v13l-4.5-4H4zM15.2 9.4l1.3-1.3 2.4 2.4 2.4-2.4 1.3 1.3-2.4 2.4 2.4 2.4-1.3 1.3-2.4-2.4-2.4 2.4-1.3-1.3 2.4-2.4z"/></svg>',
    loop: '<svg viewBox="0 0 24 24"><path d="M17 3l3 3-3 3M20 6H8a4 4 0 0 0-4 4v1M7 21l-3-3 3-3M4 18h12a4 4 0 0 0 4-4v-1"/></svg>',
  };

  let words = {};
  let opened = false, ready = false, keep = false, paused = false, muted = false, leaving = false, blocked = false;
  let volume = 0.5, countdown = 0, arrive = 0, alone = 1500, left = 0, timer = null, saving = null;
  let path = null; // of the song's sound, where the game allows one: { low, gain }
  let enterTimer, finishTimer, landingTimer, driftFrame, hurryFrame;
  let step = 0, late = false, tips = [], tip = 0, tipTimer = null;
  let waves = null, waveLook = null;
  const waveColours = ['#741331', '#ac163a', '#e3173e', '#ffffff'];
  const colour = v => typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v);

  const t = (key, vars = {}) => String(words[key] ?? '').replace(/\{(\w+)\}/g, (all, name) => (name in vars ? vars[name] : all));
  const clamp = (n, lo, hi) => Math.min(hi, Math.max(lo, n));
  // A file of the resource, from its root (the page is in ui/); nothing else.
  const file = path => (typeof path === 'string' && /^[\w-]+(\/[\w-][\w.-]*)*$/.test(path) ? '/' + path : '');
  // The slider goes as the ear hears: half way is a quarter of the power.
  const level = () => (muted ? 0 : volume * volume);
  // Set the gain on the active playback path.
  function loud(v) {
    if (path) path.gain.gain.setTargetAtTime(v, path.gain.context.currentTime, 0.012);
    else song.volume = v;
  }

  function saveNow() {
    saving = null;
    post('save', { volume, muted, keep });
  }
  function save() {
    clearTimeout(saving);
    saving = setTimeout(saveNow, 300);
  }

  // ---------------------------------------------------------------- what shows

  // Nothing to watch or hear: the logo alone.
  const bare = () => screen.classList.contains('no-video') && screen.classList.contains('no-music') && !screen.classList.contains('outside');

  function draw() {
    screen.classList.toggle('bare', bare());
    $('enter').textContent = t('enter');
    $('hint').textContent = t('sound');
    drawSteps();
    $('play').innerHTML = paused ? ICONS.play : ICONS.pause;
    $('play').title = $('play').ariaLabel = paused ? t('play') : t('pause');
    $('mute').innerHTML = muted || volume === 0 ? ICONS.muted : ICONS.sound;
    $('mute').title = $('mute').ariaLabel = muted ? t('unmute') : t('mute');
    $('mute').setAttribute('aria-pressed', String(muted));
    $('volume').value = Math.round(volume * 100);
    $('volume').title = $('volume').ariaLabel = t('volume');
    $('volume').style.setProperty('--fill', `${Math.round(volume * 100)}%`);
    $('keep').hidden = countdown <= 0; // nothing to keep it from going: no button
    $('keep').innerHTML = ICONS.loop;
    $('keep').title = $('keep').ariaLabel = t('keep');
    $('keep').setAttribute('aria-pressed', String(keep));
    // The steps say it loads. With nothing to watch or hear the screen goes by itself: no "Ready", no Enter.
    // Only when the game still isn't ready after `most` the way in shows there too, and it says why.
    $('corner').hidden = ready ? bare() && !late : !line;
    $('status').textContent = t(late ? 'late' : ready ? 'ready' : 'loading');
    screen.classList.toggle('ready', ready);
    screen.classList.toggle('late', late);
    $('count').textContent = ready && !keep && timer ? left : '';
    $('enter').hidden = !ready || bare() && !late;
    $('hint').hidden = !blocked || paused || muted;
    updateWaves();
  }

  const STEPS = ['stepCore', 'stepServer', 'stepCharacters'];
  // `step`: the one being waited for, from 1; past the last, all are done.
  function drawSteps() {
    const list = $('steps');
    list.hidden = !step || !STEPS.every(key => words[key]);
    if (list.hidden) return;
    if (!list.children.length) {
      STEPS.forEach((_, i) => {
        const item = document.createElement('li'), number = document.createElement('b');
        number.textContent = i + 1;
        item.append(document.createElement('i'), number, document.createElement('bdi'));
        list.append(item);
      });
    }
    STEPS.forEach((key, i) => {
      const item = list.children[i];
      item.lastChild.textContent = t(key);
      item.toggleAttribute('data-done', i + 1 < step);
      item.toggleAttribute('data-now', i + 1 === step);
    });
  }

  // The owner's tips, one after the other while it loads.
  function drawTip(next) {
    if (next) tip += 1;
    $('tip').hidden = !tips.length;
    $('tipLabel').textContent = t('tip');
    $('tipText').textContent = tips.length ? tips[tip % tips.length] : '';
    if (next) Motion.flash($('tipText'), 'm-swap');
  }
  function name(value) {
    const own = typeof value === 'string' && value.trim().slice(0, 60) || 'LeonidaMP';
    $('name').textContent = own;
    $('wordmark').classList.toggle('long', own.length > 28);
    $('brand').hidden = own.toLowerCase() === 'leonidamp';
  }

  function updateWaves() {
    const wanted = !gone && !leaving && waveLook && path && !logo.hidden && logo.naturalWidth &&
      !screen.classList.contains('no-music') && !Motion.reduced();
    if (!wanted) {
      waves?.stop();
      waves = null;
      return;
    }
    if (!waves && typeof loadingWaves === 'function') {
      waves = loadingWaves($('waves'), logo, path.low, waveLook, waveColours);
    }
    waves?.play(!paused && !song.paused && !document.hidden && level() > 0);
  }

  let line = false;
  // How bright a colour is to the eye, 0 to 1.
  function light(rgb) {
    const [r, g, b] = rgb.map(channel => {
      const c = channel / 255;
      return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }
  const channels = value => [1, 3, 5].map(i => parseInt(value.slice(i, i + 2), 16));
  function accent(value) {
    if (value === false) {
      screen.style.removeProperty('--accent');
      screen.style.removeProperty('--on-accent');
      waveColours.splice(0, 3, '#741331', '#ac163a', '#e3173e');
      return;
    }
    if (!colour(value)) return;
    const rgb = channels(value);
    screen.style.setProperty('--accent', value);
    screen.style.setProperty('--on-accent', light(rgb) > 0.179 ? '#000' : '#fff');
    const tint = strength => 'rgb(' + rgb.map(c => Math.round(c * strength)).join(',') + ')';
    waveColours.splice(0, 3, tint(0.5), tint(0.75), value);
  }
  function dress(look) {
    const bg = look.background;
    if (Array.isArray(bg) && bg.length >= 1 && bg.length <= 3 && bg.every(colour)) {
      const stops = bg.length === 3 ? [bg[0], bg[1] + ' 34%', bg[2]] : bg;
      screen.style.setProperty('--ground', bg.length === 1 ? bg[0] : 'radial-gradient(circle at 50% 46%,' + stops.join(',') + ')');
      // The words read on the owner's own ground, whatever the player's system says.
      screen.dataset.theme = bg.reduce((sum, c) => sum + light(channels(c)), 0) / bg.length > 0.179 ? 'light' : 'dark';
    }
    line = look.loadingLine === true;
    screen.classList.toggle('no-buttons', !look.buttons);
    screen.classList.toggle('no-bars', !look.bars);
    screen.style.setProperty('--logo', look.logoSize || 1);
  }

  // ---------------------------------------------------------------- playing

  // The song, as far as the game lets a page play sound by itself: if it doesn't, the first
  // click or key starts it.
  function sing() {
    if (!song.src || paused || gone || leaving) return;
    loud(level());
    song.play().then(() => {
      if (!gone) { blocked = false; route(); draw(); }
    }).catch(() => {
      if (!gone && !paused && !song.error) { blocked = true; draw(); }
    });
  }

  function setPaused(on) {
    if (gone || leaving) return;
    paused = on;
    post('media', { paused });
    if (paused) {
      clip.pause();
      song.pause();
    } else {
      if (clip.src) clip.play().catch(() => {});
      sing();
    }
    draw();
  }

  function setMuted(on) {
    if (gone || leaving) return;
    muted = on;
    loud(level());
    if (!muted) sing();
    save();
    draw();
  }

  function setVolume(v) {
    if (gone || leaving) return;
    volume = clamp(Math.round(v * 100) / 100, 0, 1);
    if (volume > 0 && muted) muted = false;
    loud(level());
    sing();
    save();
    draw();
  }

  function setKeep(on) {
    if (gone || leaving) return;
    keep = on;
    save();
    if (ready) (keep ? stopCountdown() : startCountdown());
    draw();
  }

  // ---------------------------------------------------------------- ready, and going in

  // Nothing to stay for: in by itself. Also when the clip or the song turns out not to play.
  function settle() {
    if (!ready || late || !bare() || leaving || gone || enterTimer) return;
    stopCountdown();
    enterTimer = setTimeout(leave, alone);
  }

  function stopCountdown() {
    clearInterval(timer);
    timer = null;
  }

  function startCountdown() {
    stopCountdown();
    if (countdown <= 0) return; // it waits for them
    left = countdown;
    timer = setInterval(() => {
      left -= 1;
      if (left <= 0) {
        stopCountdown();
        leave();
      }
      draw();
    }, 1000);
  }

  // The song's path from the start: through a filter, wide open, then
  // turned down. On the way in the filter closes, as if the music were further and further away.
  // Made only then, it would cut the song for a moment. Only where the game lets a page make
  // sound this way at once; asleep, it would silence it.
  const FULL = 18000, FAR = 260; // Hz: all of the song, and what is heard of it from afar
  function route() {
    if (path || leaving) return;
    let ctx = null;
    try {
      ctx = new AudioContext();
      if (ctx.state !== 'running') throw new Error('asleep');
      const low = ctx.createBiquadFilter(), gain = ctx.createGain();
      low.type = 'lowpass';
      low.frequency.value = FULL;
      gain.gain.value = level();
      ctx.createMediaElementSource(song).connect(low).connect(gain).connect(ctx.destination);
      song.volume = 1;
      path = { low, gain };
      ctx.addEventListener('statechange', () => { if (ctx.state !== 'running' && ctx.state !== 'closed') ctx.resume().catch(() => {}); });
    } catch {
      ctx?.close().catch(() => {});
    }
  }

  // The song from its volume to nothing in `ms`, under the world's own sounds as they come.
  function drift(ms, cinema) {
    const from = level(), start = performance.now();
    const step = now => {
      const k = clamp((now - start) / ms, 0, 1), eased = k * k * (3 - 2 * k);
      if (!gone) loud(from * Math.pow(1 - eased, 0.9) * hurried);
      if (path && cinema) path.low.frequency.value = FULL * Math.pow(FAR / FULL, eased);
      if (k < 1 && !gone) driftFrame = requestAnimationFrame(step);
    };
    driftFrame = requestAnimationFrame(step);
  }

  let gone = false, hurried = 1, since = 0;
  // This page can stay resident after joining. Release its decoders and
  // graph even when a resource stop interrupts the transition.
  function stop() {
    screen.hidden = true;
    screen.classList.remove('is-open');
    clearInterval(tipTimer);
    if (gone) return;
    gone = true;
    updateWaves();
    opened = blocked = false;
    stopCountdown();
    clearTimeout(enterTimer);
    clearTimeout(finishTimer);
    clearTimeout(landingTimer);
    cancelAnimationFrame(driftFrame);
    cancelAnimationFrame(hurryFrame);
    if (saving !== null) { clearTimeout(saving); saveNow(); }
    if (path) {
      path.gain.context.close().catch(() => {});
      path = null;
    }
    for (const media of [clip, song]) {
      media.pause();
      media.removeAttribute('src');
      media.load();
    }
  }

  function finish() {
    if (gone) return;
    stop();
    post('close');
  }

  // Going in. With `arrive`, one shot: the buttons go, film bars close in, the clip dissolves
  // into the world seen from above while the camera comes down to them; the bars open as it lands.
  function leave() {
    if (gone) return;
    if (leaving) return hurry();
    if (!ready) return;
    leaving = true;
    updateWaves();
    since = performance.now();
    finishTimer = setTimeout(finish, (arrive > 0 ? arrive : 900) + 50); // first: whatever goes wrong below, they get in
    stopCountdown();
    const cinema = arrive > 0, ms = cinema ? arrive : 900;
    const dissolve = cinema ? Math.min(2600, ms * 0.5) : 900, before = cinema ? Math.min(350, ms * 0.1) : 0;
    screen.style.setProperty('--dissolve', `${dissolve}ms`);
    screen.style.setProperty('--before', `${before}ms`);
    screen.classList.add('leaving');
    if (cinema) screen.classList.add('cinema');
    post('leaving', { ms: dissolve, wait: before });
    drift(ms, cinema);
    if (cinema) landingTimer = setTimeout(() => screen.classList.add('landing'), Math.max(0, ms - 800));
  }

  // Pressed again on the way: straight to the game.
  function hurry() {
    if (gone || hurryFrame || performance.now() - since < 600) return; // a double click isn't that
    screen.classList.add('hurry');
    const start = performance.now();
    const quick = now => { hurried = clamp(1 - (now - start) / 300, 0, 1); if (hurried > 0) hurryFrame = requestAnimationFrame(quick); };
    hurryFrame = requestAnimationFrame(quick);
    // Never postpone the existing completion deadline.
    clearTimeout(finishTimer);
    finishTimer = setTimeout(finish, Math.min(350, (arrive || 900) + 50 - (start - since)));
  }

  // ---------------------------------------------------------------- messages from the game

  const on = {
    open(m) {
      words = m.words && typeof m.words === 'object' ? m.words : words;
      volume = clamp(Number(m.volume) || 0, 0, 1);
      muted = m.muted === true;
      keep = m.keep === true;
      countdown = clamp(Math.floor(Number(m.countdown) || 0), 0, 60);
      arrive = clamp(Number(m.arrive) || 0, 0, 10000);
      alone = clamp(Number(m.alone) || 0, 0, 60000);
      if (m.look) dress(m.look);
      accent(m.accent);
      document.documentElement.style.setProperty('--video-dim', String(clamp(Number(m.dim) || 0, 0, 1)));
      clip.style.objectFit = m.fit === 'contain' ? 'contain' : 'cover';
      if (!opened) {
        opened = true;
        if (file(m.logo)) {
          waveLook = m.waves === false ? null : (m.look || {});
          logo.hidden = false;
          logo.src = file(m.logo);
          $('cover').hidden = false;
        }
        if (file(m.video)) {
          clip.src = file(m.video);
          clip.play().catch(() => {});
        } else {
          screen.classList.add('no-video');
        }
        if (file(m.music)) {
          song.src = file(m.music);
          song.loop = true;
          song.preload = 'auto';
          if (waveLook) {
            // Only a song needs them, so nobody else waits for the file.
            const script = document.createElement('script');
            script.src = 'waves.js';
            script.onload = updateWaves;
            document.head.append(script);
          }
          route();
          sing();
        } else {
          screen.classList.add('no-music');
        }
      }
      name(m.name);
      step = Number(m.step) || 0;
      tips = Array.isArray(m.tips) ? m.tips.filter(x => typeof x === 'string' && x) : [];
      drawTip();
      clearInterval(tipTimer);
      if (tips.length > 1) tipTimer = setInterval(() => { if (!document.hidden) drawTip(true); }, 9000);
      draw();
      if (screen.hidden) { screen.hidden = false; Motion.open(); }
      post('hello');
    },
    // Something was done: the next is waited for. All of it after all, though it was late: in as usual.
    step(m) {
      step = Number(m.at) || 0;
      if (step > STEPS.length) late = false;
      settle();
      draw();
    },
    // `late`: the game isn't, but they waited long enough to choose for themselves.
    ready(m) {
      if (ready) return;
      ready = true;
      late = m.late === true;
      if (bare()) settle();
      else if (!keep) startCountdown();
      draw();
    },
    words(m) {
      if (m.words && typeof m.words === 'object') words = m.words;
      if (Array.isArray(m.tips)) tips = m.tips;
      drawTip();
      draw();
    },
    // motion.js has applied the current theme and motion preference.
    theme(m) { accent(m.accent); updateWaves(); },
    // The clip plays in parts, on pages under this one: this one's own clip and background give way.
    clip() {
      screen.classList.add('outside');
      clip.pause();
      clip.removeAttribute('src');
      draw();
    },
    // client.luau asks if this page is still there: told nothing, it lets the player go. One that
    // never got as far as showing isn't there.
    alive() { if (!screen.hidden && !gone) post('alive'); },
    stop,
    // After `stop`: what never came, over the world, until client.luau takes it away.
    failed(m) {
      if (!gone) return;
      if (m.words && typeof m.words === 'object') words = m.words;
      step = Number(m.step) || 0;
      name(m.name);
      $('brand').lastChild.data = $('name').textContent;
      $('brand').hidden = false;
      $('name').textContent = t('failed');
      drawSteps();
      delete screen.dataset.theme;
      screen.classList.remove('leaving', 'cinema', 'hurry');
      screen.classList.add('failed');
      screen.hidden = false;
      Motion.open();
    },
  };

  // ---------------------------------------------------------------- the player's hands

  logo.addEventListener('error', () => { logo.hidden = true; updateWaves(); });
  logo.addEventListener('load', () => { logo.classList.add('in'); updateWaves(); });
  song.addEventListener('playing', updateWaves);
  document.addEventListener('visibilitychange', updateWaves);
  matchMedia('(prefers-reduced-motion: reduce)').addEventListener('change', updateWaves);
  clip.addEventListener('playing', () => screen.classList.add('playing'));
  clip.addEventListener('error', () => { screen.classList.add('no-video'); settle(); draw(); });
  song.addEventListener('error', () => { screen.classList.add('no-music'); blocked = false; settle(); draw(); });

  $('play').addEventListener('click', () => setPaused(!paused));
  $('mute').addEventListener('click', () => setMuted(!muted));
  $('volume').addEventListener('input', e => setVolume(Number(e.target.value) / 100));
  $('keep').addEventListener('click', () => setKeep(!keep));
  $('enter').addEventListener('click', leave);
  $('hint').addEventListener('click', sing);
  // A button keeps no focus after a click: Space and Enter are the shortcuts', not its.
  document.addEventListener('click', e => e.target.closest?.('button')?.blur());
  // Any click or key may be the one that lets the song play.
  document.addEventListener('pointerdown', () => { if (leaving) hurry(); else if (blocked) sing(); }, true);

  document.addEventListener('keydown', e => {
    const key = e.key.toLowerCase();
    if (leaving && (key === 'enter' || key === 'escape') && !e.repeat) return hurry();
    if (!opened || leaving) return;
    if (blocked) sing();
    if (key === ' ' || key === 'spacebar') setPaused(!paused);
    else if (key === 'm') setMuted(!muted);
    else if (key === 'arrowup') setVolume(volume + 0.05);
    else if (key === 'arrowdown') setVolume(volume - 0.05);
    else if (key === 'k' && countdown > 0) setKeep(!keep);
    else if ((key === 'enter' || key === 'escape') && ready) leave();
    else return;
    e.preventDefault();
  });

  // Last: a page that broke on the way here hears nothing, answers nothing, and is let go.
  window.addEventListener('message', ({ data }) => {
    if (data && (!gone || data.action === 'failed' || data.action === 'stop') && typeof data.action === 'string' && Object.hasOwn(on, data.action)) on[data.action](data);
  });
  window.addEventListener('pagehide', stop, { once: true });

  // The faces of the first picture, before it is asked for: no text that changes its shape.
  for (const face of ['italic 800', 'italic 700', '400', '600']) document.fonts.load(`${face} 1em ${face[0] === 'i' ? '"Barlow Condensed"' : 'Barlow'}`).catch(() => {});
  post('hello');

  // index.html?demo shows it in a browser, the game ready after six seconds.
  if (/[?&]demo\b/.test(location.search)) {
    on.open({
      words: { loading: 'Loading', ready: 'Ready', enter: 'Enter', keep: 'Keep watching, in a loop', play: 'Play', pause: 'Pause',
        mute: 'Mute', unmute: 'Sound on', volume: 'Volume', sound: 'Click for sound', tip: 'Tip',
        stepCore: 'Starting the city', stepServer: 'Asking the server', stepCharacters: 'Fetching your characters' },
      name: 'My server', step: 1, tips: ['A tip from config.luau.', 'And the next one.'],
      logo: 'ui/leonidamp.webp', video: 'media/clip.webm', music: 'media/song.ogg', volume: 0.5, countdown: 0, arrive: 5000, dim: 0.2,
    });
    for (const at of [2, 3, 4]) setTimeout(() => on.step({ at }), at * 1400);
    setTimeout(() => on.ready({}), 6000);
  }
})();
