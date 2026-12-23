-- Both sides. What can be put in a home, by rooms, with prices. Of "homes interior".
--
-- The models are the game's own, by names from Kerosene's list of objects (https://github.com/ACDevkit/Kerosene, commit
-- b7c889337af42b31fd467815cd65faa8f42b17cd, data/objects.txt, MIT licence: LICENSE-objects.txt). A model's number is the hash of its
-- name; residence_catalogue.test.mjs works out each one again. The rooms, prices and words are ours.
-- NOT CHECKED IN THE GAME: how each looks, its size, where its own zero point is, and where its lamp shines. Only the
-- name says what it is. Staff try them with /furniture, rate them, set how high they stand, and take bad ones out.

if SERVER then
	Config.interior = {
		placed = 80, -- pieces standing in one home, at most
		stored = 40, -- and in its store
		-- Homes whose main doors are this near each other share a limit. A game shows 400 objects at once, those of maps and
		-- of other resources included, so keep the limit below that.
		street = { radius = 80, limit = 300 },
		points = 12, -- free light points in one home, of those pieces
		doorway = 0.8, -- metres around a door of the home that stay free, so that nobody is shut in
		parts = 120, -- things of the game itself that may be cleared away in one home
		around = 4, -- metres around the player that "clear the room" takes in
		reach = 14, -- metres between a player and what they put down or change
		gap = 0.3, -- metres between two pieces of the same model
		sellShare = 0.6, -- of what was paid, when a piece is sold
		undo = 20, -- steps that can be taken back, until the player leaves the home
		lamps = true, -- false: no lamp shines. The light is drawn in each player's own game
		-- What a player's game shows. More costs frames.
		show = 35, -- metres from a home at which its furniture appears
		most = 300, -- pieces in one game, the nearest homes first
		lights = 24, -- lamps that shine in one game, the nearest first
		biggest = 4.5, -- metres: a bigger part of the game counts as the building and is never cleared away
	}
end

Catalogue = {
	rooms = { "living", "bedroom", "kitchen", "dining", "bath", "study", "fun", "lights", "decor", "garden" },
	list = {}, -- in the order below
	items = {}, -- by id
	TONES = { { 255, 176, 96 }, { 255, 224, 184 }, { 200, 222, 255 } }, -- warm, neutral, cool
	LEVELS = { 1.5, 3, 6 }, -- how strong a lamp shines
	RANGE = 7, -- metres
	-- How far from a lamp's own zero point the light is, by its kind.
	BULB = { floor = 1.5, table = 0.35, ceiling = -0.4, wall = 0.1, point = 0 },
}

local room
-- id: stays the same for ever, homes are saved with it. on: "wall" or "ceiling" when it doesn't stand on something.
-- bench: what one can make at it, where leonidamp_craftbench runs: "kitchen", "workshop" or "sewing".
local function add(id: string, name: string, model: string, price: number, en: string, fr: string, more: { lamp: string?, on: string?, bench: string? }?)
	local item = { id = id, room = room, name = name, model = "0x" .. model, price = price, lamp = more and more.lamp, on = more and more.on, bench = more and more.bench }
	Catalogue.items[id] = item
	table.insert(Catalogue.list, item)
	Homes.addText("en", { ["deco_item_" .. id] = en })
	Homes.addText("fr", { ["deco_item_" .. id] = fr })
end

