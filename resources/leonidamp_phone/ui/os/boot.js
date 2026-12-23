// The last file: the device's own parts, and everything is there: the phone may come out.
'use strict';
{
  const K = OS.kit, key = document.getElementById('foldkey'), divider = document.getElementById('divider');
  const draw = () => { const open = OS.state.form === 'open'; key.replaceChildren(K.icon(open ? 'fold' : 'unfold')); key.setAttribute('aria-label', OS.say(open ? 'fold' : 'unfold')); key.title = OS.say(open ? 'fold' : 'unfold'); };
  key.addEventListener('click', () => OS.fold(OS.state.form !== 'open'));
  OS.on('form', draw); OS.on('state', draw); draw();
  // Between two apps: pressed, they belong together from now on (or no more); pulled far to a side, one gets all the room.
  const pair = () => { divider.classList.toggle('joined', OS.joined()); divider.firstElementChild.replaceChildren(K.icon('link')); divider.setAttribute('aria-label', OS.say(OS.joined() ? 'unpair' : 'pair')); };
  OS.on('pair', pair); OS.on('kept', pair);
  divider.addEventListener('click', () => { const on = !OS.joined(); OS.join(on); OS.toast(OS.say(on ? 'paired' : 'unpaired'), 'ok'); });
  const loser = (dx) => OS.running.get(OS.pair()?.[dx * (OS.state.dir === 'rtl' ? -1 : 1) > 0 ? 1 : 0])?.el;
  OS.drag(divider, { move: (dx) => { divider.style.transform = `translateX(${dx}px)`; for (const id of OS.pair() ?? []) { const e = OS.running.get(id)?.el; if (e) e.style.opacity = e === loser(dx) ? String(Math.max(0.25, 1 - Math.abs(dx) / 260)) : ''; } }, end: (dx, dy, vx, vy, went) => {
    divider.style.transform = '';
    for (const id of OS.pair() ?? []) { const e = OS.running.get(id)?.el; if (e) e.style.opacity = ''; }
    if (!went) return;
    const p = OS.pair(), s = OS.state.dir === 'rtl' ? -1 : 1;
    if (p && Math.abs(dx) > 150) OS.alone(p[dx * s > 0 ? 1 : 0]);
  } });
}
OS.addWords('os', { en: { fold: 'Fold', unfold: 'Unfold', pair: 'Open these two together', unpair: 'No longer together', paired: 'They open together from now on', unpaired: 'No longer a pair', arrange: 'Move the phone', 'arrange.hint': 'Drag it to where you want it, or use the arrow keys.', 'arrange.reset': 'Reset' }, fr: { fold: 'Plier', unfold: 'Déplier', pair: 'Ouvrir ces deux ensemble', unpair: 'Ne plus les ouvrir ensemble', paired: 'Elles s’ouvrent ensemble désormais', unpaired: 'Elles ne vont plus ensemble', arrange: 'Déplacer le téléphone', 'arrange.hint': 'Faites-le glisser où vous voulez, ou utilisez les flèches.', 'arrange.reset': 'Par défaut' } });
OS.surfaces.push({ isOpen: () => OS.arranging(), close: () => OS.arranging(false) });
OS.setForm(OS.state.form);
OS.gestures();
OS.fire('ready');
OS.post('ready');
