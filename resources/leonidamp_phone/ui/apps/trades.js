// Trades: what work with one's hands brings today: the fish market, the round one is in, places to sell and to work, one's own
// plants. The page only shows what server/apps/trades.luau was told by the resources; a part that nobody told isn't there.
'use strict';
{
  const K = OS.kit, { h, icon } = K, arr = OS.arr, money = OS.money;
  const far = (m) => (m < 1000 ? `${Math.round(m)} m` : `${(m / 1000).toFixed(m < 10000 ? 1 : 0)} km`);
  const minutes = (at) => Math.max(1, Math.ceil((at - OS.now()) / 60));
  const ICONS = { fish_market: 'store', glow_collector: 'leaf', fishing: 'boat', delivery: 'box', farm: 'briefcase', plant: 'leaf', station: 'wrench' };
  const way = async (ctx, at) => { const r = await OS.game('waypoint', { x: at.x, y: at.y, z: at.z }); OS.toast(ctx.lang(r?.ok ? 'way.set' : 'way.no'), r?.ok ? 'ok' : 'error'); };
  const bar = (v) => h('i', { class: 'trd-bar', 'aria-hidden': 'true' }, h('i', { style: { '--v': Math.min(1, Math.max(0, v)) } }));
  const section = (title, ...kids) => h('section', { class: 'trd-part' }, h('h2', {}, title), ...kids);

  function fishRow(ctx, f) {
    const down = f.share < 100, sub = [f.have > 0 && ctx.lang('have', { n: f.have }), down ? (f.wait ? ctx.lang('again', { n: f.wait }) : ctx.lang('usual', { sum: money(f.usual) })) : ctx.lang('full')].filter(Boolean).join('  ·  ');
    return h('div', { class: `trd-fish${down ? ' down' : ''}`, role: 'listitem' }, h('b', { class: 'trd-name', dir: 'auto' }, f.label), h('b', { class: 'trd-price num' }, money(f.price)), bar(f.share / 100), h('span', { class: 'trd-sub', dir: 'auto' }, sub), down ? h('span', { class: 'trd-diff num' }, ctx.lang('less', { n: 100 - f.share })) : null);
  }
  function fish(ctx, d) {
    const list = arr(d.fish.list).sort((a, b) => b.price - a.price);
    if (!list.length) return null;
    const f = d.fish, rule = [f.drop > 0 && ctx.lang('rule', { drop: f.drop, low: f.lowest }), f.drop > 0 && f.back > 0 && ctx.lang('rule.back', { n: +(f.back * f.drop).toFixed(1) })].filter(Boolean).join(' ');
    return section(ctx.lang('fish'), h('div', { class: 'trd-list', role: 'list' }, ...list.map((x) => fishRow(ctx, x))), rule && h('p', { class: 'note' }, rule));
  }
  function round(ctx, r) {
    const part = r.left !== undefined && r.total > 0 ? 1 - r.left / r.total : 0;
    return h('section', { class: 'trd-round' }, h('span', { class: 'trd-on' }, ctx.lang(r.test ? 'round.test' : 'round')), h('b', { class: 'trd-job', dir: 'auto' }, r.label), h('strong', { class: 'num' }, money(r.earned ?? 0)),
      h('span', { class: 'trd-step', dir: 'auto' }, r.name ?? ''), bar((r.step - 1 + part) / Math.max(1, r.steps)),
      h('span', { class: 'trd-facts' }, ...[ctx.lang('step', { n: r.step, of: r.steps }), r.crew > 1 ? ctx.lang(r.lead ? 'crew.lead' : 'crew', { n: r.crew }) : ctx.lang('alone'), r.ends && ctx.lang('left', { n: minutes(r.ends) })].filter(Boolean).map((t) => h('span', {}, t))));
  }
  const places = (ctx, title, list) => (list.length ? section(ctx.lang(title), K.list(list.map((p) => ({ icon: ICONS[p.kind], title: p.name, sub: ctx.lang(`at.${p.kind}`), right: h('b', { class: 'trd-away num' }, far(p.away), icon('route')), k: `${title}-${p.id}`, run: () => way(ctx, p) })))) : null);
  const plantSub = (ctx, t) => (t.state === 'grows' || t.state === 'works' ? ctx.lang(`is.${t.state}`, { n: t.at ? minutes(t.at) : '?' }) : ctx.lang(`is.${t.state}`)) + (t.kind === 'plant' && t.state !== 'withered' ? `  ·  ${ctx.lang('quality', { n: t.quality })}` : '');
  const plants = (ctx, list) => section(ctx.lang('plants'), K.list(list.map((t) => ({ icon: ICONS[t.kind], title: ctx.lang(t.kind), sub: plantSub(ctx, t), right: h('b', { class: `trd-away num${t.state === 'ripe' || t.state === 'ready' ? ' ok' : ''}` }, far(t.away), icon('route')), k: `plant-${t.id}`, run: () => way(ctx, t) }))));

  function draw(ctx, d, el) {
    const sell = arr(d.sell), work = arr(d.work), own = arr(d.plants);
    // Prices and what goes on first; where to go beside them, or under them.
    const now = [d.round && round(ctx, d.round), d.fish && fish(ctx, d)].filter(Boolean), go = [places(ctx, 'sell', sell), places(ctx, 'work', work), own.length && plants(ctx, own)].filter(Boolean);
    if (!now.length && !go.length) return void el.append(K.empty('chart', ctx.lang('none'), ctx.lang('none.sub')));
    if (!go.length) go.push(h('p', { class: 'trd-none' }, icon('pin'), ctx.lang('nowhere')));
    // Without prices and round there is only one thing to say, but the room of both columns.
    if (!now.length && go.length > 1) now.push(go.shift());
    el.append(h('div', { class: `trd-cols${now.length ? '' : ' one'}` }, now.length ? h('div', {}, ...now) : null, h('div', {}, ...go)));
  }

  const now = { data: null, text: '', fault: null, api: null, asking: null };
  function pull(ctx) {
    return (now.asking ??= ctx.ask('look').then((r) => {
      now.asking = null;
      const text = r.ok ? JSON.stringify(r.data) : '';
      // What was there stays when an answer doesn't come; the same again isn't drawn again.
      if (r.ok ? text === now.text && !r.data.round?.ends : now.data) return;
      Object.assign(now, r.ok ? { data: r.data, text, fault: null } : { fault: r });
      if (now.api?.el.isConnected) now.api.update();
    }));
  }
  OS.on('reset', () => Object.assign(now, { data: null, text: '', fault: null }));

  OS.app({
    id: 'trades', split: false, icon: 'chart', group: 'city', when: (state) => !!state.trades && Object.values(state.trades).some(Boolean),
    words: {
      en: { app: 'Trades', refresh: 'Look again', fish: 'Fish market now', full: 'Usual price', less: '−{n}%', usual: 'Usually {sum}', again: 'Usual price in {n} min', have: 'You have {n}', rule: 'Each fish sold takes {drop}% off its price, for everyone, down to {low}%.', 'rule.back': 'It gains {n}% a minute.',
        round: 'Your round', 'round.test': 'Your round, a test', step: 'Step {n} of {of}', crew: 'Crew of {n}', 'crew.lead': 'Crew of {n}, you lead', alone: 'On your own', left: '{n} min left',
        sell: 'Where to sell', work: 'Where to work', 'at.fish_market': 'Buys your fish', 'at.glow_collector': 'Buys your harvest', 'at.fishing': 'Fishing spot', 'at.delivery': 'Parcels to deliver', 'at.farm': 'Rounds of work', nowhere: 'No place for this is on your map.',
        plants: 'Yours, nearby', plant: 'Plant', station: 'Station', quality: 'Quality {n}%', 'is.grows': 'Ripe in {n} min', 'is.ripe': 'Ripe', 'is.withered': 'Withered', 'is.works': 'Done in {n} min', 'is.ready': 'Finished', 'is.idle': 'Empty',
        none: 'Nothing today', 'none.sub': 'No market and no work on your map right now.', 'way.set': 'Marked on your map', 'way.no': 'The map can’t be marked right now' },
      fr: { app: 'Métiers', refresh: 'Regarder encore', fish: 'La criée maintenant', full: 'Prix habituel', less: '−{n} %', usual: 'D’habitude {sum}', again: 'Prix habituel dans {n} min', have: 'Vous en avez {n}', rule: 'Chaque poisson vendu baisse son prix de {drop} %, pour tous, jusqu’à {low} %.', 'rule.back': 'Il regagne {n} % par minute.',
        round: 'Votre tournée', 'round.test': 'Votre tournée, un essai', step: 'Étape {n} sur {of}', crew: 'Équipe de {n}', 'crew.lead': 'Équipe de {n}, vous menez', alone: 'En solo', left: 'Encore {n} min',
        sell: 'Où vendre', work: 'Où travailler', 'at.fish_market': 'Achète vos poissons', 'at.glow_collector': 'Achète votre récolte', 'at.fishing': 'Coin de pêche', 'at.delivery': 'Colis à livrer', 'at.farm': 'Tournées de travail', nowhere: 'Aucun lieu pour ça sur votre carte.',
        plants: 'À vous, tout près', plant: 'Plante', station: 'Station', quality: 'Qualité {n} %', 'is.grows': 'Mûre dans {n} min', 'is.ripe': 'Mûre', 'is.withered': 'Fanée', 'is.works': 'Prête dans {n} min', 'is.ready': 'Terminée', 'is.idle': 'Vide',
        none: 'Rien aujourd’hui', 'none.sub': 'Ni marché ni travail sur votre carte pour l’instant.', 'way.set': 'Marqué sur votre carte', 'way.no': 'Impossible de marquer la carte' },
    },
    open(ctx, params, fresh) {
      if (!fresh) return void pull(ctx);
      now.data = now.fault = null; now.text = '';
      now.api = ctx.push({ title: ctx.lang('app'), right: [{ icon: 'refresh', label: ctx.lang('refresh'), run: () => pull(ctx) }], body(el) {
        if (now.data) draw(ctx, now.data, el);
        else if (now.fault) el.append(K.empty('alert', ctx.why(now.fault), null, K.button(OS.say('again'), () => pull(ctx), { icon: 'refresh' })));
        else el.append(K.skeleton(5));
      } });
      pull(ctx);
      ctx.every(15000, () => pull(ctx)); // prices move with what everybody sells
    },
    show(ctx) { pull(ctx); },
    close() { now.api = null; },
  });
}