room = "living"
add("sofa_a", "prop_am_sofa_01a_3s", "2c89e0d0dc2be180", 900, "Sofa A, three seats", "Canapé A, trois places")
add("sofa_b", "prop_am_sofa_05a_3s", "a8d1b710ca87731c", 1100, "Sofa B, three seats", "Canapé B, trois places")
add("sofa_c", "prop_am_sofa_33a_3s", "122a257dd8c60735", 1450, "Sofa C, three seats", "Canapé C, trois places")
add("sofa_c1", "prop_am_sofa_33a_1s", "842691fe8d550cb3", 620, "Armchair C", "Fauteuil C")
add("sofa_d", "prop_am_sofa_34a_2s", "5b388bd073d9a3fe", 980, "Sofa D, two seats", "Canapé D, deux places")
add("sofa_d1", "prop_am_sofa_34a_1s", "d5d071b3c3db472a", 560, "Armchair D", "Fauteuil D")
add("sofa_corner", "prop_am_sofa_corner_02a", "b56846a3e8d2343c", 1900, "Corner sofa", "Canapé d'angle")
add("armchair_a", "prop_am_chair_arm_06a", "9c2e38a9f2e314aa", 380, "Armchair A", "Fauteuil A")
add("armchair_b", "prop_am_chair_arm_14a", "4a6683d2723c3106", 420, "Armchair B", "Fauteuil B")
add("rocking_chair", "prop_am_chair_rocking_01a", "f1ac07579f54a213", 310, "Rocking chair", "Fauteuil à bascule")
add("coffee_table_a", "prop_am_table_coffee_01a", "f46acb8db271cb9a", 180, "Coffee table A", "Table basse A")
add("coffee_table_b", "prop_am_table_coffee_05a", "658b522dbbe14da7", 240, "Coffee table B", "Table basse B")
add("coffee_table_c", "prop_am_table_coffee_12a", "818f9ad2e24790d2", 320, "Coffee table C", "Table basse C")
add("side_table_a", "prop_am_table_side_11a", "e88c7fc84da41c8e", 90, "Side table A", "Table d'appoint A")
add("side_table_b", "prop_am_table_side_small_04a", "dfbfafdde825d38a", 75, "Side table B", "Table d'appoint B")
add("console_table", "prop_am_table_console_02a", "aa7035ffcbc8862b", 260, "Console table", "Table console")
add("tv_a", "prop_am_tv_03a", "43b64b295d4236e7", 650, "Television A", "Téléviseur A")
add("tv_b", "prop_am_tv_05a", "ee565d7a35a64654", 1200, "Television B", "Téléviseur B")
add("speaker_a", "prop_am_speaker_01a", "f77aadbd2c6b1792", 280, "Speaker A", "Enceinte A")
add("speaker_b", "prop_am_speaker_04a", "35cc79c902245b34", 340, "Speaker B", "Enceinte B")
add("bookshelf_a", "prop_am_shelf_book_01a", "44cd11c32a22b5d6", 330, "Bookshelf A", "Bibliothèque A")
add("bookshelf_b", "prop_am_shelf_book_02a", "dc412d3912580de9", 390, "Bookshelf B", "Bibliothèque B")

room = "bedroom"
add("bed_queen", "prop_am_bed_queen_01a", "fa542a80ac73d13e", 1300, "Double bed", "Lit double")
add("mattress", "prop_am_mattress_double_02a", "a115d101aefaf5ea", 350, "Double mattress", "Matelas double")
add("dressing_table", "prop_am_table_dressing_01a", "7ff59db5d3fb16d6", 420, "Dressing table", "Coiffeuse")
add("drawers_a", "prop_am_cabinet_drawers_01a", "4f2df5cdba0481b9", 290, "Chest of drawers A", "Commode A")
add("drawers_b", "prop_am_cabinet_drawers_04a", "65caa176f2c09b07", 340, "Chest of drawers B", "Commode B")
add("coat_rack", "prop_am_coatrack_01a", "bcf1ec5c55b3cf91", 85, "Coat rack", "Portemanteau")
add("cushion_a", "prop_am_cushion_02a", "5ad98802ae77bc8a", 35, "Cushion A", "Coussin A")
add("cushion_b", "prop_am_cushion_04a", "91735a85f65ea26a", 35, "Cushion B", "Coussin B")

room = "kitchen"
add("fridge_a", "prop_am_fridge_01a", "4ab6e467100191dc", 900, "Fridge A", "Réfrigérateur A")
add("fridge_b", "prop_am_fridge_02a", "132342c7eeb5d4e3", 1250, "Fridge B", "Réfrigérateur B")
add("fridge_small", "prop_am_fridge_half_01a", "ee64da95fb64ddb0", 380, "Small fridge", "Petit réfrigérateur")
add("microwave", "prop_am_microwave_01a", "532b410d06463303", 140, "Microwave", "Micro-ondes")
add("coffee_machine", "prop_am_coffee_machine_02a", "740fe46591b6624a", 220, "Coffee machine", "Machine à café")
add("kettle", "prop_am_kettle_01a", "9f24e6ccc0c78c2e", 40, "Kettle", "Bouilloire")
add("sandwich_grill", "prop_am_grill_sandwich_01a", "997d11eb295120ec", 60, "Sandwich grill", "Appareil à croque-monsieur")
add("storage_cabinet", "prop_am_storage_cabinet_01a", "ad99d089a754fb72", 310, "Storage cabinet", "Armoire de rangement")

