# leonidamp_character

The screen where a player makes their own face, body and clothes. Needs `leonidamp_core`. A new character who picks "Your own face"
starts there. `/face [player]` opens it for staff of the group `admin`.

`config.luau`, then `restart leonidamp_character`: `onCreate` (new characters start there), `everyone` (every player makes a face of
their own; those with a ready-made look are asked once, the next time they play), `drop` (pieces nobody may choose) and the texts.

## Changes since 0.4.2

An update leaves your `config.luau` alone.

- New setting `everyone`, off unless you write `everyone = true`. The page for a new character still offers the ready-made looks.
