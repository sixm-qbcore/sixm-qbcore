# leonidamp_casino

Use in-game currency only. Never link chips, stakes or prizes to real money.

Start `leonidamp_core` before `leonidamp_casino`. Add `leonidamp_society` for company management.
At the chip counter run `/place add casino_cage main`. Use the same command at each table with
`casino_roulette`, `casino_blackjack`, `casino_slots` or `casino_wheel`.

The server draws the results for shared European roulette, five-seat blackjack, slots and one free wheel spin per day.
Open the information panel to check the rules and odds. Configure the daily loss limit, reels, prizes, company and
English or French wording in `config.luau`. Restart the resource after changes.

The ledger lives in character metadata under `casino`. On restart the resource returns unsettled stakes
and retries outstanding winnings when the character loads. A full inventory keeps the prize at the cage.
Preserve this resource's store alongside character data when moving a company-owned casino.

Adapted from [XEL 1.0.0](https://github.com/xel-framework/xel/tree/717583a/resources/xel_casino)
under [LGPL-3.0-or-later](../../../third_party/rp/LICENSE) with the [GPL terms](../../../third_party/rp/LICENSE.GPL).
The LeonidaMP edition uses its own SDK, event names, atomic exchanges, focus handling and UI theme.
The bundled Barlow and Barlow Condensed fonts include their SIL Open Font License files under `ui/fonts`.