add("kitchen_counter", "prop_am_counter_cafe_02a", "a765c85bc1d19c81", 850, "Kitchen counter", "Plan de cuisine", { bench = "kitchen" })
room = "dining"
add("dining_table_a", "prop_am_table_dining_02a", "1997a027348d34b3", 480, "Dining table A", "Table à manger A")
add("dining_table_b", "prop_am_table_dining_04a", "e1d571004501dc63", 560, "Dining table B", "Table à manger B")
add("dining_table_c", "prop_am_table_dining_09a", "9cd7c950357a5f27", 690, "Dining table C", "Table à manger C")
add("chair_wood_a", "prop_am_chair_wood_01a", "955fb19af4a21edb", 80, "Wooden chair A", "Chaise en bois A")
add("chair_wood_b", "prop_am_chair_wood_04a", "f543c0376ca45b6f", 95, "Wooden chair B", "Chaise en bois B")
add("chair_modern_a", "prop_am_chair_modern_01a", "83c27e761d543041", 130, "Modern chair A", "Chaise moderne A")
add("chair_modern_b", "prop_am_chair_modern_05a", "1882ba4b353f75d6", 150, "Modern chair B", "Chaise moderne B")
add("stool_a", "prop_am_chair_stool_01a", "d751a2bcf06cafca", 60, "Stool A", "Tabouret A")
add("stool_b", "prop_am_chair_stool_08a", "655df4512e92c0a5", 75, "Stool B", "Tabouret B")

room = "bath"
add("washing_machine", "prop_am_washing_machine_02a", "1a80a219cdc43d92", 620, "Washing machine", "Lave-linge")
add("dryer", "prop_am_dryer_01a", "f55807fb3700ebb9", 580, "Dryer", "Sèche-linge")
add("bath_shelf", "prop_am_bathroom_shelving_01a", "40488bd8d43751ad", 140, "Bathroom shelves", "Étagère de salle de bains")
add("laundry_basket", "prop_am_washing_basket_01a", "128ee66af8f7f229", 25, "Laundry basket", "Panier à linge")
add("clothes_horse", "prop_am_clothes_horse_01a", "295098f533bcc519", 45, "Clothes horse", "Étendoir")

room = "study"
add("desk_a", "prop_am_desk_office_10a", "ea5365de0016b457", 420, "Desk A", "Bureau A")
add("desk_b", "prop_am_desk_office_12a", "aac43a02dbe9bfbb", 520, "Desk B", "Bureau B")
add("office_chair_a", "prop_am_chair_office_01a", "db92490e41755f81", 180, "Office chair A", "Chaise de bureau A")
add("office_chair_b", "prop_am_chair_office_06a", "55a70fa12f3d5690", 240, "Office chair B", "Chaise de bureau B")
add("filing_cabinet", "prop_am_cabinet_filing_02a", "4fc96c490907213e", 160, "Filing cabinet", "Classeur")
add("laptop", "prop_am_laptop_01a", "5541c19936a3746b", 750, "Laptop", "Ordinateur portable")
add("monitor", "prop_am_monitor_lcd_01a", "8143b75acba2f3e3", 230, "Monitor", "Écran")
add("globe", "prop_am_globe_01a", "acf39cf8b5381c6b", 70, "Globe", "Globe terrestre")

