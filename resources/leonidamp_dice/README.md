# LeonidaMP Dice pilot

Based on [XEL](https://github.com/xel-framework/xel). The existing SDK, settings and language strings remain in use. Keep the RP license and notices with the package.

The server registers /roll and /coin via the existing SDK. It retains the shared throw cooldown and character checks. The server chooses the result. The default audience includes the actor and active characters in the same zone within 20 metres.

## Resource boundary

- leonidamp_lib exports format(pattern, fields) and boundedPair(raw, separator, maxCount, maxSides). The latter returns false on invalid notation.
- leonidamp_bridge exports audience(source, radius). It reads character IDs from leonidamp_core.getSources and checks live server positions. It owns no database or identity data.
- leonidamp_dice owns random draws, server chat delivery and command settings. This first adapter does not replace the SDK, database or economy.

Install the three folders together and restart in dependency order. Keep the old dice folder outside the active resources directory for rollback. To revert this pilot, restore that folder and remove the two new resources if no other add-on needs them.

## Regression test

Run packaging/tests/leonidamp_dice.mjs with Node and luau-web 1.5.1. Pass the previous server.luau path as the first argument for a deterministic trace comparison. This harness substitutes the game and resource transports.

For a live check, use two non-production characters. Stand in the same zone inside 20 m, run /roll 2d6, then /coin immediately and after two seconds. Confirm both see the same result, only the sender gets the cooldown warning, and a player beyond 20 m sees no result. Also test /roll 11d6 and a cuffed character.
