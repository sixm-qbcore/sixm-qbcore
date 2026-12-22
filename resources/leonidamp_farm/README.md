# leonidamp_farm

Jobs that staff make in the game, step by step, without a file or a restart: rounds of parcels, pizzas, a mine, the water
company, baggage handling, or one of your own. Crews, levels, a work vehicle with a deposit, clothes. Needs `leonidamp_core`, and
LeonidaMP build 193.

`/farm` for staff: new job, a template, place its points while walking, switch it on. `/work` for players: the round one is
in, and ending it.

A step says how one is there to do it: on foot, in a vehicle, or either way (Which points, how often). By default "go somewhere" takes
both and everything else is done on foot, as before. Jobs exported before this setting, or without it, import as they were.

The work vehicle comes out only on a spot with nobody and no vehicle within `spotRoom` metres. With none free the round doesn't
start, no deposit is kept, and a crew stays together to try again. The server knows shared vehicles only, not those of the
game's own street that it was never told of.

Who starts a crew calls only those within `crewCall` metres who may join. Open menus of that job follow as a crew forms, grows or goes.

Points less than half a metre apart share one mark, and none is drawn where the place of a job on the map has its own. Places of
other resources (a bank, a shop) can have a second mark beside them: `leonidamp_core` doesn't say which of its places are marked.

Settings are in `config.luau`, every text in `words.luau`, the templates in `templates.luau`.
## Changes since 0.4.2

An update leaves your `config.luau` and `words.luau` alone. New settings and texts they lack come from `newer.luau`. To change one, write
it in your own file; don't edit `newer.luau`.

- A step can be done on foot, in a vehicle, or either way. Jobs you have already work as before.
- The work vehicle comes out only on a free spot, checked before the deposit. Whoever starts the round is not in the way; the rest of
  the crew is. New setting `spotRoom`, 3.5 metres: put it lower if your spots are close together.
- Only those who can join are called to a crew. New setting `crewCall`, 15 metres. Open menus follow the crew.
- The texts `crewHelp` and `crewCall` can now have `{key}`, `{name}` and `{time}`. Yours stay as they are.
- Points close together share one mark on the ground.

[Documentation](../../../third_party/rp/docs/addons/xel_farm.md)
