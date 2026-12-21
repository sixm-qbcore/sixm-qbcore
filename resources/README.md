# LeonidaMP / RP resources

[Server packages](https://sixm.run/en/artifacts) · [Docs](https://sixm.run/en/docs) · [Showcase](https://sixm.run/en/scripts) · [Discord](https://discord.gg/qbcore)

## Install on a test server

1. Deploy the LeonidaMP RP recipe with a fresh server-data directory.
2. Stop the server. Back up the entire data directory before replacing existing files.
3. Copy the 39 `leonidamp_*` folders directly into `server-data/resources/`. Keep the stock `weapons` dependency enabled. Check for `resources/leonidamp_core/resource.toml`.
4. Preserve your server.toml, licence, identities and databases. Merge custom configuration separately. Leave the template disabled.
5. Start the server and run `resources --json` in the console. Check dependencies and join through F8 to test character selection, inventory and chat.

## Credits and licensing

Based on [XEL](https://github.com/xel-framework/xel), adapted for LeonidaMP. See [source notices](NOTICE.md) and [LGPL-3.0-or-later](LICENSE). The [Staff panel](leonidamp_staff/NOTICE.txt) and [core Staff bridge](leonidamp_core/server/staff_panel.luau) use [AGPL-3.0-or-later](leonidamp_staff/LICENSE.txt). Retain bundled asset licences and notices.

## Directory

| Resource | Purpose | Dependencies |
| --- | --- | --- |
| [leonidamp_ads](./leonidamp_ads) | LeonidaMP ads: small ads in the chat, and a line for companies | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_banking](./leonidamp_banking) | LeonidaMP banking: banks and cash machines | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_bills](./leonidamp_bills) | LeonidaMP bills: written by companies, paid now or later | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_bridge](./leonidamp_bridge) | LeonidaMP compatibility bridge | leonidamp_core, leonidamp_lib |
| [leonidamp_bug](./leonidamp_bug) | LeonidaMP bugs: what testers report and the errors of every script, in one list | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_casino](./leonidamp_casino) | LeonidaMP casino: chips, roulette, blackjack, slot machines and a wheel of fortune | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_character](./leonidamp_character) | LeonidaMP character: a face, a body and clothes of one's own | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_chat](./leonidamp_chat) | LeonidaMP chat: speech to those nearby, actions, whispers and commands | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_clothing](./leonidamp_clothing) | LeonidaMP clothing: try clothes on, and buy them | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_core](./leonidamp_core) | LeonidaMP framework: characters, money, jobs, items, vehicles | weapons |
| [leonidamp_delivery](./leonidamp_delivery) | LeonidaMP delivery: parcels to carry, for anyone | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_dice](./leonidamp_dice) | LeonidaMP dice: roll dice or toss a coin, seen by those nearby | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_emotes](./leonidamp_emotes) | LeonidaMP emotes: a menu of gestures | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_farm](./leonidamp_farm) | LeonidaMP farm: jobs that staff make in the game, step by step | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_fishing](./leonidamp_fishing) | LeonidaMP fishing: catch fish, and sell them | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_fuel](./leonidamp_fuel) | LeonidaMP fuel: a tank for each owned vehicle, pumps and jerrycans | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_garage](./leonidamp_garage) | LeonidaMP garages: store vehicles, take them out, pay the impound | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_ground](./leonidamp_ground) | LeonidaMP ground objects for dropped items | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_hud](./leonidamp_hud) | SixM adaptive HUD and heading for LeonidaMP | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_id](./leonidamp_id) | LeonidaMP ID card: look at yours, show it to someone close | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_jail](./leonidamp_jail) | LeonidaMP jail: sentences, served while connected | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_jobcenter](./leonidamp_jobcenter) | LeonidaMP job center: take a public job, or apply to the companies people run | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_jobs](./leonidamp_jobs) | LeonidaMP jobs: duty, police and ambulance work, dispatch | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_keys](./leonidamp_keys) | LeonidaMP keys: owned vehicles start only for those who have a key | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_landmarks](./leonidamp_landmarks) | LeonidaMP landmarks: the game's shops and petrol stations on the map, without its missions and houses | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_lib](./leonidamp_lib) | LeonidaMP shared utilities | leonidamp_core |
| [leonidamp_loading](./leonidamp_loading) | LeonidaMP loading screen: a logo, or a clip and a song, while joining | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_mechanic](./leonidamp_mechanic) | LeonidaMP mechanics: repair and customise the vehicle in the workshop, with a quote the client accepts | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_phone](./leonidamp_phone) | LeonidaMP phone: messages, contacts, location sharing and wallet | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_radio](./leonidamp_radio) | LeonidaMP radio: talk in writing with everyone on the same frequency | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_repair](./leonidamp_repair) | LeonidaMP repairs: repair kits, and work for mechanics | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_report](./leonidamp_report) | LeonidaMP reports: players ask the staff for help, the staff answers from a menu | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_rope](./leonidamp_rope) | LeonidaMP rope: tie someone up, untie them, struggle free | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_school](./leonidamp_school) | LeonidaMP driving school: the theory test, and a driving test for cars, motorbikes and trucks | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_shops](./leonidamp_shops) | LeonidaMP shops: general stores, hardware, clinics, gun shops, dealerships | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_society](./leonidamp_society) | LeonidaMP companies: the boss's menu (money, staff, hiring) | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_staff](./leonidamp_staff) | LeonidaMP Staff / Home, /staff or /ssm | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_taxi](./leonidamp_taxi) | LeonidaMP taxi: calls, a meter, and fares when nobody calls | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_template](./leonidamp_template) | LeonidaMP template: copy this folder to start a script | leonidamp_core, leonidamp_lib, leonidamp_bridge |
