// Character selection and creation. One panel on the left: the middle of the screen stays free, so a
// server can stand the character there.
'use strict';

(() => {
	const { t, h, text, list, number } = UI;
	const root = document.getElementById('characters');
	const panel = h('div', { class: 'body' });
	const acts = h('div', { class: 'acts' });
	root.append(h('div', { class: 'frame' }, panel, acts));

	let data = { max: 1, canDelete: false, list: [], models: { m: [], f: [] } };
	let view = 'pick'; // pick, delete, create
	let current = 0; // index in the list; list.length is the "new character" row
	let busy = '';
	let error = '';
	let busyTimer = 0;
	let draft = null;
	// The game puts a new look on only every few seconds: Play waits until the one
	// pointed at stands there. And after a /logout, a while before playing again.
	let look = { ready: true, wait: 0 };
	let playAt = 0; // Date.now() before which nothing can be played
	let tick = 0;

	const layer = UI.layer(root, 50, {
		key(action, el) {
			if (action === 'back') {
				if (view !== 'pick' && !busy) go('pick'); // the first screen has no way out
				return true;
			}
			if (busy) return true;
			if (view === 'pick' && action === 'accept' && (!el || el.dataset.index !== undefined)) {
				const index = shownIndex();
				if (index === data.list.length) press(index);
				else {
					if (index !== current) choose(index);
					if (index === current) confirmPick();
				}
				return true;
			}
			if (view === 'pick' && el?.dataset.index !== undefined) {
				// Up and down choose as they go, whether or not the page has the keyboard (no focus event without it).
				if (action === 'up' || action === 'down') {
					const next = Number(el.dataset.index) + (action === 'up' ? -1 : 1);
					const row = panel.querySelector(`[data-index="${next}"]`);
					if (!row) return false;
					UI.focus(row);
					point(next);
					if (next < data.list.length) choose(next);
					return true;
				}
				if (action === 'delete') { askDelete(); return true; }
			}
			if (view === 'create' && action === 'accept' && el && !el.matches('button')) { create(); return true; } // a field, or a list
			return false;
		},
		focus: land,
	});

	// The player's own body shows it, in the free middle of the screen.
	// preset: a character's own look (clothes and face); a new one has none yet.
	// roll: a new character's outfit at random, a new pick for each number.
	// pieces: what a character made in the creator is made of, instead of a preset.
	const preview = (model, preset, roll, pieces) => { if (text(model)) UI.post('characterLook', { model: text(model), preset: text(preset) || undefined, roll, pieces: Array.isArray(pieces) ? pieces : undefined }); };
	let rolls = 0;
	// Whether the game can pick outfits at random and say which (people shown, peds.presets),
	// and the last one it read: {model, roll, preset}.
	let outfits = false;
	let lastRead = null;
	const person = () => data.list[current];
	// The row in focus or under the mouse: its details show, chosen or not.
	let pointed = -1;
	const shownIndex = () => (pointed >= 0 && pointed <= data.list.length ? pointed : current);
	function point(index) {
		if (index === pointed || view !== 'pick') return;
		pointed = index;
		drawBelow();
	}
	const room = () => data.list.length < data.max;

	// choosing

	function draw() {
		if (view === 'create') drawCreate();
		else drawPick();
	}

	// The server's own logo and name, when the theme has them.
	function brand() {
		const { logo, name } = UI.brand;
		if (!logo && !name) return null;
		const image = logo ? h('img', { src: logo, alt: '', onerror: () => image.remove() }) : null;
		return h('div', { class: 'brand' }, image, name ? h('span', {}, name) : null);
	}

	const initials = (name) => { const words = name.trim().split(/\s+/); return [words[0], ...words.slice(1).slice(-1)].map((word) => [...word][0] ?? '').join(''); };
	// One mark slides to the chosen row.
	function markRow() {
		const row = view !== 'create' && layer.open && panel.querySelector(`[data-index="${current}"]`);
		if (row) Motion.select(panel.querySelector('.rows'), row);
	}
	document.fonts.addEventListener('loadingdone', markRow);
	window.addEventListener('resize', markRow);

	function drawPick() {
		// Focus goes anywhere; pressing a row chooses it, and only once the game can put
		// another look on. Until then the row in focus shows a spinner by its name.
		const row = (index, name, ...content) => h('button', {
			class: 'row',
			'data-index': index,
			'aria-pressed': String(index === current),
			disabled: view === 'delete' || !!busy,
			// On the way down of the button: a click is lost when anything is drawn again before it comes up.
			onpointerdown: (e) => { if (e.button === 0) press(index); },
			onclick: () => press(index),
			onfocus: () => point(index),
			onmouseenter: () => point(index),
			ondblclick: () => { if (index === current && person()) confirmPick(); },
		}, h('span', { class: 'name' }, name, h('span', { class: 'spinner row-wait', 'aria-hidden': 'true' })), content,
			h('span', { class: 'mark', 'aria-hidden': 'true' }, index < data.list.length ? initials(name) : icon('plus')));

		panel.replaceChildren(...[
			brand(),
			h('header', {}, h('h1', {}, t('characters_title')),
				h('span', { class: 'aside' }, t('characters_count', { used: data.list.length, max: data.max }))),
			// The mouse off the list: back to the chosen one's details (or, with keys or a
			// controller, the row they have in focus).
			h('div', { class: locked() ? 'rows locked' : 'rows', onmouseleave: () => {
				const el = document.activeElement;
				const keys = document.documentElement.dataset.input !== 'mouse';
				point(keys && el?.closest?.('#characters .row') ? Number(el.dataset.index) : current);
			} },
				h('i', { class: 'm-select', 'aria-hidden': 'true' }),
				data.list.map((p, i) => row(i, text(p.fullname), h('span', { class: 'aside' }, text(p.job)))),
				room() ? row(data.list.length, t('characters_new')) : null),
			h('div', { class: 'below' })].filter(Boolean));
		drawBelow();
		markRow();
	}

	const secondsLeft = () => Math.max(0, Math.ceil((playAt - Date.now()) / 1000));
	// The look pointed at isn't on yet, or the game takes no other for a few seconds.
	const locked = () => view === 'pick' && (!look.ready || look.wait > 0);

	// Each wait under way, one line each: playing again after a /logout, and the look.
	function waits() {
		const lines = [];
		if (secondsLeft() > 0) lines.push(t('characters_wait', { seconds: secondsLeft() }));
		if (!look.ready) lines.push(look.wait > 0 ? t('characters_look_wait', { seconds: look.wait }) : t('characters_look'));
		return lines;
	}

	// Why Play can't be pressed yet, or '' when it can.
	function notYet() {
		if (secondsLeft() > 0) return t('characters_wait', { seconds: secondsLeft() });
		if (person() && !look.ready) return t('characters_look');
		return '';
	}

	// The rows' lock follows the look, without drawing the list again (focus stays put).
	function lockRows() {
		panel.querySelector('.rows')?.classList.toggle('locked', locked());
	}

	// A row pressed: the one chosen already stays; another is chosen once the game can
	// show it (nothing happens before: the spinner by its name says why).
	function press(index) {
		if (view !== 'pick' || busy) return;
		// The new-character row chosen already: a press opens the form again.
		if (index === data.list.length && index === current) { pointed = -1; go('create'); return; }
		if (index === current || locked()) return;
		if (index === data.list.length) { current = index; pointed = -1; go('create'); return; }
		choose(index);
	}

	// A countdown on screen: drawn again each second while one runs.
	function keepTime() {
		clearInterval(tick);
		if (secondsLeft() > 0) tick = setInterval(() => {
			if (!layer.open || view !== 'pick' || busy) return;
			if (secondsLeft() <= 0) clearInterval(tick);
			drawBelow();
		}, 1000);
	}

	// Under the list: who the chosen one is, and what can be done.
	function drawBelow() {
		const below = panel.querySelector('.below');
		// Pointing at the new-character row keeps the chosen one's details.
		const p = view === 'pick' ? data.list[shownIndex()] || person() : person();
		const other = view === 'pick' && shownIndex() !== current; // pointed at, not chosen
		const pointedNew = other && shownIndex() === data.list.length;
		const parts = [];
		if (p && view === 'pick') {
			const q = p;
			const facts = [
				['character_dob', UI.date(q.dob)],
				['character_sex', t(q.sex === 'f' ? 'sex_f' : 'sex_m')],
				['hud_cash', UI.money(number(q.cash))],
				['hud_bank', UI.money(number(q.bank))],
				['characters_last_played', q.lastPlayed ? UI.date(q.lastPlayed) : t('characters_never_played')],
				['character_id', text(q.citizenid)],
			];
			parts.push(h('dl', {}, facts.map(([key, value]) => h('div', { 'data-fact': key.startsWith('hud_') ? 'money' : null }, h('dt', {}, t(key)), h('dd', {}, value)))));
		}
		if (view === 'delete' && p) {
			parts.push(h('div', { class: 'ask' }, h('h2', {}, t('characters_delete_title', { name: text(p.fullname) })),
				h('p', {}, t('characters_delete_text'))));
		}
		const wait = view === 'pick' && !busy ? notYet() : '';
		if (view === 'pick' && !busy) {
			for (const line of waits()) parts.push(h('p', { class: 'wait', role: 'status' }, h('span', { class: 'spinner', 'aria-hidden': 'true' }), line));
		}
		if (error) parts.push(h('p', { class: 'error', role: 'alert' }, error));
		if (busy) parts.push(h('p', { class: 'busy wait' }, h('span', { class: 'spinner', 'aria-hidden': 'true' }), busy));
		below.hidden = parts.length === 0;
		below.replaceChildren(...parts);
		const buttons = [];
		if (view === 'delete' && !busy) {
			buttons.push(
				h('button', { class: 'button', 'data-land': '', onclick: () => go('pick') }, UI.cap('back'), t('characters_delete_keep')),
				h('button', { class: 'button danger', onclick: remove }, t('characters_delete_confirm')));
		} else if (other && !busy) {
			// Another than the chosen one: the button chooses it, once the game can show it.
			const index = shownIndex();
			buttons.push(h('button', { class: 'button primary', disabled: locked(), 'aria-disabled': String(locked()), onclick: () => press(index) },
				UI.cap('accept'), pointedNew ? t('characters_new') : t('characters_choose')));
		} else if (p && !busy) {
			buttons.push(h('button', { class: 'button primary', disabled: !!wait, 'aria-disabled': String(!!wait), onclick: confirmPick }, UI.cap('accept'), t('characters_play')));
			if (data.canDelete) buttons.push(h('button', { class: 'button', onclick: askDelete }, UI.cap('destroy'), t('characters_delete')));
		} else if (room() && !busy) buttons.push(h('button', { class: 'button primary', disabled: secondsLeft() > 0, onclick: confirmPick }, UI.cap('accept'), t('create_submit')));
		showActs(buttons);
	}

	function showActs(buttons) {
		// The same buttons stay the same elements: drawn again under the mouse, a click on them is lost.
		const next = buttons.length ? [h('div', { class: 'buttons', 'data-for': `${view} ${shownIndex()} ${current}` }, buttons)] : [];
		if (next.length && acts.firstChild?.outerHTML === next[0].outerHTML) return;
		acts.replaceChildren(...next);
	}

	function choose(index) {
		if (index === current || view !== 'pick' || busy || locked()) return;
		current = index;
		pointed = index;
		preview(person()?.model, person()?.preset, undefined, person()?.pieces);
		error = '';
		for (const row of panel.querySelectorAll('.row')) row.setAttribute('aria-pressed', String(Number(row.dataset.index) === current));
		drawBelow();
		markRow();
	}

	function land() {
		markRow();
		if (view === 'pick') UI.focus(panel.querySelector(`[data-index="${current}"]`));
		else if (view === 'delete') UI.focus(acts.querySelector('[data-land]'));
		else UI.focus(draft?.inputs.firstname);
	}

	function go(next) {
		view = next;
		error = '';
		draft = null;
		draw();
		land();
	}

	// requests

	function setBusy(words) {
		clearTimeout(busyTimer);
		busy = words;
		// The answer is a new `characters` message. If none comes, give the screen back.
		if (words) busyTimer = setTimeout(() => fail(t('error_no_answer')), 20000);
	}

	function fail(words) {
		setBusy('');
		error = words;
		if (view === 'create') drawFoot();
		else { draw(); land(); }
	}

	async function send(route, body, words) {
		if (busy) return;
		error = '';
		setBusy(words);
		if (view === 'create') drawFoot();
		else draw();
		const answer = await UI.post(route, body);
		if (!answer.ok && busy) fail(UI.errorText(answer.error));
	}

	function confirmPick() {
		const p = person();
		if (p && notYet()) return; // the key does what the button can't
		if (p) send('characterSelect', { citizenid: p.citizenid }, t('characters_loading', { name: text(p.fullname) }));
		else if (room()) go('create');
	}

	function askDelete() {
		if (data.canDelete && person() && !busy) go('delete');
	}

	function remove() {
		const p = person();
		view = 'pick';
		send('characterDelete', { citizenid: p.citizenid }, t('characters_deleting', { name: text(p.fullname) }));
	}

	// creating

	function drawCreate() {
		const values = { sex: 'm', model: undefined };
		const inputs = {};
		const input = (name, size, { label, then, ...extra }) => {
			inputs[name] = h('input', {
				type: 'text', maxlength: size, autocomplete: 'off', spellcheck: 'false', 'aria-label': label, ...extra,
				oninput: () => {
					for (const el of Object.values(inputs)) el.removeAttribute('aria-invalid');
					if (error && !busy) { error = ''; drawFoot(); }
					then?.(inputs[name]);
				},
			});
			return inputs[name];
		};
		const field = (key, className, control) => h('div', { class: `field ${className}` }, h('span', { class: 'label' }, t(key)), control);
		const name = (key) => field(`character_${key}`, 'half', input(key, 24, { label: t(`character_${key}`) }));

		// Date of birth: three short fields in the order the locale wants, moving on when one is full.
		const PIECES = { d: ['dob_day', 2], m: ['dob_month', 2], y: ['dob_year', 4] };
		const given = [...t('dob_order')].filter((c) => Object.hasOwn(PIECES, c));
		const order = new Set(given).size === 3 ? given : ['m', 'd', 'y'];
		const dob = h('div', { class: 'dob' }, order.map((c, i) => input(c, PIECES[c][1], {
			label: t(PIECES[c][0]),
			placeholder: t(PIECES[c][0]),
			inputmode: 'numeric',
			class: `dob-${c}`,
			then: (el) => {
				el.value = el.value.replace(/\D/g, '');
				if (el.value.length === PIECES[c][1] && order[i + 1] && UI.input !== 'pad') inputs[order[i + 1]].focus();
			},
		})));

		// The style (a model: the game's wardrobe kit, a style of clothes many people wear),
		// and a person in it: whole looks (face, body and clothes together, a preset) the
		// game picks at random, kept in the order seen, so going back shows an earlier one
		// again. The one shown when they create is the look they spawn with.
		const look = h('div', { class: 'field wide' });
		const outfit = h('div', { class: 'field wide outfit' });
		const seen = {}; // model id -> {list: [{roll, preset?}], at}
		const model = () => data.models[values.sex].find((m) => m.id === values.model);
		const here = () => { const o = seen[`${values.sex}:${values.model}`]; return o ? o.list[o.at] : undefined; };
		const show = () => {
			const m = model();
			if (!m) return;
			const o = here();
			if (outfits && o) preview(m.model, o.preset, o.preset ? undefined : o.roll);
			else preview(m.model);
			drawOutfit();
		};
		const roll = () => {
			const key = `${values.sex}:${values.model}`;
			const o = seen[key] ??= { list: [], at: -1 };
			o.list.push({ roll: ++rolls });
			o.at = o.list.length - 1;
			show();
		};
		const step = (by) => {
			const o = seen[`${values.sex}:${values.model}`];
			if (!o) return roll();
			if (o.at + by >= o.list.length) return roll(); // past the newest: a new one
			if (o.at + by < 0) return;
			o.at += by;
			show();
		};
		const drawOutfit = () => {
			outfit.hidden = !outfits || !model();
			if (outfit.hidden) return;
			const o = seen[`${values.sex}:${values.model}`];
			const cur = here();
			const label = !cur ? t('outfit_none') : cur.preset ? t('outfit_n', { n: o.at + 1 }) : t('outfit_picking');
			const arrow = (picture, by, off) => h('span', { class: 'turn', 'aria-disabled': String(off), onclick: (e) => { e.stopPropagation(); step(by); } }, icon(picture));
			const box = h('div', { class: 'choose', role: 'spinbutton', tabindex: 0, 'aria-label': t('character_outfit') },
				arrow('left', -1, !o || o.at <= 0), h('span', { class: 'shown' }, label), arrow('right', 1, false));
			box.onAct = (action) => {
				if (action === 'left') step(-1);
				else if (action === 'right') step(1);
				else if (action === 'secondary') roll();
				else return false;
				return true;
			};
			const random = h('button', { class: 'button', onclick: roll }, UI.cap('secondary'), t('outfit_random'));
			const had = outfit.contains(document.activeElement);
			outfit.replaceChildren(h('span', { class: 'label' }, t('character_outfit')), h('div', { class: 'pair' }, box, random));
			if (had) box.focus();
		};
		const dress = () => {
			const models = data.models[values.sex].map((m) => ({ value: m.id, label: text(m.label) || text(m.id) }));
			values.model = models[0]?.value;
			look.hidden = models.length < 2;
			look.replaceChildren(h('span', { class: 'label' }, t('character_look')),
				UI.choice({ options: models, value: values.model, label: t('character_look'), onchange: (id) => { values.model = id; if (!here()) roll(); else show(); } }).el);
			if (outfits && !here()) roll(); else show();
		};
		// The game read the look it picked for a roll: kept with that roll.
		const read = (r) => {
			for (const o of Object.values(seen)) {
				const hit = o.list.find((e) => e.roll === r.roll);
				if (hit && !hit.preset) { hit.preset = text(r.preset); drawOutfit(); }
			}
		};
		// Outfits came to be pickable (the scene got ready): start with one.
		const ready = () => { if (outfits && model() && !here()) roll(); else drawOutfit(); };
		const sex = UI.choice({
			options: ['m', 'f'].map((value) => ({ value, label: t(`sex_${value}`) })),
			value: values.sex,
			label: t('character_sex'),
			onchange: (value) => { values.sex = value; dress(); },
		});
		dress();

		draft = { inputs, values, read, ready, preset: () => (outfits ? here()?.preset : undefined) };
		panel.replaceChildren(...[
			brand(),
			h('header', {}, h('h1', {}, t('create_title'))),
			h('div', { class: 'fields' },
				name('firstname'), name('lastname'),
				field('character_dob', 'half', dob), field('character_sex', 'half', sex.el),
				field('character_nationality', 'wide', input('nationality', 32, { label: t('character_nationality') })),
				look, outfit),
			h('div', { class: 'below' })].filter(Boolean));
		drawFoot();
	}

	function drawFoot() {
		const below = panel.querySelector('.below');
		below.replaceChildren(...[
			error ? h('p', { class: 'error', role: 'alert' }, error) : null, busy ? h('p', { class: 'busy wait' }, h('span', { class: 'spinner', 'aria-hidden': 'true' }), busy) : null].filter(Boolean));
		below.hidden = !error && !busy;
		showActs(busy ? [] : [
			h('button', { class: 'button primary', onclick: create }, UI.cap('accept'), t('create_submit')),
			h('button', { class: 'button', onclick: () => go('pick') }, UI.cap('back'), t('create_back'))]);
	}

	function create() {
		if (busy) return;
		const { inputs, values } = draft;
		const value = (name) => inputs[name].value.trim().replace(/\s+/g, ' ');
		const bad = (key, ...fields) => {
			for (const f of fields) { f.setAttribute('aria-invalid', 'true'); Motion.flash(f, 'm-error'); }
			error = t(`create_need_${key}`);
			drawFoot();
			UI.focus(fields.find((f) => !f.value) ?? fields[0]);
		};
		if (!value('firstname')) { bad('firstname', inputs.firstname); return; }
		if (!value('lastname')) { bad('lastname', inputs.lastname); return; }
		const [y, m, d] = ['y', 'm', 'd'].map((c) => Number(inputs[c].value));
		const day = new Date(y, m - 1, d);
		if (y < 1900 || day.getFullYear() !== y || day.getMonth() !== m - 1 || day.getDate() !== d || day > new Date()) {
			bad('dob', inputs.y, inputs.m, inputs.d);
			return;
		}
		if (!value('nationality')) { bad('nationality', inputs.nationality); return; }
		if (secondsLeft() > 0) { error = t('characters_wait', { seconds: secondsLeft() }); drawFoot(); return; }
		send('characterCreate', {
			firstname: value('firstname'),
			lastname: value('lastname'),
			dob: `${y}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`,
			sex: values.sex,
			nationality: value('nationality'),
			model: values.model,
			preset: draft.preset?.() || undefined,
		}, t('create_busy'));
	}

	// messages

	UI.handlers.characters = (message) => {
		const wasBusy = !!busy;
		setBusy('');
		error = '';
		if (!message.open) {
			layer.hide(() => { panel.replaceChildren(); acts.replaceChildren(); });
			showComing(false);
			draft = null;
			view = 'pick';
			return;
		}
		const people = list(message.list);
		playAt = Date.now() + number(message.wait, 0) * 1000;
		keepTime();
		data = {
			max: number(message.max, 1),
			canDelete: message.canDelete === true,
			list: people,
			models: { m: list(message.models?.m), f: list(message.models?.f) },
		};
		// A refresh doesn't wipe a half-filled form.
		if (layer.open && view === 'create' && !wasBusy) { drawFoot(); return; }
		view = people.length ? 'pick' : 'create';
		current = Math.max(0, Math.min(current, people.length - 1));
		pointed = -1;
		if (view === 'pick') preview(person()?.model, person()?.preset, undefined, person()?.pieces);
		draw();
		if (layer.open) land();
		else layer.show();
	};

	// The game says whether the look pointed at stands there yet, and how long until the next.
	UI.handlers.characterState = (message) => {
		showComing(message.coming === true);
		const next = { ready: message.ready !== false, wait: number(message.wait, 0) };
		const could = outfits;
		outfits = message.outfits === true;
		const r = message.read && typeof message.read === 'object' ? message.read : null;
		if (r && (!lastRead || r.roll !== lastRead.roll)) { lastRead = r; if (view === 'create') draft?.read?.(r); }
		if (outfits !== could && view === 'create') draft?.ready?.();
		if (next.ready === look.ready && next.wait === look.wait) return;
		look = next;
		if (layer.open && view === 'pick' && !busy) { lockRows(); drawBelow(); }
	};

	// A spinner with a word, over the picture and nothing else, while the person pointed at
	// is on its way: made, then dressed out of sight. Only after a short moment, so a quick
	// change doesn't flash it.
	const coming = h('div', { id: 'person-coming', hidden: true, role: 'status' },
		h('span', { class: 'spinner', 'aria-hidden': 'true' }), h('span', {}, t('person_coming')));
	document.body.append(coming);
	let comingTimer = 0;
	function showComing(on) {
		clearTimeout(comingTimer);
		// Never left on: past 10 s the person shows anyway (the platform's own limit).
		if (on && layer.open) comingTimer = setTimeout(() => { coming.hidden = false; comingTimer = setTimeout(() => { coming.hidden = true; }, 10000); }, 300);
		else coming.hidden = true;
	}

	// Black while their game moves them to the scene or into the world, or `clear` while it
	// shows the trip itself from the clouds. Either way nothing of the list shows.
	const loading = h('div', { id: 'loading', hidden: true, 'aria-busy': 'true' });
	document.body.append(loading);
	let loadingTimer = 0;
	UI.handlers.loading = (message) => {
		clearTimeout(loadingTimer);
		if (message.on) {
			if (!message.clear) loading.replaceChildren(h('div', {}, brand(), h('span', { class: 'spinner', 'aria-hidden': 'true' }), h('p', {}, t('world_loading'))));
			else loading.replaceChildren();
			loading.hidden = false;
			loading.classList.remove('going');
			loading.classList.toggle('clear', message.clear === true);
			// Never left on: the game would say when it is done, unless something went wrong.
			loadingTimer = setTimeout(() => UI.handlers.loading({ on: false }), 60000);
		} else if (!loading.hidden) {
			loading.classList.add('going');
			loadingTimer = setTimeout(() => { loading.hidden = true; loading.classList.remove('going'); }, 600);
		}
	};

	UI.handlers.charactersError = (message) => {
		if (layer.open) fail(text(message.text) || t('error_generic'));
	};

	UI.onInit.push(() => { if (layer.open && view !== 'create') { draw(); land(); } });
})();
