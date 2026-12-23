// The page's core: strings, theme, the link to the Luau side, input routing, and the small things
// that sit over the game (HUD, notifications, prompt, progress, death). The big screens have their
// own files.
// The contract is docs/dev/contracts.md, section 6.
'use strict';

// Every string the page shows. `init.locale` replaces them by key; {words} are filled in here.
const DEFAULT_STRINGS = {
	"locale_code": "en-US",
	"dob_order": "mdy",

	"unit_g": "{n} g",
	"unit_kg": "{n} kg",

	"key_accept": "Enter",
	"key_back": "Esc",
	"key_erase": "⌫",
	"key_erase_long": "Backspace",
	"key_secondary": "Space",
	"key_use": "U",
	"key_split": "S",
	"key_give": "G",
	"key_send": "T",
	"key_destroy": "Del",

	"hud_cash": "Cash",
	"hud_bank": "Bank",
	"hud_job": "Job",
	"hud_dirty": "Marked cash",
	"hud_society": "Company money",
	"inventory_drawn": "Out",
	"hud_off_duty": "Off duty",
	"hud_id": "ID {id}",
	"hud_speaking": "Speaking",
	"hud_health": "Health",
	"hud_stamina": "Stamina",
	"hud_vision": "Vision",
	"hud_hunger": "Hunger",
	"hud_thirst": "Thirst",
	"hud_height": "Altitude",

	"progress_cancel": "Cancel",

	"death_title": "You are down",
	"death_wait": "Another player can still revive you.",
	"death_ready": "Wait for help, or go to the hospital.",
	"death_timer": "Time left",
	"death_respawn": "Go to the hospital",
	"death_respawn_fee": "Go to the hospital for {fee}",

	"characters_title": "Choose a character",
	"characters_count": "{used} of {max}",
	"characters_new": "New character",
	"characters_play": "Play",
	"characters_choose": "Select",
	"characters_loading": "Loading {name}",
	"characters_wait": "You can play again in {seconds} s",
	"characters_look": "Getting your character ready",
	"characters_look_wait": "Getting your character ready: {seconds} s",
	"characters_delete": "Delete",
	"characters_delete_title": "Delete {name}?",
	"characters_delete_text": "Money, items and job go too. This can't be undone.",
	"characters_delete_confirm": "Delete",
	"characters_delete_keep": "Keep",
	"characters_deleting": "Deleting {name}",
	"characters_last_played": "Last played",
	"characters_never_played": "Never",

	"character_id": "Citizen ID",
	"character_firstname": "First name",
	"character_lastname": "Last name",
	"character_dob": "Date of birth",
	"character_sex": "Sex",
	"character_nationality": "Nationality",
	"character_look": "Style",
	"character_outfit": "Person",
	"outfit_n": "Person {n}",
	"outfit_picking": "Finding someone…",
	"outfit_none": "—",
	"outfit_random": "Another person",
	"person_coming": "Loading character…",
	"world_loading": "Entering the city…",
	"sex_m": "Male",
	"sex_f": "Female",
	"dob_day": "Day",
	"dob_month": "Month",
	"dob_year": "Year",

	"create_title": "New character",
	"create_submit": "Create character",
	"create_busy": "Creating character",
	"create_back": "Back",
	"create_need_firstname": "Enter a first name.",
	"create_need_lastname": "Enter a last name.",
	"create_need_dob": "Enter a real date of birth, with a four-digit year.",
	"create_need_nationality": "Enter a nationality.",

	"inventory_title": "Inventory",
	"inventory_weight": "{used} of {max}",
	"inventory_pick": "Pick something to look at it.",
	"inventory_slot_empty": "Empty slot",
	"inventory_count": "Amount",
	"inventory_put_away": "Put away",
	"edit_title": "Your screen",
	"edit_help": "Drag a piece to move it, its corner to size it.",
	"edit_help_keys": "Space goes to the piece and back. There the arrows move it, Page Up and Page Down size it.",
	"edit_open": "Arrange your screen",
	"edit_tab_inventory": "Inventory",
	"edit_tab_hud": "HUD",
	"edit_tab_map": "Map",
	"map_help": "Choose what you want to see. Only your own map changes.",
	"map_here": "On this server",
	"map_off": "Off",
	"map_on": "On",
	"map_always": "Always",
	"map_always_help": "On: you see one when you come close. Always: all of them stay at the edge of the small map, however far away.",
	"map_nearest": "Keep the nearest of each kind at the edge too",
	"map_all": "Show all",
	"map_none": "Hide all",
	"edit_layout": "Layout",
	"edit_layout_stacked": "Stacked",
	"edit_layout_belt": "Belt",
	"edit_layout_sides": "Sides",
	"edit_pockets": "Pockets",
	"edit_container": "Trunk or stash",
	"edit_card": "Chosen item",
	"edit_status": "Status bars",
	"edit_money": "Money and job",
	"edit_drive": "Speedometer",
	"edit_prompt": "Button prompt",
	"edit_notes": "Notifications",
	"edit_news": "Items you get",
	"edit_show": "Show",
	"edit_show_auto": "When needed",
	"edit_show_always": "Always",
	"edit_show_never": "Never",
	"edit_show_yes": "Yes",
	"edit_previous": "Previous piece",
	"edit_next": "Next piece",
	"edit_size": "Size",
	"edit_solid": "Opacity",
	"edit_look": "Look",
	"edit_bars": "Bars",
	"edit_rings": "Rings",
	"edit_dial": "Dial",
	"edit_way": "Direction",
	"edit_down": "Down",
	"edit_across": "Across",
	"edit_unit": "Unit",
	"edit_health": "Health too. The game shows its own as well when you are hurt",
	"edit_reset": "Reset",
	"edit_cancel": "Cancel",
	"edit_done": "Done",
	"edit_sample_note": "A message looks like this.",
	"edit_sample_prompt": "Open the trunk",
	"edit_sample_item": "Item",
	"key_drop": "D",
	"inventory_use": "Use",
	"inventory_move": "Move",
	"inventory_place": "Put down",
	"inventory_moving": "Choose a slot for {label}.",
	"inventory_put_in": "Put in {label}",
	"inventory_take": "Take",
	"inventory_split": "Split",
	"inventory_split_do": "Split off {n}",
	"inventory_put_in_n": "Put {n} in {label}",
	"inventory_take_n": "Take {n}",
	"inventory_give": "Give",
	"inventory_give_to": "Give {n} to",
	"inventory_give_nobody": "Nobody is close enough. Stand next to the player and try again.",
	"inventory_drop": "Drop",
	"inventory_drop_do": "Drop {n}",
	"inventory_drop_text": "It stays on the ground, for anyone to pick up.",
	"inventory_destroy": "Destroy",
	"inventory_destroy_text": "Destroyed items are gone for good.",
	"inventory_destroy_do": "Destroy {n}",
	"inventory_back": "Back",
	"inventory_all": "All",
	"inventory_less": "One less",
	"inventory_more": "One more",
	"kind_food": "Food",
	"kind_drink": "Drink",
	"kind_care": "Care",
	"kind_weapon": "Weapon",
	"kind_gear": "Gear",
	"kind_other": "Other",
	"meta_name": "Name",
	"meta_dob": "Date of birth",
	"meta_citizenid": "Citizen ID",
	"meta_serial": "Serial number",
	"meta_plate": "Plate",
	"inventory_close": "Close",
	"inventory_no_room": "There is no free slot in {label}.",
	"key_find": "F",
	"key_half": "H",
	"key_order": "O",
	"key_all": "A",
	"inventory_find": "Find an item",
	"inventory_sort": "Sort",
	"inventory_sort_weight": "Weight",
	"inventory_nearly": "Nearly full",
	"inventory_full": "Full",
	"inventory_over": "+{n}",
	"inventory_condition": "Condition",
	"inventory_each": "each",
	"inventory_storage": "Storage",
	"inventory_wearing": "Wearing",
	"inventory_near": "Near you",
	"inventory_no_bag": "No bag on. Wear one to carry more.",
	"inventory_hotkey": "Hotkey",
	"inventory_how_many": "How many",
	"inventory_wear": "Wear",
	"inventory_bag_menu": "Bag",
	"near_ground": "Ground",
	"near_trunk": "Trunk",
	"near_glovebox": "Glovebox",
	"near_stash": "Stash",
	"near_in_car": "You are in a vehicle.",
	"near_nothing": "Nothing here",
	"part_health": "Health",
	"part_bleeding": "Bleeding",
	"part_bad": "Badly hurt",
	"part_hurt": "Hurt",
	"part_bruised": "Bruised",
	"part_fine": "Fine",
	"part_tip": "You are bleeding. Stop it before it drains you.",
	"part_treat": "Put a bandage on",
	"part_kit": "First aid kit",
	"part_head": "Head",
	"part_torso": "Torso",
	"part_left_arm": "Left arm",
	"part_right_arm": "Right arm",
	"part_left_leg": "Left leg",
	"part_right_leg": "Right leg",
	"craft_title": "Crafting",
	"craft_make": "Make",
	"craft_stop": "Stop",
	"craft_waits": "Waits for room in your pockets",
	"craft_nothing": "Nothing to make here.",
	"foot_drag": "DRAG",
	"foot_move": "move",
	"foot_shift": "SHIFT+CLICK",
	"foot_quick": "quick move",
	"foot_ctrl": "CTRL+DRAG",
	"foot_half": "half",
	"foot_double": "DOUBLE-CLICK",
	"foot_use": "use",
	"foot_keys": "1-5",
	"foot_hotkey": "to a hotkey",
	"foot_esc": "ESC",
	"foot_close": "close",
	"rarity_common": "Common",
	"rarity_uncommon": "Uncommon",
	"rarity_rare": "Rare",
	"rarity_epic": "Epic",
	"rarity_legendary": "Legendary",
	"tab_wait": "One moment.",
	"worn_phone": "Phone",
	"worn_radio": "Radio",
	"worn_backpack": "Backpack",
	"worn_mask": "Mask",
	"worn_armour": "Armor",
	"worn_tool": "In hand",
	"worn_none": "Nothing",
	"worn_state_worn": "Worn",

	"menu_select": "Select",
	"menu_back": "Back",
	"menu_close": "Close",
	"menu_position": "{n} of {max}",
	"menu_empty": "Nothing to choose here.",

	"dialog_confirm": "Confirm",
	"dialog_cancel": "Cancel",
	"dialog_yes": "Yes",
	"dialog_no": "No",
	"dialog_choose": "Choose one",
	"dialog_required": "Fill this in.",
	"dialog_required_choice": "Pick an option to continue.",
	"dialog_required_check": "Tick this to continue.",
	"dialog_not_number": "Enter a number.",
	"dialog_min": "Enter {min} or more.",
	"dialog_max": "Enter {max} or less.",
	"dialog_min_length": "Use at least {min} characters.",
	"dialog_max_length": "Use {max} characters or fewer.",

	"error_generic": "That didn't work. Try again.",
	"error_no_answer": "The server didn't answer. Try again."
};

