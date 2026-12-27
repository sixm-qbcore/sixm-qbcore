# LeonidaMP / RP resources

[Server packages](https://sixm.run/en/artifacts) · [Docs](https://sixm.run/en/docs) · [Showcase](https://sixm.run/en/scripts) · [Discord](https://discord.gg/qbcore)

## Install on a test server

1. Start a clean **build 10004** server with the LeonidaMP RP recipe. Use RP recipe [0.4.4](../artifacts/leonidamp-rp.json) with Launcher 1.2.0 and the matching client.
2. For an existing city, stop the server and back up both server and server-data. Test on a private copy. Replace only the server directory first.
3. Use the matching RP upgrade package and follow UPGRADE.md with Node.js 22.16 or later. The repository ZIP is a source reference. Copying over existing files can overwrite configuration or leave obsolete files behind.
4. Review all .new defaults. Keep the template and developer tools disabled in production.
5. Check resources with `resources --json`. Join through F8 and verify a returning character's balance, inventory and vehicle before reopening.

For optional Discord roles and admission, follow the [setup guide](../docs/discord-integration/quick-start.md) or [migrate from the old worker](../docs/discord-integration/migrate-from-worker.md).

## Credits and licensing

You can use, edit and share these resources under their [applicable licences and credits](../LICENSING.md). Original LeonidaMP promotional material requires visible credit and cannot be resold under the linked community licence.

## Directory

| Resource | Purpose | Dependencies |
| --- | --- | --- |
| [leonidamp_ads](./leonidamp_ads) | LeonidaMP ads: small ads in the chat, and a line for companies | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_arsenal](./leonidamp_arsenal) | LeonidaMP arsenal: every firearm as an item, and the rounds in them | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_backpacks](./leonidamp_backpacks) | LeonidaMP backpacks: bags with room of their own, worn, set down, handed over or taken | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_banking](./leonidamp_banking) | LeonidaMP banking: banks and cash machines | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_bills](./leonidamp_bills) | LeonidaMP bills: written by companies, paid now or later | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_bodycare](./leonidamp_bodycare) | LeonidaMP body care: wounds by body part, bleeding and treatment | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_bridge](./leonidamp_bridge) | LeonidaMP compatibility bridge | leonidamp_core, leonidamp_lib |
| [leonidamp_bug](./leonidamp_bug) | LeonidaMP bugs: what testers report and the errors of every script, in one list | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_carstorage](./leonidamp_carstorage) | LeonidaMP car storage: room in the rear and in the cabin that follows the papers of a vehicle | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_casino](./leonidamp_casino) | LeonidaMP casino: chips, roulette, blackjack, slot machines and a wheel of fortune | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_character](./leonidamp_character) | LeonidaMP character: a face, a body and clothes of one's own | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_chat](./leonidamp_chat) | LeonidaMP chat: speech to those nearby, actions, whispers and commands | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_clothing](./leonidamp_clothing) | LeonidaMP clothing: try clothes on, and buy them | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_core](./leonidamp_core) | LeonidaMP framework: characters, money, jobs, items, vehicles | weapons |
| [leonidamp_craftbench](./leonidamp_craftbench) | LeonidaMP craft benches: making and mending legal, everyday things from materials | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_delivery](./leonidamp_delivery) | LeonidaMP delivery: parcels to carry, for anyone | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_dice](./leonidamp_dice) | LeonidaMP dice: roll dice or toss a coin, seen by those nearby | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_discord](./leonidamp_discord) | Verified Discord identity, roles and admission | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_emotes](./leonidamp_emotes) | LeonidaMP emotes: a menu of gestures | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_farm](./leonidamp_farm) | LeonidaMP farm: jobs that staff make in the game, step by step | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_fishing](./leonidamp_fishing) | LeonidaMP fishing: catch fish, and sell them | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_fuel](./leonidamp_fuel) | LeonidaMP fuel: a tank for each owned vehicle, pumps and jerrycans | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_garage](./leonidamp_garage) | LeonidaMP garages: store vehicles, take them out, pay the impound | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_gatekeeper](./leonidamp_gatekeeper) | LeonidaMP gatekeeper: tells staff in the log what must not run beside LeonidaMP | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_greenhouse](./leonidamp_greenhouse) | LeonidaMP greenhouse: invented glowing contraband, crafting stations, peddlers and collectors | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_ground](./leonidamp_ground) | LeonidaMP ground objects for dropped items | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_heists](./leonidamp_heists) | LeonidaMP Heists: corner stores, pawnbrokers, jewellers and bank branches, decided on the server | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_hud](./leonidamp_hud) | SixM adaptive HUD and heading for LeonidaMP | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_id](./leonidamp_id) | LeonidaMP ID card: look at yours, show it to someone close | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_incidents](./leonidamp_incidents) | LeonidaMP Incident board: calls for the jobs on duty, on their map, one question at a time | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_jail](./leonidamp_jail) | LeonidaMP jail: sentences, served while connected | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_jobcenter](./leonidamp_jobcenter) | LeonidaMP job center: take a public job, or apply to the companies people run | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_jobs](./leonidamp_jobs) | LeonidaMP jobs: duty, police and ambulance work, dispatch | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_keys](./leonidamp_keys) | LeonidaMP keys: owned vehicles start only for those who have a key | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_landmarks](./leonidamp_landmarks) | LeonidaMP landmarks: the game's shops and petrol stations on the map, without its missions and houses | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_lib](./leonidamp_lib) | LeonidaMP shared utilities | leonidamp_core |
| [leonidamp_loading](./leonidamp_loading) | LeonidaMP loading screen: a logo, or a clip and a song, while joining | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_mechanic](./leonidamp_mechanic) | LeonidaMP mechanics: repair and customise the vehicle in the workshop, with a quote the client accepts | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_phone](./leonidamp_phone) | LeonidaOS, the phone: calls, messages, bank, homes, cars, jobs and the apps of the city | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_quickmenu](./leonidamp_quickmenu) | LeonidaMP quick menu: F5 for everybody, F6 for people at work | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_radio](./leonidamp_radio) | LeonidaMP radio: talk in writing with everyone on the same frequency | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_repair](./leonidamp_repair) | LeonidaMP repairs: repair kits, and work for mechanics | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_report](./leonidamp_report) | LeonidaMP reports: players ask the staff for help, the staff answers from a menu | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_residence](./leonidamp_residence) | LeonidaMP Homes: the game's own houses and flats, bought or rented, with keys, storage, wardrobe and garage | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_rope](./leonidamp_rope) | LeonidaMP rope: tie someone up, untie them, struggle free | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_school](./leonidamp_school) | LeonidaMP driving school: the theory test, and a driving test for cars, motorbikes and trucks | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_shops](./leonidamp_shops) | LeonidaMP shops: general stores, hardware, clinics, gun shops, dealerships | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_society](./leonidamp_society) | LeonidaMP companies: the boss's menu (money, staff, hiring) | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_spotlight](./leonidamp_spotlight) | LeonidaMP focus: hold a key, look at something, pick what to do with it | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_staff](./leonidamp_staff) | LeonidaMP Staff | Home, /staff or /ssm | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_taxi](./leonidamp_taxi) | LeonidaMP taxi: calls, a meter, and fares when nobody calls | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_template](./leonidamp_template) | LeonidaMP template: copy this folder to start a script | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_testlab](./leonidamp_testlab) | LeonidaMP Test lab: sample trials for the workbench, to copy into your own resource | leonidamp_core, leonidamp_lib, leonidamp_bridge |
| [leonidamp_workbench](./leonidamp_workbench) | LeonidaMP Workbench: resources, errors, restarts, measurements and trials for the server's developers | leonidamp_core, leonidamp_lib, leonidamp_bridge |