add("workbench_a", "prop_am_workbench_metal_01a", "40764742e8a06839", 600, "Workbench A", "Établi A", { bench = "workshop" })
add("workbench_b", "prop_am_workbench_wood_02a", "b09f4029c52d3313", 480, "Workbench B", "Établi B", { bench = "workshop" })
add("sewing_table", "prop_am_table_wood_05a", "381c6110c81431ed", 320, "Sewing table", "Table de couture", { bench = "sewing" })
room = "fun"
add("pool_table", "prop_am_pool_table_01a", "85d0327384c390fc", 2400, "Pool table", "Billard")
add("table_tennis", "prop_am_table_tennis_01a", "3770ecbb610e6414", 700, "Table tennis", "Table de ping-pong")
add("treadmill", "prop_am_gym_treadmill_01a", "8c70002e3fc3f2a3", 1600, "Treadmill", "Tapis de course")
add("weight_bench", "prop_am_weight_bench_01a", "b824137e01b61cbe", 450, "Weight bench", "Banc de musculation")
add("yoga_mat", "prop_am_yogamat_01a", "e6055791dc8dc162", 30, "Yoga mat", "Tapis de yoga")
add("electric_guitar", "prop_am_guitar_electric_01a", "05a8182419f36cc0", 480, "Electric guitar", "Guitare électrique")
add("keyboard_piano", "prop_am_piano_keyboard_02a", "37dcfca918e86e77", 650, "Keyboard", "Clavier")

room = "lights"
add("floor_lamp_a", "prop_am_light_floor_lamp_01a", "f5da1b2eefb04c09", 150, "Floor lamp A", "Lampadaire A", { lamp = "floor" })
add("floor_lamp_b", "prop_am_light_floor_arc_01a", "12513359a5683fcc", 260, "Arc lamp", "Lampe arc", { lamp = "floor" })
add("floor_lamp_c", "prop_am_light_floor_torchiere_05a", "aea7c268112dde08", 210, "Uplighter", "Lampadaire à vasque", { lamp = "floor" })
add("table_lamp_a", "prop_am_light_table_urn_02a", "996aa08ba1be770b", 90, "Table lamp A", "Lampe de table A", { lamp = "table" })
add("table_lamp_b", "prop_am_light_table_cylinder_02a", "fc2bb89a113aa7ae", 85, "Table lamp B", "Lampe de table B", { lamp = "table" })
add("desk_lamp", "prop_am_light_table_task_02a", "12faed4a197ceb10", 70, "Desk lamp", "Lampe de bureau", { lamp = "table" })
add("salt_lamp", "prop_am_lamp_salt_01a", "8e6ca30d6a61f690", 45, "Salt lamp", "Lampe de sel", { lamp = "table" })
add("ceiling_lamp_a", "prop_am_light_pendant_drum_07a", "a4c7282b786554df", 190, "Pendant lamp A", "Suspension A", { lamp = "ceiling", on = "ceiling" })
add("ceiling_lamp_b", "prop_am_light_pendant_bowl_01a", "a3b2cf9ed10e72b4", 170, "Pendant lamp B", "Suspension B", { lamp = "ceiling", on = "ceiling" })
add("wall_lamp", "prop_am_light_sconce_shade_05a", "2b442c3019a5191c", 110, "Wall lamp", "Applique", { lamp = "wall", on = "wall" })

-- A light without a model, for the lamps that are part of the house.
do
	local point = { id = "light_point", room = "lights", price = 40, lamp = "point" }
	Catalogue.items.light_point = point
	table.insert(Catalogue.list, point)
	Homes.addText("en", { deco_item_light_point = "Light point" })
	Homes.addText("fr", { deco_item_light_point = "Point lumineux" })
end

