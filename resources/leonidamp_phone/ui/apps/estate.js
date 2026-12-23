// Homes, Cars, Maps and Health. The server (server/apps/estate.luau) and the resources that own a thing decide: a deal carries
// the price that was shown (`expected`), and another one is refused there. The pictures are drawn here, in black, white,
// greys and red: a house by its kind and the time of day, a car by its class. Closed they are lists, open they are two pages.
'use strict';
(() => {
  const K = OS.kit, { h, s, icon } = K, arr = OS.arr;
  const both = {
    en: { forSum: '{deed} for {price}', metres: '{n} m', kilometres: '{n} km', mapSet: 'Waypoint set', noMap: 'This game can’t set a waypoint right now.', nobody: 'Nobody is beside you', nobodySub: 'They have to stand right next to you.', whoGets: 'Who gets it?', look: 'Look again', yes: 'Yes', no: 'No', free: 'Free',
      house: 'House', flat: 'Flat', business: 'Business', garage: 'Garage', unsure: 'No answer yet. Look again before you try again.', 'why.unsure': 'No answer yet. Look again before you try again.', 'why.price_changed': 'The price has changed. Look again.', 'why.too_far': 'You are too far away.', nearest: 'Nearest', giveBack: 'Give back', takeBack: 'Take back', way: 'Waypoint', inMaps: 'In Maps' },
    fr: { forSum: '{deed} pour {price}', metres: '{n} m', kilometres: '{n} km', mapSet: 'Repère placé', noMap: 'Ce jeu ne peut pas placer de repère maintenant.', nobody: 'Personne près de vous', nobodySub: 'La personne doit être juste à côté de vous.', whoGets: 'Pour qui ?', look: 'Regarder encore', yes: 'Oui', no: 'Non', free: 'Gratuit',
      house: 'Maison', flat: 'Appartement', business: 'Commerce', garage: 'Garage', unsure: 'Pas encore de réponse. Regardez avant de réessayer.', 'why.unsure': 'Pas encore de réponse. Regardez avant de réessayer.', 'why.price_changed': 'Le prix a changé. Regardez encore.', 'why.too_far': 'Vous êtes trop loin.', nearest: 'Les plus proches', giveBack: 'Rendre', takeBack: 'Reprendre', way: 'Repère', inMaps: 'Dans Plans' },
  };
  const words = (en, fr) => ({ en: { ...both.en, ...en }, fr: { ...both.fr, ...fr } });
  const far = (ctx, m) => { if (typeof m !== 'number' || !isFinite(m)) return ''; if (m < 1000) return ctx.lang('metres', { n: Math.round(m) }); const n = m / 1000; return ctx.lang('kilometres', { n: new Intl.NumberFormat(OS.state.lang, { maximumFractionDigits: n < 10 ? 1 : 0 }).format(n) }); };
  const dots = (...t) => t.filter(Boolean).join(' · ');
  const seedOf = (t) => K.hue(t);
  const fee = (ctx, n) => (Number(n) > 0 ? OS.money(n) : ctx.lang('free'));

  // ---------------------------------------------------------------- where the player is, as their own game says it
  const me = { at: null };
  async function here() { const r = await OS.game('here'); const d = r?.ok && r.data; if (d && isFinite(d.x) && isFinite(d.y)) me.at = { x: d.x, y: d.y, z: d.z ?? 0, heading: Number(d.heading) || 0 }; return me.at; }
  const metres = (p, at = me.at) => (at && p ? Math.hypot(p.x - at.x, p.y - at.y) : null);
  // Degrees, clockwise from straight ahead. The game counts its heading from north, against the clock.
  const turnTo = (p, at = me.at) => (Math.atan2(p.x - at.x, p.y - at.y) * 180) / Math.PI + at.heading;
  async function waypoint(ctx, p) { const r = await OS.game('waypoint', { x: p.x, y: p.y, z: p.z ?? 0 }); OS.toast(ctx.lang(r?.ok ? 'mapSet' : 'noMap'), r?.ok ? 'ok' : 'error'); }

  // ---------------------------------------------------------------- a screen of data that is shown again at once and read anew behind it
  function live(store, get, draw, bones = 3) {
    let fresh = true, seen = null;
    const again = async (api) => { const r = await get(); if (!r.ok || !api.el.isConnected) return; const t = JSON.stringify(r.data); store.last = r.data ?? {}; if (t !== seen) { seen = t; api.update(); } };
    return {
      again,
      body(el, api) { const box = h('div', { class: 'est-stack' }); el.append(box); if (store.last) { seen = JSON.stringify(store.last); draw(store.last, box, api); } else K.load(box, get, (d) => { store.last = d; seen = JSON.stringify(d); draw(d, box, api); if (OS.focus.current()?.closest('.tabs')) OS.focus.first(); }, bones); },
      onShow(api) { if (!fresh || store.last) again(api); fresh = false; },
    };
  }
  // Open, the right side isn't left empty: `make()` gives what belongs there, or nothing yet. It goes again when the phone closes.
  function beside(ctx, mark, make) {
    const run = OS.running.get(ctx.id);
    if (!run?.panes || run.stack.length !== 1) return;
    const screen = make();
    if (!screen) return;
    run.from = null; run.mark = mark; ctx.push(screen); run.auto = true;
  }
  // What was shown is gone (sold, key given back): its page goes, the app stays.
  const leave = (ctx) => { const run = OS.running.get(ctx.id); if (run?.panes && ctx.bar) ctx.bar.show(run.tab); else ctx.pop(); };
  const paned = (ctx) => !!OS.running.get(ctx.id)?.panes;
  // Somebody beside them, for a key or an offer: {source, name}, or undefined.
  const pickPerson = (ctx, title) => OS.sheet({ title: title ?? ctx.lang('whoGets'), body(el, api) {
    const box = h('div', { class: 'est-stack' });
    el.append(box);
    K.load(box, () => ctx.ask('people'), (list) => {
      const people = arr(list);
      if (!people.length) return box.append(K.empty('people', ctx.lang('nobody'), ctx.lang('nobodySub'), K.button(ctx.lang('look'), () => api.update(), { icon: 'refresh' })));
      box.append(K.list(people.map((p) => ({ lead: K.avatar(p.name), title: p.name, k: `p-${p.source}`, run: () => api.close(p) }))));
    }, 2);
  } });
  let dealing = false; // one deal at a time, whatever is pressed
  async function deal(ctx, op, action, id, args, question) {
    if (dealing) return false;
    dealing = true;
    try {
      if (question && !(await OS.confirm(question))) return false;
      const r = await ctx.ask(op, { action, id, args });
      if (!r.ok) { OS.toast(ctx.why(r), 'error'); return false; }
      return true;
    } finally { dealing = false; }
  }

  // ================================================================ drawings
  let uid = 0;
  const G = (id, stops, more = {}) => s('linearGradient', { id, x1: 0, y1: 0, x2: 0, y2: 1, ...more }, ...stops.map(([at, c, o]) => s('stop', { offset: at, 'stop-color': c, 'stop-opacity': o })));
  const part = () => { const t = OS.state.world?.hour ?? 12; return t < 5 || t >= 21 ? 'night' : t < 8 ? 'dawn' : t < 17 ? 'day' : 'dusk'; };
  const RED = '#e3173e', SKY = { night: ['#060607', '#161619', '#303035'], dawn: ['#4a4a4f', '#97979c', '#e2e2e2'], day: ['#8d8d93', '#c6c6ca', '#f0f0f0'], dusk: ['#121214', '#3a3a3f', '#96969b'] };
  const LAND = { night: '#0e0e10', dawn: '#4a4a4e', day: '#77777c', dusk: '#1c1c1f' };
  const FAR = { night: '#1f1f23', dawn: '#77777c', day: '#adadb2', dusk: '#28282c' };
  // housePic('house' | 'flat' | 'business' | 'garage', any text): the same home always looks the same.
  function housePic(kind, name, cls = '') {
    const n = seedOf(name), time = part(), id = `eh${++uid}`, dark = time === 'night', sky = SKY[time];
    const tone = (light) => `hsl(0 0% ${light - (n % 3) * 6}%)`;
    const wall = { night: tone(30), dawn: tone(80), day: tone(98), dusk: tone(66) }[time], shade = { night: tone(22), dawn: tone(62), day: tone(82), dusk: tone(44) }[time], trim = { night: '#8a8a91', dawn: '#fff', day: '#fff', dusk: '#f2f2f2' }[time];
    const lit = time === 'day' ? '#3a3a3f' : time === 'dawn' ? '#55555b' : RED, off = time === 'day' ? '#5b5b61' : '#0d0d0f', ink = '#0b0b0c';
    const r = (x, y, w, hh, fill, rx = 0, more = {}) => s('rect', { x, y, width: w, height: hh, fill, ...more });
    const win = (x, y, w, hh, i, bars = 1) => [r(x, y, w, hh, (n >> i % 7) % 3 === 0 && time !== 'day' ? off : lit, 1.5), ...Array.from({ length: bars }, (_, b) => r(x + ((b + 1) * w) / (bars + 1) - 0.8, y, 1.6, hh, trim, 0, { opacity: 0.75 })), time === 'day' && s('path', { d: `M${x + 3} ${y + hh}L${x + w * 0.45} ${y}h${w * 0.18}L${x + w * 0.2 + 3} ${y + hh}Z`, fill: '#fff', opacity: 0.22 })];
    const palm = (x, y, hh, lean, k = 1) => { const tx = x + lean, ty = y - hh, leaf = dark || time === 'dusk' ? '#070708' : '#1c1c1f', d = [[-34, 8], [-28, -12], [-10, -22], [14, -22], [30, -10], [34, 10]]; return s('g', {}, s('path', { d: `M${x - 3} ${y}Q${x + lean * 0.2} ${y - hh * 0.5} ${tx - 1.5} ${ty}h3Q${x + lean * 0.2 + 5} ${y - hh * 0.5} ${x + 4} ${y}Z`, fill: dark || time === 'dusk' ? '#0b0b0c' : '#3a3a3f' }), ...d.map(([a, b]) => s('path', { d: `M${tx} ${ty}Q${tx + a * 0.55 * k} ${ty + (b - 13) * k} ${tx + a * k} ${ty + (b + 9) * k}Q${tx + a * 0.4 * k} ${ty + (b - 2) * k} ${tx} ${ty + 3}Z`, fill: leaf }))); };
    const bush = (x, w) => s('ellipse', { cx: x, cy: 207, rx: w, ry: w * 0.52, fill: dark || time === 'dusk' ? '#0b0b0c' : '#3a3a3f' });
    const G1 = 206; // the ground
    const kinds = {
      house: () => [r(150, 86, 124, 46, wall), r(142, 79, 140, 8, trim, 2), ...win(162, 96, 100, 24, 1, 3), r(92, 130, 220, 76, wall), r(244, 130, 68, 76, shade), r(84, 124, 236, 8, trim, 2), ...win(108, 146, 84, 34, 2, 2), r(206, 152, 26, 54, trim, 2), r(209, 155, 20, 51, ink, 1), s('circle', { cx: 225, cy: 182, r: 1.6, fill: trim }), r(254, 154, 50, 52, trim, 2), ...[0, 1, 2, 3].map((i) => r(257, 158 + i * 12, 44, 10, shade, 1)), bush(100, 15), bush(128, 11), bush(240, 9)],
      flat: () => [r(272, 92, 76, 114, shade), r(268, 88, 84, 6, trim, 2), ...[0, 1, 2, 3, 4].flatMap((y) => [0, 1].flatMap((x) => win(282 + x * 32, 102 + y * 20, 24, 11, y * 2 + x + 3, 1))), s('path', { d: 'M126 206V56Q126 38 144 38H262V206Z', fill: wall }), r(186, 22, 14, 184, RED, 3), r(120, 34, 148, 6, trim, 2), ...[0, 1, 2, 3, 4, 5, 6].flatMap((y) => [...win(138, 52 + y * 21, 40, 12, y + 1, 1), r(134, 66 + y * 21, 48, 2.4, trim, 1), ...win(208, 52 + y * 21, 42, 12, y + 4, 1), r(204, 66 + y * 21, 50, 2.4, trim, 1)]), r(168, 192, 50, 14, lit, 1), r(158, 187, 70, 6, trim, 3), bush(130, 12), bush(258, 13)],
      business: () => [s('path', { d: 'M86 206V96H128V82H272V96H314V206Z', fill: wall }), r(80, 92, 48, 6, trim, 2), r(272, 92, 48, 6, trim, 2), r(122, 77, 156, 7, trim, 2), r(130, 96, 140, 26, ink, 13), s('path', { d: 'M148 109H186M196 109H224M234 109H252', stroke: RED, 'stroke-width': 5, 'stroke-linecap': 'round', fill: 'none' }), ...win(98, 150, 84, 48, 3, 1), ...win(222, 150, 80, 48, 9, 1), r(190, 146, 24, 60, trim, 2), r(193, 149, 18, 57, lit, 1), ...Array.from({ length: 11 }, (_, i) => s('path', { d: `M${90 + i * 20} 130h20l${(i - 5) * 0.6 + 1} 14q-10 7-20 0Z`, fill: i % 2 ? '#f2f2f2' : RED, opacity: dark && i % 2 ? 0.6 : 1 })), r(86, 126, 228, 5, trim, 2)],
      garage: () => [r(84, 108, 232, 98, wall), r(76, 100, 248, 10, trim, 3), ...[96, 206].flatMap((x) => [r(x, 126, 98, 80, trim, 3), ...[0, 1, 2, 3, 4, 5].map((i) => r(x + 4, 130 + i * 12.6, 90, 10.6, i === 1 ? lit : shade, 1.5)), r(x + 43, 190, 12, 2.6, trim, 1)]), ...[145, 255].map((x) => s('path', { d: `M${x - 9} 117h18l-4-7h-10Z`, fill: dark || time === 'dusk' ? '#fff' : ink })), bush(80, 12), bush(322, 14)],
    };
    const flip = n % 2 ? 'translate(400 0) scale(-1 1)' : null, sunX = 60 + (n % 260);
    return s('svg', { viewBox: '0 0 400 260', preserveAspectRatio: 'xMidYMid slice', class: `est-pic ${cls}`.trim(), 'aria-hidden': 'true' },
      s('defs', {}, G(id, [[0, sky[0]], [0.62, sky[1]], [1, sky[2]]]), G(`${id}g`, [[0, LAND[time]], [1, dark || time === 'dusk' ? '#0b0b0c' : '#3a3a3f']]), G(`${id}w`, [[0, sky[1]], [1, sky[0]]])),
      s('rect', { width: 400, height: 212, fill: `url(#${id})` }),
      dark ? s('g', { fill: '#fff' }, ...Array.from({ length: 22 }, (_, i) => s('circle', { cx: (i * 83 + n * 7) % 400, cy: (i * 37 + n) % 110, r: i % 4 ? 0.8 : 1.4, opacity: 0.3 + (i % 5) * 0.14 })), s('circle', { cx: sunX, cy: 44, r: 15, fill: '#f2f2f2' }), s('circle', { cx: sunX - 6, cy: 40, r: 13, fill: sky[0], opacity: 0.92 })) : s('g', { fill: RED }, s('circle', { cx: sunX, cy: time === 'day' ? 54 : 128, r: time === 'day' ? 40 : 66, opacity: 0.16 }), s('circle', { cx: sunX, cy: time === 'day' ? 54 : 128, r: time === 'day' ? 24 : 42 })),
      time !== 'night' && s('g', { fill: '#fff', opacity: time === 'day' ? 0.75 : 0.28 }, s('path', { d: `M${(n * 3) % 230} 64q10-15 26-9 12-14 28-2 17-3 19 11Z` }), s('path', { d: `M${200 + ((n * 5) % 130)} 36q8-12 21-7 10-9 21 0 13-1 14 7Z` })),
      s('g', { fill: FAR[time], opacity: 0.62 }, ...Array.from({ length: 13 }, (_, i) => { const hh = 26 + ((i * 47 + n * 3) % 58); return s('rect', { x: i * 32 - 6, y: 206 - hh, width: 27, height: hh, rx: 1.5 }); })),
      palm(n % 2 ? 44 : 356, 208, 104 + (n % 26), n % 2 ? 9 : -9, 1.1),
      s('g', { transform: flip }, ...kinds[kinds[kind] ? kind : 'house']().flat(3)),
      s('rect', { y: G1 - 1, width: 400, height: 56, fill: `url(#${id}g)` }),
      kind === 'house' ? s('g', { transform: flip }, s('path', { d: 'M92 232Q90 220 118 219H226Q256 220 250 231Q244 246 200 246H128Q96 246 92 232Z', fill: trim, opacity: 0.85 }), s('path', { d: 'M99 232Q98 223 120 222.500H224Q249 223 243 231Q238 242 200 242H130Q102 242 99 232Z', fill: `url(#${id}w)` }), s('path', { d: 'M122 230h36M176 236h42', stroke: '#fff', 'stroke-width': 1.8, 'stroke-linecap': 'round', opacity: 0.55 })) : s('g', {}, s('rect', { y: 216, width: 400, height: 6, fill: dark ? '#3a3a3f' : '#d8d8d8', opacity: 0.8 }), s('rect', { y: 222, width: 400, height: 38, fill: dark || time === 'dusk' ? '#141416' : '#4a4a4f' }), s('path', { d: 'M8 242H400', stroke: '#fff', 'stroke-width': 2.4, 'stroke-dasharray': '30 26', opacity: 0.5 })),
      palm(n % 2 ? 372 : 26, 224, 120 + (n % 20), n % 2 ? -14 : 14, 1.35));
  }

  // The side of a car, looking right. body, glass, wheels [x, r]; more: other parts.
  const CARS = {
    car: { b: 'M12 66C11 55 16 51 30 49L60 45C74 31 88 25 112 25H138C158 25 170 35 182 45L213 49C227 51 231 58 230 67L227 72H14Z', g: 'M71 45C82 34 92 30 109 30V45ZM115 30H137C152 30 162 37 171 45H115Z', w: [[57, 15], [185, 15]] },
    sport: { b: 'M9 64C9 54 17 50 34 49L70 45C88 32 104 28 123 28C148 28 162 37 180 47C206 49 227 54 232 65L229 71H11Z', g: 'M84 45C98 36 108 33 121 33L123 46ZM129 33C146 34 156 39 167 47L130 46Z', w: [[53, 15.5], [189, 15.5]], x: 'M8 44L34 41V44L20 49H10Z' },
    classic: { b: 'M9 60C8 50 14 46 27 45L58 44C66 30 76 27 92 27H110C124 28 132 36 139 44L208 46C225 47 233 52 232 61L229 69H11Z', g: 'M67 44C73 34 79 31 91 31V44ZM96 31H109C120 32 126 38 131 44H96Z', w: [[52, 15], [188, 15]], l: 'M14 57H228' },
    muscle: { b: 'M9 62C8 50 14 46 28 45L50 44C72 30 88 27 108 27H124C138 28 148 36 157 44L214 47C228 49 233 55 232 64L229 71H11Z', g: 'M68 44C82 34 92 31 107 31L109 44ZM115 31H123C135 32 142 38 148 44H115Z', w: [[53, 16], [187, 16]], x: 'M172 41Q188 38 202 43V46H170Z' },
    suv: { b: 'M14 66L15 40C17 27 23 23 36 22H138C153 23 163 31 173 43L212 48C226 50 231 57 230 67L227 73H16Z', g: 'M25 43C26 31 30 27 39 27H68V43ZM74 27H106V43H74ZM112 27H137C149 28 156 35 163 43H112Z', w: [[56, 17.5], [186, 17.5]], l: 'M42 19H132' },
    pickup: { b: 'M9 67V46C9 43 11 42 14 42H94L97 26C98 22 101 20 106 20H143C158 21 167 30 178 42L214 47C227 49 231 56 230 67L227 73H12Z', g: 'M103 42L105 28C106 25 108 25 110 25H121V42ZM127 25H142C154 26 160 33 167 42H127Z', w: [[53, 18], [187, 18]], l: 'M14 50H92' },
    buggy: { b: 'M22 62C22 54 28 51 40 50H92L150 50L206 54C218 56 221 60 220 66L212 70H28Z', g: '', w: [[52, 20], [188, 20]], l: 'M66 50L88 22H136L168 52M104 22L98 50' },
    van: { b: 'M12 69V25C13 17 18 14 28 14H148C169 15 184 26 197 43L218 48C228 51 231 58 230 68L227 74H14Z', g: 'M22 40V26C23 22 25 21 30 21H60V40ZM66 21H102V40H66ZM108 21H147C163 22 173 30 183 41H108Z', w: [[54, 16.5], [188, 16.5]] },
    truck: { b: 'M8 66V14C8 11 10 9 13 9H150V72H8ZM156 72V24C156 20 159 18 163 18H194C204 19 210 28 214 40L228 46C232 49 233 54 232 64V72Z', g: 'M164 40V28C164 26 165 25 167 25H193C200 26 203 33 206 40Z', w: [[46, 16.5], [78, 16.5], [192, 16.5]] },
    bike: { b: 'M74 52L98 40C108 34 118 38 128 38L156 30L166 40L150 58L112 64L88 60ZM60 40L92 38L98 45L72 49Z', g: '', w: [[54, 23], [186, 23]], l: 'M54 64L92 54M186 64L160 28L172 20M112 64H132' },
    heli: { b: 'M96 34C120 20 172 22 188 48C194 60 182 68 160 68H122C104 68 96 58 92 48L14 40L10 22L22 24L30 34Z', g: 'M146 31C166 32 178 42 181 52H146Z', w: [], l: 'M36 14H226M132 26V14M104 80H190M124 68L118 80M166 68L172 80' },
    plane: { b: 'M10 28L24 26L46 44L166 42C198 42 226 50 232 58C226 66 200 70 166 70L58 66C36 64 20 50 10 28ZM92 58L150 58L104 86H88Z', g: 'M184 46C198 47 208 50 214 54H186Z', w: [], l: 'M62 52H164' },
    boat: { b: 'M12 54L228 46C222 62 206 74 188 76H42C26 76 16 66 12 54ZM78 48L96 30H138L166 45Z', g: 'M88 46L99 34H112V45ZM118 34H136L150 44L118 45Z', w: [], l: 'M20 60L218 55' },
  };
  function carPic(cls, big) {
    const c = CARS[cls] ?? CARS.car, id = `ec${++uid}`;
    return s('svg', { viewBox: '0 0 240 96', class: `est-carpic${big ? ' big' : ''}`, 'aria-hidden': 'true' },
      s('defs', {}, G(id, [[0, '#fafafa'], [0.42, '#c6c6ca'], [0.62, '#8a8a90'], [1, '#48484d']]), G(`${id}g`, [[0, '#3a3a3f'], [1, '#0b0b0c']])),
      s('ellipse', { cx: 121, cy: cls === 'boat' ? 78 : 87, rx: 108, ry: 5, fill: '#000', opacity: 0.32 }),
      cls === 'boat' && s('path', { d: 'M4 80q14-7 28 0t28 0 28 0 28 0 28 0 28 0 28 0 28 0', fill: 'none', stroke: '#8a8a91', 'stroke-width': 3, 'stroke-linecap': 'round' }),
      c.x && s('path', { d: c.x, fill: RED }),
      ['bike', 'buggy', 'heli'].includes(cls) && s('path', { d: c.l, fill: 'none', stroke: '#9a9aa0', 'stroke-width': 4, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' }),
      s('path', { d: c.b, fill: `url(#${id})` }), c.g && s('path', { d: c.g, fill: `url(#${id}g)` }),
      c.l && !['bike', 'buggy', 'heli'].includes(cls) && s('path', { d: c.l, fill: 'none', stroke: RED, 'stroke-width': 3 }),
      c.w.length > 1 && !['bike', 'buggy', 'truck'].includes(cls) && s('g', {}, s('path', { d: 'M224 53l-10-3 1 6 11 1Z', fill: '#fff' }), s('path', { d: 'M12 54l8-2v6l-9 1Z', fill: RED })),
      ...c.w.flatMap(([x, r]) => { const y = 86 - r; return [s('circle', { cx: x, cy: y, r: r + 2, fill: cls === 'bike' ? 'none' : '#2f2f34' }), s('circle', { cx: x, cy: y, r, fill: cls === 'bike' ? 'none' : '#0b0b0c', stroke: cls === 'bike' ? '#3a3a3f' : '#0b0b0c', 'stroke-width': cls === 'bike' ? 7 : 0 }), s('circle', { cx: x, cy: y, r: r * (cls === 'bike' ? 0.78 : 0.62), fill: cls === 'bike' ? 'none' : '#d4d4d8', stroke: '#d4d4d8', 'stroke-width': cls === 'bike' ? 2 : 0 }), s('path', { d: Array.from({ length: 5 }, (_, i) => { const a = (i * 72 * Math.PI) / 180; return `M${x} ${y}L${(x + Math.sin(a) * r * 0.6).toFixed(1)} ${(y - Math.cos(a) * r * 0.6).toFixed(1)}`; }).join(''), stroke: cls === 'bike' ? '#d4d4d8' : '#55555b', 'stroke-width': 2 }), s('circle', { cx: x, cy: y, r: 3.4, fill: RED })]; }));
  }
  const plate = (text, cls = '') => h('span', { class: `est-plate ${cls}`.trim() }, h('small', { 'aria-hidden': 'true' }, 'LEONIDA'), h('b', {}, String(text ?? '')));

  // ================================================================ Homes
  OS.icons.door ??= { line: 'M6 20.5V4.6c0-.6.4-1.100 1-1.100h10c.6 0 1 .5 1 1.100v15.900M3.500 20.500h17M14.600 11.600v1.300' };
  const KIND_ICON = { house: 'home', flat: 'building', business: 'store', garage: 'garage' };
  const RIGHTS = [['storage', 'box'], ['garage', 'car'], ['decorate', 'palette']];
  const kindOf = (k) => (KIND_ICON[k] ? k : 'house');
  const lockPill = (ctx, one) => h('span', { class: `est-chip ${one.forced ? 'warn' : one.locked ? 'shut' : 'open'}` }, icon(one.forced ? 'alert' : one.locked ? 'lock' : 'unlock'), ctx.lang(one.forced ? 'forcedShort' : one.locked ? 'locked' : 'open'));
  const whose = (ctx, one) => ctx.lang(one.mine !== 'own' ? 'keyOnly' : one.state === 'rented' ? 'rentedOut' : 'yours');
  const isLate = (one) => typeof one.paidUntil === 'number' && one.paidUntil < OS.now();
  // Sums and actions of one home. `row`: its line in the list, all there is when leonidamp_residence can't be asked for more.
  function homeScreen(ctx, row) {
    let card = null, screen;
    const name = () => card?.label || card?.name || row.name;
    const get = async () => { const r = await ctx.ask('card', { id: row.id }); return !r.ok && r.why === 'missing' && !r.text ? { ok: true, data: { ...row, simple: true } } : r; };
    const again = async (api) => { const r = await get(); if (r.ok && api.el.isConnected) { card = r.data; api.setTitle(name()); api.update(); } if (paned(ctx)) ctx.listAgain?.(); };
    const act = async (api, action, args, question, done) => { if (!(await deal(ctx, 'act', action, row.id, args, question))) { if (question && 'expected' in args) again(api); return false; } if (done) OS.toast(done, 'ok'); return true; };
    const go = async (what, more) => { const ok = await ctx.get('go', { what, id: row.id, more }); if (ok && what === 'way') OS.toast(ctx.lang('mapSet'), 'ok'); };
    function actions(api) {
      const c = card, list = [], mine = c.mine, at = isFinite(c.x) && isFinite(c.y) ? { x: c.x, y: c.y, z: c.z ?? 0, name: name() } : null;
      const big = (i, label, run, cls = '', off = false) => h('button', { class: `est-act ${cls}`, onclick: K.once(run), disabled: off, 'data-k': `act-${i}` }, h('i', {}, icon(i)), h('span', {}, label));
      if (!c.simple && mine && c.rights?.enter && !c.forced) list.push(big(c.locked ? 'lock' : 'unlock', ctx.lang(c.locked ? 'unlock' : 'lock'), async () => { if (await act(api, 'lock', { on: !c.locked })) { OS.sound(c.locked ? 'unlock' : 'lock'); await again(api); } }, c.locked ? 'on' : ''));
      list.push(big('route', ctx.lang('way'), () => go('way')));
      if (at) list.push(big('map', ctx.lang('inMaps'), () => OS.go('maps', at)));
      list.push(big('hand-off', ctx.lang('page'), () => go('open')));
      return h('div', { class: 'est-acts', style: { '--n': list.length } }, ...list);
    }
    // A key: its rights, and for a new one how long it is good.
    function keySheet(api, holder, person) {
      const had = holder?.rights ?? {}, rights = Object.fromEntries(RIGHTS.map(([r]) => [r, had[r] === true]));
      let hours = 0;
      return OS.sheet({ title: holder?.name ?? person.name, body(el) {
        el.append(K.list([{ icon: 'door', title: ctx.lang('enter'), right: ctx.lang('yes') }, ...RIGHTS.map(([r, i]) => K.switchRow({ icon: i, title: ctx.lang(`right_${r}`), sub: ctx.lang(`about_${r}`), on: rights[r], change: (v) => { rights[r] = v; } }))], { title: ctx.lang('rights') }));
        if (person) el.append(h('div', { class: 'group' }, h('h2', { class: 'group-t' }, ctx.lang('howLong')), K.segment([[0, 'always'], [1, 'hour1'], [24, 'day1'], [168, 'week1']].map(([id, w]) => ({ id, label: ctx.lang(w) })), 0, (v) => { hours = v; })), h('p', { class: 'note' }, ctx.lang('askedFirst')));
        else if (holder.untilAt > 0) el.append(h('p', { class: 'note' }, ctx.lang('keyUntil', { t: OS.until(holder.untilAt) })));
      }, actions: (sh) => (person ? [K.button(ctx.lang('giveNow'), K.once(async () => { if (await act(api, 'key', { to: person.source, rights: { enter: true, ...rights }, hours: hours || undefined }, null, ctx.lang('asked', { name: person.name }))) sh.close(); }), { kind: 'tint', icon: 'key' })]
        : [K.button(ctx.lang('takeBack'), K.once(async () => { if (await act(api, 'unkey', { citizenid: holder.citizenid }, { title: ctx.lang('askTake', { home: name(), name: holder.name }), yes: ctx.lang('takeBack'), danger: true }, ctx.lang('taken'))) { sh.close(); again(api); } }), { kind: 'danger' }), K.button(OS.say('save'), K.once(async () => { if (await act(api, 'rights', { citizenid: holder.citizenid, rights: { enter: true, ...rights } }, null, ctx.lang('saved'))) { sh.close(); again(api); } }), { kind: 'tint' })]) });
    }
    async function offer(api) {
      const to = await pickPerson(ctx, ctx.lang('offerWho'));
      if (!to) return;
      const price = await OS.amount({ title: ctx.lang('offer'), text: ctx.lang('offerText', { home: name(), name: to.name }), max: card.resale > 0 ? card.resale : undefined });
      if (price === null) return;
      await act(api, 'offer', { to: to.source, price }, { title: ctx.lang('askOffer', { home: name(), name: to.name, price: OS.money(price) }), text: ctx.lang('askOfferText'), yes: ctx.lang('forSum', { deed: ctx.lang('offerYes'), price: OS.money(price) }) }, ctx.lang('asked', { name: to.name }));
    }
    function draw(el, api) {
      const c = card, own = c.mine === 'own', price = (n) => OS.money(n), days = c.days ?? 0;
      el.append(actions(api));
      if (c.forced) el.append(h('div', { class: 'est-alert' }, icon('siren'), h('span', {}, ctx.lang('forced'))));
      for (const held of arr(c.held)) el.append(h('div', { class: 'est-alert calm' }, icon('box'), h('span', {}, ctx.lang('held', { home: held.name, n: held.days }))));
      if (c.state === 'free' && !c.mine) {
        const at = c.remote === false, buys = [], holds = Number(c.bank ?? OS.state.money.bank), short = (sum) => Number.isFinite(holds) && sum > holds;
        const offerCard = (kind, sum, about, run) => h('div', { class: 'est-price' }, h('span', {}, h('small', {}, ctx.lang(kind === 'buy' ? 'forSale' : 'forRent')), h('b', { class: 'num' }, price(sum)), h('em', {}, at ? ctx.lang('onlyThere') : short(sum) ? ctx.lang('missing', { sum: price(sum - holds) }) : about)), K.button(ctx.lang(kind), K.once(run), { kind: kind === 'buy' ? 'tint' : c.price > 0 ? 'soft' : 'tint', disabled: at || c.simple || short(sum), k: `deal-${kind}` }));
        const bought = async (word) => { OS.sound('paid'); OS.toast(ctx.lang(word, { home: name() }), 'ok'); await again(api); };
        if (c.price > 0) buys.push(offerCard('buy', c.price, ctx.lang('buyAbout'), async () => { if (await act(api, 'buy', { expected: c.price }, { title: ctx.lang('askBuy', { home: name(), price: price(c.price) }), text: ctx.lang('fromAccount', { sum: price(c.bank ?? OS.state.money.bank) }), yes: ctx.lang('forSum', { deed: ctx.lang('buy'), price: price(c.price) }) })) await bought('bought'); }));
        if (c.rent > 0) buys.push(offerCard('rent', c.rent, days ? ctx.lang('rentAbout', { days }) : '', async () => { if (await act(api, 'rent', { expected: c.rent }, { title: ctx.lang('askRent', { home: name(), price: price(c.rent), days }), text: ctx.lang('rentText', { sum: price(c.bank ?? OS.state.money.bank) }), yes: ctx.lang('forSum', { deed: ctx.lang('rent'), price: price(c.rent) }) })) await bought('hired'); }));
        el.append(h('div', { class: 'card est-prices' }, ...buys));
      }
      if (own && c.paidUntil && !c.simple) {
        const left = Math.max(0, Math.ceil((c.paidUntil - OS.now()) / 86400)), late = c.late !== undefined && c.late !== null, span = Math.max(1, days);
        el.append(h('div', { class: `card pad est-rent${late ? ' late' : ''}` }, h('div', { class: 'est-rent-top' }, h('span', {}, h('b', {}, late ? ctx.lang('lateTitle') : ctx.lang('paidTitle', { n: left })), h('small', {}, late ? ctx.lang('late', { n: c.late }) : ctx.lang('paidUntil', { t: OS.time(c.paidUntil, { weekday: 'long', day: 'numeric', month: 'long' }) }))), h('span', { class: 'est-rent-sum num' }, price(c.rentDue))), h('i', { class: 'est-meter', style: { '--v': late ? 1 : Math.min(1, left / span) } }),
          K.button(ctx.lang(late ? 'payLate' : 'pay'), K.once(async () => {
            let weeks = 1;
            if ((c.ahead ?? 1) > 1) { weeks = await OS.menu(Array.from({ length: Math.min(4, c.ahead) }, (_, i) => ({ id: i + 1, icon: 'calendar', label: ctx.lang('payDays', { n: (i + 1) * days }), right: price(c.rentDue * (i + 1)) })), ctx.lang(late ? 'payLate' : 'pay')); if (typeof weeks !== 'number') return; }
            if (await act(api, 'pay', { weeks, expected: c.rentDue * weeks }, { title: ctx.lang(late ? 'askPayLate' : 'askPay', { home: name(), price: price(c.rentDue * weeks), days: days * weeks }), text: ctx.lang('fromAccount', { sum: price(c.bank ?? OS.state.money.bank) }), yes: ctx.lang('payYes', { price: price(c.rentDue * weeks) }) })) { OS.sound('paid'); OS.toast(ctx.lang('paidDone'), 'ok'); await again(api); }
          }), { kind: late ? 'main' : 'tint', wide: true, icon: 'card', k: 'pay' })));
      }
      if (!c.simple) {
        const has = c.has ?? {}, fact = (i, big, small) => h('div', { class: 'est-fact' }, icon(i), h('b', {}, big), h('span', {}, small));
        el.append(h('div', { class: 'est-facts' }, fact('box', has.storage ? String(c.storage?.slots ?? '') : OS.say('none'), has.storage ? ctx.lang('slots', { kg: Math.floor((c.storage?.maxWeight ?? 0) / 1000) }) : ctx.lang('storage')), fact('garage', c.spaces > 0 ? String(c.spaces) : OS.say('none'), ctx.lang(c.spaces > 0 ? 'carsFit' : 'garage')), fact('door', String(arr(c.doors).length), ctx.lang('doors'))));
      }
      if (own && !c.simple) {
        const keys = arr(c.keys), most = c.mostKeys ?? 0, full = keys.length >= most;
        el.append(h('section', { class: 'group' }, h('h2', { class: 'group-t est-split' }, ctx.lang('keys'), h('span', { class: 'num' }, `${keys.length} / ${most}`)), h('div', { class: 'card est-keys' },
          h('button', { class: 'est-key add', disabled: full, onclick: K.once(async () => { const to = await pickPerson(ctx); if (to) keySheet(api, null, to); }), 'data-k': 'key-add' }, h('i', {}, icon('plus')), h('span', {}, ctx.lang(full ? 'allGiven' : 'giveKey'))),
          ...keys.map((k) => h('button', { class: 'est-key', onclick: () => keySheet(api, k), 'data-k': `key-${k.citizenid}` }, K.avatar(k.name, { size: 62 }), h('span', { dir: 'auto' }, k.name.split(' ')[0]), h('em', {}, ...RIGHTS.filter(([r]) => k.rights?.[r]).map(([, i]) => icon(i)), k.untilAt > 0 && icon('clock'))))), !keys.length && h('p', { class: 'note' }, ctx.lang('noKeys'))));
      }
      const rows = [];
      if (own && !c.simple) {
        rows.push({ icon: 'edit', title: ctx.lang('rename'), sub: ctx.lang('renameAbout'), k: 'rename', run: async () => { const t = await OS.prompt({ title: ctx.lang('rename'), text: ctx.lang('renameText'), value: c.label ?? '', placeholder: c.name, max: 40, empty: true, yes: OS.say('save') }); if (t !== null && t !== (c.label ?? '') && (await act(api, 'rename', { name: t }))) again(api); } });
        if (!c.paidUntil && c.resale > 0) rows.push({ icon: 'tag', title: ctx.lang('offer'), sub: ctx.lang('offerAbout'), k: 'offer', run: () => offer(api) });
      }
      const gone = () => leave(ctx);
      if (own && c.paidUntil && !c.simple) rows.push({ icon: 'close', danger: true, title: ctx.lang('leave'), sub: ctx.lang('leaveAbout'), k: 'leave', run: async () => { if (await act(api, 'leave', {}, { title: ctx.lang('askLeave', { home: name() }), text: ctx.lang('askLeaveText'), yes: ctx.lang('leave'), danger: true }, ctx.lang('left'))) gone(); } });
      else if (own && c.sellShare > 0) rows.push({ icon: 'cash', danger: true, title: ctx.lang('sell'), sub: ctx.lang('sellAbout'), right: price(c.sellBack), k: 'sell', run: async () => { if (await act(api, 'sell', { expected: c.sellBack }, { title: ctx.lang('askSell', { home: name(), price: price(c.sellBack) }), text: ctx.lang('askSellText'), yes: ctx.lang('forSum', { deed: ctx.lang('sell'), price: price(c.sellBack) }), danger: true }, ctx.lang('sold'))) { OS.sound('paid'); gone(); } } });
      else if (c.mine === 'key' && !c.simple) rows.push({ icon: 'key', danger: true, title: ctx.lang('returnKey'), k: 'return', run: async () => { if (await act(api, 'unkey', { citizenid: OS.state.me.citizenid }, { title: ctx.lang('askReturn', { home: name() }), yes: ctx.lang('giveBack'), danger: true }, ctx.lang('returned'))) gone(); } });
      if (rows.length) el.append(K.list(rows));
    }
    screen = { title: '', body(el, api) {
      const c = card ?? row;
      api.el.classList.add('est-hero');
      ctx.homeAgain = (id) => { if (id === row.id) again(api); };
      el.append(h('div', { class: 'est-top' }, housePic(kindOf(c.kind), `home ${row.id}`), h('div', { class: 'est-top-in' }, h('div', { class: 'est-chips' }, h('span', { class: 'est-chip' }, icon(KIND_ICON[kindOf(c.kind)]), ctx.lang(kindOf(c.kind))), c.mine ? lockPill(ctx, c) : null), h('h1', { dir: 'auto' }, h('span', {}, name())), h('p', { dir: 'auto' }, dots(c.area, c.mine ? whose(ctx, c) : far(ctx, row.distance))))));
      const box = h('div', { class: 'est-stack' });
      el.append(box);
      if (card) draw(box, api); else K.load(box, get, (d) => { card = d; api.setTitle(name()); if (card.area && card.area !== row.area) api.update(); else draw(box, api); }, 4);
    }, onShow: (api) => { if (card) again(api); else api.setTitle(name()); } };
    return screen;
  }
  // The picture and the words open it; the lock is a button of its own in the bar under it.
  function homeCard(ctx, one, price) {
    const late = isLate(one), open = () => ctx.push(homeScreen(ctx, one));
    const face = h('button', { class: 'est-face', onclick: open, 'data-k': `home-${one.id}`, 'aria-label': one.name }, housePic(kindOf(one.kind), `home ${one.id}`), late && h('span', { class: 'est-late' }, icon('alert'), ctx.lang('lateShort')), h('b', { class: 'est-name', dir: 'auto' }, one.name));
    const about = h('button', { class: 'est-about', 'data-skip': '', tabindex: -1, onclick: () => face.click() }, h('span', { dir: 'auto' }, price ? one.area : whose(ctx, one)), h('small', { dir: 'auto' }, dots(price ? ctx.lang(kindOf(one.kind)) : one.area, far(ctx, one.distance))));
    if (price) return h('div', { class: 'est-card' }, face, h('div', { class: 'est-bar' }, about, h('b', { class: 'est-sum num' }, OS.money(one[price]), price === 'rent' && h('small', {}, ctx.lang('perRent')))));
    const face2 = () => { lock.classList.toggle('open', !one.locked); lock.setAttribute('aria-label', ctx.lang(one.locked ? 'unlock' : 'lock')); lock.replaceChildren(icon(one.locked ? 'lock' : 'unlock'), ctx.lang(one.locked ? 'locked' : 'open')); };
    const lock = h('button', { class: 'est-lock', 'data-k': `lock-${one.id}`, onclick: K.once(async () => { if (await deal(ctx, 'act', 'lock', one.id, { on: !one.locked })) { one.locked = !one.locked; OS.sound(one.locked ? 'lock' : 'unlock'); face2(); ctx.homeAgain?.(one.id); } }) });
    face2();
    return h('div', { class: 'est-card' }, face, h('div', { class: 'est-bar' }, about, lock));
  }
  function homesTabs(ctx) {
    const store = {}, get = () => ctx.ask('list'), firstOf = (one) => { if (one) beside(ctx, `home-${one.id}`, () => homeScreen(ctx, one)); };
    ctx.first = () => { const at = OS.running.get(ctx.id)?.tab ?? 'mine', d = store.last; firstOf(at === 'mine' ? arr(d?.mine ?? OS.state.homes?.mine)[0] ?? arr(d?.offers)[0] : arr(d?.offers).find((o) => o[at === 'buy' ? 'price' : 'rent'] > 0)); };
    const mine = () => { const l = live(store, get, (d, el, api) => {
      const list = arr(d.mine);
      if (!list.length) firstOf(arr(d.offers)[0]); // without a home the right side shows the nearest offer
      if (!list.length) return el.append(K.empty('home', ctx.lang('noHomes'), ctx.lang('noHomesSub'), [['price', 'buy', 'seeOffers'], ['rent', 'rent', 'seeRents']].filter(([p]) => arr(d.offers).some((o) => o[p] > 0)).slice(0, 1).map(([, tab, w]) => K.button(ctx.lang(w), () => bar.show(tab), { kind: 'tint' }))));
      ctx.listAgain = () => l.again(api);
      el.append(...list.map((one) => homeCard(ctx, one)), K.list([{ icon: 'lock', title: ctx.lang('lockAll'), sub: ctx.lang('lockAllAbout'), chevron: false, k: 'lock-all', run: K.once(async () => { if (!(await ctx.get('go', { what: 'lock' }))) return; OS.sound('lock'); OS.toast(ctx.lang('locking'), 'ok'); setTimeout(() => l.again(api), 600 + 400 * list.length); }) }]));
      firstOf(list[0]);
    }); return { title: ctx.lang('app'), ...l }; };
    const market = (price) => () => {
      let kind = 'all', sort = 'near';
      return { title: ctx.lang(price === 'price' ? 'forSale' : 'forRent'), right: [{ icon: 'map', label: ctx.lang('onMap'), run: async () => { if (await ctx.get('go', { what: 'offers' })) OS.toast(ctx.lang('onMapDone'), 'ok'); } }], ...live(store, get, (d, el, api) => {
        const all = arr(d.offers).filter((o) => o[price] > 0), kinds = [...new Set(all.map((o) => kindOf(o.kind)))];
        if (!all.length) return el.append(K.empty('building', ctx.lang('noOffers'), ctx.lang('noOffersSub')));
        if (!kinds.includes(kind)) kind = 'all';
        const list = all.filter((o) => kind === 'all' || kindOf(o.kind) === kind).sort((a, b) => (sort === 'near' ? (a.distance ?? 0) - (b.distance ?? 0) : a[price] - b[price]));
        el.append(h('div', { class: 'est-chiprow' }, ...(kinds.length > 1 ? ['all', ...kinds] : []).map((k) => h('button', { class: 'est-filter', 'aria-pressed': String(k === kind), 'data-k': `kind-${k}`, onclick: () => { kind = k; api.update(); } }, k !== 'all' && icon(KIND_ICON[k]), ctx.lang(k))), h('button', { class: 'est-filter sort', 'data-k': 'sort', onclick: () => { sort = sort === 'near' ? 'cheap' : 'near'; api.update(); } }, icon(sort === 'near' ? 'pin' : 'cash'), ctx.lang(sort))),
          h('p', { class: 'note' }, d.free > arr(d.offers).length ? ctx.lang('nearestOf', { n: list.length, all: d.free }) : ctx.lang('found', { n: list.length })), ...list.map((one) => homeCard(ctx, one, price)));
        firstOf(list[0]);
      }) };
    };
    const bar = ctx.tabs([{ id: 'mine', icon: 'key', label: ctx.lang('tabMine'), screen: mine }, { id: 'buy', icon: 'home', label: ctx.lang('buy'), screen: market('price') }, { id: 'rent', icon: 'calendar', label: ctx.lang('rent'), screen: market('rent') }]);
    ctx.bar = bar;
    return bar;
  }
  OS.app({
    id: 'homes', icon: 'home', group: 'city', when: (st) => st.has.residence, detail: (ctx) => ctx.first?.(),
    words: words({ app: 'Homes', tabMine: 'Mine', noHomes: 'No home yet', noHomesSub: 'Buy one, rent one, or let somebody give you a key.', seeOffers: 'See what’s for sale', seeRents: 'See what’s for rent', yours: 'Yours', rentedOut: 'Rented by you', keyOnly: 'You have a key', locked: 'Locked', open: 'Open', forcedShort: 'Held open', lockAll: 'Lock all doors', lockAllAbout: 'Of every home above', locking: 'Locking every home', forSale: 'For sale', forRent: 'For rent', all: 'All', near: 'Nearest', cheap: 'Lowest price',
      onMap: 'Show or hide them on the game’s map', onMapDone: 'Look at the game’s map', nearestOf: '{n} near you. In the whole city {all} homes are free.', found: '{n} in the city', noOffers: 'Nothing right now', noOffersSub: 'Look again later.', buy: 'Buy', buyAbout: 'Paid once', rent: 'Rent', rentAbout: 'Every {days} days, from your account', perRent: 'rent', onlyThere: 'Only at its door', slots: 'slots, {kg} kg', storage: 'Storage', carsFit: 'cars fit in', doors: 'Doors', lock: 'Lock', unlock: 'Unlock', forced: 'The police hold the doors open.', held: 'Your things from {home} still wait there. Days left: {n}',
      keys: 'Keys', giveKey: 'Give a key', allGiven: 'All given', noKeys: 'Nobody else has a key.', rights: 'What this key may do', enter: 'Doors', right_storage: 'Storage', right_garage: 'Garage', right_decorate: 'Furnishing', about_storage: 'Open it, take and put in', about_garage: 'Take out and park cars', about_decorate: 'Place and move furniture', howLong: 'How long', always: 'Always', hour1: '1 hour', day1: '1 day', week1: '1 week', askedFirst: 'They are asked first.', keyUntil: 'This key ends {t}.', giveNow: 'Give this key', askTake: 'Take the key to {home} back from {name}?', asked: '{name} has been asked', saved: 'Saved', taken: 'The key is taken back', returnKey: 'Give my key back', askReturn: 'Give your key to {home} back? You won’t get in any more.', returned: 'You gave the key back',
      sell: 'Sell', sellAbout: 'The city buys it back', askSell: 'Sell {home} for {price}?', askSellText: 'Its keys and furniture go with it. What is in the storage waits for you.', sold: 'Sold', leave: 'End the tenancy', leaveAbout: 'What was paid stays paid', askLeave: 'Give up {home}?', askLeaveText: 'What was paid stays paid. Its keys and furniture go with it.', left: 'You gave it up', askBuy: 'Buy {home} for {price}?', bought: '{home} is yours', askRent: 'Rent {home} for {price} every {days} days?', rentText: 'It is taken from your account by itself. In it now: {sum}', hired: 'You rented {home}', missing: 'Your account is {sum} short', fromAccount: 'From your account. In it now: {sum}',
      pay: 'Pay rent ahead', payLate: 'Pay the rent now', payYes: 'Pay {price}', askPayLate: 'Pay the rent of {price} for {home}?', payDays: '{n} more days', askPay: 'Pay {price} for {days} more days in {home}?', paidDone: 'Rent paid', paidTitle: 'Days paid for: {n}', paidUntil: 'Until {t}', lateTitle: 'The rent is late', late: 'Days left to pay: {n}', lateShort: 'Rent is late', page: 'Full page', rename: 'Name', renameAbout: 'What you call this home', renameText: 'Only you and those with a key see it. Empty: its own name again.', offer: 'Offer to somebody', offerAbout: 'Sell it to a person beside you', offerWho: 'Who may buy it?', offerText: 'What {name} pays for {home}', askOffer: 'Offer {home} to {name} for {price}?', askOfferText: 'If they agree, it changes hands at once: keys and all.', offerYes: 'Offer' },
    { app: 'Logements', tabMine: 'À moi', noHomes: 'Pas encore de logement', noHomesSub: 'Achetez, louez, ou recevez une clé de quelqu’un.', seeOffers: 'Voir ce qui est à vendre', seeRents: 'Voir ce qui est à louer', yours: 'À vous', rentedOut: 'Loué par vous', keyOnly: 'Vous avez une clé', locked: 'Fermé', open: 'Ouvert', forcedShort: 'Tenu ouvert', lockAll: 'Fermer toutes les portes', lockAllAbout: 'De tous les logements ci-dessus', locking: 'Fermeture de tous les logements', forSale: 'À vendre', forRent: 'À louer', all: 'Tous', near: 'Plus proches', cheap: 'Moins chers',
      onMap: 'Les montrer ou cacher sur la carte du jeu', onMapDone: 'Regardez la carte du jeu', nearestOf: '{n} près de vous. Dans toute la ville, {all} logements sont libres.', found: '{n} en ville', noOffers: 'Rien pour l’instant', noOffersSub: 'Revenez plus tard.', buy: 'Acheter', buyAbout: 'Payé une fois', rent: 'Louer', rentAbout: 'Tous les {days} jours, sur votre compte', perRent: 'loyer', onlyThere: 'Seulement à sa porte', slots: 'places, {kg} kg', storage: 'Rangement', carsFit: 'voitures', doors: 'Portes', lock: 'Fermer', unlock: 'Ouvrir', forced: 'La police tient les portes ouvertes.', held: 'Vos affaires de {home} y attendent encore. Jours restants : {n}',
      keys: 'Clés', giveKey: 'Donner une clé', allGiven: 'Toutes données', noKeys: 'Personne d’autre n’a de clé.', rights: 'Ce que permet cette clé', enter: 'Portes', right_storage: 'Rangement', right_garage: 'Garage', right_decorate: 'Ameublement', about_storage: 'L’ouvrir, prendre et déposer', about_garage: 'Sortir et garer des voitures', about_decorate: 'Poser et déplacer des meubles', howLong: 'Durée', always: 'Toujours', hour1: '1 heure', day1: '1 jour', week1: '1 semaine', askedFirst: 'La personne est d’abord consultée.', keyUntil: 'Cette clé finit {t}.', giveNow: 'Donner cette clé', askTake: 'Reprendre à {name} la clé de {home} ?', asked: 'La question est posée à {name}', saved: 'Enregistré', taken: 'La clé est reprise', returnKey: 'Rendre ma clé', askReturn: 'Rendre votre clé de {home} ? Vous ne pourrez plus entrer.', returned: 'Vous avez rendu la clé',
      sell: 'Vendre', sellAbout: 'La ville le rachète', askSell: 'Vendre {home} pour {price} ?', askSellText: 'Ses clés et ses meubles partent avec. Ce qui est dans le rangement vous attend.', sold: 'Vendu', leave: 'Mettre fin au bail', leaveAbout: 'Ce qui est payé reste payé', askLeave: 'Quitter {home} ?', askLeaveText: 'Ce qui est payé reste payé. Ses clés et ses meubles partent avec.', left: 'Vous l’avez quitté', askBuy: 'Acheter {home} pour {price} ?', bought: '{home} est à vous', askRent: 'Louer {home} pour {price} tous les {days} jours ?', rentText: 'C’est pris tout seul sur votre compte. Dessus maintenant : {sum}', hired: 'Vous louez {home}', missing: 'Il manque {sum} sur votre compte', fromAccount: 'Sur votre compte. Dessus maintenant : {sum}',
      pay: 'Payer un loyer d’avance', payLate: 'Payer le loyer', payYes: 'Payer {price}', askPayLate: 'Payer le loyer de {price} pour {home} ?', payDays: '{n} jours de plus', askPay: 'Payer {price} pour {days} jours de plus à {home} ?', paidDone: 'Loyer payé', paidTitle: 'Jours payés : {n}', paidUntil: 'Jusqu’au {t}', lateTitle: 'Le loyer est en retard', late: 'Jours pour payer : {n}', lateShort: 'Loyer en retard', page: 'Page complète', rename: 'Nom', renameAbout: 'Comment vous l’appelez', renameText: 'Visible par vous et ceux qui ont une clé. Vide : son propre nom.', offer: 'Proposer à quelqu’un', offerAbout: 'Le vendre à une personne près de vous', offerWho: 'Qui peut l’acheter ?', offerText: 'Ce que {name} paie pour {home}', askOffer: 'Proposer {home} à {name} pour {price} ?', askOfferText: 'Si la personne accepte, il change de mains aussitôt, clés comprises.', offerYes: 'Proposer' }),
    async open(ctx, params, fresh) {
      if (fresh) homesTabs(ctx);
      if (params?.id) { const r = await ctx.ask('list'), d = r.ok && r.data, one = d && [...arr(d.mine), ...arr(d.offers)].find((x) => x.id === params.id); if (one && OS.front() === 'homes') ctx.push(homeScreen(ctx, one)); }
    },
    widget: { sizes: ['s', 'm'], on: ['state'], draw(el, size) {
      const list = arr(OS.state.homes?.mine), one = list.find((x) => x.late) ?? list.find((x) => !x.locked) ?? list[0], t = (k, f) => OS.sayIn('homes', k, f);
      el.append(h('div', { class: `est-wid ${size}` }, housePic(kindOf(one?.kind), `home ${one?.id}`), h('span', { class: 'est-wid-in' }, h('b', { class: 'est-name', dir: 'auto' }, one?.name ?? t('noHomes')), one && h('small', {}, icon(one.late ? 'alert' : one.locked ? 'lock' : 'unlock'), t(one.late ? 'lateShort' : one.locked ? 'locked' : 'open')))));
    } },
  });

  // ================================================================ Cars
  const WHERE = { out: ['ok', 'car'], impound: ['bad', 'alert'], home: ['', 'home'], garage: ['', 'garage'] };
  const place = (ctx, c) => (c.where === 'out' ? ctx.lang('out') : c.where === 'impound' ? ctx.lang('impound') : ctx.lang('at', { place: c.place || ctx.lang('garage') }));
  const status = (ctx, c) => { const [tone, i] = WHERE[c.where] ?? WHERE.garage; return h('span', { class: `est-chip flat ${tone}` }, icon(i), place(ctx, c)); };
  function carScreen(ctx, first, store) {
    const car = () => arr(store.last?.list).find((c) => c.id === first.id) ?? first, get = () => ctx.ask('list');
    const again = async (api) => { const r = await get(); if (!r.ok || !api.el.isConnected) return; store.last = r.data; if (!arr(r.data.list).some((c) => c.id === first.id)) return leave(ctx); api.update(); if (paned(ctx)) ctx.listAgain?.(); };
    const act = async (action, args, question, done) => { if (!(await deal(ctx, 'act', action, first.id, args, question))) return false; if (done) OS.toast(done, 'ok'); return true; };
    async function bring(api) {
      const c = car(), d = store.last ?? {}, fees = d.fees ?? {}, homes = arr(d.homes).filter((o) => o.id !== c.home), items = homes.map((o) => ({ id: `h${o.id}`, icon: KIND_ICON[kindOf(o.kind)], label: o.name, sub: ctx.lang('bringAbout'), right: fee(ctx, fees.bring) }));
      if (c.where === 'out') items.push({ id: 'back', icon: 'garage', label: ctx.lang('back'), sub: ctx.lang('backAbout'), right: fee(ctx, fees.back) });
      const pick = await OS.menu(items, ctx.lang('bring'));
      if (typeof pick !== 'string') return;
      const to = homes.find((o) => `h${o.id}` === pick), sum = Number(to ? fees.bring : fees.back) || 0;
      if (await act('bring', { home: to?.id, expected: sum }, { title: ctx.lang('askBring', { car: c.label, place: to?.name ?? ctx.lang('publicGarage') }), text: sum > 0 ? ctx.lang('costs', { price: OS.money(sum) }) : ctx.lang('costsNothing'), yes: sum > 0 ? ctx.lang('forSum', { deed: ctx.lang('bringYes'), price: OS.money(sum) }) : ctx.lang('bringYes') }, ctx.lang('coming'))) { if (sum > 0) OS.sound('paid'); }
      again(api);
    }
    return { title: '', body(el, api) {
      api.el.classList.add('est-hero');
      const c = car(), d = store.last ?? {}, at = isFinite(c.x) && isFinite(c.y) && c.where !== 'impound' ? { x: c.x, y: c.y, z: c.z ?? 0, name: c.label } : null;
      el.append(h('div', { class: 'est-top car' }, h('i', { class: 'est-slash' }), carPic(c.class, true), h('div', { class: 'est-top-in' }, h('h1', { dir: 'auto' }, h('span', {}, c.label)), plate(c.plate, 'big'))));
      const box = h('div', { class: 'est-stack' });
      el.append(box);
      const dist = at && metres(at);
      box.append(h('div', { class: `card pad est-where ${c.where}` }, h('span', { class: 'row-ic' }, icon((WHERE[c.where] ?? WHERE.garage)[1])), h('span', { class: 'row-mid' }, h('b', {}, place(ctx, c)), h('small', {}, c.where === 'impound' ? dots(c.fee !== undefined && ctx.lang('payThere', { price: fee(ctx, c.fee) }), c.note) : dist !== null && dist !== undefined && dist !== false ? ctx.lang('away', { far: far(ctx, dist) }) : c.mine ? ctx.lang('fetch') : ctx.lang('shared', { name: c.owner ?? '' })))));
      const buttons = [];
      if (at) buttons.push(K.button(ctx.lang('way'), () => waypoint(ctx, at), { kind: 'tint', icon: 'route' }), K.button(ctx.lang('inMaps'), () => OS.go('maps', at), { icon: 'map' }));
      if (c.where === 'impound') buttons.push(K.button(ctx.lang('lots'), () => bar(ctx).show('near'), { kind: 'tint', icon: 'garage' }));
      if (buttons.length) box.append(h('div', { class: 'est-two', style: { '--n': buttons.length } }, ...buttons));
      const rows = [];
      if (c.mine && !d.plain && c.where !== 'impound' && (c.where === 'out' || arr(d.homes).some((o) => o.id !== c.home))) rows.push({ icon: 'transfer', title: ctx.lang('bring'), sub: ctx.lang('bringSub'), k: 'bring', run: K.once(() => bring(api)) });
      if (typeof c.km === 'number') rows.push({ icon: 'timer', title: ctx.lang('driven'), right: `${c.km.toLocaleString(OS.state.lang)} km` });
      if (!c.mine) rows.push({ icon: 'person', title: ctx.lang('owner'), right: c.owner ?? '' });
      if (rows.length) box.append(K.list(rows));
      if (c.mine && !d.plain) {
        const keys = arr(c.keys), most = d.mostKeys ?? 0, full = most > 0 && keys.length >= most;
        box.append(h('section', { class: 'group' }, h('h2', { class: 'group-t est-split' }, ctx.lang('keys'), most > 0 && h('span', { class: 'num' }, `${keys.length} / ${most}`)), h('div', { class: 'card est-keys' },
          h('button', { class: 'est-key add', disabled: full, 'data-k': 'key-add', onclick: K.once(async () => { const to = await pickPerson(ctx); if (to && (await act('key', { to: to.source }, { title: ctx.lang('askGive', { car: c.label, name: to.name }), text: ctx.lang('askGiveText'), yes: ctx.lang('giveKey') }, ctx.lang('asked', { name: to.name })))) setTimeout(() => again(api), 4000); }) }, h('i', {}, icon('plus')), h('span', {}, ctx.lang(full ? 'allGiven' : 'giveKey'))),
          ...keys.map((k) => h('button', { class: 'est-key', 'data-k': `key-${k.citizenid}`, onclick: K.once(async () => { if (await act('unkey', { citizenid: k.citizenid }, { title: ctx.lang('askTake', { car: c.label, name: k.name }), yes: ctx.lang('takeBack'), danger: true }, ctx.lang('taken'))) again(api); }) }, K.avatar(k.name, { size: 62 }), h('span', { dir: 'auto' }, k.name.split(' ')[0])))), !keys.length && h('p', { class: 'note' }, ctx.lang('noKeys'))));
      }
      const last = [];
      if (d.page && c.mine) last.push({ icon: 'hand-off', title: ctx.lang('page'), sub: ctx.lang('pageAbout'), k: 'page', run: () => ctx.get('go', { what: 'cars' }) });
      if (!c.mine) last.push({ icon: 'key', danger: true, title: ctx.lang('returnKey'), k: 'return', run: K.once(async () => { if (await act('unkey', { citizenid: OS.state.me.citizenid }, { title: ctx.lang('askReturn', { car: c.label }), yes: ctx.lang('giveBack'), danger: true }, ctx.lang('returned'))) { store.last = null; leave(ctx); } }) });
      if (last.length) box.append(K.list(last));
    }, onShow: async (api) => { api.setTitle(car().label); if (!me.at && (await here()) && api.el.isConnected) api.update(); } };
  }
  const bars = new WeakMap(), bar = (ctx) => bars.get(ctx);
  function carsTabs(ctx) {
    const store = {}, near = {};
    // At the right: the first car, or where the garages are around the player.
    const around = () => { const maps = { lang: (k, f) => OS.sayIn('maps', k, f) }, d = near.last ?? {}, all = [...arr(d.garages), ...arr(d.lots)].map((p) => ({ ...p, name: p.label })); if (!all.length) return null; let dial, up; return { title: ctx.lang('around'), body(el, api) { up = api; dial = radar(maps, (p) => OS.go('maps', { x: p.x, y: p.y, z: p.z, name: p.name, cat: p.cat })); el.append(dial.el); requestAnimationFrame(() => dial.set(all)); }, onShow() { ctx.follow = async () => { await here(); if (up?.el.isConnected) dial.place(); }; }, onClose() { ctx.follow = null; } }; };
    ctx.first = () => { const one = arr(store.last?.list).find((c) => c.mine) ?? arr(store.last?.list)[0]; if ((OS.running.get(ctx.id)?.tab ?? 'cars') === 'near') beside(ctx, null, around); else if (one) beside(ctx, `car-${one.id}`, () => carScreen(ctx, one, store)); else if (near.last) beside(ctx, null, around); else if (store.last && paned(ctx)) ctx.ask('near').then((r) => { if (r.ok) { near.last = r.data; ctx.first(); } }); };
    ctx.every(1000, () => ctx.follow?.());
    const mine = () => ({ title: ctx.lang('app'), ...live(store, async () => { await here(); return ctx.ask('list'); }, (d, el, api) => {
      ctx.listAgain = () => api.update();
      const list = arr(d.list);
      if (!list.length) { ctx.first(); return el.append(K.empty('car', ctx.lang('noCars'), ctx.lang('noCarsSub'))); }
      const card = (c) => h('button', { class: `card est-car ${c.where}`, 'data-k': `car-${c.id}`, onclick: () => ctx.push(carScreen(ctx, c, store)) }, h('span', { class: 'est-car-p' }, carPic(c.class)), h('span', { class: 'est-car-t' }, h('b', { dir: 'auto' }, c.label), status(ctx, c), h('span', {}, plate(c.plate), c.mine ? null : h('small', { dir: 'auto' }, icon('key'), c.owner ?? ''))));
      const own = list.filter((c) => c.mine), shared = list.filter((c) => !c.mine);
      el.append(...own.map(card));
      if (shared.length) el.append(h('h2', { class: 'group-t' }, ctx.lang('sharedTitle')), ...shared.map(card));
      ctx.first();
    }) });
    const nearby = () => ({ title: ctx.lang('nearTitle'), ...live(near, async () => { await here(); return ctx.ask('near'); }, (d, el) => {
      const rows = (list, i) => arr(list).map((p) => ({ icon: i, title: p.label, sub: far(ctx, metres(p) ?? p.far), k: `pl-${p.id}`, run: () => OS.go('maps', { x: p.x, y: p.y, z: p.z, name: p.label, cat: p.cat }) }));
      const a = rows(d.garages, 'garage'), b = rows(d.lots, 'route');
      if (!a.length && !b.length) return el.append(K.empty('garage', ctx.lang('noPlaces'), ctx.lang('noPlacesSub')));
      if (a.length) el.append(K.list(a, { title: ctx.lang('garages') }));
      if (b.length) el.append(K.list(b, { title: ctx.lang('lots'), note: ctx.lang('lotsNote') }));
      ctx.first();
    }) });
    bars.set(ctx, ctx.bar = ctx.tabs([{ id: 'cars', icon: 'car', label: ctx.lang('app'), screen: mine }, { id: 'near', icon: 'garage', label: ctx.lang('garages'), screen: nearby }]));
    return store;
  }
  OS.app({
    id: 'cars', icon: 'car', group: 'city', detail: (ctx) => ctx.first?.(),
    words: words({ app: 'Cars', noCars: 'No cars', noCarsSub: 'You own none, and nobody shares one with you.', shared: 'Shared by {name}', sharedTitle: 'Shared with you', out: 'In the city', at: 'At {place}', impound: 'Impounded', payThere: '{price}, paid at the lot', away: '{far} from you', fetch: 'Fetch it there', lots: 'Impound lots', lotsNote: 'Impounded cars are paid for and fetched there.', garages: 'Garages', nearTitle: 'Garages', around: 'Around you', noPlaces: 'No garage known', noPlacesSub: 'This city has none on its map.',
      bring: 'Have it brought', bringSub: 'To a home or a public garage', bringAbout: 'Into its garage', back: 'To a public garage', backAbout: 'The nearest one', publicGarage: 'the nearest public garage', askBring: 'Have {car} brought to {place}?', bringYes: 'Bring it', costs: 'It costs {price}, from your account.', costsNothing: 'It costs nothing.', coming: 'It is on its way', driven: 'Driven', owner: 'Owner', keys: 'Keys', giveKey: 'Give a key', allGiven: 'All given', noKeys: 'Nobody else has a key.', asked: '{name} has been asked', askGive: 'Give {name} a key to {car}?', askGiveText: 'They are asked first. They can take it out and drive it.', askTake: 'Take the key to {car} back from {name}?', taken: 'The key is taken back', page: 'Full page', pageAbout: 'Everything about your cars', returnKey: 'Give my key back', askReturn: 'Give your key to {car} back?', returned: 'You gave the key back' },
    { app: 'Voitures', noCars: 'Aucune voiture', noCarsSub: 'Vous n’en avez pas, et personne n’en partage avec vous.', shared: 'Partagée par {name}', sharedTitle: 'Partagées avec vous', out: 'En ville', at: 'Garée : {place}', impound: 'En fourrière', payThere: '{price}, à payer là-bas', away: 'À {far} de vous', fetch: 'À prendre là-bas', lots: 'Fourrières', lotsNote: 'Les voitures en fourrière se paient et se reprennent là-bas.', garages: 'Garages', nearTitle: 'Garages', around: 'Autour de vous', noPlaces: 'Aucun garage connu', noPlacesSub: 'Cette ville n’en a pas sur sa carte.',
      bring: 'La faire amener', bringSub: 'À un logement ou un garage public', bringAbout: 'Dans son garage', back: 'À un garage public', backAbout: 'Le plus proche', publicGarage: 'un garage public proche', askBring: 'Faire amener {car} à {place} ?', bringYes: 'Amener', costs: 'Cela coûte {price}, sur votre compte.', costsNothing: 'C’est gratuit.', coming: 'Elle est en route', driven: 'Parcouru', owner: 'Propriétaire', keys: 'Clés', giveKey: 'Donner une clé', allGiven: 'Toutes données', noKeys: 'Personne d’autre n’a de clé.', asked: 'La question est posée à {name}', askGive: 'Donner à {name} une clé de {car} ?', askGiveText: 'La personne est d’abord consultée. Elle pourra la sortir et la conduire.', askTake: 'Reprendre à {name} la clé de {car} ?', taken: 'La clé est reprise', page: 'Page complète', pageAbout: 'Tout sur vos voitures', returnKey: 'Rendre ma clé', askReturn: 'Rendre votre clé de {car} ?', returned: 'Vous avez rendu la clé' }),
    async open(ctx, params, fresh) {
      const store = fresh ? (ctx.store = carsTabs(ctx)) : ctx.store;
      if (params?.id) { const r = await ctx.ask('list'); if (!r.ok || OS.front() !== 'cars') return; store.last = r.data; const c = arr(r.data.list).find((x) => x.id === params.id); if (c) ctx.push(carScreen(ctx, c, store)); }
    },
  });

  // ================================================================ Maps
  const CAT = { money: 'bank', garage: 'garage', impound: 'alert', fuel: 'fuel', repair: 'wrench', shop: 'cart', dealer: 'car', work: 'briefcase', city: 'building', fun: 'dice', saved: 'star', parked: 'car', spot: 'pin' };
  const PINS = ['pin', 'star', 'heart', 'home', 'briefcase', 'car', 'food', 'boat', 'moon', 'flag', 'leaf', 'eye'];
  const look = (p) => p.icon ?? (p.kind === 'atm' ? 'cash' : p.kind === 'clothing' ? 'tag' : CAT[p.cat] ?? CAT.spot);
  const RANGES = [100, 250, 500, 1000, 2500, 5000, 10000];
  // What is around, from above: every point stands where it really is from the player, straight ahead is up. No streets: nobody told us those.
  function radar(ctx, pick) {
    const dial = s('svg', { viewBox: '-200 -200 400 400', class: 'est-dial', 'aria-hidden': 'true' }, ...Array.from({ length: 72 }, (_, i) => s('path', { d: `M0 -196V${i % 6 ? -190 : -185}`, transform: `rotate(${i * 5})`, class: i % 18 ? '' : 'big' })), ...[['north', 0], ['east', 90], ['south', 180], ['west', 270]].map(([w, a]) => { const t = s('text', { transform: `rotate(${a}) translate(0 -166)`, class: w === 'north' ? 'n' : '', 'text-anchor': 'middle' }); t.textContent = ctx.lang(w); return t; }));
    const pins = h('div', { class: 'est-pins' }), mid = h('span', { class: 'est-ring-t mid' }), edge = h('span', { class: 'est-ring-t edge' }), word = h('p', { class: 'est-radar-no' });
    const zoom = (d) => { const i = RANGES.indexOf(range) + d; if (RANGES[i]) { range = RANGES[i]; own = true; place(); } };
    const inB = K.iconButton('plus', ctx.lang('closer'), () => zoom(-1)), outB = K.iconButton('minus', ctx.lang('wider'), () => zoom(1));
    const disc = h('div', { class: 'est-disc' }, h('i', { class: 'est-ring a' }), h('i', { class: 'est-ring b' }), dial, h('i', { class: 'est-cone' }), mid, edge, pins, h('i', { class: 'est-me' }), word), el = h('div', { class: 'est-radar' }, disc, h('div', { class: 'est-zoom' }, inB, outB));
    let list = [], range = 1000, own = false, angle = 0;
    const nodes = new Map();
    function place() {
      const at = me.at;
      inB.disabled = range === RANGES[0]; outB.disabled = range === RANGES.at(-1);
      mid.textContent = far(ctx, range / 2); edge.textContent = far(ctx, range);
      if (!at) { pins.replaceChildren(); nodes.clear(); word.textContent = ctx.lang('nowhere'); return; }
      const want = at.heading; let d = (want - angle) % 360; if (d > 180) d -= 360; if (d < -180) d += 360; angle += d; dial.style.transform = `rotate(${angle.toFixed(1)}deg)`;
      const groups = [], R = (disc.offsetWidth || 400) / 2;
      for (const p of list) { const m = metres(p, at); if (m > range) continue; const a = (turnTo(p, at) * Math.PI) / 180, r = Math.max(34, (m / range) * R * 0.77), x = Math.sin(a) * r, y = -Math.cos(a) * r, g = groups.find((o) => Math.hypot(o.x - x, o.y - y) < 40); if (g) g.all.push(p); else if (groups.length < 26) groups.push({ x, y, all: [p] }); }
      const keep = new Set();
      for (const g of groups) {
        const p = g.all[0], id = `${p.cat}-${p.id}`; keep.add(id);
        let b = nodes.get(id);
        if (!b) { b = h('button', { class: `est-pin${p.cat === 'parked' || p.cat === 'spot' ? ' red' : ''}`, 'aria-label': p.name, 'data-k': `pin-${id}`, onclick: () => (b.all.length > 1 ? OS.menu(b.all.slice(0, 12).map((q) => { return { icon: look(q), label: q.name, sub: far(ctx, metres(q)), run: () => pick(q) }; }), ctx.lang('here', { n: b.all.length })) : pick(b.all[0])) }, icon(look(p))); nodes.set(id, b); pins.append(b); }
        b.all = g.all; b.style.transform = `translate(${g.x.toFixed(1)}px, ${g.y.toFixed(1)}px)`;
        if (g.all.length > 1) b.dataset.more = g.all.length > 99 ? '99' : g.all.length; else delete b.dataset.more;
      }
      for (const [id, b] of nodes) if (!keep.has(id)) { b.remove(); nodes.delete(id); }
      word.textContent = groups.length ? '' : ctx.lang('nothingNear', { far: far(ctx, range) });
    }
    return { el, place, set(next) { list = next; if (!own) { const m = list.map((p) => metres(p)).filter((x) => x !== null).sort((a, b) => a - b), need = m[Math.min(m.length - 1, 5)] ?? 1000; range = RANGES.find((r) => r >= need) ?? RANGES.at(-1); } place(); } };
  }
  // One place: which way, how far, and what to do with it. The arrow follows the player while it is open.
  function placeSheet(ctx, p, changed) {
    const arrow = h('span', { class: 'est-arrow' }, s('svg', { viewBox: '0 0 48 48' }, s('path', { d: 'M24 5L40 41Q41 44 37.500 42.500L24 36L10.500 42.500Q7 44 8 41Z' }))), big = h('b', { class: 'num' }), ways = h('span');
    let angle = null;
    const NAMES = ['ahead', 'aheadRight', 'toRight', 'behindRight', 'behind', 'behindLeft', 'toLeft', 'aheadLeft'];
    const draw = () => { const m = metres(p) ?? p.far; big.textContent = typeof m === 'number' ? far(ctx, m) : ''; arrow.hidden = !me.at; if (!me.at) { ways.textContent = ctx.lang('nowhere'); return; } const t = ((turnTo(p) % 360) + 360) % 360; let d = angle === null ? t : (t - angle) % 360; if (d > 180) d -= 360; if (d < -180) d += 360; angle = angle === null ? t : angle + d; arrow.style.transform = `rotate(${angle.toFixed(1)}deg)`; ways.textContent = m < 6 ? ctx.lang('youAre') : ctx.lang(NAMES[Math.round(t / 45) % 8]); };
    draw();
    const timer = setInterval(async () => { if (!OS.state.open) return; await here(); draw(); }, 1000);
    here().then(draw);
    return OS.sheet({ title: p.name, body(el, api) {
      el.append(h('div', { class: 'est-goal' }, h('div', { class: 'est-goal-dial' }, arrow), h('div', {}, big, ways, h('small', {}, icon(look(p)), p.plate ?? ctx.lang(`cat_${CAT[p.cat] ? p.cat : 'spot'}`)))),
        K.button(ctx.lang('way'), async () => { await waypoint(ctx, p); }, { kind: 'tint', wide: true, icon: 'route' }),
        h('div', { class: 'est-two', style: { '--n': 2 } }, K.button(ctx.lang('share'), () => { api.close(); OS.go('messages', { place: { x: p.x, y: p.y, z: p.z ?? 0, name: p.name } }); }, { icon: 'send' }),
          p.saved ? K.button(OS.say('edit'), async () => { api.close(); if (await editPlace(ctx, p)) changed?.(); }, { icon: 'edit' }) : K.button(OS.say('save'), async () => { api.close(); if (await editPlace(ctx, { ...p, saved: false })) changed?.(); }, { icon: 'star' })));
    } }).finally(() => clearInterval(timer));
  }
  // A new one, or one of theirs: its name and sign. True when something changed.
  function editPlace(ctx, p) {
    let sign = p.saved ? p.icon : PINS.includes(p.icon) ? p.icon : 'pin';
    return OS.sheet({ title: ctx.lang(p.saved ? 'editPlace' : 'newPlace'), body(el, api) {
      const f = K.field({ label: ctx.lang('name'), value: p.name ?? '', placeholder: ctx.lang('nameHint'), max: 40, k: 'name' }), grid = h('div', { class: 'est-signs' }, ...PINS.map((n) => h('button', { 'aria-pressed': String(n === sign), 'aria-label': n, 'data-k': `sign-${n}`, onclick: (e) => { sign = n; for (const b of grid.children) b.setAttribute('aria-pressed', String(b === e.currentTarget)); } }, icon(n))));
      const save = K.once(async () => { const name = f.input.value.trim(); if (!name) return f.input.focus(); const r = p.saved ? await ctx.get('edit', { id: p.id, name, icon: sign }) : await ctx.get('save', { name, icon: sign, x: p.x, y: p.y, z: p.z }); if (r) { OS.toast(ctx.lang('saved'), 'ok'); api.close(true); } });
      el.append(f, h('div', { class: 'group' }, h('h2', { class: 'group-t' }, ctx.lang('sign')), grid), h('div', { class: 'est-two', style: { '--n': p.saved ? 2 : 1 } }, p.saved && K.button(OS.say('delete'), K.once(async () => { if ((await OS.confirm({ title: ctx.lang('askDelete', { name: p.name }), yes: OS.say('delete'), danger: true })) && (await ctx.get('remove', { id: p.id }))) api.close(true); }), { kind: 'danger', icon: 'trash' }), K.button(OS.say('save'), save, { kind: 'tint', icon: 'check' })));
    } });
  }
  function mapsTabs(ctx) {
    const st = { cat: null, text: '' };
    const placeRow = (p, changed) => { return { icon: look(p), title: p.name, sub: p.plate ?? ctx.lang(`cat_${CAT[p.cat] ? p.cat : 'spot'}`), right: h('span', { class: 'est-far num' }, far(ctx, metres(p) ?? p.far)), k: `pl-${p.cat}-${p.id}`, run: () => placeSheet(ctx, p, changed) }; };
    const around = () => {
      let r, chips, box, count = 0, screenApi, last = null;
      const read = async () => {
        const mark = ++count, cat = st.cat;
        if (!last) box.replaceChildren(K.skeleton(4));
        const [a] = await Promise.all([ctx.ask('places', { cat: cat ?? undefined, text: st.text || undefined }), here()]);
        if (mark !== count || !box.isConnected) return;
        if (!a.ok) { box.replaceChildren(K.empty('alert', ctx.why(a), null, K.button(OS.say('again'), read, { icon: 'refresh' }))); return; }
        if (!me.at && a.data.here) me.at = { ...a.data.here, heading: 0 };
        last = a.data; draw();
      };
      const draw = () => {
        const list = arr(last.list).map((p) => ({ ...p, name: p.label })).sort((a, b) => (metres(a) ?? a.far ?? 0) - (metres(b) ?? b.far ?? 0)), counts = last.counts ?? {};
        chips.hidden = !last.total && !st.cat;
        chips.replaceChildren(...[null, ...Object.keys(CAT).filter((c) => counts[c])].map((c) => h('button', { class: 'est-filter', 'aria-pressed': String(c === st.cat), 'data-k': `cat-${c ?? 'all'}`, onclick: () => { st.cat = st.cat === c ? null : c; for (const b of chips.children) b.setAttribute('aria-pressed', String(b.dataset.k === `cat-${st.cat ?? 'all'}`)); read(); } }, icon(c ? CAT[c] : 'compass'), c ? ctx.lang(`cat_${c}`) : ctx.lang('all'), h('small', { class: 'num' }, String(c ? counts[c] : last.total ?? 0)))));
        r.set(list);
        box.replaceChildren(list.length ? K.list(list.slice(0, 40).map((p) => placeRow(p)), { title: last.n > 40 ? ctx.lang('nearestOf', { n: 40, all: last.n }) : ctx.lang('nearest') }) : K.empty('map', ctx.lang('noPlaces'), ctx.lang(st.text ? 'noFound' : 'noPlacesSub')));
        OS.focus?.keep();
      };
      let seen = '';
      const follow = async () => { if (OS.overOpen()) return; const before = me.at; await here(); if (!screenApi?.el.isConnected || !me.at) return; const t = `${me.at.x.toFixed(0)}:${me.at.y.toFixed(0)}:${Math.round(me.at.heading / 2)}`; if (t !== seen) { seen = t; r.place(); } if (before && metres(before) > 400) read(); };
      ctx.follow = follow;
      const gameMap = async () => { const x = await OS.game('map'); if (x?.ok) OS.shut(); else OS.toast(ctx.lang('noGameMap'), 'error'); };
      return { title: ctx.lang('app'), search: (t) => { st.text = t; read(); },
        body(el, api) { screenApi = api; r = radar(ctx, (p) => placeSheet(ctx, p)); chips = h('div', { class: 'est-chiprow' }); box = h('div', { class: 'est-stack' }); api.el.classList.add('est-map');
          const tile = (i, label, k, run) => h('button', { class: 'est-go', 'data-k': k, onclick: run }, icon(i), h('span', {}, label));
          r.el.append(h('div', { class: 'est-gos' }, OS.apps.has('account') && tile('people', ctx.lang('people'), 'people', () => OS.go('account', { page: 'people' })), tile('globe', ctx.lang('gameMapShort'), 'game-map', gameMap)));
          el.append(r.el, h('div', { class: 'est-found' }, chips, box)); ctx.dial = r; requestAnimationFrame(r.place); if (last) draw(); else read(); }, onClose: () => { ctx.follow = ctx.dial = null; } };
    };
    const saved = () => {
      const store = {}; let l;
      l = live(store, async () => { await here(); return ctx.ask('saved'); }, (d, el, api) => {
        const changed = () => l.again(api), list = arr(d.list).map((p) => ({ ...p, cat: 'saved', saved: true })), parked = arr(d.parked).map((p) => ({ ...p, cat: 'parked' }));
        const left = h('div', { class: 'est-stack' }), right = h('div', { class: 'est-stack' });
        el.classList.add('est-cols'); el.append(left, right);
        if (parked.length) left.append(h('section', { class: 'group' }, h('h2', { class: 'group-t' }, ctx.lang('parked')), ...parked.map((p) => h('button', { class: 'card est-parked', 'data-k': `car-${p.id}`, onclick: () => placeSheet(ctx, p) }, carPic(p.class), h('span', {}, h('b', { dir: 'auto' }, p.name), h('small', {}, me.at ? ctx.lang('away', { far: far(ctx, metres(p)) }) : p.plate))))));
        left.append(K.button(ctx.lang('saveHere'), async () => { if (await editPlace(ctx, { name: '' })) changed(); }, { kind: 'tint', wide: true, icon: 'pin' }));
        if (list.length) right.append(K.list(list.map((p) => placeRow(p, changed)), { title: ctx.lang('mine'), note: ctx.lang('room', { n: list.length, most: d.most ?? 40 }) })); else right.append(K.empty('star', ctx.lang('noSaved'), ctx.lang('noSavedSub')));
      });
      return { title: ctx.lang('saved_'), ...l };
    };
    ctx.every(1000, () => ctx.follow?.());
    ctx.watch('form', () => requestAnimationFrame(() => ctx.dial?.place()));
    return ctx.tabs([{ id: 'around', icon: 'compass', label: ctx.lang('around'), screen: around }, { id: 'saved', icon: 'star', label: ctx.lang('saved_'), screen: saved }]);
  }
  OS.app({
    id: 'maps', icon: 'map', group: 'city', split: false,
    words: words({ app: 'Maps', people: 'Find people', gameMapShort: 'Game map', around: 'Around', saved_: 'My places', saved: 'Saved', north: 'N', east: 'E', south: 'S', west: 'W', all: 'All', closer: 'Closer', wider: 'Wider', nowhere: 'Your position isn’t known right now', nothingNear: 'Nothing within {far}', here: '{n} places here', nearestOf: 'The {n} nearest of {all}', noPlaces: 'No places', noPlacesSub: 'This city has none of these on its map.', noFound: 'Nothing here is called that.', gameMap: 'Open the game’s map', noGameMap: 'The game’s map can’t be opened from here.',
      cat_money: 'Bank & ATM', cat_garage: 'Garages', cat_impound: 'Impound', cat_fuel: 'Fuel', cat_repair: 'Repair', cat_shop: 'Shops', cat_dealer: 'Car dealer', cat_work: 'Work', cat_city: 'Services', cat_fun: 'Leisure', cat_saved: 'My place', cat_parked: 'My car', cat_spot: 'Place', share: 'Share', youAre: 'You are there', ahead: 'Straight ahead', aheadRight: 'Ahead, to the right', toRight: 'To your right', behindRight: 'Behind, to the right', behind: 'Behind you', behindLeft: 'Behind, to the left', toLeft: 'To your left', aheadLeft: 'Ahead, to the left',
      newPlace: 'Save place', editPlace: 'Edit place', name: 'Name', nameHint: 'Fishing spot, meeting point …', sign: 'Sign', askDelete: 'Delete {name}?', parked: 'Where I parked', away: '{far} from you', saveHere: 'Save where I am', mine: 'Saved places', room: '{n} of {most} places', noSaved: 'Nothing saved', noSavedSub: 'Save where you stand, or any place you look at.', 'why.name': 'Give it a name.', 'why.nowhere': 'Your position isn’t known right now.', 'why.full': 'You can’t save more places. Delete one first.', spotName: 'Shared place' },
    { app: 'Plans', people: 'Trouver', gameMapShort: 'Carte du jeu', around: 'Autour', saved_: 'Mes lieux', saved: 'Enregistré', north: 'N', east: 'E', south: 'S', west: 'O', all: 'Tout', closer: 'Plus près', wider: 'Plus loin', nowhere: 'Votre position est inconnue pour l’instant', nothingNear: 'Rien à moins de {far}', here: '{n} lieux ici', nearestOf: 'Les {n} plus proches sur {all}', noPlaces: 'Aucun lieu', noPlacesSub: 'Cette ville n’en a pas sur sa carte.', noFound: 'Rien ne porte ce nom ici.', gameMap: 'Ouvrir la carte du jeu', noGameMap: 'La carte du jeu ne s’ouvre pas d’ici.',
      cat_money: 'Banques', cat_garage: 'Garages', cat_impound: 'Fourrière', cat_fuel: 'Essence', cat_repair: 'Réparation', cat_shop: 'Magasins', cat_dealer: 'Concession', cat_work: 'Travail', cat_city: 'Services', cat_fun: 'Loisirs', cat_saved: 'Mon lieu', cat_parked: 'Ma voiture', cat_spot: 'Lieu', share: 'Partager', youAre: 'Vous y êtes', ahead: 'Tout droit', aheadRight: 'Devant, à droite', toRight: 'À votre droite', behindRight: 'Derrière, à droite', behind: 'Derrière vous', behindLeft: 'Derrière, à gauche', toLeft: 'À votre gauche', aheadLeft: 'Devant, à gauche',
      newPlace: 'Nouveau lieu', editPlace: 'Modifier le lieu', name: 'Nom', nameHint: 'Coin de pêche, rendez-vous…', sign: 'Symbole', askDelete: 'Supprimer {name} ?', parked: 'Où je suis garé', away: 'À {far} de vous', saveHere: 'Enregistrer où je suis', mine: 'Lieux enregistrés', room: '{n} lieux sur {most}', noSaved: 'Rien d’enregistré', noSavedSub: 'Enregistrez où vous êtes, ou un lieu que vous regardez.', 'why.name': 'Donnez-lui un nom.', 'why.nowhere': 'Votre position est inconnue pour l’instant.', 'why.full': 'Vous ne pouvez plus rien enregistrer. Supprimez d’abord un lieu.', spotName: 'Lieu partagé' }),
    open(ctx, params, fresh) {
      if (fresh) mapsTabs(ctx);
      const x = Number(params?.x), y = Number(params?.y);
      if (params?.x !== undefined && isFinite(x) && isFinite(y)) placeSheet(ctx, { x, y, z: Number(params.z) || 0, name: String(params.name || ctx.lang('spotName')).slice(0, 60), cat: CAT[params.cat] ? params.cat : 'spot', id: 'shown' });
    },
  });

  // ================================================================ Health
  const SHAPES = { head: 'M80 8C94 8 102 18 102 33C102 49 93 60 80 60C67 60 58 49 58 33C58 18 66 8 80 8Z', chest: 'M66 64H94L118 72C124 75 126 80 125 88L118 160C118 166 114 170 108 170H52C46 170 42 166 42 160L35 88C34 80 36 75 42 72Z', left_arm: 'M29 78C33 78 34 82 34 87L38 128L28 176C27 183 13 182 14 174L18 128L17 92C17 82 22 78 29 78Z', right_arm: 'M131 78C127 78 126 82 126 87L122 128L132 176C133 183 147 182 146 174L142 128L143 92C143 82 138 78 131 78Z', left_leg: 'M46 175H77V236L72 306C71 315 53 315 52 306L45 236Z', right_leg: 'M83 175H114L115 236L108 306C107 315 89 315 88 306L83 236Z' };
  const MID = { head: [80, 34], chest: [80, 114], left_arm: [25, 128], right_arm: [135, 128], left_leg: [61, 240], right_leg: [99, 240] };
  function bodyPic(wounds) {
    const by = Object.fromEntries(wounds.map((w) => [w.part, w]));
    return s('svg', { viewBox: '0 0 160 322', class: 'est-body', 'aria-hidden': 'true' }, ...Object.entries(SHAPES).map(([p, d]) => s('path', { d, class: by[p] ? (by[p].heavy ? 'heavy' : 'light') : '' })), ...wounds.filter((w) => w.bleeding && MID[w.part]).map((w) => s('g', { transform: `translate(${MID[w.part][0]} ${MID[w.part][1]})` }, s('circle', { r: 13, class: 'spot' }), s('path', { d: 'M0 -8C5 -2 6 1 6 3.500A6 6 0 0 1 -6 3.500C-6 1 -5 -2 0 -8Z', class: 'drop' }))));
  }
  const VITALS = [['health', 'heart'], ['hunger', 'food'], ['thirst', 'drop'], ['stress', 'bolt']];
  const bad = (k, v) => (k === 'stress' ? v >= 75 : v <= 25);
  const meter = (v, low) => h('i', { class: `est-meter${low ? ' low' : ''}`, style: { '--v': v / 100 } });
  OS.app({
    id: 'health', icon: 'heartbeat', group: 'tools', split: false, when: (st) => st.has.bodycare,
    words: words({ app: 'Health', health: 'Health', hunger: 'Food', thirst: 'Water', stress: 'Stress', fine: 'You are fine', fineSub: 'No wounds.', hurt: 'You are hurt', bleedingNow: 'You are bleeding', bleedingSub: 'It takes a little health until it stops. Bandage it.', wounds: 'Wounds', light: 'Light wound', heavy: 'Heavy wound', bleeding: 'Bleeding', part_head: 'Head', part_chest: 'Chest', part_left_arm: 'Left arm', part_right_arm: 'Right arm', part_left_leg: 'Left leg', part_right_leg: 'Right leg', treat: 'Treat wounds', treatSub: 'With a bandage or a first aid kit', medic: 'Call a medic', medicSub: 'Asks the emergency services', low: 'Low', high: 'High', hint: 'Light wounds close by themselves. A medic helps better than a bandage.', body: 'Body' },
    { app: 'Santé', health: 'Santé', hunger: 'Faim', thirst: 'Soif', stress: 'Stress', fine: 'Vous allez bien', fineSub: 'Aucune blessure.', hurt: 'Vous êtes blessé', bleedingNow: 'Vous saignez', bleedingSub: 'Cela prend un peu de santé tant que ça dure. Mettez un bandage.', wounds: 'Blessures', light: 'Blessure légère', heavy: 'Blessure grave', bleeding: 'Saigne', part_head: 'Tête', part_chest: 'Torse', part_left_arm: 'Bras gauche', part_right_arm: 'Bras droit', part_left_leg: 'Jambe gauche', part_right_leg: 'Jambe droite', treat: 'Soigner', treatSub: 'Avec un bandage ou une trousse', medic: 'Appeler un médecin', medicSub: 'Demande aux secours', low: 'Bas', high: 'Élevé', hint: 'Les blessures légères se ferment seules. Un médecin soigne mieux qu’un bandage.', body: 'Corps' }),
    open(ctx, params, fresh) {
      if (!fresh) return;
      const store = {}; let api0 = null, l = live(store, () => ctx.ask('look'), (d, el, api) => {
        const wounds = arr(d.wounds), state = d.bleeding ? 'bad' : wounds.length ? 'warn' : 'ok';
        const right = h('div', { class: 'est-stack' });
        el.classList.add('est-cols'); api.el.classList.add('est-care');
        el.append(h('div', { class: `card est-cond ${state}` }, bodyPic(wounds), h('div', {}, h('span', { class: 'est-cond-ic' }, icon(d.bleeding ? 'drop' : wounds.length ? 'pill' : 'check')), h('b', {}, ctx.lang(d.bleeding ? 'bleedingNow' : wounds.length ? 'hurt' : 'fine')), h('p', {}, ctx.lang(d.bleeding ? 'bleedingSub' : wounds.length ? 'hint' : 'fineSub')))), right);
        const vit = VITALS.filter(([k]) => typeof d[k] === 'number');
        if (vit.length) right.append(h('div', { class: 'est-vitals', style: { '--n': vit.length > 3 ? 2 : vit.length } }, ...vit.map(([k, i]) => h('div', { class: 'card' }, h('small', {}, icon(i), ctx.lang(k)), h('span', {}, h('b', { class: 'num' }, String(d[k])), bad(k, d[k]) && K.pill(ctx.lang(k === 'stress' ? 'high' : 'low'), 'warn')), meter(d[k], bad(k, d[k]))))));
        if (wounds.length) right.append(K.list(wounds.map((w) => ({ icon: w.bleeding ? 'drop' : 'pill', title: ctx.lang(`part_${w.part}`), sub: ctx.lang(w.heavy ? 'heavy' : 'light'), right: w.bleeding ? K.pill(ctx.lang('bleeding'), 'bad') : null })), { title: ctx.lang('wounds') }));
        right.append(K.list([wounds.length ? { icon: 'pill', title: ctx.lang('treat'), sub: ctx.lang('treatSub'), k: 'treat', run: K.once(() => ctx.get('treat')) } : null, { icon: 'medic', title: ctx.lang('medic'), sub: ctx.lang('medicSub'), k: 'medic', run: () => OS.go('sos', { service: 'medic' }) }]));
      });
      ctx.push({ title: ctx.lang('app'), body: (el, api) => { api0 = api; l.body(el, api); }, onShow: l.onShow });
      ctx.show_ = () => api0 && l.again(api0);
      ctx.on('changed', () => ctx.show_());
      ctx.every(6000, () => ctx.show_());
    },
    show: (ctx) => ctx.show_?.(),
    widget: { sizes: ['s', 'm'], on: ['state', 'push:health:changed'], draw(el, size) {
      const d = OS.state.health ?? {}, vit = VITALS.filter(([k]) => typeof d[k] === 'number').slice(0, size === 's' ? 2 : 4), n = arr(d.wounds).length;
      el.append(h('div', { class: `est-hwid ${size}` }, h('b', {}, OS.sayIn('health', d.bleeding ? 'bleedingNow' : n ? 'hurt' : 'fine')), h('div', {}, ...vit.map(([k, i]) => h('span', {}, icon(i), h('b', { class: 'num' }, String(d[k])), meter(d[k], bad(k, d[k])))))));
    } },
  });
  OS.on('push:health:changed', (d) => { OS.state.health = d; });
})();
