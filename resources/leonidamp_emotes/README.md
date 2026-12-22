# leonidamp_emotes

Gestures for LeonidaMP servers: 1,982 of the game's own, in a menu or by name. Needs `leonidamp_core`.
Their names come from a public list: some 390 were tried in the game.

`/emotes` opens the menu, `/e dance_rock_high` plays one, `x` or walking ends it.

## Exports

`call("leonidamp_emotes", "currentGesture", source)` on the server gives the id of the gesture that player does now, as typed after
`/e`, or nil. Hands up is `handsup`. It only reads.

The server notes a gesture when it sends it, and forgets it when the player stops it, starts another, goes more than 2.5 metres
away, sits in a vehicle, is cuffed, goes down, leaves, or when a gesture that is done once has had its time. The player's game says
when a clip ends (`leonidamp_emotes:over`), which can only end their own latest one. What the server can't see: a changed game
that never says so while the player stands still.

## Settings

Settings are in `config.luau`, the list in `emotes.luau`.
## Changes since 0.4.2

Nothing to do for you: `config.luau` has no new setting.

- New export `currentGesture`. Backpacks and heists use it for hands up.
- The stop key raises no error in a game too old to say whether a gesture still plays.

[Documentation](../../../third_party/rp/docs/addons/xel_emotes.md)