room = "decor"
add("grandfather_clock", "prop_am_clock_grandfather_01a", "1010e9db870a051c", 1500, "Grandfather clock", "Horloge comtoise")
add("wall_clock", "prop_am_clock_wall_01a", "b4ad81ba5875c0a5", 60, "Wall clock", "Horloge murale", { on = "wall" })
add("wall_art_a", "prop_am_house_wallart_03a", "28b5a7739d90b63f", 120, "Wall art A", "Décoration murale A", { on = "wall" })
add("wall_art_b", "prop_am_house_wallart_07c", "12bc439bfb302336", 140, "Wall art B", "Décoration murale B", { on = "wall" })
add("wall_art_c", "prop_am_house_wallart_15a", "c08599d342fdd027", 180, "Wall art C", "Décoration murale C", { on = "wall" })
add("sculpture", "prop_am_art_sculpture_01a", "73d36601f1e0066b", 900, "Sculpture", "Sculpture")
add("vase_a", "prop_am_vase_01a", "9e468ccda0b2b5e1", 55, "Vase A", "Vase A")
add("vase_b", "prop_am_vase_06a", "7e48b06285e4cdd0", 65, "Vase B", "Vase B")
add("figurine", "prop_am_orn_figurine_01a", "a288625db4ff9c51", 40, "Figurine", "Figurine")
add("candles", "prop_am_candles_01a", "8143d925cec3fcbf", 25, "Candles", "Bougies")
add("dog_bed", "prop_am_dog_bed_01a", "791cd8be171477ca", 60, "Dog bed", "Panier pour chien")
add("standing_fan", "prop_am_fan_stand_01a", "78b7d6d33d0825b1", 75, "Standing fan", "Ventilateur sur pied")

room = "garden"
add("garden_bench", "prop_am_bench_garden_01a", "81da3c3ede4de7bb", 220, "Garden bench", "Banc de jardin")
add("patio_table", "prop_am_table_metalpatio_01a", "d30f3b18f0ce53e6", 190, "Patio table", "Table de terrasse")
add("patio_chair", "prop_am_chair_metalpatio_01a", "271b398fc532097b", 85, "Patio chair", "Chaise de terrasse")
add("wicker_chair", "prop_am_chair_wicker_01a", "2aa6ee9a1460ca3f", 120, "Wicker chair", "Chaise en osier")
add("picnic_table", "prop_am_table_picnic_01a", "6665072dfd7b3d65", 260, "Picnic table", "Table de pique-nique")
add("fire_pit", "prop_am_firepit_03a", "50002d33a334500c", 320, "Fire pit", "Brasero")
add("barbecue", "prop_am_bbq_01a", "58fd5140111d2e7c", 380, "Barbecue", "Barbecue")
add("flower_pot", "prop_am_pot_roman_01a", "45076ff89161c284", 50, "Garden pot", "Pot de jardin")

-- Things somebody made at a bench (leonidamp_craftbench), which can stand in a home. No price: putting one up takes it out of the
-- pockets, taking it down gives it back. A bird house has no place here, as no name of a model is certain to be one.
Catalogue.made = {}
local function made(id: string, name: string, model: string, item: string, en: string, fr: string, lamp: string?)
	local one = { id = id, room = "made", name = name, model = "0x" .. model, price = 0, fromItem = item, lamp = lamp }
	Catalogue.items[id] = one
	table.insert(Catalogue.made, one)
	Homes.addText("en", { ["deco_item_" .. id] = en })
	Homes.addText("fr", { ["deco_item_" .. id] = fr })
end
made("made_lantern", "prop_am_lantern_01a", "b0af77b11406ca75", "craft_lantern", "Camp lantern", "Lanterne de camping", "table")

