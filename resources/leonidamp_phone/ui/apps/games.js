// Four small games of our own: Moray (an eel in the reef), Skyline (a tower, floor by floor), Keepsakes (pairs) and High
// Tide (numbers that wash together). Each has a front with the city's table, and a screen to play on. Nothing is drawn while
// nobody plays: away from the screen a game waits. Black, white and red, in both themes. Wide, the field is at the left and
// score, best and table are at the right; folding changes only that, the game goes on.
'use strict';
(() => {
  const K = OS.kit, { h, s, icon } = K, arr = OS.arr;
  const G = (k, f) => OS.sayIn('game', k, f);
  OS.addWords('game', {
    en: { play: 'Play', goOn: 'Go on', again: 'Play again', newGame: 'New game', leave: 'Leave', paused: 'Paused', best: 'Best', score: 'Score', record: 'New best', over: 'Game over', table: 'Best in the city', you: 'You', first: 'Nobody yet. Be the first.', rank: 'No. {n} in the city', all: 'All', offTable: 'The city’s table missed this one; your phone kept it.', pause: 'Pause', ready: 'Ready' },
    fr: { play: 'Jouer', goOn: 'Continuer', again: 'Rejouer', newGame: 'Nouvelle partie', leave: 'Quitter', paused: 'Pause', best: 'Record', score: 'Score', record: 'Nouveau record', over: 'Partie terminée', table: 'Les meilleurs de la ville', you: 'Vous', first: 'Personne encore. Soyez le premier.', rank: 'N° {n} de la ville', all: 'Tous', offTable: 'Le tableau de la ville l’a manqué ; votre téléphone l’a gardé.', pause: 'Pause', ready: 'Prêt' },
  });
  const num = (n) => Number(n).toLocaleString('en-US');
  const KEYS = { ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', w: 'up', s: 'down', a: 'left', d: 'right', W: 'up', S: 'down', A: 'left', D: 'right', Enter: 'enter', ' ': 'enter' };

  // The screen to play on. make(api) -> {el, nav(dir), frame(dt, t), go(), stop(), keep()}. api: score(n), over(title), sound(name).
  function playScreen(ctx, spec, resume) {
    let run = false, ended = false, rest = 0, side, raf = 0, last = 0, game, score = 0, root, cover, scoreEl, bestEl, pauseB, shown = false, offs = [];
    const id = ctx.id, best = () => Math.max(ctx.kept('best', 0), ctx.mine ?? 0);
    const visible = () => shown && OS.state.open && !OS.state.locked && OS.front() === id && !OS.overOpen();
    // While this screen is up the keys are the game's, not the feet's.
    let typing = false;
    const grab = (on) => { if (typing !== on) { typing = on; OS.post('typing', { on }); } };
    const setScore = (n) => { if (n === score) return; score = n; scoreEl.textContent = num(n); const c = cover.querySelector('strong'); if (c) c.textContent = num(n); bestEl.textContent = num(Math.max(best(), n)); OS.move(scoreEl, { transform: 'scale(1)' }, { from: { transform: 'scale(1.18)' }, ms: 260, ease: OS.EASE.out }); };
    function loop(t) { raf = 0; if (!run) return; if (!visible()) return pause(); const dt = t < rest ? 0 : Math.min(0.05, (t - last) / 1000 || 0); last = t; OS.safe(game.frame, dt, t / 1000); if (run) raf = requestAnimationFrame(loop); }
    function go() { cover.replaceChildren(); cover.hidden = true; pauseB.disabled = false; run = true; last = performance.now(); game.go?.(); if (game.frame && !raf) raf = requestAnimationFrame(loop); grab(true); OS.focus.first(); }
    function pause() { if (!run) return; run = false; cancelAnimationFrame(raf); raf = 0; game.stop?.(); keep(); if (!ended) curtain(G('paused'), null, [[G('goOn'), go, 'main'], [G('newGame'), fresh], [G('leave'), () => ctx.pop()]]); if (!OS.state.open || OS.front() !== id) grab(false); }
    function curtain(title, extra, buttons) {
      pauseB.disabled = true;
      cover.replaceChildren(h('div', { class: 'gm-box' }, h('b', {}, title), h('strong', {}, num(score)), extra, h('div', {}, ...buttons.map(([label, fn, kind], i) => { const b = K.button(label, fn, { kind: kind ?? 'soft', wide: true, k: `g-${i}` }); if (!i) b.dataset.first = ''; return b; }))));
      cover.hidden = false;
      OS.move(cover, { opacity: '1' }, { from: { opacity: '0' }, ms: 220 }); OS.move(cover.firstChild, { transform: 'scale(1)' }, { from: { transform: 'scale(.9)' }, ms: 360, ease: OS.EASE.pop });
      OS.focus.first();
    }
    const keep = () => { const v = game?.keep?.(); if (v !== undefined) ctx.keep('run', ended ? null : v); };
    // The best stays on the phone; the city's table takes what the server believes.
    async function tell() { const n = score; if (n <= 0) return null; const top = n > best(); if (top) ctx.keep('best', n); const r = await ctx.ask('score', { score: n }); if (r.ok) ctx.front?.(); return { top, ok: r.ok }; }
    async function over(title) {
      if (ended) return;
      ended = true; run = false; cancelAnimationFrame(raf); raf = 0; keep(); OS.sound('end');
      const note = h('p', {}, score > best() && score > 0 ? G('record') : `${G('best')} ${num(best())}`), t = tell();
      setTimeout(() => { if (root.isConnected) curtain(title ?? G('over'), note, [[G('again'), fresh, 'main'], [G('leave'), () => ctx.pop()]]); }, 420);
      const r = await t;
      if (r && !r.ok && r.top) note.textContent = G('offTable');
    }
    function fresh() { if (!ended && score > 0) tell(); ended = false; ctx.keep('run', null); begin(null); }
    function begin(from) {
      game?.stop?.(); game?.end?.(); score = 0; ended = false; scoreEl.textContent = '0'; bestEl.textContent = num(best());
      ctx.ask('start', { on: !!from }); topTable(ctx, side);
      game = spec.make({ score: setScore, over, sound: OS.sound, from, running: () => run, text: ctx.lang });
      root.querySelector('.gm-field').replaceChildren(game.el);
      go();
    }
    const heard = (e) => {
      if (!visible() || e.ctrlKey || e.metaKey || e.altKey) return;
      if (run && (e.key === 'p' || e.key === 'P')) { e.preventDefault(); e.stopImmediatePropagation(); return pause(); }
      const d = KEYS[e.key];
      if (!run || !d || !game.nav) return;
      e.preventDefault(); e.stopImmediatePropagation();
      if (!(e.repeat && d === 'enter')) game.nav(d);
    };
    return {
      title: spec.id, bare: true, ink: 'light',
      onNav: (d) => { if (!run) return false; if (d === 'back') { pause(); return true; } if (!game.nav) return false; game.nav(d); return true; },
      onBack: () => { if (!run) return false; pause(); return true; },
      onShow() { shown = true; addEventListener('keydown', heard, true); offs = [OS.on('form', () => { rest = performance.now() + 1100; }), OS.on('shut', () => { pause(); grab(false); }), OS.on('front', (f) => { if (f !== id) { pause(); grab(false); } else if (shown) grab(true); }), OS.on('open', () => { if (visible()) grab(true); })]; begin(resume); },
      onHide() { run = false; cancelAnimationFrame(raf); raf = 0; if (!ended) { keep(); if (!game.keep && score > 0) { ended = true; tell(); } } shown = false; removeEventListener('keydown', heard, true); for (const f of offs.splice(0)) f(); grab(false); game?.stop?.(); game?.end?.(); ctx.front?.(); },
      body(el) {
        scoreEl = h('b', { class: 'num' }, '0'); bestEl = h('span', { class: 'num' }, num(best())); pauseB = K.iconButton('pause', G('pause'), pause); cover = h('div', { class: 'gm-cover', hidden: true }); side = h('section', { class: 'gm-table' });
        root = h('div', { class: `gm gm-${spec.id}` }, h('div', { class: 'gm-hud' }, h('h2', {}, ctx.lang('app')), h('div', {}, h('small', {}, G('score')), scoreEl), h('div', {}, h('small', {}, G('best')), bestEl), pauseB, side), h('div', { class: 'gm-field' }), cover);
        el.append(root);
      },
    };
  }
  // The city's table, into `into`.
  async function topTable(ctx, into, then) {
    const line = (x, i) => h('div', { class: `gm-line${x.me ? ' me' : ''}` }, h('i', {}, String(i)), h('span', { class: 'num' }, x.me ? `${G('you')} · ${x.number ?? ''}` : x.number ?? '–'), h('b', { class: 'num' }, num(x.score)));
    const r = await ctx.ask('top');
    if (!into?.isConnected) return;
    if (!r.ok) return void (r.why !== 'slow' && into.replaceChildren(h('p', {}, ctx.why(r))));
    ctx.mine = r.data.mine ?? 0; then?.();
    const list = arr(r.data.list), at = list.findIndex((x) => x.me);
    into.replaceChildren(h('header', {}, h('b', {}, G('table')), list.length > 5 && h('button', { 'data-k': 'all', onclick: () => OS.sheet({ title: G('table'), body: (e) => e.append(h('div', { class: 'gm-table in' }, ...list.map((x, i) => line(x, i + 1)))) }) }, G('all'))), ...(list.length ? list.slice(0, 5).map((x, i) => line(x, i + 1)) : [h('p', {}, G('first'))]));
    if (at > 4 || at < 0 && r.data.mine) into.append(line({ me: true, number: OS.state.me.number, score: r.data.mine }, r.data.rank));
  }
  // The front: its picture, its best, the city's table.
  function frontScreen(ctx, spec) {
    let table, buttons, bestEl;
    const load = () => topTable(ctx, table, draw);
    const draw = () => {
      const saved = ctx.kept('run'), play = (from) => ctx.push(playScreen(ctx, spec, from)), one = K.button(saved ? G('goOn') : G('play'), () => play(ctx.kept('run') ?? null), { kind: 'main', icon: 'play', wide: true, k: 'play' });
      one.dataset.first = '';
      buttons.replaceChildren(one, ...(saved ? [K.button(G('newGame'), () => { ctx.keep('run', null); play(null); }, { wide: true, k: 'new' })] : []));
      bestEl.textContent = num(Math.max(ctx.kept('best', 0), ctx.mine ?? 0));
    };
    ctx.front = () => { if (buttons?.isConnected) { draw(); load(); } };
    return {
      title: ctx.lang('app'), bare: true, ink: 'light',
      body(el) {
        table = h('section', { class: 'gm-table' }); buttons = h('div', { class: 'gm-go' }); bestEl = h('b', { class: 'num' });
        el.append(h('div', { class: `gm-front gm-${spec.id}` }, h('div', { class: 'gm-art', 'aria-hidden': 'true' }, spec.art()), h('div', { class: 'gm-side' }, h('h1', { class: 'gm-name' }, h('span', {}, ctx.lang('app'))), h('p', { class: 'gm-how' }, ctx.lang('how')), h('div', { class: 'gm-best' }, icon('trophy'), h('span', {}, G('best')), bestEl), buttons, table)));
        draw(); load();
      },
    };
  }
  const game = (spec) => OS.app({ id: spec.id, icon: spec.icon, group: 'play', split: false, words: spec.words, open(ctx, p, fresh) { if (fresh) ctx.push(frontScreen(ctx, spec)); } });

  // A sharp canvas in the page's own pixels.
  function canvas(w, h_) { const c = document.createElement('canvas'), k = 1.5; c.width = w * k; c.height = h_ * k; c.style.width = `${w}px`; c.style.height = `${h_}px`; const g = c.getContext('2d'); g.scale(k, k); return [c, g]; }
  const disc = (g, x, y, r) => { g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); };
  const sparks = () => { const list = []; return { list, add(x, y, n, colour, v = 120, up = 0) { for (let i = 0; i < n; i++) { const a = Math.random() * 6.3, q = v * (0.4 + Math.random() * 0.8); list.push({ x, y, vx: Math.cos(a) * q, vy: Math.sin(a) * q - up, t: 0, life: 0.45 + Math.random() * 0.4, r: 2 + Math.random() * 3, c: Array.isArray(colour) ? colour[i % colour.length] : colour }); } }, draw(g, dt, fall = 0) { for (let i = list.length - 1; i >= 0; i--) { const p = list[i]; p.t += dt; if (p.t > p.life) { list.splice(i, 1); continue; } p.vy += fall * dt; p.x += p.vx * dt; p.y += p.vy * dt; g.globalAlpha = 1 - p.t / p.life; g.fillStyle = p.c; g.fillRect(p.x - p.r, p.y - p.r, p.r * 2, p.r * 2); } g.globalAlpha = 1; } }; };

  // ================================================================== Moray
  const W = 16, H = 21, C = 28;
  const DIRS = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] };
  function reef() {
    const [c, g] = canvas(W * C, H * C), sky = g.createLinearGradient(0, 0, 0, H * C);
    sky.addColorStop(0, '#1c1c1f'); sky.addColorStop(1, '#0b0b0c'); g.fillStyle = sky; g.fillRect(0, 0, W * C, H * C);
    g.fillStyle = 'rgba(255,255,255,.028)'; for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) if ((x + y) % 2) g.fillRect(x * C, y * C, C, C);
    g.fillStyle = 'rgba(255,255,255,.045)'; for (let i = 0; i < 5; i++) { const x = 20 + i * 96; g.beginPath(); g.moveTo(x, 0); g.lineTo(x + 34, 0); g.lineTo(x + 150, H * C); g.lineTo(x + 50, H * C); g.fill(); }
    const coral = (x, y, k, col) => { g.strokeStyle = col; g.lineCap = 'butt'; const arm = (px, py, a, l, w) => { if (l < 7) return; const qx = px + Math.cos(a) * l, qy = py + Math.sin(a) * l; g.lineWidth = w; g.beginPath(); g.moveTo(px, py); g.lineTo(qx, qy); g.stroke(); arm(qx, qy, a - 0.45, l * 0.72, w * 0.74); arm(qx, qy, a + 0.5, l * 0.7, w * 0.74); }; arm(x, y, -1.57, 26 * k, 8 * k); };
    coral(34, 594, 1.1, '#3a3a3e'); coral(410, 594, 1.3, '#46464c'); coral(338, 598, 0.8, '#5c0a19'); coral(110, 600, 0.75, '#2a2a2e');
    return c;
  }
  // The eel along its points: [x, y] in pixels, the head first.
  function eel(g, pts, open, dead, t = 0) {
    if (pts.length < 2) return;
    const path = (w, col) => { g.strokeStyle = col; g.lineWidth = w; g.lineJoin = g.lineCap = 'round'; g.beginPath(); pts.forEach(([x, y], i) => (i ? g.lineTo(x, y) : g.moveTo(x, y))); g.stroke(); };
    path(24, 'rgba(0,0,0,.6)'); path(20, dead ? '#55555b' : '#c9c9c5'); path(13, dead ? '#77777c' : '#f2f2f2'); path(4, dead ? '#8a8a91' : '#ffffff');
    g.fillStyle = dead ? '#3a3a3e' : '#0b0b0c';
    let run = 0; for (let i = 1; i < pts.length; i++) { const [ax, ay] = pts[i - 1], [bx, by] = pts[i], l = Math.hypot(bx - ax, by - ay) || 1; for (let q = 14 - (run % 14); q < l; q += 14) { const n = Math.floor((run + q) / 14), side = n % 2 ? 5.5 : -5.5, u = q / l; disc(g, ax + (bx - ax) * u - ((by - ay) / l) * side, ay + (by - ay) * u + ((bx - ax) / l) * side, 2.3); } run += l; }
    const [hx, hy] = pts[0], [nx, ny] = pts[1], a = Math.atan2(hy - ny, hx - nx);
    g.save(); g.translate(hx, hy); g.rotate(a);
    g.fillStyle = dead ? '#55555b' : '#c9c9c5'; g.beginPath(); g.ellipse(1, 0, 16, 13, 0, 0, 7); g.fill(); g.fillStyle = dead ? '#77777c' : '#f2f2f2'; g.beginPath(); g.ellipse(0, 0, 13, 9.5, 0, 0, 7); g.fill();
    const m = 0.12 + open * 0.55; g.fillStyle = '#e3173e'; g.beginPath(); g.moveTo(5, 0); g.arc(5, 0, 13, -m, m); g.fill();
    for (const q of [-1, 1]) { g.fillStyle = dead ? '#c9c9c5' : '#e3173e'; disc(g, 2, q * 7.5, 4.6); g.fillStyle = '#0b0b0c'; if (dead) { g.fillRect(-1, q * 7.5 - 1, 6, 2); } else disc(g, 3.4, q * 7.5, 2.3); }
    g.restore();
  }
  function shrimp(g, x, y, t) { g.save(); g.translate(x, y + Math.sin(t * 3.2) * 2); g.rotate(Math.sin(t * 2) * 0.16); g.fillStyle = 'rgba(227,23,62,.24)'; disc(g, 0, 0, 15); g.lineCap = 'round'; for (const [r, w, c] of [[6.5, 8.5, '#e3173e'], [6.5, 4, '#ff8197']]) { g.strokeStyle = c; g.lineWidth = w; g.beginPath(); g.arc(0, 0, r, -0.7, 3.5); g.stroke(); } g.fillStyle = '#e3173e'; g.beginPath(); g.moveTo(-6, -1); g.lineTo(-14, -8); g.lineTo(-3, -8); g.fill(); g.fillStyle = '#fff'; disc(g, 5.4, -4.2, 1.7); g.strokeStyle = '#ff8197'; g.lineWidth = 1.3; g.beginPath(); g.moveTo(6, -6); g.quadraticCurveTo(11, -14, 15, -10); g.stroke(); g.restore(); }
  function pearl(g, x, y, t, left) { const r = 9 + Math.sin(t * 5) * 0.8; g.fillStyle = `rgba(255,255,255,${0.14 + 0.1 * Math.sin(t * 5)})`; disc(g, x, y, r + 8); const p = g.createRadialGradient(x - 3, y - 4, 1, x, y, r); p.addColorStop(0, '#fff'); p.addColorStop(0.6, '#dededa'); p.addColorStop(1, '#8a8a91'); g.fillStyle = p; disc(g, x, y, r); g.strokeStyle = '#fff'; g.lineWidth = 2.5; g.beginPath(); g.arc(x, y, r + 5, -1.57, -1.57 + 6.283 * left); g.stroke(); }
  game({
    id: 'serpent', icon: 'game',
    words: { en: { app: 'Moray', how: 'Steer the eel to the shrimps. Mind the reef, and your own tail.' }, fr: { app: 'Murène', how: 'Guidez la murène vers les crevettes. Gare au récif, et à votre queue.' } },
    art() { const [c, g] = canvas(472, 330); g.drawImage(reef(), 0, -290, 472, 620); const pts = Array.from({ length: 46 }, (_, i) => [340 - i * 7, 176 + Math.sin(i / 6.2) * 62]); g.save(); g.translate(236, 176); g.scale(1.35, 1.35); g.translate(-236, -176); eel(g, pts, 0.8); shrimp(g, 362, 128, 0.4); g.restore(); g.fillStyle = 'rgba(255,255,255,.4)'; for (const [x, y, r] of [[60, 60, 5], [84, 38, 3], [70, 24, 2], [420, 270, 4], [436, 246, 2.5]]) disc(g, x, y, r); return c; },
    make(api) {
      const [c, g] = canvas(W * C, H * C), back = reef(), fx = sparks(), el = h('div', { class: 'gm-reef' }, c);
      let body = Array.from({ length: 5 }, (_, i) => [7 - i, 10]), dir = 'right', want = [], t = 0, gone = [2, 10], food, gem = null, eaten = 0, score = 0, wait = 0.9, dead = 0, bite = 0, now = 0;
      const free = () => { let p; do p = [1 + Math.floor(Math.random() * (W - 2)), 1 + Math.floor(Math.random() * (H - 2))]; while (body.some(([x, y]) => x === p[0] && y === p[1]) || (food && food[0] === p[0] && food[1] === p[1])); return p; };
      const px = ([x, y]) => [x * C + C / 2, y * C + C / 2];
      food = [11, 10];
      function turn(d) { const at = want.at(-1) ?? dir, [a, b] = DIRS[d], [x, y] = DIRS[at]; if (want.length < 2 && d !== at && !(a === -x && b === -y)) want.push(d); }
      function step() {
        dir = want.shift() ?? dir;
        const [dx, dy] = DIRS[dir], n = [body[0][0] + dx, body[0][1] + dy], eats = n[0] === food[0] && n[1] === food[1], gems = gem && n[0] === gem.at[0] && n[1] === gem.at[1];
        if (n[0] < 0 || n[1] < 0 || n[0] >= W || n[1] >= H || body.slice(0, eats ? undefined : -1).some(([x, y]) => x === n[0] && y === n[1])) { dead = 0.001; fx.add(...px(body[0]), 16, ['#fff', '#e3173e'], 170); api.sound('lock'); return; }
        body.unshift(n);
        if (gems) { score += 50; gem = null; bite = 0.2; api.sound('paid'); fx.add(...px(n), 18, ['#fff', '#e3173e'], 150); }
        if (eats) { eaten++; score += 10; bite = 0.2; api.sound('tap'); fx.add(...px(n), 9, ['#ff8197', '#fff'], 90, 30); food = free(); gone = null; if (eaten % 6 === 0) gem = { at: free(), left: 1 }; } else gone = body.pop();
        api.score(score);
      }
      // Pressed: it swims that way, seen from its head.
      c.addEventListener('pointerdown', (e) => { if (!api.running()) return; const r = c.getBoundingClientRect(), [hx, hy] = px(body[0]), x = ((e.clientX - r.left) / r.width) * W * C - hx, y = ((e.clientY - r.top) / r.height) * H * C - hy, [ax] = DIRS[want.at(-1) ?? dir]; turn(ax ? (y > 0 ? 'down' : 'up') : x > 0 ? 'right' : 'left'); });
      return {
        el, nav: (d) => { if (DIRS[d]) turn(d); }, go: () => { if (body) wait = Math.max(wait, 0.7); },
        frame(dt) {
          now += dt;
          const pace = Math.max(0.082, 0.185 - eaten * 0.0026);
          if (dead) { dead += dt; if (dead > 0.7) { api.over(); return; } } else if (wait > 0) { wait -= dt; if (wait <= 0) t = pace; } else { t += dt; while (t >= pace && !dead) { t -= pace; step(); } if (gem && (gem.left -= dt / 7) <= 0) gem = null; }
          // The head glides into its cell and the tail out of the one it left, so a turn never jumps.
          const u = dead || wait > 0 ? 1 : t / pace, pts = body.map(px), go = (a, b) => [a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u];
          if (gone && !dead) pts.push(go(px(gone), pts.at(-1)));
          pts[0] = go(pts[1], pts[0]); if (u < 0.02) pts.shift();
          bite = Math.max(0, bite - dt);
          const near = Math.hypot(body[0][0] - food[0], body[0][1] - food[1]) < 3.2 ? 0.9 : 0;
          g.drawImage(back, 0, 0, W * C, H * C); shrimp(g, ...px(food), now); if (gem) pearl(g, ...px(gem.at), now, gem.left);
          g.save(); if (dead) g.translate(Math.sin(dead * 60) * 6 * Math.max(0, 0.4 - dead), 0); eel(g, pts, bite ? 0.1 : near, !!dead); g.restore(); fx.draw(g, dt);
          if (wait > 0) { g.fillStyle = 'rgba(255,255,255,.95)'; g.font = "italic 800 44px 'Barlow Condensed'"; g.textAlign = 'center'; g.fillText(G('ready').toUpperCase(), (W * C) / 2, 210); }
        },
      };
    },
  });

  // ================================================================== Skyline
  const TW = 472, TH = 760, FH = 38;
  // Storeys: white, greys and black go round, each fifth is red.
  const COATS = [['#f2f2f2', '#c9c9c5', '#0b0b0c'], ['#8a8a91', '#6b6b72', '#0b0b0c'], ['#2a2a2e', '#1c1c1f', '#f2f2f2'], ['#c9c9c5', '#a6a6ab', '#0b0b0c'], ['#e3173e', '#b9123a', '#f2f2f2']];
  function storey(g, x, y, w, n, lit = 1) {
    const [a, b, c] = COATS[n % 5]; g.fillStyle = a; g.fillRect(x, y, w, FH); g.fillStyle = b; g.fillRect(x + w * 0.72, y, w * 0.28, FH); g.fillStyle = n % 5 === 2 ? '#55555b' : '#fff'; g.fillRect(x, y, w, 2); g.fillStyle = 'rgba(0,0,0,.45)'; g.fillRect(x, y + FH - 3, w, 3);
    const k = Math.floor((w - 10) / 21); if (k > 0) { const gap = (w - k * 13) / (k + 1); for (let i = 0; i < k; i++) { g.fillStyle = c; g.globalAlpha = lit && (i * 5 + n * 3) % 4 ? 1 : 0.28; g.fillRect(x + gap + i * (13 + gap), y + 11, 13, 17); } g.globalAlpha = 1; }
  }
  // Bands of dusk that sink as the tower grows: red below, night above.
  function dusk(g, up, stars) {
    g.fillStyle = '#0b0b0c'; g.fillRect(0, 0, TW, TH);
    const low = up * 0.4; [[250, '#1f070d'], [340, '#3f0a14'], [420, '#6a0c20'], [500, '#94102a'], [580, '#c3143a']].forEach(([y, c]) => { if (y + low < TH) { g.fillStyle = c; g.fillRect(0, y + low, TW, TH); } });
    g.fillStyle = '#fff'; const k = Math.min(1, up / 900); for (const [x, y, r] of stars) { const q = (y + up * 0.12) % TH; if (q > 250 + low) continue; g.globalAlpha = 0.25 + 0.6 * k; g.fillRect(x, q, r, r); } g.globalAlpha = 1;
    if (430 + low < TH + 90) { g.fillStyle = '#f2f2f2'; disc(g, 360, 430 + low, 78); }
    const y0 = TH + up * 0.5; if (y0 - 330 < TH) { g.fillStyle = '#16060b'; for (const [x, w, z] of [[0, 52, 210], [48, 38, 280], [92, 64, 170], [150, 30, 246], [176, 58, 196], [230, 44, 300], [280, 60, 184], [336, 34, 256], [368, 62, 206], [424, 50, 272]]) g.fillRect(x, y0 - z, w, z + 10); }
  }
  const skyDots = Array.from({ length: 70 }, (_, i) => [(i * 89.3) % TW, (i * 151.7) % TH, i % 5 ? 1.6 : 2.8]);
  game({
    id: 'blocks', icon: 'building',
    words: { en: { app: 'Skyline', how: 'Press when the floor is right above the tower. What sticks out falls down.', perfect: 'Perfect', wider: 'Wider again' }, fr: { app: 'Skyline', how: 'Appuyez quand l’étage est juste au-dessus de la tour. Ce qui dépasse tombe.', perfect: 'Parfait', wider: 'Plus large' } },
    art() { const [c, g] = canvas(472, 330); g.save(); g.translate(0, -430); dusk(g, 300, skyDots); let x = 136, w = 200; for (let i = 0; i < 6; i++) { storey(g, x, 722 - i * FH, w, i); x += [9, 0, 12, 4, 0, 8][i]; w -= [16, 0, 20, 10, 0, 14][i]; } storey(g, 252, 474, 140, 7); g.restore(); return c; },
    make(api) {
      const [c, g] = canvas(TW, TH), fx = sparks(), el = h('div', { class: 'gm-tower' }, c);
      let floors = [{ x: 116, w: 240 }], cur = null, bits = [], cam = 0, score = 0, row = 0, words = null, done = 0;
      const top = (n) => TH - 96 - n * FH;
      const next = () => { const n = floors.length, w = floors.at(-1).w, left = n % 2; cur = { w, x: left ? -w : TW, v: (left ? 1 : -1) * Math.min(440, 190 + n * 6.5) }; };
      next();
      function drop() {
        if (!cur || done) return;
        const under = floors.at(-1), n = floors.length, off = cur.x - under.x, y = top(n) + cam;
        if (Math.abs(off) >= under.w) { if (cur.x + cur.w < 4 || cur.x > TW - 4) return; bits.push({ ...cur, y, vy: 0, vx: cur.v * 0.3, r: 0, vr: Math.sign(cur.v), n }); cur = null; done = 0.001; api.sound('lock'); return; }
        let x = Math.max(cur.x, under.x), w = under.w - Math.abs(off);
        if (Math.abs(off) < 7) {
          x = under.x; w = under.w; row++; score += 25; words = { t: 0, s: row > 1 ? `${api.text('perfect')} ×${row}` : api.text('perfect') }; api.sound('paid');
          for (let i = 0; i < 12; i++) fx.add(x + (w / 11) * i, y + FH, 1, ['#fff', '#e3173e'], 90, 20);
          if (row % 4 === 0 && w < 240) { const more = Math.min(26, 240 - w); x = Math.max(4, x - more / 2); w += more; words.s = api.text('wider'); }
        } else { row = 0; score += 10; const cut = Math.abs(off); bits.push({ x: off > 0 ? under.x + under.w : cur.x, w: cut, y, vy: 0, vx: Math.sign(off) * 60, r: 0, vr: Math.sign(off) * 1.6, n }); api.sound('tap'); }
        floors.push({ x, w }); api.score(score);
        if (w < 5) { cur = null; done = 0.001; } else next();
      }
      c.addEventListener('pointerdown', () => { if (api.running()) drop(); });
      return {
        el, nav: (d) => { if (d === 'enter' || d === 'down') drop(); },
        frame(dt) {
          const n = floors.length, goal = Math.max(0, (n - 8) * FH);
          cam += (goal - cam) * Math.min(1, dt * 6);
          if (cur) { cur.x += cur.v * dt; if (cur.x > TW - cur.w * 0.35 && cur.v > 0 || cur.x < -cur.w * 0.65 && cur.v < 0) cur.v *= -1; }
          dusk(g, cam, skyDots);
          g.fillStyle = '#0b0b0c'; g.fillRect(0, top(0) + FH + cam, TW, 200); g.fillStyle = '#e3173e'; g.fillRect(0, top(0) + FH + cam, TW, 5);
          for (let i = Math.max(0, Math.floor(cam / FH) - 4); i < n; i++) storey(g, floors[i].x, top(i) + cam, floors[i].w, i);
          if (cur) { storey(g, cur.x, top(n) + cam, cur.w, n); g.fillStyle = 'rgba(255,255,255,.1)'; g.fillRect(cur.x, top(n) + cam + FH, cur.w, 0); }
          for (let i = bits.length - 1; i >= 0; i--) { const b = bits[i]; b.vy += 1500 * dt; b.y += b.vy * dt; b.x += b.vx * dt; b.r += b.vr * dt; if (b.y > TH + 80) { bits.splice(i, 1); continue; } g.save(); g.translate(b.x + b.w / 2, b.y + FH / 2); g.rotate(b.r); storey(g, -b.w / 2, -FH / 2, b.w, b.n, 0); g.restore(); }
          fx.draw(g, dt, 300);
          if (words && (words.t += dt) < 0.9) { g.globalAlpha = Math.min(1, (0.9 - words.t) * 3); g.fillStyle = '#fff'; g.font = "italic 800 46px 'Barlow Condensed'"; g.textAlign = 'center'; g.fillText(words.s.toUpperCase(), TW / 2, top(n) + cam - 60 - words.t * 26); g.globalAlpha = 1; }
          if (done && (done += dt) > 0.8) api.over();
        },
      };
    },
  });

  // ================================================================== Keepsakes
  const FACES = ['car', 'boat', 'heart', 'key', 'sun', 'moon', 'music', 'camera', 'dice', 'plane', 'star', 'leaf'];
  const shuffle = (a) => { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
  // Red on white, white on red, white on black: easier to remember than one colour.
  const cardFace = (f) => h('span', { class: `gm-face f${FACES.indexOf(f) % 3}` }, icon(f));
  const cardBack = () => h('span', { class: 'gm-back' }, s('svg', { viewBox: '0 0 60 60' }, s('path', { d: 'M30 52V28M30 28C22 18 13 19 8 27c8-3 15-3 22 1zM30 28c8-10 17-9 22-1-8-3-15-3-22 1zM30 28C26 17 19 11 11 13c8 3 14 8 19 15zM30 28c4-11 11-17 19-15-8 3-14 8-19 15z' })));
  game({
    id: 'pairs', icon: 'puzzle',
    words: { en: { app: 'Keepsakes', how: 'Turn two cards and find the pairs. In a row counts more. Three rounds, each one larger.', round: 'Round {n} of 3', row: '{n} in a row', end: 'All found' }, fr: { app: 'Souvenirs', how: 'Retournez deux cartes et trouvez les paires. À la suite, ça rapporte plus. Trois manches de plus en plus grandes.', round: 'Manche {n} sur 3', row: '{n} à la suite', end: 'Tout trouvé' } },
    art: () => h('div', { class: 'gm-fan' }, ...[[-24, 0], [-8, 4], [8, 2], [24, null]].map(([r, f], i) => h('div', { style: `transform:translate(${(i - 1.5) * 82}px,${Math.abs(i - 1.5) * 18}px) rotate(${r}deg)` }, f === null ? cardBack() : cardFace(FACES[f])))),
    make(api) {
      const grid = h('div', { class: 'gm-cards' }), label = h('p', { class: 'gm-round' }), el = h('div', { class: 'gm-pairs-f' }, label, grid);
      let round = 0, up = [], left = 0, row = 0, score = 0, busy = true, began = 0, waits = [];
      const later = (fn, ms) => waits.push(setTimeout(fn, ms));
      function deal() {
        const n = [8, 10, 12][round], faces = shuffle([...FACES.keys()]).slice(0, n), all = shuffle([...faces, ...faces]);
        left = n; up = []; busy = true; label.textContent = api.text('round', { n: round + 1 });
        grid.dataset.n = n;
        grid.replaceChildren(...all.map((f, i) => { const b = h('button', { class: 'gm-card', 'data-k': `card-${i}`, 'data-first': i === 0, 'aria-label': `${i + 1}`, onclick: () => flip(b, f) }, h('span', { class: 'gm-turn' }, cardBack(), cardFace(FACES[f]))); return b; }));
        [...grid.children].forEach((e, i) => OS.move(e, { transform: 'translateY(0) scale(1)', opacity: '1' }, { from: { transform: 'translateY(60px) scale(.7)', opacity: '0' }, ms: 420, delay: i * 18, ease: OS.EASE.pop }));
        later(() => { busy = false; began = performance.now(); }, 460); OS.focus.first();
      }
      function flip(b, f) {
        if (busy || !api.running() || b.classList.contains('up')) return;
        b.classList.add('up'); api.sound('tap'); up.push([b, f]);
        if (up.length < 2) return;
        const [[a, x], [c, y]] = up; up = []; busy = true;
        if (x === y) {
          row++; score += 100 + 40 * Math.min(4, row - 1); left--;
          later(() => { a.classList.add('found'); c.classList.add('found'); api.score(score); if (row > 1) label.textContent = api.text('row', { n: row }); busy = false; if (!left) finish(); }, 330);
        } else { row = 0; label.textContent = api.text('round', { n: round + 1 }); later(() => { a.classList.add('no'); c.classList.add('no'); }, 340); later(() => { for (const e of [a, c]) e.classList.remove('up', 'no'); busy = false; }, 860); }
      }
      function finish() { const par = [40, 60, 80][round]; score += Math.max(0, Math.round(par - (performance.now() - began) / 1000)) * 10; api.score(score); api.sound('paid'); busy = true; if (++round < 3) later(deal, 700); else later(() => api.over(api.text('end')), 500); }
      deal();
      return { el, end: () => { for (const w of waits) clearTimeout(w); } };
    },
  });

  // ================================================================== High Tide
  // From white over greys to black, then into the red.
  const SEA = ['#f2f2f2', '#c9c9c5', '#a6a6ab', '#6b6b72', '#46464c', '#26262a', '#4a0915', '#7b0d23', '#a81130', '#e3173e'];
  const seaOf = (v) => ({ '--sea': SEA[Math.min(SEA.length, Math.log2(v)) - 1] }), seaCls = (v) => (v <= 8 ? 'pale' : v > 1024 ? 'top' : '');
  game({
    id: 'merge', icon: 'grid',
    words: { en: { app: 'High Tide', how: 'Push everything one way. Two that are alike wash together. How far do you get?', full: 'No room left', reach: '{n}! On it goes.' }, fr: { app: 'Marée haute', how: 'Poussez tout d’un côté. Deux pareils ne font plus qu’un. Jusqu’où irez-vous ?', full: 'Plus de place', reach: '{n} ! Et ça continue.' } },
    art: () => h('div', { class: 'gm-sea' }, ...[2, 8, 64, 4, 128, 1024, 16, 32, 512].map((v) => h('i', { style: seaOf(v), class: seaCls(v), 'data-l': String(v).length }, String(v)))),
    make(api) {
      const S = 106, box = h('div', { class: 'gm-tiles' }, ...Array.from({ length: 16 }, (_, i) => h('u', { style: `transform:translate(${(i % 4) * S}px,${Math.floor(i / 4) * S}px)` }))), el = h('div', { class: 'gm-tide' }, box);
      let cells = Array(16).fill(null), score = 0, busy = false, queue = [], top = 0, waits = [];
      const later = (fn, ms) => waits.push(setTimeout(fn, ms));
      const at = (i) => `translate(${(i % 4) * S}px,${Math.floor(i / 4) * S}px)`;
      function tile(i, v, how) { const face = h('b', { class: seaCls(v), style: seaOf(v), 'data-l': String(v).length }, String(v)), e = h('i', { style: `transform:${at(i)}` }, face); box.append(e); if (how) OS.move(face, { transform: 'scale(1)', opacity: '1' }, { from: { transform: how === 'new' ? 'scale(.3)' : 'scale(1.22)', opacity: how === 'new' ? '0' : '1' }, ms: 240, ease: OS.EASE.pop }); cells[i] = { v, e }; }
      function add(how = 'new') { const free = cells.flatMap((c, i) => (c ? [] : [i])); if (free.length) tile(free[Math.floor(Math.random() * free.length)], Math.random() < 0.9 ? 2 : 4, how); }
      const stuck = () => cells.every(Boolean) && cells.every((c, i) => !((i % 4 < 3 && cells[i + 1].v === c.v) || (i < 12 && cells[i + 4].v === c.v)));
      function push(d) {
        if (busy) { if (queue.length < 2) queue.push(d); return; }
        const line = (n) => [0, 1, 2, 3].map((k) => (d === 'left' ? n * 4 + k : d === 'right' ? n * 4 + 3 - k : d === 'up' ? k * 4 + n : (3 - k) * 4 + n));
        let moved = false, gain = 0; const after = [];
        for (let n = 0; n < 4; n++) {
          const idx = line(n), have = idx.map((i) => cells[i]).filter(Boolean), to = [];
          const from = idx.filter((i) => cells[i]);
          for (let k = 0; k < have.length; k++) { const slot = idx[to.length]; if (have[k + 1] && have[k].v === have[k + 1].v) { const v = have[k].v * 2, a = have[k].e, b = have[k + 1].e; gain += v; a.style.transform = b.style.transform = at(slot); after.push(() => { a.remove(); b.remove(); tile(slot, v, 'pop'); }); to.push({ v, e: a }); moved = true; k++; } else { have[k].e.style.transform = at(slot); if (from[k] !== slot) moved = true; to.push(have[k]); } }
          idx.forEach((i, k) => { cells[i] = to[k] ?? null; });
        }
        if (!moved) return;
        busy = true; if (gain) { score += gain; api.sound('tap'); }
        later(() => {
          for (const f of after) f(); add(); api.score(score); busy = false;
          const most = Math.max(...cells.map((c) => c?.v ?? 0)); if (most > top) { top = most; if (most >= 1024) { OS.toast(api.text('reach', { n: most }), 'ok'); api.sound('paid'); } }
          if (stuck()) { queue = []; api.over(api.text('full')); } else if (queue.length) push(queue.shift());
        }, OS.reduced() ? 10 : 125);
      }
      OS.drag(el, { end: (dx, dy, vx, vy, went) => { if (went && api.running() && Math.max(Math.abs(dx), Math.abs(dy)) > 24) push(Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? 'right' : 'left') : dy > 0 ? 'down' : 'up'); } });
      const was = api.from, board = arr(was?.b);
      if (board.length === 16) { board.forEach((v, i) => v && tile(i, v, 'pop')); score = was.s; top = Math.max(...board); queueMicrotask(() => api.score(score)); } else { add(); add(); }
      return { el, nav: (d) => { if (DIRS[d]) push(d); }, keep: () => (score ? { b: cells.map((c) => c?.v ?? 0), s: score } : null), end: () => { for (const w of waits) clearTimeout(w); } };
    },
  });
})();
