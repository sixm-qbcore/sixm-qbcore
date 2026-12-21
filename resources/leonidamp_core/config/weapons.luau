-- The weapons the platform can put in a player's hand, by the name items use.
-- The list is the platform's (its `weapons` resource must be running); a hash
-- that isn't on it is refused by players' games. `lethal` ones are what
-- Config.weapons.enforce watches.

Config.weaponHashes = {
	rifle = { hash = "13a8dc79", lethal = true },
	pistol = { hash = "362c337e", lethal = true },
	bat = { hash = "29e48687", lethal = true },
	["golf-club"] = { hash = "0208ac5f", lethal = true },
	sledgehammer = { hash = "027df103", lethal = true },
	machete = { hash = "ed6e6008", lethal = true },
	["hunting-knife"] = { hash = "6b992eee", lethal = true },
	crowbar = { hash = "d39bacd9", lethal = true },
	molotov = { hash = "517ab3f0", lethal = true, thrown = true },
	["sticky-bomb"] = { hash = "25eae03c", lethal = true, thrown = true },
	["frag-grenade"] = { hash = "c24e18bf", lethal = true, thrown = true },
	["flash-grenade"] = { hash = "82ace2d4", thrown = true },
	flashlight = { hash = "eba4bbde" },
	binoculars = { hash = "9b1c613c" },
	["fishing-rod"] = { hash = "ccca787d" },
}