-- The game's own lamps, by the same list and hash: clearing a room leaves them hanging.
Catalogue.fixtures = {}
for model in ([[
02a79b33fb2c8eb3 034655a1a3b47b22 03a214f203759b5c 05720209ba9b199e 066e15c4ef8fb173 06757ecf107bb774 07e00cb3e6c99cfb
085760e272d29a2f 087b02c4f74a33f0 099366186991d01e 099b34dca523aa8f 0cd55e1ecd4699c8 1206bc33976f37c1 12513359a5683fcc
12faed4a197ceb10 131a0c76ef944304 1370111016f39512 141a5392f49c4ca4 145c781333b77b60 14b57d541341b758 14cf519858cc0cf8
14f9fca6617aae28 150e4f90cfd86c2e 15eef7fb4052e958 16169c216751ea9c 16f0dc241556fa19 1775a4bdbc88f594 1775b21fdf71d444
17e91b8fe14b223f 18ae11a8efc67022 1a082651503d37ca 1a81711601ab7757 1ae94180225c6a17 1b286656a38591e3 1b94df467d6acd62
1bc9bdef936ebcea 1c5f8c99fff91473 1c91e465089c42c3 1ce95e61e1744c0c 1df5cfeeabc10049 1e19e76ea05470ca 1f75de2f289c2aed
20031610a240ec53 2215a71cfc23e1c5 22eaf9c506c4afcd 238a6c9f75f899d2 24bd3604db511961 267ac3c2435b09ce 26d8850ce6461a06
29b861ed22aa97c7 29caae37353a9285 29ebc94781cc1a39 2a50b9e4366f248b 2b442c3019a5191c 2c855c24aeb18e09 2d36aa2cc79dd133
2d43288bb6157269 2d69a95d57d55465 2dabca6d89aa9336 2e315a5dfd0de83a 2f07f5fbc22339e2 2f431d581a8f20e4 300d3a9ea7e9718c
3106de9f454d264f 324ea5a55bc24694 32f8417c324603bc 32f9e414b49797ff 334d9d54856d7af6 33bda2c3000dc99b 34b03124686fefe5
365e6a1fc8813740 369e7837eb635147 39cbacba1c188ea6 3a51d434c31cc9bb 3b2b52b8ab50e9ad 3b31fafc467b882a 3b707e8c0aab8ef8
3d08de09c214409c 3e4ed5ea980f14e1 41434648a30ccb9d 43c0438e4b6e6dc9 45315d51619e9f59 4581d0e9e9fa3a23 4632c6a31035a4d8
464b17963ba27d49 46b2cbbe3353f37c 46b716e1af917ecf 47e39c3724ffa371 49b92dec0d067044 49de7d5d95396e61 4b3ea8bc115ba099
4bd2af3754385c88 4cdd2ca06d82aaf4 4d8acbf4aeb793cd 4eaad468e5e05a28 4f14bc74028b7323 515f2ba6da0ec77a 53cf79098618eaac
5423cd559683b23b 5887b55e1c8a4f70 593982b6edc62b97 593c69301aeb84fa 5a40b060c476a78b 5b83bc1a1cec744e 5c7946e8b3d9c4ab
5d6ae896f7e5dd33 5ded22cba147212f 5e064cc8847e2ac6 5ea4e1a659fcb27a 5f128739ae38acec 60787f27208dde8f 60b5b16ec59bbff8
6443fcebd718295e 64fdff5950d0fd83 656ef8415d83a04b 6579357c3601bce9 67d8f660a5159bdc 699c1185c1b9f3b2 6a52783818b97c6b
6bd392aeb5a11fa3 6d171bd3487a39fb 6e024ee137ad0389 6e03b044e77d27e1 7269c473a624b0a4 74073f7115ae1bdc 74223dd2ae5350df
74b5bb5cc84101b9 75d6613a2a6b9caf 76ba6406000c5d02 78255b6fbc108154 7a2e0cafac3cfd45 7c7b4bce1bcdaa38 7ccfa921c3023554
7d78709b8e753891 7dffb734c4da880c 7f9ad85540d6a4ab 805b0d7f1c9d951a 80efd758f79e4c20 8143d925cec3fcbf 8293b91ef11c47ef
832bbdb105f7261a 834ff76fe36a4c43 87b88eecd7fe2cdf 888b0e5d3c6f88d3 8aa6d7d242ed7b15 8b1373cd311744a1 8b7998f78d3e0091
8d54546501ae2fbb 8e236bd9445da06e 8e6ca30d6a61f690 92938795e44c5797 938dc423f5375268 93b8f52953337d53 9621d92e99fd76b8
96c3995e7d4e2bc6 9725e3ba2c3a5f78 98b788d3d6480b4b 996aa08ba1be770b 99e2b12928e95cb9 9bc03ef2eeeeeeda 9dcd65c0562a7ce8
9f1467019843250a 9fb2ede5dff11094 a0b2304e5d8e57f4 a0eb472bf6ccf3a2 a1b27350b89feb1d a2c62ec8deb03440 a3b2cf9ed10e72b4
a4447b8caf641e7e a46051301171b1d2 a4c7282b786554df a4ce1cc90a026f9e a523c688cd76431c a5f6dad5debd5461 a767cdd299ffddb7
a7ca9ac15d265a8b a936a3212ae3ef8a aaf37fb2b9551333 ac872f94676e0c78 adf3b644f2fdc410 ae6c316da24a9987 aea7c268112dde08
af2877be022386a5 b0af77b11406ca75 b0f4a54e9915497a b11b1480249af424 b3c86aecfc5c186e b402d87185d95e6a b404a202ee61dcf9
b5b5c02a92fa9379 b5c71bbec4358a90 b685999d493daf2e b6f2c27f3d7d76f7 b87de32824dfbbb5 b87f333ec5826b0c b8fc7400cd6bb97a
ba19103522916ae5 bbb139f8c637c1e1 bbdf81bfdc912bda bc8cbfb47d8b11ce bcaa60d7b62650d2 bcfd5d96431ae9ba bdfa206599150b38
be1ce1920654138a bf2ad3788ec950d0 bfa8f6033f6d89c0 bfd4b0cb3485caba c065c78da2a349da c087bac4af3d1ba5 c18494bd1d489f10
c2fa2fb3bc1bb7ae c45c8486793c62b2 c60432507cbf0128 c60c2de9a11d37aa c82710cb5115b6b8 c841039b83474b85 c938baca915b49b4
c9d23ddbb4b50263 ca4e0b0b3dd36e59 cacd2f0f64b6c1af ccd5a01ae4997a38 cd0fdd27012762e4 cd27bec762b206e8 d1266e60e389a79f
d16c3803ea45127b d1d755d5b1f9aac0 d35918b3bccd22b8 d5b22dd56d8e3e86 d8c2f6521a110001 db6699439ae1b6bb dca478e6d725bad2
dcf40ac4e6d5480e dd93a105e063822b e213820586e9bd1f e2441fa00b12736b e25808a59fcf14cd e27dd916d8498623 e516c4127e704948
e734934f52ec4df9 e8525d149c8e7dd1 e894b34630f35648 e8f06ee41f3b5dae e95143758ae1189b ea4fc1ea95d2ee19 eae7d37dfbe0448d
eb5561a007d5b159 ef6c1a20b6b01a5f efaf9b681f29a8d4 f16d42233df8044d f18451381e72ea6f f1e5a20a4ce5052a f36ff3bc44c71648
f46c8a0e6b060e4e f5cc9acb9a1243fa f5da1b2eefb04c09 f6bf8c01cf233a7c f6c8df8c5c4fbfb0 f6d4d96c57bf9004 fa7bb0ae1577819b
fb6f57e327e94ec2 fc1f8c99efeed85e fc2bb89a113aa7ae fc64d81d83718a4e fc6cdfd70af0f1aa fd7a6bd8436ad872 fdb9ab424ce73c99
fe7edd83b55b0046 fefc245dc082a6bb ffeb4da8e2629699
]]):gmatch("%x+") do Catalogue.fixtures["0x" .. model] = true end

