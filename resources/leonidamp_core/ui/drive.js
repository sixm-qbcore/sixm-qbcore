// What the HUD shows at the wheel: speed, fuel, lights, and whatever else is known of the vehicle. It is part of
// #hud, so it comes and goes with it. The round instrument is styled in css/drive.css.
'use strict';

(() => {
	const { h, svg, number } = UI;
	const STYLES = ['dial', 'bars'];
	const UNITS = { kmh: [1, 'km/h', 1, 'km'], mph: [0.621371, 'mph', 0.621371, 'mi'], kn: [0.539957, 'kn', 1, 'km'] };
	const RED = 0.85; // of the revs, where the red begins
	const LOW = 15; // percent of fuel
	const HURT = 70; // percent of the body: under it, it is worth showing

	// The glyphs of a dashboard, on the grid of icons.js.
	const GLYPHS = {
		pump: 'M4 3h10v18h1v1.5H3V21h1zM6 5.2v5h6v-5zM15 10.5h1.5a2 2 0 0 1 2 2V17a1 1 0 0 0 2 0V9.8L17.2 6.5 18.4 5.3l3.2 3.2a2 2 0 0 1 .6 1.4V17a2.8 2.8 0 0 1-5.6 0v-4.5H15z',
		low: 'M13 4.5c5 0 9 3 9 7.5s-4 7.5-9 7.5c-1.6-2-2.2-4.6-2.2-7.5S11.4 6.5 13 4.5zM1.5 6.8l7.5-2v2.1l-7.5 2zM1.5 11.8l6.9-1.8v2.1l-6.9 1.8zM1.5 16.8l7.5-2v2.1l-7.5 2z',
		high: 'M13 4.5c5 0 9 3 9 7.5s-4 7.5-9 7.5c-1.6-2-2.2-4.6-2.2-7.5S11.4 6.5 13 4.5zM1.5 5.8h7.5v2.1H1.5zM1.5 10.95h6.9v2.1H1.5zM1.5 16.1h7.5v2.1H1.5z',
		gauge: 'M12 4a10 10 0 0 1 8.2 15.7H3.8A10 10 0 0 1 12 4zM12 7a1.2 1.2 0 1 0 .01 0zM5.8 12.5a1.2 1.2 0 1 0 .01 0zM18.2 12.5a1.2 1.2 0 1 0 .01 0zM16.2 8.2l-5.6 5.2a2.2 2.2 0 1 0 2.8 2.8z',
		turn: 'M10.5 4v5H22v6H10.5v5L2 12z',
		engine: 'M8 5h7v1.8h-2.3V8.5H16l2 2.5h1.5V9H22v9h-2.5v-2H18l-2 3H8.5L6 16.5H4.5V18.5H2v-7.5h2.5v2H6V10l1.8-1.5h2.5V6.8H8z',
		belt: 'M12 2a3 3 0 1 1-.01 0zM8.5 9h7l2 12h-3.2L8.9 12.5 8 21H5.5zM11 10.5l5 8-.8-6z',
	};
	const glyph = (name) => svg('svg', { class: 'glyph', viewBox: '-1 -1 26 26', 'aria-hidden': 'true' },
		svg('path', { d: GLYPHS[name] ?? ICONS[name], 'fill-rule': 'evenodd' }));

	// A 270-degree sweep from the lower left. Both tracks share a 90-unit radius.
	// Their normalized lengths let the same fractions drive the dial and the bars.
	function dial() {
		function arc(name, d, redline = false) {
			const track = svg('g', { class: 'arc-' + name }, svg('path', { class: 'rail', d }));
			if (redline) track.append(svg('path', { class: 'red', d, pathLength: 1, 'stroke-dasharray': `0 ${RED} 1 1` }));
			track.append(svg('path', { class: 'fill', d, pathLength: 1 }));
			return track;
		}
		const ticks = svg('g', { class: 'ticks' });
		for (let i = 0; i <= 16; i++) {
			ticks.append(svg('path', { d: i % 2 ? 'M100 19v3' : 'M100 19v7', transform: `rotate(${-135 + i * 270 / 16} 100 100)` }));
		}
		return svg('svg', { class: 'dial', viewBox: '0 0 200 200', 'aria-hidden': 'true' },
			arc('speed', 'M36.36 163.64A90 90 0 1 1 163.64 163.64', true),
			arc('fuel', 'M47.1 172.81A90 90 0 0 0 152.9 172.81'),
			ticks, svg('path', { class: 'needle', d: 'M95 2h10l-5 26Z' }));
	}

	let root = null;
	let parts = {};
	let style = 'dial';
	let set = {};
	let values = {};

	function build() {
		const round = style === 'dial';
		const digits = [0, 1, 2].map(() => h('i'));
		const bar = (name, picture) => {
			return h('div', { class: `meter ${name}` }, h('span', { class: 'lamp' }, glyph(picture)), h('span', { class: 'gauge-bar' }, h('i')));
		};
		const lamp = (name, picture = name) => h('span', { class: 'lamp', 'data-lamp': name }, glyph(picture));
		parts = {
			digits,
			speed: h('b', { class: 'speed outlined' }, digits),
			unit: h('span', { class: 'caps outlined unit' }),
			gear: h('b', { class: 'gear' }),
			way: h('span', { class: 'caps outlined way' }),
			high: h('span', { class: 'caps outlined height' }),
			body: bar('body', 'car'),
			left: lamp('left', 'turn'), right: lamp('right', 'turn'), lights: lamp('lights', 'low'), beams: lamp('beams', 'high'),
			engine: lamp('engine'), lock: lamp('lock', 'key'), belt: lamp('belt'),
			revs: round ? h('span', { class: 'caps revs', role: 'meter', 'aria-label': 'RPM', 'aria-valuemin': 0, 'aria-valuemax': 100 }, 'RPM') : null,
			level: round ? h('span', { class: 'caps level' }) : null,
		};
		const p = parts;
		const face = h('div', { class: 'face' }, p.speed, h('div', { class: 'under' }, p.left, p.unit, p.right));
		const lamps = h('div', { class: 'lamps' }, p.revs, p.lights, p.beams, p.engine, p.lock, p.belt);
		root = h('div', { id: 'drive', 'data-style': style, 'data-side': set.side === 'right' ? 'right' : 'map' },
			round ? [
				h('div', { class: 'instrument' }, dial(), lamps, face, h('div', { class: 'tank' }, lamp('pump'), p.level)),
				h('div', { class: 'beside' }, p.gear, p.body, p.high, p.way),
			] : [
				face, p.gear, lamps,
				h('div', { class: 'meters' }, bar('pace', 'gauge'), bar('fuel', 'pump'), p.body),
				h('div', { class: 'beside' }, p.high, p.way),
			]);
		document.getElementById('hud').append(root);
	}

	const share = (value) => Math.max(0, Math.min(1, value));
	const lit = (el, on) => el.toggleAttribute('data-on', !!on);
	const write = (el, words) => { if (el.textContent !== words) el.textContent = words; };

	function draw() {
		if (!root) return;
		const v = UI.editing === 'hud' && !values.open
			? { open: true, kind: 'car', speed: 87, fuel: 62, body: 96, odometer: 187.4 } : values;
		root.toggleAttribute('data-open', v.open === true);
		if (v.open !== true) return;
		const kind = v.kind ?? 'car';
		if (root.dataset.kind !== kind) root.dataset.kind = kind;
		const [by, unit, far, length] = UNITS[v.kind === 'boat' || v.kind === 'air' ? 'kn' : set.unit] ?? UNITS.kmh;
		const kmh = Math.max(0, number(v.speed));
		const speed = Math.min(999, Math.round(kmh * by));
		const shown = String(speed).padStart(3, ' ');
		parts.digits.forEach((el, i) => { write(el, shown[i].trim()); el.toggleAttribute('data-none', shown[i] === ' '); });
		write(parts.unit, unit);

		// The big band is the engine's when something tells us the revs. Without them it is the speed's, and says so by
		// having no red zone.
		const revs = Number.isFinite(v.rpm);
		const full = number(set.full?.[kind]);
		const part = share(revs ? v.rpm : kmh / (full > 0 ? full : 260));
		root.toggleAttribute('data-revs', revs);
		root.toggleAttribute('data-red', revs && part >= RED);
		root.style.setProperty('--part', part.toFixed(3));
		if (revs && parts.revs) {
			const percent = String(Math.round(part * 100));
			if (parts.revs.getAttribute('aria-valuenow') !== percent) parts.revs.setAttribute('aria-valuenow', percent);
		}
		const gear = v.gear === undefined || v.gear === false ? '' : typeof v.gear === 'number' ? (v.gear < 0 ? 'R' : v.gear === 0 ? 'N' : String(v.gear)) : UI.text(v.gear).slice(0, 2);
		write(parts.gear, gear);
		lit(parts.gear, gear);

		const fuel = Number.isFinite(v.fuel);
		const level = fuel ? share(v.fuel / 100) : 0;
		root.toggleAttribute('data-fuel', fuel);
		root.toggleAttribute('data-low', fuel && v.fuel <= LOW);
		root.style.setProperty('--fuel', level.toFixed(3));
		if (parts.level) write(parts.level, fuel ? `${Math.round(level * 100)}%` : '');
		const body = typeof v.body === 'number';
		lit(parts.body, body && (v.body < HURT || v.peek));
		root.style.setProperty('--body', share(number(v.body) / 100).toFixed(3));

		write(parts.way, typeof v.odometer === 'number' ? `${(v.odometer * far).toFixed(1)} ${length}` : '');
		write(parts.high, typeof v.height === 'number' ? `${UI.t('hud_height')} ${Math.round(v.height)} m` : '');
		const turn = v.indicators;
		lit(parts.left, turn === 'left' || turn === 'hazard');
		lit(parts.right, turn === 'right' || turn === 'hazard');
		lit(parts.lights, v.headlights === true && v.beams !== true);
		lit(parts.beams, v.beams === true);
		lit(parts.engine, v.engine === false);
		lit(parts.lock, v.locked === true);
		lit(parts.belt, v.belt === false);
	}

	// A patch, like `hud`: only what changed.
	UI.handlers.drive = (message) => {
		for (const [key, value] of Object.entries(message)) if (key !== 'action') values[key] = value;
		draw();
	};

	UI.redrawDrive = draw;
	UI.drive = (settings) => {
		set = settings && typeof settings === 'object' ? settings : {};
		style = STYLES.includes(set.style) ? set.style : STYLES[0];
		root?.remove();
		root = null;
		parts = {};
		if (set.enabled === false) return;
		build();
		draw();
	};
})();
