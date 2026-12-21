Config = {}

-- The object each item is on the ground, by the name of the item: its model's number, 16 hex digits. Items that aren't
-- here are in a box, and so is a pile of different things. The numbers are the game's own for the names in Kerosene's list
-- of objects (github.com/ACDevkit/Kerosene, MIT licence); the first six are those leonidamp_core puts in a hand.
Config.models = {
	bread = 'c91b46cee1fe87a7', -- a bun
	sandwich = '480e29e97a70e849',
	burger = 'b1878daf5ddee55a',
	water = 'cd3cde49d1a9d19c', -- a small bottle
	cola = 'ff69f88bfce45d50', -- a can
	coffee = '47b99392bac2290f',
	orange = 'a8d6fddbece70c9f',
	phone = '27ff07a669b198f4',
	idcard = 'baaa505d66034fd3', -- a wallet
	lighter = '3e4ed5ea980f14e1',
	radio = '811a343152ca7caf',
	lockpick = 'bf962190a070f745', -- a screwdriver
	rope = '6df4fcdbfa3ccdf8',
	bandage = '0298ae816e747562', -- a small first aid kit
	medkit = 'dd14e556aeeea79f',
	defib = '652770ec2dc070ce',
	repairkit = '8dfaab9cee48f691', -- a toolbox
	handcuffs = '5c0492435044971c',
	evidencebag = 'c4214c473f25539a',
	scrap = '413a01416e977d27', -- a wheel rim
	weed = 'b044a4e8456d5a52',
	coke = 'a1360bd78b054a34',
	goldwatch = '5f99f9e7ed86c391',
	pistol = '1253c31c1605636a', -- in its case
	rifle = '901409d8ee363c81', -- in its case
	sledgehammer = '9c4d0af149809a5d',
	knife = '873f824a6d88773b',
	crowbar = '3277b214739c9f68',
	molotov = 'fa6fa270da4acc03', -- a bottle
	flashlight = '2c855c24aeb18e09',
	jerrycan = '551b82612392c67e',
	flyer = '6677c01e5ed50e0c',
}

-- The boxes. More than one, because two of the same can't stand right beside each other.
Config.boxes = { '12e9374fbe172f78', '4c04e5ce026355be', 'a96a198da252988f' }

-- Where someone stands is measured at their waist: the ground is this much lower, in metres.
Config.down = 0.92
Config.frozen = false -- true: nothing moves it. false: it falls to the ground, and can be kicked
Config.solid = true -- false: people and cars go through it
Config.distance = 60 -- metres from which it is seen