const UI = (() => {
	let strings = { ...DEFAULT_STRINGS };
	let currency = '$';
	let keys = { inventory: '', interact: '', hud: '', cancel: '' };

	// values from Luau

	// Luau can't tell an empty list from an empty table: anything that isn't an array is an empty list.
	const list = (value) => (Array.isArray(value) ? value.filter((v) => v !== null && v !== undefined) : []);
	const number = (value, fallback = 0) => {
		const n = value === null || (typeof value === 'string' && value.trim() === '') ? NaN : Number(value);
		return Number.isFinite(n) ? n : fallback;
	};
	const text = (value) => {
		if (value === null || value === undefined) return '';
		return typeof value === 'object' ? text(value.label ?? value.name) : String(value);
	};

	// strings

	function t(key, vars) {
		const raw = strings[key] ?? key;
		return vars ? raw.replace(/\{(\w+)\}/g, (all, name) => (Object.hasOwn(vars, name) ? String(vars[name]) : all)) : raw;
	}
	const has = (key) => Object.hasOwn(strings, key);

	function format(make) {
		try { return make(t('locale_code')); } catch { return make('en-US'); }
	}
	const count = (n) => format((code) => new Intl.NumberFormat(code, { maximumFractionDigits: 2 }).format(n));
	// Written as the game writes it in every language, and as LeonidaMP.money does on the server: $334,580.
	const money = (n) => (n < 0 ? '-' : '') + currency + new Intl.NumberFormat('en-US').format(Math.abs(Math.round(n)));
	const weight = (grams) => (Math.abs(grams) < 1000
		? t('unit_g', { n: count(Math.round(grams)) })
		: t('unit_kg', { n: count(Math.round(grams / 10) / 100) }));

	// A date as YYYY-MM-DD, an ISO date and time, or Unix time in seconds or milliseconds.
	function date(value) {
		if (value === null || value === undefined || value === '') return '';
		const plain = /^(\d{4})-(\d\d)-(\d\d)$/.exec(String(value));
		let day;
		if (plain) day = new Date(+plain[1], +plain[2] - 1, +plain[3]);
		else if (Number.isFinite(Number(value))) day = new Date(Number(value) * (Number(value) > 1e11 ? 1 : 1000));
		else day = new Date(String(value).replace(' ', 'T'));
		if (Number.isNaN(day.getTime())) return text(value);
		return format((code) => new Intl.DateTimeFormat(code, { year: 'numeric', month: '2-digit', day: '2-digit' }).format(day));
	}

	// theme

	// A file inside the page's folder, such as fonts/mine.woff2. Anything else is no file.
	function ownFile(value, kinds) {
		const path = text(value);
		return new RegExp(`^[\\w-][\\w.-]*(/[\\w-][\\w.-]*)*\\.(${kinds})$`, 'i').test(path) && !path.includes('..') ? path : '';
	}

	// Theme options follow the RP contract. Leave layout and motion variables
	// alone, including the safe zone the player has chosen.
	const hex = v => typeof v === 'string' && /^#[0-9a-f]{6}$/i.test(v);
	const rgb = value => [1, 3, 5].map(i => parseInt(value.slice(i, i + 2), 16));
	const mix = (a, b, f) => a.map((v, i) => Math.round(v + (b[i] - v) * f));
	const css = (a, alpha = 1) => 'rgb(' + a.join(' ') + ' / ' + alpha + ')';
	const black = [0, 0, 0], white = [255, 255, 255];
	function luminance(a) {
		const [r, g, b] = a.map(v => v / 255 <= 0.04045 ? v / 3294.6 : ((v / 255 + 0.055) / 1.055) ** 2.4);
		return r * 0.2126 + g * 0.7152 + b * 0.0722 + 0.05;
	}
	function readable(ink, surface) {
		const ratio = luminance(ink) / luminance(surface);
		return ratio >= 4.5 || ratio <= 1 / 4.5;
	}
	const foreground = surface => luminance(surface) > Math.sqrt(0.0525) ? black : white;
	const themeKeys = new Set();
	let brand = { logo: '', name: '' }, displayFace = null, displayPath = '';

	function displayFont(path) {
		if (displayPath === path) return;
		const style = document.documentElement.style;
		if (displayFace) document.fonts.delete(displayFace);
		displayFace = null;
		displayPath = path;
		style.removeProperty('--money-font');
		if (!path || !window.FontFace) return;
		const face = new FontFace('Server display', 'url("' + path + '")');
		displayFace = face;
		face.load().then(() => {
			if (displayFace !== face) return;
			document.fonts.add(face);
			style.setProperty('--money-font', '"Server display", var(--font-display)');
		}).catch(() => {
			if (displayFace === face) { displayPath = ''; displayFace = null; }
		});
	}

	let autoPalette;
	matchMedia('(prefers-color-scheme: light)').addEventListener('change', () => {
		if (autoPalette) applyTheme(autoPalette);
	});
	function applyTheme(given) {
		const theme = given && typeof given === 'object' ? given : {};
		brand = { logo: ownFile(theme.logo, 'png|jpe?g|webp|gif|svg') || 'leonidamp.png', name: text(theme.name).trim().slice(0, 60) || "LeonidaMP" };
		const root = document.documentElement;
		for (const name of themeKeys) root.style.removeProperty(name);
		themeKeys.clear();
		const set = (name, value) => {
			themeKeys.add(name);
			root.style.setProperty(name, value);
		};
		const glass = theme.style === 'glass';
		autoPalette = root.dataset.theme === 'auto' && !hex(theme.surface) && (glass || hex(theme.text)) ? theme : null;
		root.dataset.style = glass ? 'glass' : 'game';
		root.toggleAttribute('data-accent', hex(theme.accent));
		delete root.dataset.tone;
		const radius = Number.isFinite(theme.radius) && theme.radius >= 0 && theme.radius <= 40 ? theme.radius : glass ? 26 : 0;
		if (radius) set('--radius', radius / 16 + 'rem');
		if (typeof theme.font === 'string' && /^[\p{L}\p{N} ,'"_-]{1,200}$/u.test(theme.font) && CSS.supports('font-family', theme.font + ', sans-serif')) {
			const fallback = getComputedStyle(root).getPropertyValue('--font-sans');
			set('--font-sans', theme.font + ', ' + fallback);
		}
		displayFont(ownFile(theme.displayFont, 'woff2?|ttf|otf'));
		if (hex(theme.accent)) {
			set('--accent', theme.accent);
			set('--on-accent', css(foreground(rgb(theme.accent))));
		}
		if (!glass && !hex(theme.surface) && !hex(theme.text)) return;
		const sheet = getComputedStyle(root);
		const pick = (v, name) => rgb(hex(v) ? v : sheet.getPropertyValue(name).trim());
		const surface = pick(theme.surface, '--bg');
		const opacity = glass ? (Number.isFinite(theme.glass) && theme.glass >= 0 && theme.glass <= 1 ? theme.glass : 0.72) : 1;
		// Account for light scenery behind a dark panel and vice versa.
		const behind = mix(surface, foreground(surface), (1 - opacity) * 0.6);
		const textColour = pick(theme.text, '--fg');
		const ink = readable(textColour, behind) && readable(textColour, surface) ? textColour : foreground(surface);
		const muted = mix(ink, surface, 0.28);
		const raised = mix(surface, ink, 0.09);
		root.dataset.tone = foreground(surface) === white ? 'dark' : 'light';
		set('--panel', css(surface, opacity));
		set('--overlay', css(surface, glass ? opacity : 0.94));
		set('--bg', css(surface));
		set('--surface', css(surface));
		set('--fg', css(ink));
		set('--muted', css(readable(muted, surface) && readable(muted, behind) && readable(muted, raised) ? muted : ink));
		set('--dim', 'var(--muted)');
		set('--raised', css(readable(ink, raised) ? raised : surface));
		set('--ink', 'var(--raised)');
		set('--plate-bg', css(ink));
		set('--plate-fg', css(surface));
		set('--line', css(ink, 0.12));
		set('--line-strong', css(ink, 0.24));
	}

	// elements

	// h('button', {class, onclick, disabled, 'aria-label'}, children...). Strings become text nodes.
	function h(tag, props = {}, ...children) {
		const el = document.createElement(tag);
		if (tag === 'button') el.type = 'button';
		if (tag === 'h1' || tag === 'h2') el.classList.add('plate');
		for (const [key, value] of Object.entries(props)) {
			if (value === undefined || value === null || value === false) continue;
			if (key.startsWith('on')) el.addEventListener(key.slice(2), value);
			else if (key === 'class') el.className = value;
			else if (key === 'value') el.value = value;
			else el.setAttribute(key, value === true ? '' : String(value));
		}
		const inside = children.flat().filter((c) => c !== null && c !== undefined && c !== false);
		el.append(...inside.map((c) => (c instanceof Node ? c : String(c))));
		if (inside.some((c) => foreign(c))) el.classList.add('script');
		return el;
	}
	// Our letters are Latin ones, slanted and narrow. Bangla, Arabic, Hebrew, Hindi, Thai, Chinese, Japanese and Korean
	// stand upright in the system's own type and need their height: class `script` (css/base.css).
	const FOREIGN = /[\u0590-\u08ff\u0900-\u0eff\u1780-\u17ff\u3040-\u9fff\uac00-\ud7af\ufb1d-\ufdff\ufe70-\ufefc]/;
	const foreign = (words) => typeof words === 'string' && FOREIGN.test(words);

	// A key cap that follows the input in use: the keyboard's name, or the controller's letter. With the
	// mouse it is gone, and the icon right after it shows instead.
	const PAD = { accept: 'A', back: 'B', erase: 'B', secondary: 'X', use: 'Y' };
	const cap = (action, key) => h('span', { class: PAD[action] ? 'cap' : 'cap no-pad', 'aria-hidden': 'true' },
		h('kbd', { class: 'on-keys' }, key || t(`key_${action}`)),
		PAD[action] ? h('kbd', { class: 'on-pad' }, PAD[action]) : null);
	function picture(name) {
		const known = Object.hasOwn(ICONS, name);
		const drawn = Object.hasOwn(ART, name) ? name : known ? '' : itemArt(name);
		if (drawn) return art(drawn);
		return icon(known ? name : itemIcon(name));
	}
	const hint = (action, label) => h('span', { class: 'hint' }, cap(action), label);

	// the Luau side

	async function post(route, body = {}) {
		try {
			const response = await fetch(`/${route}`, {
				method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
			});
			const answer = await response.json();
			return { ok: answer?.ok !== false, error: answer?.error };
		} catch {
			return { ok: false, error: 'no_answer' };
		}
	}

	// `error` is a short code with a string of its own, or already a sentence.
	function errorText(error) {
		const code = text(error);
		if (has(`error_${code}`)) return t(`error_${code}`);
		return /\s/.test(code) ? code : t('error_generic');
	}

	const handlers = {};
	const onInit = [];

	// layers and input

	// The open layer with the highest z gets the keys; the ones below it are inert.
	const layers = [];
	let front = null;

	// `steps`: it tells one step back from closing (a menu). For the others Escape is simply the way back.
	function layer(el, z, { key, letter, focus: land, steps = false }) {
		const self = { el, z, key, letter, land, steps, open: false };
		layers.push(self);
		layers.sort((a, b) => a.z - b.z);
		// Release input immediately. A reopen cancels the pending DOM cleanup.
		let exit;
		self.show = () => {
			exit?.cancel();
			exit = null;
			el.hidden = false;
			self.open = true;
			refresh();
		};
		self.hide = (clear) => {
			if (exit) return;
			self.open = false;
			refresh();
			const finish = () => { el.hidden = true; clear?.(); exit = null; };
			if (el.hidden || Motion.reduced()) return finish();
			el.inert = true;
			const anim = el.animate([{ opacity: 0 }], { duration: 140, easing: 'cubic-bezier(.4,0,1,1)' });
			exit = anim;
			anim.onfinish = () => { if (exit === anim) finish(); };
		};
		return self;
	}

	function refresh() {
		const next = layers.findLast((l) => l.open) ?? null;
		for (const l of layers) l.el.inert = !l.open || l !== next;
		if (next === front) return;
		front = next;
		wanted = null;
		if (front) front.land?.();
		else document.activeElement?.blur?.();
		insist();
	}

	// A screen opens on its first field, so the player can type at once. But the platform may give this page
	// the keyboard only after it has opened, when asking for the focus did nothing yet, and may drop the focus
	// on the body just after we got it. So the page remembers where the focus belongs and puts it back: a few
	// times after a screen opens, when the window gets the focus, and when it falls on nothing. What the player
	// chose since is where it belongs, and nothing happens while no screen is open.
	const AGAIN = [30, 80, 200, 500, 1000];
	let wanted = null;
	let insisting = [];
	let returned = []; // when it was last put back: two sides pulling at it must not go on for ever
	const visited = new WeakSet(); // fields that had the focus, and so a caret to keep

	function insist() {
		for (const timer of insisting) clearTimeout(timer);
		insisting = front ? AGAIN.map((ms) => setTimeout(giveBack, ms)) : [];
	}

	function giveBack() {
		const active = document.activeElement;
		// Never window.focus() here: the page would say it has the keyboard without having it, and leave the keys
		// that the Luau side hands over.
		if (!front || (active && active !== document.body)) return;
		const now = performance.now();
		returned = returned.filter((at) => now - at < 1000);
		if (returned.length >= 12) return;
		returned.push(now);
		const el = wanted;
		if (!el?.isConnected || !front.el.contains(el) || !isUsable(el)) { front.land?.(); return; }
		const caret = isTyping(el) && visited.has(el) ? [el.selectionStart, el.selectionEnd] : null;
		el.focus({ preventScroll: true });
		if (caret) el.setSelectionRange(...caret);
	}

	document.addEventListener('focusin', ({ target }) => {
		if (!front?.el.contains(target)) return;
		wanted = target;
		visited.add(target);
	});
	// Nothing took it over: look again once whatever moved it is done.
	document.addEventListener('focusout', ({ relatedTarget }) => { if (front && !relatedTarget) setTimeout(giveBack, 0); });
	window.addEventListener('focus', () => { if (front) { giveBack(); insist(); } });

	function setInput(mode) {
		if (document.documentElement.dataset.input !== mode) document.documentElement.dataset.input = mode;
	}

	const isKey = (pressed, name) => !!text(keys[name]) && pressed.toLowerCase() === text(keys[name]).toLowerCase();
	const isTyping = (el) => !!el?.matches?.('input, textarea');
	const isUsable = (el) => !el.disabled && !el.closest('[inert], [hidden]') && el.getClientRects().length > 0;
	const stops = (root) => [...root.querySelectorAll('button, input, [tabindex="0"]')]
		.filter((el) => el.tabIndex >= 0 && isUsable(el));

	function focus(el) {
		if (!el) return false;
		if (front?.el.contains(el)) wanted = el;
		el.focus({ preventScroll: true });
		el.scrollIntoView({ block: 'nearest', inline: 'nearest' });
		return true;
	}

	// Moves the focus to the closest control that lies in that direction, if there is one. What sits straight ahead
	// wins over what is merely close: sideways distance costs three times as much. Between two that are
	// equally near, the one that starts on the same line wins, so a form leads to its main button.
	// `only`: whether a control may be the next one.
	function step(root, direction, only = () => true) {
		const from = document.activeElement;
		const all = stops(root).filter((el) => el === from || only(el));
		if (!all.includes(from)) return focus(all[0]);
		const vertical = direction === 'up' || direction === 'down';
		const forward = direction === 'down' || direction === 'right';
		const span = (el) => {
			const r = el.getBoundingClientRect();
			return vertical ? { a: r.top, b: r.bottom, c: r.left, d: r.right } : { a: r.left, b: r.right, c: r.top, d: r.bottom };
		};
		const here = span(from);
		let best = null;
		let bestCost = Infinity;
		for (const el of all) {
			if (el === from) continue;
			const there = span(el);
			const ahead = forward ? there.a - here.b : here.a - there.b;
			if (ahead < -2) continue;
			const aside = Math.max(0, there.c - here.d, here.c - there.d);
			const cost = ahead + aside * 3 + Math.abs(there.c - here.c) * 0.1;
			if (cost < bestCost) { best = el; bestCost = cost; }
		}
		return focus(best);
	}

	// One action from any device. True when something took it.
	function act(action) {
		if (!front) return false;
		if (!front.steps) {
			if (action === 'erase') return false;
			if (action === 'escape') action = 'back';
		}
		const active = document.activeElement;
		const el = active !== front.el && front.el.contains(active) ? active : null;
		if (action === 'accept' && isTyping(el) && document.documentElement.dataset.input === 'pad'
			&& window.SixMPad?.openKeyboard) {
			window.SixMPad.openKeyboard(el);
			return true;
		}
		if (el?.onAct?.(action)) return true;
		if (front.key?.(action, el)) return true;
		if (action === 'accept') {
			if (!el) focus(stops(front.el)[0]);
			else if (!isTyping(el)) el.click();
			return true;
		}
		if (['up', 'down', 'left', 'right'].includes(action)) { step(front.el, action); return true; }
		return false;
	}

	const KEYS = {
		ArrowUp: 'up', ArrowDown: 'down', ArrowLeft: 'left', ArrowRight: 'right', Enter: 'accept', Escape: 'escape', Backspace: 'erase',
		' ': 'secondary', PageUp: 'page_up', PageDown: 'page_down', Home: 'home', End: 'end', Delete: 'delete',
	};
	const ONCE = ['accept', 'back', 'escape', 'erase', 'secondary', 'tertiary', 'delete'];
	const TEXT_KEYS = ['ArrowLeft', 'ArrowRight', ' ', 'Home', 'End', 'Delete', 'Backspace'];

	// The key that opened a screen may still be down when we get the keyboard: its repeats are not for us, or
	// they would be typed in the first field.
	const held = new Set();
	window.addEventListener('keydown', (e) => {
		if (!e.repeat) held.add(e.code);
		else if (!held.has(e.code)) { e.preventDefault(); e.stopImmediatePropagation(); }
	}, true);
	window.addEventListener('keyup', (e) => held.delete(e.code), true);
	window.addEventListener('blur', () => held.clear());

	window.addEventListener('keydown', (e) => {
		if (e.defaultPrevented || e.isComposing || e.ctrlKey || e.altKey || e.metaKey) return;
		setInput('keys');
		const el = document.activeElement;
		const typing = isTyping(el);
		const action = Object.hasOwn(KEYS, e.key) ? KEYS[e.key] : null;
		if (!action || (typing && TEXT_KEYS.includes(e.key))) {
			// A field made for one small number turns left and right into steps.
			if (action && el.onAct?.(action)) e.preventDefault();
			else if (!action && !typing && !e.repeat && (isKey(e.key, 'cancel') && cancelProgress() || front?.letter?.(e.key))) e.preventDefault();
			return;
		}
		if (e.repeat && ONCE.includes(action)) { e.preventDefault(); return; }
		if (act(action)) e.preventDefault();
	});
	for (const type of ['pointerdown', 'wheel']) {
		window.addEventListener(type, () => setInput('mouse'), { capture: true, passive: true });
	}

	// Keys the Luau side read for us. Only when the page has no keyboard of its own: else they come twice.
	// `free`: a menu the player walks about with. The page was never given the keyboard, whatever it believes.
	const HANDED = {
		left: 'left', right: 'right', up: 'up', down: 'down', home: 'home', end: 'end', delete: 'delete', tab: 'down',
		page_up: 'page_up', page_down: 'page_down', accept: 'accept', back: 'back', close: 'escape',
	};
	function write(el, put, back) {
		let [from, to] = [el.selectionStart ?? el.value.length, el.selectionEnd ?? el.value.length];
		if (back && from === to) from = Math.max(0, from - 1);
		if (put && el.maxLength >= 0 && el.value.length - (to - from) + put.length > el.maxLength) return;
		el.setRangeText(put, from, to, 'end');
		el.dispatchEvent(new Event('input', { bubbles: true }));
	}
	handlers.typed = (message) => {
		if ((document.hasFocus() && !message.free) || !front) return;
		const field = () => [document.activeElement, wanted].find((el) => isTyping(el) && front?.el.contains(el) && isUsable(el));
		setInput(message.pad ? 'pad' : 'keys');
		for (const c of text(message.text)) {
			const el = field();
			if (c === '\r' || c === '\n') act('accept');
			else if (c === '\x1b') act('escape');
			else if (c === '\b') { if (el) write(el, '', true); else act('erase'); }
			else if (c >= ' ' && el) write(el, c, false);
			else if (c === ' ') act('secondary');
			else if (c > ' ') front?.letter?.(c);
		}
		for (const key of list(message.keys)) {
			const el = field();
			if (el && ['left', 'right', 'home', 'end'].includes(key) && !el.onAct) {
				const at = { left: el.selectionStart - 1, right: el.selectionEnd + 1, home: 0, end: el.value.length }[key];
				el.setSelectionRange(Math.max(0, at), Math.max(0, at));
			} else if (Object.hasOwn(HANDED, key)) act(HANDED[key]);
		}
	};

	function fromPad(action, source) {
		if (source !== 'keyboard') setInput('pad');
		act(action);
	}

	// one choice out of a few

	// Two looks for the same job: side by side when everything fits, otherwise one value with arrows
	// that opens into a list. Left and right change it, space opens the list.
	// Enter is for the form around it: there, space, the arrows and the mouse change the value.
	function choice({ options, value, label, onchange }) {
		const all = list(options);
		let index = all.findIndex((o) => o.value === value);
		let draw = () => {};
		const set = (next) => {
			if (next < 0 || next >= all.length || next === index) return;
			index = next;
			draw();
			onchange?.(all[index].value);
		};
		const turn = (by) => { if (all.length) set(index < 0 ? 0 : (index + by + all.length) % all.length); };
		const result = (el, stop) => { draw(); return { el, stop, get value() { return all[index]?.value; } }; };

		if (all.length > 0 && all.length <= 3 && all.reduce((n, o) => n + text(o.label).length, 0) <= 26) {
			const segments = all.map((o, i) => h('span', { class: 'segment', role: 'radio', onclick: () => set(i) }, text(o.label)));
			const el = h('div', { class: 'segments', role: 'radiogroup', tabindex: 0, 'aria-label': label }, segments);
			draw = () => segments.forEach((s, i) => s.setAttribute('aria-checked', String(i === index)));
			el.onAct = (action) => {
				if (action === 'left' && index > 0) set(index - 1);
				else if (action === 'right' && index < all.length - 1) set(index + 1);
				else if (action === 'secondary') turn(1);
				else return false;
				return true;
			};
			return result(el, el);
		}

		const shown = h('span', { class: 'shown' });
		const arrow = (picture, by) => h('span', { class: 'turn', onclick: (e) => { e.stopPropagation(); turn(by); } }, icon(picture));
		const button = h('div', {
			class: 'choose', role: 'combobox', tabindex: 0, 'aria-label': label, 'aria-haspopup': 'listbox', 'aria-expanded': 'false',
		}, arrow('left', -1), shown, arrow('right', 1));
		const rows = h('div', { class: 'choices', role: 'listbox', hidden: true });
		let mark = 0;
		const point = () => [...rows.children].forEach((row, i) => {
			row.toggleAttribute('data-cur', i === mark);
			if (i === mark) row.scrollIntoView({ block: 'nearest' });
		});
		// The list is drawn over everything, at the box, so a panel that clips what sticks out of
		// it (the character screen's) can't cut it off; upwards when there is no room below.
		const place = () => {
			const box = button.getBoundingClientRect();
			const gap = 6;
			Object.assign(rows.style, { position: 'fixed', left: `${box.left}px`, width: `${box.width}px`, right: 'auto', zIndex: 50 });
			const tall = Math.min(rows.scrollHeight, 240);
			const below = window.innerHeight - box.bottom - gap;
			const up = below < tall && box.top - gap > below;
			Object.assign(rows.style, up
				? { top: 'auto', bottom: `${window.innerHeight - box.top + gap}px`, maxHeight: `${Math.max(80, box.top - gap * 2)}px` }
				: { top: `${box.bottom + gap}px`, bottom: 'auto', maxHeight: `${Math.max(80, below - gap)}px` });
		};
		const shut = () => open(false);
		const moved = (e) => { if (e.target !== rows) open(false); }; // the list's own scrolling isn't a move
		const open = (yes) => {
			rows.hidden = !yes;
			button.setAttribute('aria-expanded', String(yes));
			if (yes) {
				place();
				mark = Math.max(0, index);
				point();
				window.addEventListener('resize', shut);
				document.addEventListener('scroll', moved, { capture: true });
			} else {
				window.removeEventListener('resize', shut);
				document.removeEventListener('scroll', moved, { capture: true });
			}
		};
		rows.append(...all.map((o, i) => h('div', {
			class: 'option',
			role: 'option',
			onmousemove: () => { if (mark !== i) { mark = i; point(); } },
			onclick: () => { set(i); open(false); },
		}, text(o.label))));
		button.addEventListener('click', () => open(rows.hidden));
		button.addEventListener('blur', () => open(false));
		rows.addEventListener('pointerdown', (e) => e.preventDefault()); // keeps the focus on the button
		draw = () => {
			shown.textContent = index < 0 ? t('dialog_choose') : text(all[index].label);
			button.toggleAttribute('data-empty', index < 0);
		};
		button.onAct = (action) => {
			if (rows.hidden) {
				if (action === 'left') turn(-1);
				else if (action === 'right') turn(1);
				else if (action === 'secondary' || (action === 'accept' && document.documentElement.dataset.input === 'pad')) open(true);
				else return false;
				return true;
			}
			if (action === 'up' || action === 'down') {
				mark = Math.max(0, Math.min(all.length - 1, mark + (action === 'up' ? -1 : 1)));
				point();
			} else if (action === 'accept' || action === 'secondary') {
				set(mark);
				open(false);
			} else if (action === 'back') open(false);
			return true;
		};
		return result(h('div', { class: 'choice' }, button, rows), button);
	}

	// HUD

	// The game's own HUD, carried on: hunger and thirst under its three bars, money and job on the other
	// side. Like the game's, it stays away until there is something to see. init.hudMode: "auto" (a change,
	// a need running low, or the player holding the show key), "always", or "off".
	const hud = document.getElementById('hud');
	const SHOW = 6000;
	const SHOW_NEED = 4000;
	const LOW = 25;
	const PURSES = { bank: 'bank', cash: 'wallet', dirty: 'cash', society: 'work' };
	const NEEDS = { health: 'heart', hunger: 'food', thirst: 'drop', stamina: 'stamina' };
	const JOBS = [
		[/medic|ambul|doctor|m[ée]dec|nurse|hospital/i, 'medkit'],
		[/police|sheriff|officer|trooper|marshal/i, 'star'],
		[/mechan|m[ée]can|tow|garage/i, 'tool'],
		[/taxi|driver|chauffeur|truck|courier/i, 'car'],
	];
	const state = {};
	const rows = {}; // what the HUD is made of
	const timers = {}; // rows that are up for a moment
	const sums = {}; // what came and went while a money line was up
	let hudMode = 'auto';

	function svg(tag, props, ...children) {
		const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
		for (const [key, value] of Object.entries(props)) el.setAttribute(key, String(value));
		el.append(...children);
		return el;
	}

	function disc(picture) {
		const el = svg('svg', { class: 'disc', viewBox: '0 0 24 24', 'aria-hidden': 'true' });
		el.append(svg('path', { class: 'mark', d: ICONS[picture], 'fill-rule': 'evenodd' }));
		return el;
	}

	function buildHud() {
		const line = (key, picture, words, extra = '') => {
			const round = picture ? disc(picture) : null;
			return { el: h('div', { class: `line ${extra}`, 'data-line': key }, words, round), words, round };
		};
		for (const [key, picture] of Object.entries(PURSES)) {
			rows[key] = line(key, picture, h('b', { class: 'money outlined', 'aria-label': t(`hud_${key}`) }));
			if (key === 'cash' || key === 'bank') {
				rows[key].el.prepend(h('span', { class: 'account-label' }, t(`hud_${key}`)));
			}
			rows[`${key}Diff`] = line(key, picture, h('b', { class: 'money outlined' }), 'diff');
		}
		rows.job = line('job', 'work', h('span', { class: 'caps outlined' }));
		rows.job.el.prepend(h('span', { class: 'account-label' }, t('hud_job')));
		rows.gang = line('gang', '', h('span', { class: 'caps outlined' }));
		rows.id = line('id', '', h('span', { class: 'caps outlined' }));
		rows.speaking = line('speaking', 'mic', h('span', { class: 'caps outlined' }, t('hud_speaking')));
		for (const [key, picture] of Object.entries(NEEDS)) {
			const fill = h('i');
			const el = h('div', { class: 'need', 'data-need': key, role: 'meter', 'aria-label': t(`hud_${key}`), 'aria-valuemin': 0, 'aria-valuemax': 100 },
				disc(picture), h('span', { class: 'gauge-bar' }, fill));
			rows[key] = { el, fill };
		}
		rows.vision = { el: h('div', { class: 'need', 'data-need': 'vision', role: 'img' }, disc('vision')) };
		hud.replaceChildren(h('div', { id: 'status' }, rows.health.el, rows.hunger.el, rows.thirst.el, rows.stamina.el, rows.vision.el), h('div', { id: 'lines' },
			...Object.keys(PURSES).flatMap((key) => [rows[key].el, rows[`${key}Diff`].el]), rows.job.el, rows.gang.el, rows.id.el, rows.speaking.el, taskBox));
	}


	// The balance and its change share one deadline. Rebuild only the balance's
	// ring on a new change, or when returning to a partially elapsed timer.
	function moneyRing(key) {
		const row = rows[key];
		const timer = !hud.hidden && !document.hidden && row.el.hasAttribute('data-on') ? timers[key] : undefined;
		if (row.timer === timer) return;
		row.timer = timer;
		row.ring?.remove();
		row.ring = null;
		if (!timer) return;
		const arc = svg('circle', { class: 'money-ring', cx: 12, cy: 12, r: 17, pathLength: 100, transform: 'rotate(-90 12 12)' });
		arc.style.animationDuration = timer.ms + 'ms';
		arc.style.animationDelay = (timer.start - performance.now()) + 'ms';
		row.round.append(arc);
		row.ring = arc;
	}

	document.addEventListener('visibilitychange', () => {
		for (const key of Object.keys(PURSES)) if (rows[key]) moneyRing(key);
	});

	// Optional leonidamp_hud overlay. Heading changes never redraw money, needs or the dial.
	const cardinal = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
	const degrees = h('b'), direction = h('strong');
	// From 90 degrees before north to 90 after it comes round again, so either side of the mark always has something.
	const strip = h('div', { class: 'strip' });
	for (let at = -90; at <= 450; at += 15) {
		strip.append(h(at % 45 ? 'i' : 'span', { class: at % 90 ? undefined : 'main', style: `--at:${at}` }, at % 45 ? null : cardinal[(at / 45 + 8) % 8]));
	}
	const compass = h('div', { id: 'roadCompass', dir: 'ltr', hidden: true }, h('div', { class: 'tape', 'aria-hidden': 'true' }, strip), h('div', { class: 'now' }, direction, degrees));
	let road = false, bearing = null;
	handlers.roadHud = message => {
		const active = message.active === true;
		const angle = Number.isFinite(message.bearing) ? message.bearing : null;
		if (angle !== bearing) {
			// Past north the tape starts over: that one step isn't shown.
			strip.style.transition = bearing === null || Math.abs(angle - bearing) > 180 ? 'none' : '';
			bearing = angle;
			if (angle !== null) {
				strip.style.setProperty('--bearing', angle);
				direction.textContent = cardinal[Math.round(angle / 45) % 8];
				degrees.textContent = String(angle).padStart(3, '0') + '°';
			}
			compass.hidden = !active || angle === null;
		}
		if (road === active) return;
		road = active;
		hud.toggleAttribute('data-road', road);
		drawHud();
	};

	const callStrip = h('div', { id: 'phoneCall', hidden: true, role: 'status' });
	handlers.phoneCall = ({ mode, peer }) => {
		const label = mode === 'incoming' ? 'Incoming' : mode === 'dialing' ? 'Calling' : mode === 'active' ? 'In call' : '';
		callStrip.hidden = !label;
		callStrip.replaceChildren();
		if (!label) return;
		callStrip.append(h('b', { class: 'plate' }, label), h('strong', {}, text(peer)),
			h('span', {}, mode === 'incoming' ? '/answer  |  /hangup' : '/hangup'));
		if (!callStrip.isConnected) hud.append(callStrip);
	};

	// A new element: the number starts over, and a count still in flight ends with the old one.
	function forget(key) {
		const words = rows[key].words.cloneNode();
		words.classList.remove('m-bump');
		rows[key].words.replaceWith(words);
		rows[key].words = words;
		rows[key].value = null;
	}

	function drawHud() {
		if (!callStrip.hidden && !callStrip.isConnected) hud.append(callStrip);
		if (road && !compass.isConnected) hud.append(compass);
		compass.hidden = !road || bearing === null;
		const editing = UI.editing === 'hud';
		const shown = editing ? { cash: 1240, bank: 18300, job: 'Mechanic', hunger: 64, thirst: 38, ...state } : state;
		hud.hidden = (!shown.visible && !editing) || hudMode === 'off';
		const peek = shown.peek === true;
		const always = id => editing || peek || (UI.custom?.show(id) ?? hudMode) === 'always';
		// The detailed HUD pins personal balances and employment only. Respect saved HUD modes.
		const pinned = road && !UI.custom?.show('money');
		let all = always('money');
		const on = (key, yes) => rows[key].el.toggleAttribute('data-on', !!yes);
		for (const key of Object.keys(PURSES)) {
			const value = number(shown[key]);
			const personal = key === 'bank' || key === 'cash';
			if (typeof shown[key] === 'number') {
				// Snap personal balances to the server value. The separate delta still animates.
				if (road && personal && rows[key].value !== value) forget(key);
				rows[key].value = value;
				Motion.count(rows[key].words, value, money);
			}
			on(key, typeof shown[key] === 'number' && (timers[key] || (pinned && personal) || (all && (key !== 'dirty' || value > 0 || peek))));
			moneyRing(key);
			const sum = timers[key] ? sums[key] : 0;
			on(`${key}Diff`, sum);
			if (sum) {
				rows[`${key}Diff`].words.textContent = (sum > 0 ? '+' : '') + money(sum);
				rows[`${key}Diff`].el.dataset.sign = sum > 0 ? 'up' : 'down';
			}
		}
		const job = text(shown.job);
		const off = shown.onDuty === false;
		const picture = JOBS.find(([words]) => words.test(job))?.[1] ?? 'work';
		if (rows.job.label !== job || rows.job.off !== off) {
			rows.job.label = job;
			rows.job.off = off;
			rows.job.words.replaceChildren(job, ...(off ? [h('small', {}, t('hud_off_duty'))] : []));
			rows.job.round.querySelector('.mark').setAttribute('d', ICONS[picture]);
			rows.job.el.toggleAttribute('data-off', off);
		}
		on('job', job && (pinned || all || timers.job));
		const gang = text(shown.gang);
		if (rows.gang.words.textContent !== gang) rows.gang.words.textContent = gang;
		on('gang', gang && (all || timers.job));
		rows.id.words.textContent = t('hud_id', { id: text(shown.id) });
		on('id', peek && shown.id !== undefined);
		on('speaking', shown.speaking === true);
		const status = document.getElementById('status');
		const look = UI.custom?.status ?? {};
		status.dataset.look = look.look ?? 'bars';
		status.toggleAttribute('data-row', look.row === true);
		const focus = shown.vision;
		const known = focus === 'active' || focus === 'ready' || focus === 'off';
		on('vision', known);
		// A drop on the health, not its colour alone. It is up as long as they bleed.
		const bleeds = shown.bleeding === true;
		if (rows.health.el.hasAttribute('data-bleeding') !== bleeds) {
			rows.health.el.toggleAttribute('data-bleeding', bleeds);
			rows.health.drop?.remove();
			rows.health.drop = bleeds ? h('span', { class: 'bleeds', role: 'img', 'aria-label': t('part_bleeding') }, icon('drop')) : null;
			if (bleeds) rows.health.el.append(rows.health.drop);
		}
		if (known && rows.vision.last !== focus) {
			rows.vision.last = focus;
			rows.vision.el.dataset.state = focus;
			rows.vision.el.setAttribute('aria-label', t('hud_vision') + ' ' + focus);
		}
		all = always('status') || (road && !UI.custom?.show('status'));
		for (const key of Object.keys(NEEDS)) {
			const value = Math.max(0, Math.min(100, Math.round(number(shown[key], 100))));
			const enabled = key !== 'health' || road || look.health === true || shown.bleeding === true;
			on(key, enabled && typeof shown[key] === 'number' && (key === 'stamina' || all || timers[key] || value < (key === 'health' ? 100 : LOW) || (key === 'health' && shown.bleeding === true)));
			if (rows[key].last === value) continue;
			rows[key].last = value;
			rows[key].el.setAttribute('aria-valuenow', value);
			rows[key].el.style.setProperty('--amount', value + '%');
			Motion.bar(rows[key].fill, value / 100);
			rows[key].el.classList.toggle('is-low', value < LOW);
		}
	}

	// Keep temporary HUD rows visible until their respective deadlines.
	function reveal(key, ms) {
		clearTimeout(timers[key]?.id);
		const id = setTimeout(() => { delete timers[key]; delete sums[key]; drawHud(); }, ms);
		timers[key] = { id, ms, start: performance.now() };
	}

	let hudTimer;
	let lastHud = 0;
	handlers.hud = (message) => {
		// Opening the map leaves this character's timers intact. Only an unload
		// discards the previous character's changes and any count still in flight.
		if (message.characterLoaded === false) {
			for (const key of Object.keys(timers)) {
				clearTimeout(timers[key].id);
				delete timers[key];
			}
			for (const key of Object.keys(PURSES)) {
				delete sums[key];
				delete state[key];
				forget(key);
				rows[`${key}Diff`].words.textContent = '';
			}
		}
		// Only what changes in front of the player is news: not the first values, nor those of another character.
		const before = state.visible ? { ...state } : {};
		for (const [key, value] of Object.entries(message)) if (key !== 'action') state[key] = value;
		for (const key of Object.keys(PURSES)) {
			const by = typeof before[key] !== 'number' || typeof state[key] !== 'number' ? 0 : Math.round(number(state[key]) - number(before[key]));
			if (by) { sums[key] = (sums[key] ?? 0) + by; reveal(key, SHOW); }
		}
		const changed = (key) => before[key] !== undefined && text(before[key]) !== text(state[key]);
		if (changed('job') || changed('onDuty') || changed('gang')) reveal('job', SHOW);
		for (const key of Object.keys(NEEDS)) if (number(state[key]) > number(before[key], Infinity)) reveal(key, SHOW_NEED);
		clearTimeout(hudTimer);
		const wait = message.visible === false ? 0 : Math.max(0, 100 - (performance.now() - lastHud));
		hudTimer = setTimeout(() => { lastHud = performance.now(); drawHud(); }, wait);
	};

	// notifications

	function samples(on) {
		for (const el of document.querySelectorAll('#notes > [data-sample], #news > [data-sample]')) el.remove();
		if (on) {
			notes.append(h('div', { class: 'note card', 'data-type': 'info', 'data-sample': true }, h('span', { class: 'badge' }, icon('info')), h('div', { class: 'body' }, h('p', {}, t('edit_sample_note')))));
			news.append(h('div', { class: 'got', 'data-sign': 'up', 'data-sample': true }, picture('water'), h('b', { class: 'by' }, '+1'), h('span', { class: 'name' }, t('edit_sample_item'))));
			drawPrompt({ visible: true, text: t('edit_sample_prompt') });
		} else drawPrompt(lastPrompt);
	}

	const notes = document.getElementById('notes');
	const NOTE_ICONS = { info: 'info', success: 'check', warning: 'alert', error: 'cross' };
	const waiting = [];
	const onScreen = [];

	function notify(message) {
		const note = {
			text: text(message.text),
			title: text(message.title),
			type: Object.hasOwn(NOTE_ICONS, message.type) ? message.type : 'info',
			ms: Math.max(1000, number(message.ms, 5000)),
			times: 1,
		};
		const same = [...onScreen, ...waiting].find((n) => n.text === note.text && n.title === note.title && n.type === note.type);
		if (same) {
			same.times += 1;
			if (same.el) { same.again.textContent = `×${same.times}`; expire(same); }
			return;
		}
		waiting.push(note);
		nextNote();
	}

	// Three at once, the newest at the bottom. The rest wait their turn.
	function nextNote() {
		while (waiting.length && onScreen.length < 3) {
			const note = waiting.shift();
			note.again = h('span', { class: 'again' }, note.times > 1 ? `×${note.times}` : '');
			note.el = h('div', { class: 'note card', 'data-type': note.type },
				h('span', { class: 'badge' }, icon(NOTE_ICONS[note.type])),
				h('div', { class: 'body' }, note.title ? h('strong', {}, note.title) : null, h('p', {}, note.text)),
				note.again);
			onScreen.push(note);
			note.el.onmouseenter = () => {
				clearTimeout(note.timer);
				note.left = Math.max(0, note.left - (performance.now() - note.start));
			};
			note.el.onmouseleave = () => schedule(note);
			notes.append(note.el);
			expire(note);
		}
	}

	function expire(note) {
		clearTimeout(note.timer);
		note.el.querySelector('.ttl')?.remove();
		note.el.style.setProperty('--ttl', note.ms + 'ms');
		note.el.append(h('i', { class: 'ttl' }));
		note.left = note.ms;
		if (!note.el.matches(':hover')) schedule(note);
	}

	function schedule(note) {
		note.start = performance.now();
		note.timer = setTimeout(() => {
			onScreen.splice(onScreen.indexOf(note), 1);
			note.el.onmouseenter = note.el.onmouseleave = null;
			note.el.dataset.leaving = '';
			const finish = () => { note.el.remove(); nextNote(); };
			const exits = note.el.getAnimations();
			if (exits.length) Promise.allSettled(exits.map(a => a.finished)).then(finish);
			else finish();
		}, note.left);
	}

	handlers.notify = notify;

	// What came into the pockets and what left them: a tile each, for a moment. The same thing again
	// within that moment counts on the tile that is there.
	const news = document.getElementById('news');
	const tiles = new Map(); // name and sign -> {el, by, count, timer}
	handlers.items = (message) => {
		for (const item of list(message.list)) {
			const by = Math.trunc(number(item.by));
			if (!by) continue;
			const key = `${text(item.name)}${by > 0 ? '+' : '-'}`;
			let tile = tiles.get(key);
			if (!tile) {
				tile = { by: 0, sum: h('b', { class: 'by' }) };
				tile.el = h('div', { class: 'got', 'data-sign': by > 0 ? 'up' : 'down' },
					picture(text(item.name)), tile.sum, h('span', { class: 'name' }, text(item.label) || text(item.name)));
				tiles.set(key, tile);
				news.append(tile.el);
				while (news.children.length > 6) news.firstChild.remove();
			}
			tile.by += by;
			tile.sum.textContent = `${tile.by > 0 ? '+' : '−'}${Math.abs(tile.by)}`;
			clearTimeout(tile.timer);
			tile.timer = setTimeout(() => {
				tiles.delete(key);
				tile.el.dataset.leaving = '';
				setTimeout(() => tile.el.remove(), 200);
			}, 3200);
		}
	};

	// prompt

	// In the style of the game's own button prompts, in the row above them.
	const taskBox = h('section', { id: 'task', hidden: true });
	let clockTimer;
	handlers.task = (message) => {
		clearTimeout(clockTimer);
		taskBox.hidden = !message.open;
		taskBox.replaceChildren();
		if (!message.open) return;
		const row = (...children) => h('div', { class: 'line caps outlined', 'data-on': true }, ...children);
		taskBox.append(row(text(message.title), disc('work')));
		if (message.text) taskBox.append(row(text(message.text)));
		const details = [];
		if (message.note) details.push(h('span', {}, text(message.note)));
		if (typeof message.seconds === 'number') {
			const clock = h('time');
			details.push(clock);
			const end = performance.now() + number(message.seconds) * 1000;
			function tick() {
				const ms = end - performance.now();
				const left = Math.max(0, Math.ceil(ms / 1000));
				clock.textContent = Math.floor(left / 60) + ':' + String(left % 60).padStart(2, '0');
				clock.toggleAttribute('data-late', left <= 10);
				if (left > 0) clockTimer = setTimeout(tick, Math.max(16, ms - (left - 1) * 1000));
			}
			tick();
		}
		const count = number(message.count);
		if (count > 1) {
			const done = Math.min(count, Math.max(0, number(message.done)));
			details.push(done + '/' + count, h('progress', { max: count, value: done }));
		}
		if (details.length) taskBox.append(row(...details));
	};

	const labels = document.getElementById('labels');
	handlers.worldLabels = (message) => {
		labels.replaceChildren(...list(message.list).slice(0, 64).map((name) =>
			h('span', { class: 'caps outlined' }, text(name))));
	};
	handlers.worldLabelsAt = (message) => {
		const at = Array.isArray(message.at) ? message.at : [];
		const half = window.innerHeight / 2, middle = window.innerWidth / 2;
		for (let i = 0; i < labels.children.length; i++) {
			const x = at[i * 3], y = at[i * 3 + 1];
			const alpha = Number.isFinite(x) && Number.isFinite(y) ? number(at[i * 3 + 2]) : 0;
			const style = labels.children[i].style;
			style.opacity = String(Math.min(1, Math.max(0, alpha)));
			if (alpha > 0) style.transform = 'translate(' + (middle + x * half) + 'px,' + (half - y * half) + 'px) translate(-50%, -100%)';
		}
	};

	const prompt = document.getElementById('prompt');
	let lastPrompt = { visible: false };
	handlers.prompt = (message) => {
		lastPrompt = message;
		if (UI.editing !== 'hud') drawPrompt(message);
	};
	function drawPrompt(message) {
		prompt.hidden = !message.visible;
		if (!message.visible) return;
		const key = text(message.key) || text(keys.interact);
		prompt.replaceChildren(h('span', { class: 'caps outlined' }, text(message.text)), ...(key ? [h('kbd', {}, key)] : []));
	};

	// progress

	// It takes no focus: the player goes on playing, and the Luau side listens for the cancel key. The page
	// only does so itself while another screen has the keyboard.
	const progress = document.getElementById('progress');
	let running = null;

	function endProgress() {
		if (!running) return;
		clearTimeout(running.timer);
		clearInterval(running.tick);
		running = null;
		progress.hidden = true;
	}

	function cancelProgress() {
		if (!running?.cancel) return false;
		const { id } = running;
		endProgress();
		post('progressCancel', { id });
		return true;
	}

	handlers.progress = (message) => {
		if (!message.open) {
			if (running && (message.id === undefined || message.id === running.id)) endProgress();
			return;
		}
		endProgress();
		const ms = Math.max(0, number(message.ms));
		const fill = h('i');
		running = { id: message.id, cancel: message.cancel === true };
		const percent = h('b');
		progress.setAttribute('aria-label', text(message.label));
		progress.replaceChildren(
			h('div', { class: 'text' }, h('span', {}, text(message.label)), percent),
			h('div', { class: 'run' }, h('div', { class: 'track' }, fill),
				running.cancel ? h('span', { class: 'stop' }, t('progress_cancel'), text(keys.cancel) ? h('kbd', {}, text(keys.cancel)) : null) : null));
		progress.hidden = false;
		const start = performance.now();
		function update() {
			const v = ms ? Math.min(1, (performance.now() - start) / ms) : 1;
			Motion.bar(fill, v);
			const n = Math.floor(v * 100);
			progress.setAttribute('aria-valuenow', n);
			percent.textContent = n + '%';
			if (v === 1) { clearInterval(running.tick); Motion.flash(percent, 'm-bump'); }
		}
		running.tick = setInterval(update, 100);
		update();
		// The Luau side closes it. This only covers a close that never comes.
		running.timer = setTimeout(endProgress, ms + 500);
	};

	// death

	// `seconds` is what is left when the message leaves; the page counts down between messages. The page may
	// not have the mouse here, so the button names the interact key, which works from the game as well.
	const death = document.getElementById('death');
	let down = null;
	const deathLayer = layer(death, 20, {
		key: (action) => action === 'back',
		letter: (key) => isKey(key, 'interact') && !down?.button.hidden && (respawn(), true),
		focus: () => focus(down?.button.hidden ? null : down?.button),
	});

	handlers.death = (message) => {
		if (!message.visible) { clearInterval(down?.tick); down = null; deathLayer.hide(); return; }
		const fee = number(message.fee);
		const same = JSON.stringify([fee, text(message.key)]);
		if (down?.same === same) {
			down.until = performance.now() + Math.max(0, number(message.seconds)) * 1000;
			down.allowed = message.canRespawn === true;
			down.button.disabled = false;
			drawDeath();
			return;
		}
		clearInterval(down?.tick);
		down = {
			same,
			until: performance.now() + Math.max(0, number(message.seconds)) * 1000,
			allowed: message.canRespawn === true,
			timer: h('b', { role: 'timer' }),
			line: h('p'),
			button: h('button', { class: 'button primary', onclick: respawn, hidden: true },
				text(message.key) || text(keys.interact) ? h('kbd', {}, text(message.key) || text(keys.interact)) : null,
				fee > 0 ? t('death_respawn_fee', { fee: money(fee) }) : t('death_respawn')),
		};
		down.clock = h('div', { class: 'clock' }, h('span', {}, t('death_timer')), down.timer);
		death.replaceChildren(h('div', { class: 'downed frame' },
			h('div', { class: 'body' }, h('div', { class: 'words' }, h('h1', {}, t('death_title')), down.line), down.clock),
			h('div', { class: 'acts' }, down.button)));
		down.tick = setInterval(drawDeath, 250);
		drawDeath();
		deathLayer.show();
	};

	function drawDeath() {
		if (!down) return;
		const left = Math.max(0, Math.ceil((down.until - performance.now()) / 1000));
		const ready = down.allowed && left === 0;
		down.timer.textContent = `${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`;
		down.line.textContent = t(ready ? 'death_ready' : 'death_wait');
		down.clock.hidden = left === 0;
		const appears = ready && down.button.hidden;
		down.button.hidden = !ready;
		if (appears && front === deathLayer) focus(down.button);
	}

	async function respawn() {
		const mine = down;
		if (!mine || mine.button.disabled) return;
		mine.button.disabled = true;
		const answer = await post('respawn');
		if (down !== mine || answer.ok) return;
		mine.button.disabled = false;
		notify({ type: 'error', text: errorText(answer.error) });
		focus(mine.button);
	}

	// start

	let lastLook = '';
	let lastDash = '';

	handlers.init = (message) => {
		if (message.keys && typeof message.keys === 'object') keys = { ...keys, ...message.keys };
		if (Array.isArray(message.quickKeys)) keys.quick = message.quickKeys;
		// It comes again whenever the player moves their HUD: only start over when the words or the look changed.
		const layout = ['sides', 'belt'].includes(message.inventoryLayout) ? message.inventoryLayout : 'stacked';
		document.documentElement.dataset.layout = layout;
		const look = JSON.stringify([message.locale, message.currency, message.theme, layout]);
		const fresh = look !== lastLook;
		lastLook = look;
		if (fresh) {
			strings = { ...DEFAULT_STRINGS };
			for (const [key, value] of Object.entries(message.locale ?? {})) if (typeof value === 'string') strings[key] = value;
			if (message.currency !== undefined) currency = text(message.currency);
			document.documentElement.lang = t('locale_code');
			applyTheme(message.theme);
		}
		hudMode = ['always', 'off'].includes(message.hudMode) ? message.hudMode : 'auto';
		// How far the player moved the game's HUD inwards (0 to 1, up to a tenth of the height), and how far
		// down our money starts where the game shows its own.
		const root = document.documentElement.style;
		root.setProperty('--safe', `${Math.max(0, Math.min(1, number(message.safeZone))) * 10}vh`);
		root.setProperty('--shift', `calc(var(--u) * ${Math.max(0, Math.min(800, number(message.hudShift)))})`);
		const drive = UI.custom ? UI.custom.load(message) : message.drive;
		const dash = JSON.stringify(drive ?? null);
		if (fresh) buildHud();
		if (fresh || dash !== lastDash) UI.drive?.(drive);
		lastDash = dash;
		drawHud();
		if (fresh) for (const redraw of onInit) redraw();
	};

	function start() {
		applyTheme();
		buildHud();
		const pad = window.SixMPad; // the platform's controller helper, with its on-screen keyboard
		if (pad?.bind) pad.bind(document.body, { handle: (action, _el, source) => { fromPad(action, source); return true; } });
		window.addEventListener('message', ({ data }) => {
			if (!data || typeof data !== 'object') return;
			if (data.type === 'sixm-controller') {
				if (!pad?.bind) fromPad(data.action, data.input);
			} else if (typeof data.action === 'string' && Object.hasOwn(handlers, data.action)) handlers[data.action](data);
		});
		post('ready');
	}

	// index.html?demo shows the page in an ordinary browser with made-up data. The game never asks for it.
	document.addEventListener('DOMContentLoaded', () => {
		if (!new URLSearchParams(location.search).has('demo')) start();
		else document.head.append(h('script', { src: 'demo.js', onload: start }));
	});

	return {
		t, has, foreign, list, number, text, count, money, weight, date, h, cap, picture, hint, post, errorText, handlers, onInit,
		layer, focus, stops, step, choice, notify, setInput, svg,
		redrawHud: drawHud, samples,
		get hudOff() { return hudMode === 'off'; },
		get hudMode() { return hudMode; },
		get hasHealth() { return typeof state.health === 'number'; },
		isFront: (l) => front === l,
		get keys() { return keys; },
		isKey,
		get brand() { return brand; },

		get input() { return document.documentElement.dataset.input; },
	};
})();
