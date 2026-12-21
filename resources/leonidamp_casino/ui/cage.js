// The cage: chips for money and money for chips. The amount is typed or made of chips; the server checks it all again.
'use strict';
GAMES.cage = (() => {
  const { h, str, list, num, word, tell, chip, stack, button } = C;
  let ui = null, setup = {}, way = 'buy', amount = 0, account = null, sure = false, confirmation;
  const MONEY = (n) => `${C.table.currency}${num(n)}`;

  const have = () => (way === 'buy' ? Number(C.state?.money?.[account]) || 0 : Number(C.state?.purse?.chips) || 0);
  function set(n) { amount = Math.max(0, Math.min(Math.floor(n) || 0, setup.most)); draw(); }
  function pick(w) { way = w; account = list(way === 'buy' ? setup.buyWith : setup.cashInto)[0]; set(0); }
  const go = () => { if (amount > 0 && amount <= have()) { tell(way === 'buy' ? 'buy' : 'cash', amount, account); set(0); } };

  function draw() {
    const s = C.state ?? {}, ways = list(way === 'buy' ? setup.buyWith : setup.cashInto);
    for (const b of ui.tabs.children) b.setAttribute('aria-pressed', String(b.dataset.way === way));
    ui.amount.textContent = num(amount);
    ui.pile.replaceChildren(...(amount ? [stack(amount, 7)] : []));
    ui.over.hidden = amount <= have();
    ui.accounts.replaceChildren(h('h3', {}, word(way === 'buy' ? 'payWith' : 'payInto')), ...ways.map((a) => h('button', { class: 'row', tabindex: -1, 'data-go': true, 'aria-pressed': String(a === account), onclick: () => { account = a; draw(); } },
      h('span', {}, word(a)), h('b', {}, s.money?.[a] !== undefined ? MONEY(s.money[a]) : ''))));
    ui.go.disabled = !amount || amount > have();
    ui.go.firstChild.textContent = amount ? `${word(way === 'buy' ? 'buy' : 'cashIn')} · ${way === 'buy' ? num(amount) : MONEY(amount)}` : word(way === 'buy' ? 'buy' : 'cashIn');
    const p = s.purse ?? {}, lost = Number(p.lost) || 0, limit = Number(p.limit) || 0;
    ui.chips.textContent = num(Number(p.chips) || 0);
    ui.day.replaceChildren(h('span', {}, word(lost >= 0 ? 'lost' : 'won')), h('b', {}, num(Math.abs(lost))), limit ? h('i', {}, `/ ${num(limit)}`) : null);
    const bar = h('i'); bar.style.width = `${limit ? Math.max(0, Math.min(100, lost / limit * 100)) : 0}%`;
    ui.meter.replaceChildren(bar); ui.meter.hidden = !limit;
    const kept = list(p.kept);
    ui.kept.replaceChildren(...(kept.length ? [h('h3', {}, word('kept')), h('ul', {}, kept.map((k) => h('li', {}, str(k)))), button('', word('take'), () => tell('take'))] : []));
    const sale = s.sale;
    ui.sale.hidden = !sale;
    if (sale) ui.sale.replaceChildren(h('h3', {}, word('sale')), h('p', {}, word('saleHelp')), h('div', { class: 'price' }, h('span', {}, str(sale.company)), h('b', {}, str(sale.price))),
      button(sure ? 'main' : '', word(sure ? 'sure' : 'buy'), () => {
        clearTimeout(confirmation);
        if (sure) {
          sure = false;
          tell('own');
        } else {
          sure = true;
          confirmation = setTimeout(() => { sure = false; draw(); }, 3000);
        }
        draw();
      }));
    if (sale && !sale.can) ui.sale.lastChild.disabled = true;
  }

  return {
    start(box, s) {
      setup = { most: 100000, ...s, chips: list(s.chips) };
      ui = { tabs: h('div', { class: 'tabs' }, ['buy', 'cash'].map((w) => h('button', { class: 'chip-tab', tabindex: -1, 'data-go': true, 'data-way': w, onclick: () => pick(w) }, word(w === 'buy' ? 'buy' : 'cashIn')))),
        amount: h('strong'), pile: h('div', { class: 'pile' }), over: h('small', { class: 'over' }, word('noMore')), accounts: h('div', { class: 'accounts' }), chips: h('b'), day: h('p', { class: 'day' }), meter: h('p', { class: 'meter' }), kept: h('div', { class: 'kept' }), sale: h('div', { class: 'sale' }) };
      ui.over.textContent = '–';
      ui.go = button('main', word('buy'), go, 'Enter');
      const adds = h('div', { class: 'rail' }, setup.chips.map((n) => h('button', { tabindex: -1, 'data-go': true, onclick: () => set(amount + n) }, chip(n), h('small', {}, `+${num(n)}`))));
      box.replaceChildren(h('div', { class: 'cage' },
        h('section', { class: 'counter' }, ui.tabs, h('div', { class: 'amount' }, ui.pile, h('div', {}, h('small', {}, word('amount')), ui.amount)), adds,
          h('div', { class: 'tools' }, button('', word('clear'), () => set(0), '⌫'), button('', word('all'), () => set(have()), 'A')), ui.accounts, ui.go),
        h('aside', { class: 'wallet' }, h('div', { class: 'big' }, chip(1000, ''), h('div', {}, h('small', {}, word('chips')), ui.chips)), ui.day, ui.meter, ui.kept, ui.sale)));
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
    stop() { clearTimeout(confirmation); sure = false; ui = null; },
  };
})();