-- How far `at` is from the inside of a home, on the ground: 0 within it. For who hears of its furniture.
function Catalogue.away(inside: any, at: any): number
	if Homes.isInside({ corners = inside.corners, bottom = -1, top = 1 }, { x = at.x, y = at.y, z = 0 }) then return 0 end
	local best, before = math.huge, inside.corners[#inside.corners]
	for _, c in inside.corners do
		local dx, dy = c.x - before.x, c.y - before.y
		local long = dx * dx + dy * dy
		local t = if long > 0 then math.clamp(((at.x - before.x) * dx + (at.y - before.y) * dy) / long, 0, 1) else 0
		best = math.min(best, math.sqrt((at.x - before.x - t * dx) ^ 2 + (at.y - before.y - t * dy) ^ 2))
		before = c
	end
	return best
end

-- A lamp's setting in one number: 100 when it is on, 10 for each tone, 1 for each level. nil: no such setting.
function Catalogue.light(code: any): (boolean?, number?, number?)
	if type(code) ~= "number" or code % 1 ~= 0 or code < 11 or code > 133 then return nil end
	local tone, level = code // 10 % 10, code % 10
	if tone < 1 or tone > #Catalogue.TONES or level < 1 or level > #Catalogue.LEVELS then return nil end
	return code >= 100, tone, level
end
