// The player's own screen: where each piece of the inventory and of the HUD stands, how large it is, and how it
// looks, and which blips are on their map. `UI.custom` puts their choices on the page; the edit mode (/ui, /blips, or
// the gear of the pockets) changes them.
// Nothing here is trusted by the server: it keeps a cleaned copy (server/ui.luau) and gives it back to the same player.
'use strict';

(() => {
  const { h, t, number, text } = UI;

  // `at`: what it is on the page. A place is {x, y, s}: 0 to 1 of the free room, so 1 is the right or the lower edge
  // on any screen, and its size.
  const PIECES = {
    pockets: { scene: 'inventory', at: '#inventory .tray[data-side="player"]' },
    container: { scene: 'inventory', at: '#inventory .tray[data-side="other"]' },
    card: { scene: 'inventory', at: '#inventory .details' },
    status: { scene: 'hud', at: '#status', modes: true, part: true },
    money: { scene: 'hud', at: '#lines', modes: true, part: true },
    drive: { scene: 'hud', at: '#drive', hide: true, part: true },
    prompt: { scene: 'hud', at: '#prompt' },
    notes: { scene: 'hud', at: '#notes' },
    news: { scene: 'hud', at: '#news', hide: true },
  };
  const LAYOUTS = ['stacked', 'belt', 'sides'];
  const NEEDS = ['health', 'hunger', 'thirst'];
  const COLOURS = ['#f27a7a', '#f0bb7c', '#f3dd7a', '#7fd97a', '#8eeef5', '#84bdf0', '#a878e0', '#e8a2bf', '#ffffff'];
  const STATES = ['off', 'on', 'always'];
  // As the game colours its blips.
  const TINTS = { white: '#ffffff', black: '#ffffff', blue: '#a9c9ff', green: '#8fe59a', pink: '#ff9cd4', purple: '#bda0f2', red: '#ff8d88', teal: '#66eedd', yellow: '#f9e272', grey: '#b9bec9' };
  const SMALL = 0.6;
  const LARGE = 1.5;
  const of = (scene) => Object.keys(PIECES).filter((id) => PIECES[id].scene === scene);
  const within = (v, low, high) => Math.max(low, Math.min(high, v));
  const round = (v) => Math.round(v * 10000) / 10000;

  // ---------------------------------------------------------------- what a player chose

  // Only what is known and in range. What is left out is as the server has it.
  function clean(raw) {
    const from = (v) => (v && typeof v === 'object' && !Array.isArray(v) ? v : {});
    const one = (v, all) => (all.includes(v) ? v : undefined);
    const given = from(raw);
    const out = { layout: one(given.layout, LAYOUTS), at: {}, fade: {}, show: {}, status: {}, drive: {}, map: { kinds: {} } };
    for (const id of Object.keys(PIECES)) {
      const p = from(given.at)[id];
      if (Array.isArray(p) && p.length === 3 && p.every((v) => typeof v === 'number' && Number.isFinite(v))) {
        out.at[id] = [within(p[0], 0, 1), within(p[1], 0, 1), within(p[2], SMALL, LARGE)];
      }
      const fade = from(given.fade)[id];
      if (typeof fade === 'number' && fade >= 20 && fade < 100) out.fade[id] = Math.round(fade);
      const show = from(given.show)[id];
      if (show === 'never' && (PIECES[id].hide || PIECES[id].modes)) out.show[id] = show;
      else if (PIECES[id].modes && ['auto', 'always'].includes(show)) out.show[id] = show;
    }
    const status = from(given.status);
    out.status = { look: one(status.look, ['bars', 'rings']), row: status.row === true || undefined, health: status.health === true || undefined, colours: {} };
    for (const need of NEEDS) if (/^#[0-9a-f]{6}$/.test(from(status.colours)[need])) out.status.colours[need] = status.colours[need];
    const drive = from(given.drive);
    out.drive = { style: one(drive.style, ['dial', 'bars']), unit: one(drive.unit, ['kmh', 'mph']) };
    const map = from(given.map);
    for (const [key, state] of Object.entries(from(map.kinds)).slice(0, 150)) if (STATES.includes(state)) out.map.kinds[key] = state;
    if (map.nearest === false) out.map.nearest = false;
    return out;
  }

  let mine = clean();
  let server = { layout: 'stacked', drive: null, customize: true };

  const sheet = new CSSStyleSheet();
  document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];

  // A rule for each piece that was moved. It reaches pieces that are made again each time they open, and grows and
  // shrinks from the side it stands at.
  function apply() {
    const root = document.documentElement;
    root.dataset.layout = mine.layout ?? server.layout;
    // With a piece of the HUD where the player put it, the others don't make room for a menu (css/drive.css).
    root.toggleAttribute('data-moved', of('hud').some((id) => mine.at[id]));
    const rules = [];
    const rule = (at, body) => rules.push(`:root:root:root:root ${at} { ${body} }`);
    for (const [id, { at }] of Object.entries(PIECES)) {
      const place = mine.at[id];
      if (place) {
        const [x, y, s] = place;
        rule(at, `position: fixed; inset: auto; left: ${x * 100}vw; top: ${y * 100}vh; margin: 0; translate: ${-x * s * 100}% ${-y * s * 100}%; scale: ${s}; transform-origin: 0 0;`
          + (id === 'card' && root.dataset.layout === 'sides' ? ' width: 30rem;' : ''));
      }
      // On its own a box is as wide as the other one, whether it has a scroll bar or not.
      if (place && PIECES[id].scene === 'inventory' && id !== 'card') rule(`${at} .slots`, 'scrollbar-gutter: stable;');
      const gone = mine.show[id] === 'never';
      if (gone) {
        const target = id === 'money' ? '#lines > .line:not([data-line="speaking"])' : at;
        rules.push(`:root:not([data-edit]) ${target} { display: none !important; }`);
      }
      const fade = gone ? 35 : mine.fade[id];
      if (fade) rule(at, `filter: opacity(${fade}%);`);
    }
    for (const [need, colour] of Object.entries(mine.status.colours)) rule('#status', `--hud-${need}: ${colour};`);
    sheet.replaceSync(rules.join('\n'));
    UI.redrawHud?.();
  }

  // Moved, what stands beside the dial goes on the side away from the edge of the screen.
  const driveSettings = () => (server.drive && typeof server.drive === 'object'
    ? { ...server.drive, ...Object.fromEntries(Object.entries(mine.drive).filter(([, v]) => v)), ...(mine.at.drive ? { side: mine.at.drive[0] > 0.5 ? 'right' : 'map' } : {}) } : server.drive);

  UI.custom = {
    // From `init`: how the server has it, and what this player made of it.
    load(message) {
      server = {
        layout: LAYOUTS.includes(message.inventoryLayout) ? message.inventoryLayout : 'stacked',
        drive: message.drive,
        customize: message.customize !== false,
      };
      if (!server.customize && editing) end(false);
      if (!editing) mine = clean(server.customize ? message.ui : undefined);
      apply();
      return driveSettings();
    },
    get allowed() { return server.customize; },
    // For the HUD: "auto", "always" or "never"; nothing for as the server has it.
    show: (id) => mine.show[id],
    get status() { return mine.status; },
  };

  // ---------------------------------------------------------------- the edit mode

  const root = document.getElementById('edit');
  let editing = false;
  let scene = 'inventory';
  let chosen = 'pockets';
  let before = null; // what it was when they began
  let frames = {};
  let panel = null;
  let guides = null;
  let grab = null;
  let loop = 0;
  let groups = []; // the blips there are: [{title, own, kinds: [{key, label, icon, colour, count, now}]}]
  const layer = UI.layer(root, 20, { key: onKey, focus: () => UI.focus(panel?.querySelector('.tabs button[aria-checked="true"]')) });

  const el = (id) => document.querySelector(PIECES[id].at);
  // The HUD can be off on this server, and a vehicle's part of it switched off.
  const there = (id) => !!el(id) && !(PIECES[id].part && UI.hudOff);

  function begin(to) {
    if (editing || !server.customize) return;
    before = JSON.stringify(mine);
    editing = true;
    panel = null;
    carried = false;
    root.style.removeProperty('--panel-x');
    root.style.removeProperty('--panel-y');
    open(to === 'hud' || (to === 'map' && groups.length) ? to : 'inventory');
    layer.show();
    aside();
    cancelAnimationFrame(loop);
    follow();
  }

  function open(next) {
    scene = next;
    UI.editing = scene;
    document.documentElement.dataset.edit = scene;
    UI.inventoryPreview(scene === 'inventory');
    UI.samples(scene === 'hud');
    UI.redrawHud?.();
    UI.redrawDrive?.();
    if (scene !== 'map' && (PIECES[chosen].scene !== scene || !there(chosen))) chosen = of(scene).find(there) ?? of(scene)[0];
    draw();
    if (layer.open) aside();
  }

  // The sheet goes where it covers the least, unless the player has put it somewhere.
  let carried = false;
  window.addEventListener('resize', () => {
    if (editing && scene === 'map') aside();
  });
  function aside() {
    if (carried && scene !== 'map') return;
    const [W, H] = size();
    const own = panel.getBoundingClientRect();
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    // On the right, from the top: the map is in the lower left corner, and shows what they choose.
    if (scene === 'map') {
      const left = (W - own.width) - Math.min(2.5 * rem, W * 0.03);
      root.style.setProperty('--panel-x', `${within(carried ? own.left : left, 0, W - own.width)}px`);
      root.style.setProperty('--panel-y', carried ? `${within(own.top, 0, H - own.height)}px` : '2rem');
      return;
    }
    root.style.removeProperty('--panel-y');
    const taken = of(scene).filter(there).map((id) => el(id).getBoundingClientRect());
    // As tall as it gets, with the options of the status bars.
    const bottom = own.top + Math.max(own.height, 50 * rem);
    const cost = (x) => taken.reduce((sum, r) => sum + Math.max(0, Math.min(r.right, x + own.width) - Math.max(r.left, x)) * Math.max(0, Math.min(r.bottom, bottom) - Math.max(r.top, own.top)), 0);
    const middle = (W - own.width) / 2;
    const best = [middle, middle - 14 * rem, middle + 14 * rem, middle + 20 * rem, middle - 20 * rem, 2.5 * rem].filter((x) => x >= 0).reduce((a, b) => (cost(b) < cost(a) ? b : a));
    root.style.setProperty('--panel-x', `${best}px`);
  }

  function end(keep) {
    if (!editing) return;
    if (!keep) {
      mine = clean(JSON.parse(before));
      tellMap();
    }
    editing = false;
    UI.editing = '';
    grab = null;
    cancelAnimationFrame(loop);
    delete document.documentElement.dataset.edit;
    UI.samples(false);
    UI.inventoryPreview(null);
    apply();
    UI.drive?.(driveSettings());
    layer.hide();
    root.replaceChildren();
    [frames, panel, guides] = [{}, null, null];
    if (keep && JSON.stringify(mine) !== before) {
      UI.post('editSave', { ui: JSON.parse(JSON.stringify(mine)) }).finally(() => UI.post('editClose'));
    } else UI.post('editClose');
  }

  UI.handlers.edit = (message) => {
    if (message.open) {
      groups = UI.list(message.map).filter((g) => UI.list(g?.kinds).length);
      begin(message.scene);
    }
    else end(true); // closed from outside: they went down, or left. What they did so far isn't lost
  };

  // ---------------------------------------------------------------- moving and sizing

  const size = () => [window.innerWidth, window.innerHeight];
  const placeOf = (id, left, top, w, height, s) => {
    const [W, H] = size();
    return [W - w > 1 ? round(within(left / (W - w), 0, 1)) : 0, H - height > 1 ? round(within(top / (H - height), 0, 1)) : 0, round(s)];
  };

  // From then on it stands where it stands now. The three of the inventory share a layout: with one of them out of it
  // the others would move up, so they are all pinned.
  function pin(id) {
    const all = (PIECES[id].scene === 'inventory' ? of('inventory') : [id]).filter((one) => !mine.at[one] && there(one));
    const places = all.map((one) => {
      const r = el(one).getBoundingClientRect();
      return placeOf(one, r.left, r.top, r.width, r.height, 1);
    });
    all.forEach((one, i) => { mine.at[one] = places[i]; });
    if (all.length) apply();
    return mine.at[id];
  }

  function moveTo(id, left, top) {
    const s = pin(id)[2];
    const r = el(id).getBoundingClientRect();
    const side = driveSettings()?.side;
    mine.at[id] = placeOf(id, left, top, r.width, r.height, s);
    apply();
    if (id === 'drive' && driveSettings()?.side !== side) UI.drive?.(driveSettings());
  }

  // Its size, with the upper left corner where it is.
  function resize(id, s) {
    const at = pin(id);
    const r = el(id).getBoundingClientRect();
    const to = within(s, SMALL, LARGE);
    const by = to / at[2];
    mine.at[id] = placeOf(id, r.left, r.top, r.width * by, r.height * by, to);
    apply();
  }

  // Edges and middles that are near enough pull: those of the screen, and of the other pieces.
  const NEAR = 7;
  function snapped(id, left, top, w, height) {
    const [W, H] = size();
    const rem = parseFloat(getComputedStyle(document.documentElement).fontSize);
    const others = of(scene).filter((one) => one !== id && there(one)).map((one) => el(one).getBoundingClientRect()).filter((r) => r.width > 1);
    const pull = (start, length, whole, edges) => {
      let best = null;
      for (const [line, offset] of edges(length, whole)) {
        const d = line - offset - start;
        if (Math.abs(d) <= NEAR && (!best || Math.abs(d) < Math.abs(best.d))) best = { d, line };
      }
      return best;
    };
    const lines = (a, b) => (length, whole) => [
      [2.5 * rem, 0], [whole - 2.5 * rem, length], [whole / 2, length / 2],
      ...others.flatMap((r) => [[r[a], 0], [r[b], length], [r[b] + rem, 0], [r[a] - rem, length]]),
    ];
    const x = pull(left, w, W, lines('left', 'right'));
    const y = pull(top, height, H, lines('top', 'bottom'));
    guides.x.hidden = !x;
    guides.y.hidden = !y;
    if (x) guides.x.style.left = `${x.line}px`;
    if (y) guides.y.style.top = `${y.line}px`;
    return [left + (x?.d ?? 0), top + (y?.d ?? 0)];
  }

  function onGrab(e, id, sizing) {
    if (e.button !== 0) return;
    e.preventDefault();
    e.stopPropagation();
    choose(id);
    const r = el(id)?.getBoundingClientRect();
    if (!r) return;
    const s = mine.at[id]?.[2] ?? 1;
    grab = { id, sizing, dx: e.clientX - r.left, dy: e.clientY - r.top, x: e.clientX, y: e.clientY, w: r.width, height: r.height, left: r.left, s, live: false };
    frames[id].frame.setPointerCapture?.(e.pointerId);
  }

  window.addEventListener('pointermove', (e) => {
    if (!grab) return;
    if (!grab.live && Math.hypot(e.clientX - grab.x, e.clientY - grab.y) < 4) return;
    grab.live = true;
    if (grab.panel) {
      carried = true;
      const [W, H] = size();
      root.style.setProperty('--panel-x', `${within(e.clientX - grab.dx, 0, W - grab.w)}px`);
      root.style.setProperty('--panel-y', `${within(e.clientY - grab.dy, 0, H - grab.height)}px`);
    } else if (grab.sizing) {
      resize(grab.id, grab.s * Math.max(0.1, (e.clientX - grab.left + (grab.w - grab.dx)) / grab.w));
      drawValues();
    } else {
      const [left, top] = e.altKey ? [e.clientX - grab.dx, e.clientY - grab.dy] : snapped(grab.id, e.clientX - grab.dx, e.clientY - grab.dy, grab.w, grab.height);
      moveTo(grab.id, left, top);
    }
  });
  const drop = () => {
    if (!grab) return;
    const moved = grab.live && !grab.panel;
    grab = null;
    if (guides) [guides.x.hidden, guides.y.hidden] = [true, true];
    if (moved) draw();
  };
  window.addEventListener('pointerup', drop);
  window.addEventListener('pointercancel', drop);

  // The frames follow the pieces, whatever moves them.
  function follow() {
    for (const [id, { frame }] of Object.entries(frames)) {
      const r = el(id)?.getBoundingClientRect();
      frame.hidden = !r || r.width < 2;
      if (frame.hidden) continue;
      const to = `${r.left.toFixed(1)}px ${r.top.toFixed(1)}px ${r.width.toFixed(1)}px ${r.height.toFixed(1)}px`;
      if (frame.dataset.to === to) continue;
      frame.dataset.to = to;
      Object.assign(frame.style, { left: `${r.left}px`, top: `${r.top}px`, width: `${r.width}px`, height: `${r.height}px` });
      // Its name stays in sight at the upper edge of the screen.
      frame.toggleAttribute('data-under', r.top < 34);
    }
    loop = requestAnimationFrame(follow);
  }

  // ---------------------------------------------------------------- what is on screen

  function choose(id) {
    if (chosen === id) return;
    chosen = id;
    draw();
  }

  const named = (id) => t(`edit_${id}`);
  let values = []; // what follows a drag without being drawn again
  const drawValues = () => { for (const write of values) write(); };

  function segments(label, options, now, set) {
    return h('div', { class: 'field' }, h('span', { class: 'label' }, label),
      h('div', { class: 'segments', role: 'radiogroup', 'aria-label': label }, options.map(([value, words]) => h('button', {
        class: 'segment', role: 'radio', 'aria-checked': String(value === now), 'data-key': `${label}:${value}`, onclick: () => { set(value); changed(); },
      }, words))));
  }

  function stepper(label, read, by, low, high, set) {
    const shown = h('output', {});
    const write = () => { shown.textContent = `${read()}%`; };
    values.push(write);
    write();
    const turn = (sign, words, d) => h('button', { class: 'turn', 'aria-label': `${label}: ${words}`, 'data-key': `${label}${sign}`, onclick: () => { set(within(Math.round((read() + d) / by) * by, low, high)); draw(); } }, sign);
    return h('div', { class: 'field' }, h('span', { class: 'label' }, label), h('div', { class: 'stepper' }, turn('−', t('inventory_less'), -by), shown, turn('+', t('inventory_more'), by)));
  }

  const check = (label, now, set) => h('button', { class: 'check', role: 'checkbox', 'aria-checked': String(now), 'data-key': label, onclick: () => { set(!now); changed(); } },
    h('span', { class: 'box' }, icon('check')), label);

  const swatches = (label, now, set) => h('div', { class: 'field' }, h('span', { class: 'label' }, label),
    h('div', { class: 'swatches', role: 'radiogroup', 'aria-label': label }, COLOURS.map((colour) => h('button', {
      class: 'swatch', role: 'radio', 'aria-label': colour, 'aria-checked': String(colour === now), 'data-key': `${label}${colour}`, style: `--swatch: ${colour}`, onclick: () => { set(colour); changed(); },
    }))));

  function changed() {
    apply();
    UI.drive?.(driveSettings());
    draw();
  }

  // The layouts, as small drawings of themselves.
  const layoutTile = (name) => h('button', {
    class: 'layout', role: 'radio', 'aria-checked': String((mine.layout ?? server.layout) === name && !of('inventory').some((id) => mine.at[id])), 'data-key': `layout:${name}`,
    onclick: () => {
      mine.layout = name === server.layout ? undefined : name;
      for (const id of of('inventory')) delete mine.at[id];
      changed();
    },
  }, h('span', { class: 'sketch', 'data-sketch': name }, h('i'), h('i')), h('span', {}, t(`edit_layout_${name}`)));

  // Without a mouse: to the piece before or after this one.
  const other = (all, by) => h('button', {
    class: 'turn', 'aria-label': t(by < 0 ? 'edit_previous' : 'edit_next'), 'data-key': `other:${by}`, onclick: () => choose(all.at((all.indexOf(chosen) + by) % all.length)),
  }, by < 0 ? '‹' : '›');

  function options(id) {
    const piece = PIECES[id];
    const size_ = () => Math.round((mine.at[id]?.[2] ?? 1) * 100);
    const list = [];
    if (piece.modes) {
      list.push(segments(t('edit_show'), ['auto', 'always', 'never'].map((v) => [v, t(`edit_show_${v}`)]), mine.show[id] ?? (UI.hudMode === 'always' ? 'always' : 'auto'), (v) => { mine.show[id] = v; }));
    } else if (piece.hide) {
      list.push(segments(t('edit_show'), [['auto', t('edit_show_yes')], ['never', t('edit_show_never')]], mine.show[id] ?? 'auto', (v) => { if (v === 'never') mine.show[id] = v; else delete mine.show[id]; }));
    }
    list.push(h('div', { class: 'pair' },
      stepper(t('edit_size'), size_, 5, SMALL * 100, LARGE * 100, (v) => resize(id, v / 100)),
      stepper(t('edit_solid'), () => mine.fade[id] ?? 100, 10, 20, 100, (v) => { if (v >= 100) delete mine.fade[id]; else mine.fade[id] = v; apply(); })));
    if (id === 'status') {
      list.push(h('div', { class: 'pair' },
        segments(t('edit_look'), [['bars', t('edit_bars')], ['rings', t('edit_rings')]], mine.status.look ?? 'bars', (v) => { mine.status.look = v; }),
        segments(t('edit_way'), [[false, t('edit_down')], [true, t('edit_across')]], mine.status.row === true, (v) => { mine.status.row = v || undefined; })));
      if (UI.hasHealth) list.push(check(t('edit_health'), mine.status.health === true, (v) => { mine.status.health = v || undefined; }));
      for (const need of NEEDS) {
        if (need === 'health' && !mine.status.health) continue;
        list.push(swatches(t(`hud_${need}`), getComputedStyle(el('status')).getPropertyValue(`--hud-${need}`).trim().toLowerCase(), (v) => { mine.status.colours[need] = v; }));
      }
    }
    if (id === 'drive') {
      const now = driveSettings() ?? {};
      list.push(h('div', { class: 'pair' },
        segments(t('edit_look'), [['dial', t('edit_dial')], ['bars', t('edit_bars')]], now.style === 'bars' ? 'bars' : 'dial', (v) => { mine.drive.style = v; }),
        segments(t('edit_unit'), [['kmh', 'km/h'], ['mph', 'mph']], now.unit === 'mph' ? 'mph' : 'kmh', (v) => { mine.drive.unit = v; })));
    }
    return list;
  }

  // ---------------------------------------------------------------- the blips of the map

  const tellMap = () => UI.post('editMap', { map: JSON.parse(JSON.stringify(mine.map)) });
  const stateOf = (kind) => mine.map.kinds[kind.key] ?? kind.now;
  const setState = (kind, state) => { if (state === kind.now) delete mine.map.kinds[kind.key]; else mine.map.kinds[kind.key] = state; };
  const mapChanged = () => { tellMap(); draw(); };

  // The game's picture in the colour it has there. A kind without one is a point.
  function blip(kind) {
    const colour = text(kind.colour) || 'white';
    const el = UI.blipPicture(text(kind.icon)) ?? h('span', { class: 'blip', 'data-point': true });
    el.style.setProperty('--tint', TINTS[colour] ?? TINTS.white);
    el.style.maskSize = el.style.backgroundSize;
    el.style.maskPosition = el.style.backgroundPosition;
    if (colour === 'black') el.dataset.black = '';
    return el;
  }
  const many = (kind) => (number(kind.count) > 1 ? h('span', { class: 'many' }, String(number(kind.count))) : null);

  // One that can also stay at the edge of the small map: three choices.
  const blipRow = (kind) => h('div', { class: 'blip-row', 'data-state': stateOf(kind) }, blip(kind), h('span', { class: 'name' }, text(kind.label), many(kind)),
    h('div', { class: 'segments', role: 'radiogroup', 'aria-label': text(kind.label) }, STATES.map((state) => h('button', {
      class: 'segment', role: 'radio', 'aria-checked': String(state === stateOf(kind)), 'data-key': `${kind.key}:${state}`, onclick: () => { setState(kind, state); mapChanged(); },
    }, t(`map_${state}`)))));
  // The others are there or not: the whole tile is the switch.
  const blipTile = (kind) => h('button', {
    class: 'blip-tile', role: 'switch', 'aria-checked': String(stateOf(kind) !== 'off'), 'data-state': stateOf(kind), 'data-key': kind.key,
    onclick: () => { setState(kind, stateOf(kind) === 'off' ? 'on' : 'off'); mapChanged(); },
  }, blip(kind), h('span', { class: 'name' }, text(kind.label), many(kind)), h('span', { class: 'knob', 'aria-hidden': 'true' }));

  function blipGroup(group, i) {
    const all = UI.list(group.kinds);
    const title = group.own ? t('map_here') : text(group.title);
    // Back on, each is as the server has it, so that one press doesn't fill the edge of the small map.
    const every = (on) => h('button', { class: 'text-button', 'data-key': `every:${i}:${on}`, 'aria-label': `${title}: ${t(on ? 'map_all' : 'map_none')}`, onclick: () => {
      for (const kind of all) setState(kind, !on ? 'off' : kind.now === 'off' ? 'on' : kind.now);
      mapChanged();
    } }, t(on ? 'map_all' : 'map_none'));
    return h('section', { class: 'blip-group' }, h('div', { class: 'blip-head' }, h('h2', {}, title), every(true), every(false)),
      group.own ? h('div', { class: 'blip-tiles' }, all.map(blipTile)) : all.map(blipRow),
      group.own ? null : h('p', { class: 'blip-help' }, t('map_always_help')),
      group.own ? null : check(t('map_nearest'), mine.map.nearest !== false, (v) => { if (v) delete mine.map.nearest; else mine.map.nearest = false; tellMap(); }));
  }

  function reset() {
    if (scene === 'map') {
      mine.map = { kinds: {} };
      return mapChanged();
    }
    for (const id of of(scene)) { delete mine.at[id]; delete mine.fade[id]; delete mine.show[id]; }
    if (scene === 'inventory') mine.layout = undefined;
    else { mine.status = { colours: {} }; mine.drive = {}; }
    changed();
  }

  function draw() {
    if (!editing) return;
    const scrolled = panel?.dataset.scene === scene ? panel.querySelector('.parts').scrollTop : 0;
    const key = document.activeElement?.dataset?.key;
    const onFrame = document.activeElement?.dataset?.piece;
    values = [];
    const all = of(scene).filter(there);
    frames = Object.fromEntries(all.map((id) => {
      const frame = h('button', { class: 'frame-of', 'data-piece': id, 'aria-label': named(id), onfocus: () => choose(id), onpointerdown: (e) => onGrab(e, id, false) },
        h('span', { class: 'tag' }, named(id)), h('i', { class: 'corner', onpointerdown: (e) => onGrab(e, id, true) }));
      frame.toggleAttribute('data-cur', id === chosen);
      return [id, { frame }];
    }));
    guides = { x: h('i', { class: 'guide', 'data-way': 'x', hidden: true }), y: h('i', { class: 'guide', 'data-way': 'y', hidden: true }) };
    const tab = (name) => h('button', { class: 'segment', role: 'radio', 'aria-checked': String(scene === name), 'data-key': `tab:${name}`, onclick: () => open(name) }, t(`edit_tab_${name}`));
    const head = h('header', { onpointerdown: onGrabPanel }, h('h1', {}, t('edit_title')),
      scene === 'map' ? h('p', {}, t('map_help')) : [h('p', { class: 'by-mouse' }, t('edit_help')), h('p', { class: 'by-keys' }, t('edit_help_keys'))]);
    const own = all.includes(chosen);
    panel = h('div', { class: 'sheet panel', role: 'group', 'aria-label': t('edit_title'), 'data-scene': scene },
      head,
      h('div', { class: 'parts' },
        h('div', { class: 'segments tabs', role: 'radiogroup' }, tab('inventory'), tab('hud'), groups.length ? tab('map') : null),
        scene === 'map' ? groups.map(blipGroup) : null,
        scene === 'inventory' ? h('div', { class: 'layouts', role: 'radiogroup', 'aria-label': t('edit_layout') }, LAYOUTS.map(layoutTile)) : null,
        own ? h('div', { class: 'which' }, h('h2', {}, named(chosen)), other(all, -1), other(all, 1)) : null,
        own ? options(chosen) : null),
      h('footer', {},
        h('button', { class: 'button', 'data-key': 'reset', onclick: reset }, t('edit_reset')),
        h('button', { class: 'button', 'data-key': 'cancel', onclick: () => end(false) }, t('edit_cancel')),
        h('button', { class: 'button primary', 'data-key': 'done', onclick: () => end(true) }, UI.cap('back'), t('edit_done'))));
    root.replaceChildren(guides.x, guides.y, ...all.map((id) => frames[id].frame), panel);
    if (scrolled) panel.querySelector('.parts').scrollTop = scrolled;
    // Redrawn under the player's hands: the focus goes back to the same thing.
    const again = onFrame ? frames[onFrame]?.frame : key ? panel.querySelector(`[data-key="${CSS.escape(key)}"]`) : null;
    if (again && layer.open) UI.focus(again);
  }

  function onGrabPanel(e) {
    if (e.button !== 0) return;
    const r = panel.getBoundingClientRect();
    grab = { panel: true, dx: e.clientX - r.left, dy: e.clientY - r.top, x: e.clientX, y: e.clientY, w: r.width, height: r.height, live: false };
  }

  // ---------------------------------------------------------------- keys and controller

  function onKey(act, on) {
    if (act === 'back') { end(true); return true; }
    const id = on?.dataset?.piece;
    if (id) {
      const step = { left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1] }[act];
      if (step) {
        const r = el(id)?.getBoundingClientRect();
        if (r) moveTo(id, r.left + step[0] * 8, r.top + step[1] * 8);
        draw();
        return true;
      }
      if (act === 'page_up' || act === 'page_down') { resize(id, (mine.at[id]?.[2] ?? 1) + (act === 'page_up' ? 0.05 : -0.05)); draw(); return true; }
      if (act === 'accept' || act === 'secondary') { UI.focus(panel.querySelector('.tabs button[aria-checked="true"]')); return true; }
      return false;
    }
    // From the panel to the piece it is about, to move it without a mouse.
    if (act === 'secondary') { if (frames[chosen]) UI.focus(frames[chosen].frame); return true; }
    if (['up', 'down', 'left', 'right'].includes(act)) { UI.step(panel, act); return true; }
    return false;
  }

  UI.onInit.push(() => { if (editing) draw(); });
})();
