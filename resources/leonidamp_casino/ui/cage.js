// The cage: chips for money and money for chips. The amount is typed or made of chips; the server checks it all again.
'use strict';
GAMES.cage = (() => {
  const { h, str, list, num, word, tell, chip, stack, button } = C;
  let ui = null, setup = {}, way = 'buy', amount = 0, account = null, sure = false, confirmation, drawn = {};
  const MONEY = (n) => `${str(C.table?.currency)}${num(n)}`;

  // Built again only when something in it is new: what has been picked with the keys stays picked.
  const once = (el, key, make) => { if (drawn[el.className] !== key) { drawn[el.className] = key; el.replaceChildren(...make()); } };

  const have = () => (way === 'buy' ? Number(C.state?.money?.[account]) || 0 : Number(C.state?.purse?.chips) || 0);
  function set(n) { amount = Math.max(0, Math.min(Math.floor(n) || 0, setup.most)); draw(); }
  function pick(w) { way = w; account = list(way === 'buy' ? setup.buyWith : setup.cashInto)[0]; set(0); }
  const go = () => { if (amount > 0 && amount <= have()) { tell(way === 'buy' ? 'buy' : 'cash', amount, account); set(0); } };

  function draw() {
    const s = C.state ?? {}, ways = list(way === 'buy' ? setup.buyWith : setup.cashInto);
    for (const b of ui.tabs.querySelectorAll('button')) b.setAttribute('aria-pressed', String(b.dataset.way === way));
    ui.tabs.style.setProperty('--at', way === 'buy' ? 0 : 1);
    ui.amount.textContent = num(amount);
    ui.amount.toggleAttribute('data-over', amount > have());
    once(ui.pile, amount, () => (amount ? [stack(amount, 7)] : []));
    once(ui.accounts, way, () => [h('h3', {}, word(way === 'buy' ? 'payWith' : 'payInto')), h('div', { class: 'list' }, h('i', { class: 'm-select' }), ways.map((a) => h('button', { class: 'row', tabindex: -1, 'data-go': true, 'data-account': a, onclick: () => { account = a; draw(); } }, h('span', {}, word(a)), h('b'))))]);
    ui.accounts.style.setProperty('--at', Math.max(0, ways.indexOf(account)));
    for (const b of ui.accounts.querySelectorAll('.row')) { const a = b.dataset.account; b.setAttribute('aria-pressed', String(a === account)); b.lastChild.textContent = s.money?.[a] !== undefined ? MONEY(s.money[a]) : ''; }
    ui.go.disabled = !amount || amount > have();
    ui.go.firstChild.textContent = amount ? `${word(way === 'buy' ? 'buy' : 'cashIn')} · ${way === 'buy' ? num(amount) : MONEY(amount)}` : word(way === 'buy' ? 'buy' : 'cashIn');
    const p = s.purse ?? {}, lost = Number(p.lost) || 0, limit = Number(p.limit) || 0;
    Motion.count(ui.chips, Number(p.chips) || 0, num);
    ui.day.replaceChildren(h('span', {}, word(lost >= 0 ? 'lost' : 'won')), h('b', {}, num(Math.abs(lost))), ...(limit ? [h('i', {}, `/ ${num(limit)}`)] : []));
    Motion.bar(ui.meter, limit ? lost / limit : 0); ui.meter.hidden = !limit;
    const kept = list(p.kept), sale = s.sale;
    once(ui.kept, kept.join('\n'), () => (kept.length ? [h('h3', {}, word('kept')), h('ul', {}, kept.map((k) => h('li', {}, str(k)))), button('', word('take'), () => tell('take'))] : []));
    ui.sale.hidden = !sale;
    if (sale) once(ui.sale, `${str(sale.company)}${str(sale.price)}`, () => [h('h3', {}, word('sale')), h('p', {}, word('saleHelp')), h('div', { class: 'price' }, h('span', {}, str(sale.company)), h('b', {}, str(sale.price))),
      button('', '', () => {
        clearTimeout(confirmation);
        sure = !sure;
        if (sure) confirmation = setTimeout(() => { sure = false; draw(); }, 3000); else tell('own');
        draw();
      })]);
    if (sale) { const b = ui.sale.lastChild; b.disabled = !sale.can; b.className = `btn btn-${sure ? 'accent' : 'ghost'} act`; b.firstChild.textContent = word(sure ? 'sure' : 'buy'); }
  }

  return {
    start(box, s) {
      setup = { most: 100000, ...s, chips: list(s.chips) };
      drawn = {};
      ui = { tabs: h('div', { class: 'tabs' }, h('i', { class: 'under' }), ['buy', 'cash'].map((w) => h('button', { class: 'chip-tab', tabindex: -1, 'data-go': true, 'data-way': w, onclick: () => pick(w) }, word(w === 'buy' ? 'buy' : 'cashIn')))),
        amount: h('strong'), pile: h('div', { class: 'pile' }), accounts: h('div', { class: 'accounts' }), chips: h('b'), day: h('p', { class: 'day' }), meter: h('p', { class: 'bar meter' }, h('i')), kept: h('div', { class: 'kept' }), sale: h('div', { class: 'sale' }) };
      ui.go = button('main', word('buy'), go, 'Enter');
      const adds = h('div', { class: 'rail' }, setup.chips.map((n) => h('button', { tabindex: -1, 'data-go': true, onclick: () => set(amount + n) }, chip(n), h('small', {}, `+${num(n)}`))));
      box.replaceChildren(h('div', { class: 'house cage' },
        h('section', { class: 'counter m-item' }, ui.tabs, h('div', { class: 'amount' }, ui.pile, h('div', {}, h('h3', {}, word('amount')), ui.amount)), adds,
          h('div', { class: 'tools' }, button('', word('clear'), () => set(0), 'Del'), button('', word('all'), () => set(have()))), ui.accounts, ui.go),
        h('aside', { class: 'wallet m-item' }, h('div', { class: 'big' }, h('h3', {}, word('chips')), ui.chips), ui.day, ui.meter, ui.kept, ui.sale)));
      ui.go.dataset.go = 'first';
      pick('buy');
    },
    state() { if (!account) pick(way); draw(); },
    key(k) {
      if (/^[0-9]$/.test(k)) { set(amount * 10 + Number(k)); return true; }
      if (k === 'undo') { set(Math.floor(amount / 10)); return true; }
      if (k === 'clear') { set(0); return true; }
      if (k === 'less' || k === 'more') { pick(k === 'more' ? 'cash' : 'buy'); return true; }
      if (k === 'ready') { go(); return true; }
      return false;
    },
    hints: () => [[word('amount'), '0 - 9', null], [`${word('buy')} / ${word('cashIn')}`, 'Q E', 'LB RB'], [word('select'), 'Enter', 'A']],
    stop() { clearTimeout(confirmation); sure = false; },
  };
})();
