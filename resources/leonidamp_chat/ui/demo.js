// Preview in an ordinary browser: open index.html?demo. Not part of the game (leave it out of resource.toml).
//   ?demo=closed | open | commands | long
//   &image=<address> for a picture of your own behind it
// The keyboard works as it does in the game: T to talk, / for a command, Enter, Esc, Page Up and Down.
'use strict';

(() => {
  const query = new URLSearchParams(location.search);
  const send = (message) => window.dispatchEvent(new MessageEvent('message', { data: message }));
  window.demo = { send, posts: [] };
  window.fetch = async (url) => { window.demo.posts.push(url); return { json: async () => ({ ok: true }) }; };

  const COMMANDS = [
    { name: '/me', usage: '<action>', help: 'What your character does' },
    { name: '/do', usage: '<fact>', help: 'What can be seen or heard around you' },
    { name: '/w', usage: '<id> <message>', help: 'Whisper to one player' },
    { name: '/ooc', usage: '<message>', help: 'Out of character, to everyone' },
    { name: '/duty', help: 'Go on or off duty' },
    { name: '/report', usage: '<message>', help: 'Ask the staff for help with something that went wrong in the scene' },
    { name: '/clear' },
  ];
  const LINES = [
    { kind: 'system', text: 'You are on channel 4.' },
    { kind: 'near', author: 'Rosa Delgado', text: 'Is anybody hurt here?' },
    { kind: 'near', author: 'Marcus Webb', text: 'My leg. I fell off the pier, do not ask how.', color: [242, 187, 124] },
    { kind: 'me', author: 'Rosa Delgado', text: 'kneels down and opens her first aid kit.' },
    { kind: 'do', author: 'Marcus Webb', text: 'The ankle is swollen and turning blue.' },
    { kind: 'say', author: 'Ines', text: 'brb, two minutes', tag: { text: 'Staff', color: [127, 217, 122] } },
    { kind: 'whisper', author: 'Ines Okafor', text: 'Do not tell him about the boat.' },
    { kind: 'whisper', to: 'Ines Okafor', text: 'What boat?' },
    { kind: 'near', author: '<b>Not bold</b>', text: '<img src=x onerror=alert(1)> is only text.', tag: { text: 'Police', color: [60, 90, 200] } },
    { kind: 'server', text: 'The server restarts in ten minutes. Park your car and find a quiet spot.' },
  ];

  // ---------------------------------------------------------------- the Luau side, in short

  let open = false;
  let letters = [];
  let caret = 0;
  let at = 1;
  const matches = () => (letters[0] === '/' && !letters.includes(' ') ? COMMANDS.filter((c) => c.name.startsWith(letters.join(''))) : []);
  function show() {
    send({ action: 'typing', text: letters.join(''), caret });
    const items = matches().slice(0, 6);
    at = Math.min(Math.max(1, at), items.length || 1);
    send(items.length ? { action: 'suggest', items, at } : { action: 'suggest', items: {} });
  }
  function start(words) {
    open = true;
    letters = [...words];
    caret = letters.length;
    at = 1;
    send({ action: 'open', open: true, command: words === '/' });
    show();
  }
  function stop() { open = false; send({ action: 'open', open: false, command: false }); }

  window.addEventListener('keydown', (e) => {
    if (e.ctrlKey || e.altKey || e.metaKey) return;
    if (!open) {
      if (e.key === 't' || e.key === '/') { start(e.key === '/' ? '/' : ''); e.preventDefault(); }
      return;
    }
    if (e.key === 'Escape') stop();
    else if (e.key === 'Enter') {
      if (letters.length) send({ action: 'line', kind: 'near', author: 'Rosa Delgado', text: letters.join('') });
      stop();
    } else if (e.key === 'Backspace') { if (caret) { letters.splice(caret - 1, 1); caret -= 1; } show(); } else if (e.key === 'ArrowLeft') { caret = Math.max(0, caret - 1); show(); } else if (e.key === 'ArrowRight') { caret = Math.min(letters.length, caret + 1); show(); } else if (e.key === 'ArrowUp') { at -= 1; show(); } else if (e.key === 'ArrowDown') { at += 1; show(); } else if (e.key === 'PageUp') send({ action: 'scroll', by: 3 });
    else if (e.key === 'PageDown') send({ action: 'scroll', by: -3 });
    else if (e.key === 'Tab' && matches().length) { letters = [...`${matches()[at - 1].name} `]; caret = letters.length; show(); } else if (e.key.length === 1) { letters.splice(caret, 0, e.key); caret += 1; show(); } else return;
    e.preventDefault();
  });

  // ---------------------------------------------------------------- behind it

  const back = document.createElement('canvas');
  back.style.cssText = 'position:fixed;inset:0;width:100%;height:100%;z-index:-1';
  document.body.prepend(back);
  function paint() {
    const w = back.width = innerWidth;
    const y = back.height = innerHeight;
    const u = y / 1080;
    const g = back.getContext('2d');
    const safe = Number(query.get('safe') ?? 0) * 108;
    // What is above and below: the game's bars, ours, and the mini-map.
    const around = () => {
      g.strokeStyle = 'rgb(43 45 82 / .7)';
      const box = (color, x, top, wide, high, round) => { g.fillStyle = color; g.beginPath(); g.roundRect(x * u, top * u, wide * u, high * u, round * u); g.fill(); g.stroke(); };
      [45, 76, 107, 138, 169].forEach((row, i) => {
        const color = ['rgb(255 255 255 / .55)', 'rgb(255 255 255 / .55)', 'rgb(255 255 255 / .55)', 'white', 'white'][i];
        box(color, 34 + safe, row - 12 + safe, 24, 24, 12);
        box(color, 65 + safe, row - 7 + safe, 224, 14, 0);
      });
      box('rgb(255 255 255 / .55)', 34 + safe, 885 - safe, 310, 168, 18);
    };
    if (query.get('image')) {
      const picture = new Image();
      picture.onload = () => {
        const scale = Math.max(w / picture.width, y / picture.height);
        g.drawImage(picture, (w - picture.width * scale) / 2, (y - picture.height * scale) / 2, picture.width * scale, picture.height * scale);
        around();
      };
      picture.src = query.get('image');
      return;
    }
    const sky = g.createLinearGradient(0, 0, 0, y);
    sky.addColorStop(0, '#5fb2e6'); sky.addColorStop(0.55, '#f3f6ee'); sky.addColorStop(0.56, '#49a3b8'); sky.addColorStop(0.66, '#9fd8d3'); sky.addColorStop(0.67, '#fdf3d8'); sky.addColorStop(1, '#ecd5a4');
    g.fillStyle = sky;
    g.fillRect(0, 0, w, y);
    around();
  }
  paint();
  window.addEventListener('resize', paint);

  // ---------------------------------------------------------------- what to show

  const theme = {};
  if (query.get('style')) theme.style = query.get('style');
  setTimeout(() => {
    send({ action: 'init', theme, safeZone: Number(query.get('safe') ?? 0), fadeSeconds: Number(query.get('fade') ?? 60), locale: {} });
    const screen = query.get('demo') || 'closed';
    if (screen === 'long') for (let i = 1; i <= 60; i += 1) send({ action: 'line', kind: 'near', author: 'Marcus Webb', text: `Line ${i}${i % 7 ? '' : ', a longer one that has to go on to a second row before it is done'}` });
    for (const line of LINES) send({ action: 'line', ...line });
    if (screen === 'open' || screen === 'long') start('');
    if (screen === 'commands') start('/');
  }, 0);
})();
