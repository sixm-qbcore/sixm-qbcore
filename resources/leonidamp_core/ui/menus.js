// The list menu and the dialog form.
// After an answer the screen stays until the Luau side closes it or sends the next one: scripts often
// ask again at once, and the screen shouldn't blink in between.
'use strict';

(() => {
	const { t, h, text, list, number } = UI;
	// Only build the lookup on the first menu that uses map symbols.
	let tiles;
	function tileOf(name) {
		if (typeof name !== 'string' || typeof BLIPS === 'undefined') return undefined;
		if (!tiles) {
			tiles = new Map();
			BLIPS.names.forEach((key, index) => tiles.set(key.toLowerCase(), index));
		}
		return tiles.get(name.toLowerCase());
	}

	function blipPicture(index) {
		const x = index % BLIPS.columns, y = Math.floor(index / BLIPS.columns);
		const tile = h('span', { class: 'blip', 'aria-hidden': 'true' });
		tile.style.backgroundSize = `${BLIPS.columns * 100}% ${BLIPS.rows * 100}%`;
		tile.style.backgroundPosition = `${100 * x / Math.max(1, BLIPS.columns - 1)}% ${100 * y / Math.max(1, BLIPS.rows - 1)}%`;
		return tile;
	}
	UI.blipPicture = name => {
		const index = tileOf(name);
		return index === undefined ? null : blipPicture(index);
	};
	const PATIENCE = 1500; // then it closes by itself

	// Phone screens keep the core menu's input route and one-based selection indexes.
	const glyphs = {
  lens:'M2 6H7L9 3H15L17 6H22V20H2Z M12 8a5 5 0 1 0 .001 0Z',
  gallery:'M2 3H22V21H2Z M4 18H20L15 10L11 15L8 12Z M8 6a2 2 0 1 0 .001 0Z',
		dial: 'M7 3H4a2 2 0 0 0-2 2c0 9.4 7.6 17 17 17a2 2 0 0 0 2-2v-3l-5-2-2 2a14 14 0 0 1-7-7l2-2Z',
		sms: 'M12 3C6.2 3 2 6.6 2 11.4c0 2.7 1.3 5 3.7 6.6l-1.2 3.5 5-1.9c.8.2 1.6.3 2.5.3 5.8 0 10-3.7 10-8.5S17.8 3 12 3Z',
		people: 'M12 3a4.4 4.4 0 1 0 0 8.8A4.4 4.4 0 0 0 12 3ZM4 20c0-4 3-6.6 8-6.6s8 2.6 8 6.6c0 2-16 2-16 0Z',
		wallet: 'M3 6h18v14H3zM5 3h14v2H5z',
		air: 'M2 8Q12 -1 22 8l-2 2Q12 3 4 10ZM6 12q6-6 12 0l-2 2q-4-4-8 0zm4 4q2-2 4 0l-2 3Z',
		signal: 'M2 20v-4h3v4zm5 0v-8h3v8zm5 0V8h3v12zm5 0V4h3v16Z',
	};
	function glyph(key) {
		const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
		svg.setAttribute('viewBox','0 0 24 24');
		svg.setAttribute('aria-hidden','true');
		const path = document.createElementNS(svg.namespaceURI, 'path');
		path.setAttribute('d',glyphs[key]); path.setAttribute('fill-rule','evenodd');
		path.setAttribute('fill','currentColor');
		svg.append(path);
		return svg;
	}
	let clockTimer;
	function statusBar() {
		return h('div',{class:'ph-status'},h('time'),h('i',{class:'ph-camera'}),h('span',{},glyph('signal'),glyph('air')));
	}
	function refreshClock() {
		clearTimeout(clockTimer);
		const nodes = document.querySelectorAll('.phone-view time');
		if (!nodes.length) return;
		const date = new Date();
		const stamp = date.toLocaleTimeString([], {hour:'2-digit',minute:'2-digit',hour12:false});
		for (const n of nodes) n.textContent = stamp;
		const day = menu.querySelector('.ph-day');
		if (day) day.textContent = date.toLocaleDateString('en-US',{weekday:'long',month:'long',day:'numeric'});
		clockTimer = setTimeout(refreshClock, 60020 - date.getSeconds()*1000 - date.getMilliseconds());
	}
	function localPhotos(list,title,number) {
  const key='sixm.photos.v1.'+number;
  const session=shown;
  const panel=h('div',{class:'ph-photos'});
  const status=h('p',{'aria-live':'polite'});
  const pictures=h('div');
  const button=(label,onclick)=>h('button',{onclick},label);
  list.replaceChildren(panel);
  let photos=[],busy=false;
  try { photos=JSON.parse(localStorage.getItem(key)||'[]'); }
  catch { panel.append('Local gallery unavailable.');return; }
  function update(next) {
   localStorage.setItem(key,JSON.stringify(next));
   photos=next;
   render();
  }
  function render() {
   pictures.replaceChildren();
   status.textContent=photos.length+' / 8 saved on this device';
   for (const item of photos) {
    const remove=button('Delete',()=>{
     if (remove.textContent==='Delete') {remove.textContent='Confirm delete';return;}
     try {update(photos.filter(p=>p!==item));} catch {status.textContent='Unable to delete.';}
    });
    pictures.append(h('img',{src:item.url,loading:'lazy',alt:'Saved picture'}),h('p',{},new Date(item.time).toLocaleString()),remove);
   }
  }
  async function take(file) {
   if (busy || shown!==session) return;
   if (photos.length>=8) {status.textContent='Gallery full. Delete a picture first.';return;}
   busy=true;
   let stream,source;
   try {
    if (file) {
     if (!['image/jpeg','image/webp','image/png'].includes(file.type)||file.size>12582912) throw Error();
     source=await createImageBitmap(file);
    } else {
     stream=await navigator.mediaDevices.getDisplayMedia({video:{displaySurface:'window'},audio:false});
     if (stream.getVideoTracks()[0].getSettings().displaySurface!=='window') {
      status.textContent='Choose only the game window.';return;
     }
     if (shown!==session) return;
     source=document.createElement('video');
     source.muted=true;
     source.srcObject=stream;
     menu.classList.add('ph-capturing');
     await Promise.race([source.play(),new Promise((_,reject)=>setTimeout(reject,3500))]);
    }
    if (shown!==session) return;
    if (stream) await new Promise(resolve=>setTimeout(resolve,180));
    if (shown!==session) return;
    const width=source.videoWidth||source.width,height=source.videoHeight||source.height;
    const scale=Math.min(1,1280/Math.max(width,height));
    const canvas=h('canvas',{width:Math.round(width*scale),height:Math.round(height*scale)});
    canvas.getContext('2d').drawImage(source,0,0,canvas.width,canvas.height);
    const url=canvas.toDataURL('image/jpeg',.78);
    if (!url.startsWith('data:image/jpeg;')) throw Error();
    try {update([{url,time:Date.now()},...photos]);}
    catch {status.textContent='Device storage full or unavailable.';}
   } catch {
    status.textContent=file?'Choose a PNG, JPEG or WebP up to 12 MB.':'Capture cancelled or unsupported. Import a game screenshot instead.';
   } finally {
    if (stream) menu.classList.remove('ph-capturing');
    stream?.getTracks().forEach(track=>track.stop());
    source?.close?.();
    busy=false;
   }
  }
  if (title==='Camera') {
   const picker=h('input',{type:'file',hidden:true,accept:'image/jpeg,image/png,image/webp',onchange:()=>{
    const file=picker.files[0];picker.value='';if(file) take(file);
   }});
   panel.append(button('Capture game window',()=>take()),picker,button('Import screenshot',()=>picker.click()));
  }
  panel.append(status,pictures);
  render();
 }

 function phoneMenu(message) {
		const title = text(message.title).slice(8);
		const home = title === 'Home' && shown.items[0]?.label === 'New contact';
		const listbox = menu.querySelector('.rows');

		const header = menu.querySelector('header');
		const heading = menu.querySelector('h1');
		const foot = menu.querySelector('footer');
		menu.dataset.app = home ? 'home' : ['Conversation','Group chat'].includes(title) ? 'Messages' : ['Wallet','Contacts','Messages'].includes(title) ? title : 'person';
		menu.prepend(statusBar());
		heading.textContent = title;
		foot.replaceChildren(h('button',{class:'ph-home','aria-label':'Close phone',onclick:closeMenu}));
		if (!home) {
			if (['Messages','Conversation','Group chat'].includes(title)) shown.rows.forEach((row,i)=>{
				const label = text(shown.items[i].label);
				if (label==='You' || label.startsWith('To ')) row.classList.add('ph-sent');
			});
			shown.phoneChild=true;
   if (['Camera','Gallery'].includes(title) && shown.items[0]?.label==='Local photos' && /^\d{6}$/.test(message.subtitle)) {
    localPhotos(listbox,title,message.subtitle);
   }
   header.prepend(h('button',{class:'ph-back',onclick:goBack,'aria-label':'Back'},icon('left')));
			refreshClock();
			return;
		}
		const [name, code] = text(message.subtitle).split(/\s+\/\s+/);
		header.replaceChildren(h('span',{class:'ph-day'}),h('time',{id:'menu-title'}));
		const apps=['dial','sms','people','wallet'];
		const labels=['Phone','Messages','Contacts','Wallet'];
		const extra = {
			Banking:['bank','bank'], Garage:['garage','car'], Taxi:['taxi','pin'], Jobs:['jobs','work'],
			Bills:['bills','paper'], Ads:['ads','send'], 'ID Card':['identity','id'], Dispatch:['dispatch','alert'],
   Tweets:['tweets','send'],Groups:['groups','people'],Camera:['lens','lens'],Gallery:['gallery','gallery']
		};
		const calling = shown.items[4]?.right;
		menu.toggleAttribute('data-calling', !!calling);
		shown.rows.forEach((row,i)=>{
			const label = text(shown.items[i].label);
			if (Object.hasOwn(extra,label)) {
				const [key, symbol] = extra[label];
				row.classList.add('ph-app','ph-'+key);
				row.replaceChildren(h('span',{class:'ph-tile'},glyphs[symbol] && symbol!=='people' ? glyph(symbol) : icon(symbol)),h('span',{},label));
			} else if (i<4) {
				row.classList.add('ph-app','ph-'+apps[i]);
				row.setAttribute('title',text(shown.items[i].description));
				row.replaceChildren(h('span',{class:'ph-tile'},glyph(apps[i])),h('span',{},labels[i]));
			} else if (!['Answer','Decline','Cancel call','End call'].includes(label)) {
				// An app that another resource brings, in the server's language: its own icon says what it is.
				row.classList.add('ph-app');
				row.replaceChildren(h('span',{class:'ph-tile'},icon(shown.items[i].icon)),h('span',{},label));
			} else {
				const pick = shown.items[i].label === 'Answer';
				row.classList.add('ph-pick',pick?'yes':'no');
				row.replaceChildren(glyph('dial'),text(shown.items[i].label));
			}
		});
		const peer = shown.items[4]?.right;
		const identity = h('div',{class:'ph-id'},h('span',{},peer ? 'Call' : 'My number'),h('b',{},text(peer || code)),h('small',{},peer ? text(shown.items[4].label)==='Answer'?'Incoming call':text(shown.items[4].label)==='End call'?'In call':'Calling' : name));
		listbox.prepend(identity);
		refreshClock();
	}



	// list menu

	const menu = document.getElementById('menu');
	let shown = null; // {id, items, cursor, busy, back, free, rows, place, error}
	let mouse = ''; // where it was: rows that scroll under a mouse at rest don't choose themselves
	let trail = []; // titles from the first menu to this one

	// Whether this is the list that was there, the next one, or one before it.
	function wayTo(title) {
		const at = trail.lastIndexOf(title);
		if (at < 0) return trail.push(title) > 1 ? 'on' : 'first';
		const same = at === trail.length - 1;
		trail.length = at + 1;
		return same ? 'same' : 'back';
	}

	// Scripts send ready words. Money in them becomes an element of its own, and runs from what the same menu
	// showed there last time. Something that came or went (+$850) is no balance: it stays still.
	const balances = new Map(); // title -> Map(place -> amount)
	function moneyIn(title) {
		const before = balances.get(title), now = new Map();
		balances.delete(title);
		balances.set(title, now);
		if (balances.size > 20) balances.delete(balances.keys().next().value);
		const sign = UI.money(0).slice(0, -1).replace(/[^\w\s]/g, '\\$&');
		const sums = sign && new RegExp(`${sign}\\d[\\d,]*(?!\\.?\\d)`, 'g');
		return (words, place) => {
			const out = [];
			let at = 0;
			for (const { 0: written, index } of sums ? words.matchAll(sums) : []) {
				const amount = Number(written.replace(/\D/g, ''));
				if (UI.money(amount) !== written) continue;
				const el = h('span', { class: 'sum' }, written);
				if (place && !/[-+]$/.test(words.slice(0, index))) {
					const key = `${place} ${out.length}`;
					now.set(key, amount);
					if (before?.has(key) && before.get(key) !== amount) {
						Motion.count(el, before.get(key), UI.money);
						Motion.count(el, amount, UI.money);
					}
				}
				out.push(words.slice(at, index), el);
				at = index + written.length;
			}
			return [...out, words.slice(at)].filter((part) => part !== '');
		};
	}

	// What stands on the right: a sum, a number (with a bar for a share: 5 / 8, 60%), a word, or a few words.
	const NUMBER = /^[-+x#×]?\s?\d[\d.,:]*(\s?[/·-]\s?\d[\d.,:]*)*\s?(%|x|m|km|g|kg|l|s|ms|h|min)?$/i;
	function rightOf(words, parts) {
		const sum = parts.some((part) => typeof part !== 'string');
		const is = sum ? 'sum' : NUMBER.test(words) || !/[\p{L}\p{N}]/u.test(words) ? 'number' : words.length <= 18 ? 'word' : 'words';
		const [, a, b = 100] = /^(\d+)(?:\s?%|\s?\/\s?(\d+))$/.exec(words) ?? [];
		const share = a / b;
		const bar = share <= 1 ? h('span', { class: 'bar', 'aria-hidden': 'true' }, h('i')) : null;
		if (bar) Motion.bar(bar.firstChild, share);
		return h('span', { class: 'right', 'data-is': is, 'data-up': words.startsWith('+') }, parts, bar);
	}

	const menuLayer = UI.layer(menu, 30, { key: onMenuKey, steps: true, focus: () => { if (!shown?.free) UI.focus(menu.querySelector('.rows')); } });

	UI.handlers.menu = (message) => {
		if (!message.open) {
			if (shown && (message.id === undefined || message.id === shown.id)) hideMenu();
			return;
		}
		menu.classList.remove('ph-capturing');
  const items = list(message.items);
		const keep = shown && shown.id === message.id ? shown.cursor : -1;
		// `back`: another menu led here. `free`: the player walks about meanwhile, so the page has neither the
		// keyboard nor the mouse, and asks for neither.
		shown = { id: message.id, items, cursor: -1, busy: false, back: message.back === true, free: message.free === true };
		if (shown.free) UI.setInput(message.pad ? 'pad' : 'keys');
		const drawn = (item) => Object.hasOwn(ICONS, text(item.icon)) || Object.hasOwn(ART, text(item.icon));
		const title = text(message.title);
		const phone = title.startsWith('Phone / ');
		const way = wayTo(title);
		const money = moneyIn(title);
		const scrolled = way === 'same' ? menu.querySelector('.rows')?.scrollTop : undefined;
		const labels = items.map((item) => text(item.label));
		const once = (label) => labels.indexOf(label) === labels.lastIndexOf(label);
		const symbols = items.some(item => tileOf(item.blip) !== undefined);
		const pictures = symbols || items.some(drawn);
		function picture(item) {
			const index = tileOf(item.blip);
			if (index !== undefined) return blipPicture(index);
			return drawn(item) ? UI.picture(text(item.icon)) : null;
		}
		shown.rows = items.map((item, i) => h('div', {
			class: 'row', role: 'option', id: `menu-${i}`, 'aria-disabled': String(item.disabled === true),
			onmousemove: (e) => {
				const at = `${e.screenX} ${e.screenY}`;
				if (at !== mouse) { mouse = at; moveTo(i); }
			},
			onclick: () => { if (isOpen(i)) { moveTo(i); choose(); } },
		},
			pictures ? h('span', { class: symbols ? 'picture symbols' : 'picture' }, picture(item)) : null,
			h('span', { class: 'words' }, h('span', { class: 'name' }, text(item.label)),
				text(item.description) ? h('span', { class: 'about' }, text(item.description)) : null),
			text(item.right) ? rightOf(text(item.right), money(text(item.right), once(labels[i]) && labels[i])) : null));
		if (!phone) shown.rows.forEach(Motion.item);
		shown.indicator = h('i', { class: 'm-select', 'aria-hidden': 'true' });
		shown.place = h('span', { class: 'place' });
		shown.error = h('p', { class: 'error', role: 'alert', hidden: true });
		menu.classList.toggle('phone-view', phone);
		menu.dataset.way = way;
		delete menu.dataset.busy;
		shown.radial = !!message.radial && items.length === 10;
		menu.classList.toggle('radial-view', shown.radial);
		if (shown.radial) {
			shown.rows.forEach((row,i) => {
				const symbol = icon(items[i].icon);
				if (message.radial === 3) {
					const paths = [
						null,
						'M5 12V6a1 1 0 012 0v5h1V3a1 1 0 012 0v8h1V2a1 1 0 012 0v9h1V4a1 1 0 012 0v11l3-4c2-2 4 0 2 2l-5 8H8L2 13c-1-2 1-3 3-1Z',
						'M9 5L21 2v14a4 3 0 11-3-3V7l-7 2v10a4 3 0 11-3-3V5Z',
						'M9 2a3 3 0 110 6 3 3 0 010-6ZM7 9h5l1 5h6l3 7h-3l-2-4H9ZM3 8h2l2 10h9v3H5Z',
						'M13 1L2 14h8l-1 9L22 9h-9l3-8Z',
						'M1 4h3v11h17V9h2v12h-2v-3H4v3H1ZM8 8a3 3 0 110 6 3 3 0 010-6ZM12 8h5q3 0 3 3v3h-8Z',
						'M4 4h16v16H4Z'
					];
					if (paths[i]) symbol.firstChild.setAttribute('d',paths[i]);
				}
				row.replaceChildren(h('span',{class:'hex-icon'},symbol,
					i === 7 || i === 8 ? icon(items[i].icon) : null),h('span',{},text(items[i].label)));
				row.style.gridColumn = String([1,3,5,7,2,4,6,3,5,4][i]) + ' / span 2';
				row.style.gridRow = String(i<4 ? 1 : i<7 ? 2 : i<9 ? 3 : 4);
			});
		}
		delete menu.dataset.app;
		menu.removeAttribute('data-calling');
		menu.replaceChildren(
			h('header', {}, h('h1', { id: 'menu-title' }, title), shown.place, text(message.subtitle) ? h('p', {}, money(text(message.subtitle), '/')) : null),
			h('div', { class: 'rows', role: 'listbox', tabindex: 0, 'aria-labelledby': 'menu-title' },
				shown.indicator, items.length ? shown.rows : h('p', { class: 'say' }, icon('info'), t('menu_empty'))),
			shown.error,
			h('footer', {}, items.some((_, i) => isOpen(i)) ? h('span', { class: 'hint' }, ['↑', '↓'].map((key) => h('kbd', { class: 'on-keys', 'aria-hidden': 'true' }, key)), UI.cap('accept'), t('menu_select')) : null,
				shown.back ? h('button', { tabindex: -1, 'aria-label': `${t('menu_back')} (${t('key_erase_long')})`, onclick: goBack }, UI.cap('erase'), icon('left'), t('menu_back')) : null,
				h('button', { tabindex: -1, onclick: closeMenu }, shown.back ? UI.cap('escape', t('key_back')) : UI.cap('back'), icon('cross'), t('menu_close'))));
		if (phone) phoneMenu(message);
		menuLayer.show();
		if (!shown.free && document.activeElement !== menu.querySelector('.rows') && UI.isFront(menuLayer)) UI.focus(menu.querySelector('.rows'));
		const start = [keep, number(message.at, 0) - 1].find((i) => i >= 0 && isOpen(i)) ?? items.findIndex((_, i) => isOpen(i));
		// It opens on its row, without travelling there.
		const listbox = menu.querySelector('.rows');
		if (scrolled !== undefined) listbox.scrollTop = scrolled;
		else if (start > 0 && !shown.radial) listbox.scrollTop = shown.rows[start].offsetTop - (listbox.clientHeight - shown.rows[start].offsetHeight) / 2;
		moveTo(start);
	};

	// Type that came late, or another size of the screen: the mark goes where its row is now.
	const settle = () => { if (shown?.cursor >= 0) mark(shown.rows[shown.cursor]); };
	document.fonts.addEventListener('loadingdone', settle);
	window.addEventListener('resize', settle);

	const isOpen = (i) => !!shown.items[i] && shown.items[i].disabled !== true;

	function moveTo(i) {
		if (!shown || shown.busy || !isOpen(i) || i === shown.cursor) return;
		shown.rows[shown.cursor]?.removeAttribute('data-cur');
		shown.cursor = i;
		const row = shown.rows[i];
		row.setAttribute('data-cur', '');
		const listbox = menu.querySelector('.rows');
		listbox.setAttribute('aria-activedescendant', row.id);
		mark(row);
		if (shown.radial) return;
		// Above the first one that can be chosen there may be lines to read.
		if (!shown.items.slice(0, i).some((_, n) => isOpen(n)) && row.offsetTop + row.offsetHeight <= listbox.clientHeight) listbox.scrollTo({ top: 0 });
		shown.place.textContent = t('menu_position', { n: i + 1, max: shown.items.length });
	}

	function mark(row) {
		if (!shown.radial) return Motion.select(menu.querySelector('.rows'), row);
		shown.indicator.style.setProperty('--sel-x', row.offsetLeft + 'px');
		shown.indicator.style.setProperty('--sel-y', row.offsetTop + 'px');
	}

	// The next row that can be chosen, going round at the ends when `by` is one step.
	function walk(by) {
		const total = shown.items.length;
		if (shown.cursor < 0) { // nothing to choose, but maybe more to read
			menu.querySelector('.rows').scrollBy({ top: Math.sign(by) * (shown.rows[0]?.offsetHeight ?? 0) });
			return;
		}
		const round = Math.abs(by) === 1;
		let i = shown.cursor;
		for (let tries = 0; tries < total; tries += 1) {
			i += Math.sign(by) * (tries === 0 ? Math.abs(by) : 1);
			if (round) i = (i + total) % total;
			else if (i < 0 || i >= total) { edge(by > 0 ? total - 1 : 0, by > 0 ? -1 : 1); return; }
			if (isOpen(i)) { moveTo(i); return; }
		}
	}
	function edge(from, by) {
		for (let i = from; i >= 0 && i < shown.items.length; i += by) if (isOpen(i)) { moveTo(i); return; }
	}

	function onMenuKey(action) {
		if (action === 'escape') closeMenu();
		else if (action === 'back' || action === 'erase') goBack();
		else if (action === 'accept') choose();
		else if (shown.radial && (action === 'left' || action === 'right')) walk(action === 'right' ? 1 : -1);
		else if (shown.radial && action === 'down') moveTo([4,4,5,6,7,7,8,9,9,0][shown.cursor]);
		else if (shown.radial && action === 'up') moveTo([9,9,9,9,0,1,3,4,6,8][shown.cursor]);
		else if (menu.dataset.app === 'home' && action === 'left') walk(-1);
		else if (menu.dataset.app === 'home' && action === 'right') walk(1);
		else if (menu.dataset.app === 'home' && (action === 'up' || action === 'down')) {
			const i=shown.cursor, n=shown.items.length;
			const step=action==='down'?1:-1;
			if (menu.hasAttribute('data-calling')) walk(step);
			else moveTo((i+4*step+n)%n);
		}
		else if (action === 'up') walk(-1);
		else if (action === 'down') walk(1);
		else if (action === 'page_up') walk(-8);
		else if (action === 'page_down') walk(8);
		else if (action === 'home') edge(0, 1);
		else if (action === 'end') edge(shown.items.length - 1, -1);
		return true;
	}

	async function choose() {
		const mine = shown;
		if (!mine || mine.busy || !isOpen(mine.cursor)) return;
		mine.busy = true;
		menu.dataset.busy = '';
		mine.error.hidden = true;
		const answer = await UI.post('menuSelect', { id: mine.id, index: mine.cursor + 1 });
		if (shown !== mine) return; // another menu is already there
		if (answer.ok) { setTimeout(() => { if (shown === mine) hideMenu(); }, PATIENCE); return; }
		mine.busy = false;
		delete menu.dataset.busy;
		mine.error.textContent = UI.errorText(answer.error);
		mine.error.hidden = false;
		Motion.flash(mine.rows[mine.cursor], 'm-error');
	}

	// To the menu before. This one stays until that one comes, so nothing blinks. The first one just closes.
	function goBack() {
		const mine = shown;
		if (mine.busy) return;
		if (!mine.back && !mine.phoneChild) { closeMenu(); return; }
		mine.busy = true;
		if (mine.phoneChild && !mine.back) UI.post('phoneBack',{kind:'menu',id:mine.id}); else UI.post('menuBack', { id: mine.id });
		setTimeout(() => { if (shown === mine) hideMenu(); }, PATIENCE);
	}

	// All of it, however deep.
	function closeMenu() {
		if (shown.busy) return; // already answered
		const { id } = shown;
		hideMenu();
		UI.post('menuClose', { id });
	}

	function hideMenu() {
		shown = null;
		trail = [];
		menuLayer.hide(() => { menu.replaceChildren(); delete menu.dataset.busy; refreshClock(); });
	}

	// dialog

	const root = document.getElementById('dialog');
	let form = null; // {id, fields, busy, error}
	const dialogLayer = UI.layer(root, 40, {
		key(action, el) {
			if (action === 'back') { closeDialog(); return true; }
			if (action === 'accept' && el && !el.matches('button')) { submit(); return true; } // a field, or a list
			if (el && (action === 'up' || action === 'down')) {
				const fields = UI.stops(root.querySelector('.body'));
				const at = fields.indexOf(el);
				if (at < 0) return action === 'up' && !!fields.length && UI.focus(fields.at(-1));
				const next = fields[at + (action === 'down' ? 1 : -1)];
				return next ? UI.focus(next) : false;
			}
			return false;
		},
		focus: () => UI.focus(form?.fields[0]?.stop ?? root.querySelector('.button')),
	});

	UI.handlers.dialog = (message) => {
		if (!message.open) {
			if (form && (message.id === undefined || message.id === form.id)) hideDialog();
			return;
		}
		const phone = text(message.title).startsWith('Phone / ');
		root.classList.toggle('phone-view', phone);
		if (phone) message = { ...message, title: message.title.slice(8) };
		const fields = list(message.fields).map(buildField);
		const words = (value, key) => text(value) || t(key);
		form = { id: message.id, fields, busy: false, error: h('p', { class: 'error', role: 'alert', hidden: true }) };
		root.replaceChildren(h('div', { class: 'sheet frame' }, h('div', { class: 'body' },
			h('h1', { id: 'dialog-title' }, text(message.title)),
			text(message.text) ? h('p', { class: 'text' }, text(message.text)) : null,
			fields.map((f) => f.el),
			form.error),
		h('div', { class: 'acts' }, h('div', { class: 'buttons' },
			h('button', { class: 'button primary', onclick: submit }, UI.cap('accept'), words(message.confirm, fields.length ? 'dialog_confirm' : 'dialog_yes')),
			h('button', { class: 'button', onclick: closeDialog }, UI.cap('back'), words(message.cancel, fields.length ? 'dialog_cancel' : 'dialog_no'))))));
		if (phone) {
			const sheet = root.querySelector('.sheet');
			sheet.prepend(statusBar());
   sheet.querySelector('h1').prepend(h('button',{class:'ph-back','aria-label':'Back',onclick:()=>{
    if (!form || form.busy) return;
    form.busy=true;
    UI.post('phoneBack',{kind:'dialog',id:form.id});
   }},icon('left')));
			const composer = sheet.querySelector('textarea');
			if (composer) {
				const count = h('span',{class:'ph-count'},'0 / 160');
				composer.after(count);
				composer.addEventListener('input',()=>{count.textContent = composer.value.length + ' / 160';});
			}
			sheet.append(h('div',{class:'ph-end'},h('button',{class:'ph-home','aria-label':'Cancel',onclick:closeDialog})));
			refreshClock();
		}
		const already = dialogLayer.open;
		dialogLayer.show();
		if (already && UI.isFront(dialogLayer)) dialogLayer.land();
	};

	// Each field gives its element, where the focus lands, and read(): {value} or {error}.
	function buildField(def) {
		const label = text(def.label) || text(def.name);
		const problem = h('p', { class: 'problem', hidden: true });
		const required = def.required === true;
		const min = def.min === undefined ? null : number(def.min, null);
		const max = def.max === undefined ? null : number(def.max, null);
		const range = def.type === 'number' && min !== null && max !== null ? h('small', {}, `${UI.count(min)} – ${UI.count(max)}`) : null;
		const wrap = (control, stop, read) => ({
			name: text(def.name), stop, problem, read, el: h('div', { class: 'field' }, h('span', { class: 'label' }, label, range), control, problem),
		});

		if (def.type === 'check') {
			let on = def.default === true;
			const box = h('button', { class: 'check', role: 'checkbox', onclick: () => { on = !on; problem.hidden = true; box.removeAttribute('aria-invalid'); draw(); } },
				h('span', { class: 'box' }, icon('check')), label);
			const draw = () => box.setAttribute('aria-checked', String(on));
			draw();
			return {
				name: text(def.name), stop: box, problem, el: h('div', { class: 'field' }, box, problem),
				read: () => (required && !on ? { error: t('dialog_required_check') } : { value: on }),
			};
		}
		if (def.type === 'select') {
			const choice = UI.choice({
				options: def.options, value: def.default, label, onchange: () => { problem.hidden = true; choice.stop.removeAttribute('aria-invalid'); },
			});
			return wrap(choice.el, choice.stop, () => (required && choice.value === undefined ? { error: t('dialog_required_choice') } : { value: choice.value }));
		}

		const isNumber = def.type === 'number';
		const input = h(root.classList.contains('phone-view') && max === 160 ? 'textarea' : 'input', {
			type: 'text',
			inputmode: isNumber ? 'decimal' : undefined,
			maxlength: !isNumber && max > 0 ? max : 500,
			placeholder: text(def.placeholder) || undefined,
			value: text(def.default),
			autocomplete: 'off',
			spellcheck: 'false',
			'aria-label': label,
			oninput: () => { problem.hidden = true; input.removeAttribute('aria-invalid'); },
		});
		return wrap(input, input, () => {
			// The SDK rejects control characters. Flatten pasted SMS line breaks before submitting.
			const value = (input.tagName === 'TEXTAREA' ? input.value.replace(/[\r\n\t]+/g, ' ') : input.value).trim();
			if (!value) return required ? { error: t('dialog_required') } : { value: isNumber ? undefined : '' };
			if (isNumber) {
				const n = Number(value.replace(',', '.'));
				if (!Number.isFinite(n)) return { error: t('dialog_not_number') };
				if (min !== null && n < min) return { error: t('dialog_min', { min: UI.count(min) }) };
				if (max !== null && n > max) return { error: t('dialog_max', { max: UI.count(max) }) };
				return { value: n };
			}
			if (min !== null && value.length < min) return { error: t('dialog_min_length', { min }) };
			if (max !== null && value.length > max) return { error: t('dialog_max_length', { max }) };
			return { value };
		});
	}

	async function submit() {
		const mine = form;
		if (!mine || mine.busy) return;
		const values = {};
		let first = null;
		for (const field of mine.fields) {
			const { value, error } = field.read();
			field.problem.hidden = !error;
			field.problem.textContent = error ?? '';
			field.stop.toggleAttribute('aria-invalid', false);
			if (error) {
				field.stop.setAttribute('aria-invalid', 'true');
				Motion.flash(field.stop, 'm-error');
				first ??= field;
			} else if (value !== undefined) values[field.name] = value;
		}
		if (first) { UI.focus(first.stop); return; }
		mine.busy = true;
		mine.error.hidden = true;
		const answer = await UI.post('dialogSubmit', { id: mine.id, values });
		if (form !== mine) return;
		if (answer.ok) { setTimeout(() => { if (form === mine) hideDialog(); }, PATIENCE); return; }
		mine.busy = false;
		mine.error.textContent = UI.errorText(answer.error);
		mine.error.hidden = false;
		Motion.flash(mine.error, 'm-error');
	}

	function closeDialog() {
		if (!form || form.busy) return;
		const { id } = form;
		hideDialog();
		UI.post('dialogClose', { id });
	}

	function hideDialog() {
		form = null;
		dialogLayer.hide(() => { root.replaceChildren(); refreshClock(); });
	}
})();
