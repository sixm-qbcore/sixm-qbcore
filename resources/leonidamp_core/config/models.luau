-- The styles a new character can choose from. `model` is the 64-bit hash of one of the
-- game's wardrobe kits: a style of clothes that many different people wear (each of its
-- looks, a preset, is a whole person). `id` is what is remembered in forms, `label` what
-- players read.
-- The hashes come from Kerosene's list (github.com/ACDevkit/Kerosene, MIT licence).
-- More can be found with the F3 menu of the platform, or in its peds.txt.

Config.models = {
	m = {
		{ id = "face", label = "Your own face", model = "f696e2e66386f821", made = true }, -- leonidamp_character makes it, right after
		{ id = "casual", label = "Casual", model = "1daa0fb76a94fc2c" },
		{ id = "city", label = "City", model = "13bb5f7616899f6d" },
		{ id = "cuban", label = "Guayabera", model = "66ec502f0bddff4b" },
		{ id = "streetwear", label = "Streetwear", model = "2d0764b63ae0cb7e" },
		{ id = "hiphop", label = "Hip-hop", model = "cb497456903293de" },
		{ id = "skater", label = "Skater", model = "f1b508c8730603af" },
		{ id = "arty", label = "Arty", model = "68c7e4e2f56ce1fc" },
		{ id = "business", label = "Business", model = "37e46824de0001a9" },
		{ id = "elegant", label = "Elegant", model = "f383e91505db5484" },
		{ id = "club", label = "Country club", model = "667ac671eed6c152" },
		{ id = "night", label = "Night out", model = "f404154f7cfdecae" },
		{ id = "sport", label = "Sport", model = "4554dd7544d4916d" },
		{ id = "biker", label = "Biker", model = "3276f5c8fe1c1571" },
		{ id = "country", label = "Country", model = "54f0eec696d2072b" },
		{ id = "fisher", label = "Fishing", model = "cb89fe8d3efff135" },
		{ id = "retired", label = "Retired", model = "ba0d6adb776db4e3" },
		{ id = "own", label = "Your own clothes", model = "fbf1dae41545b75d" }, -- the one leonidamp_clothing can dress
	},
	f = {
		{ id = "face", label = "Your own face", model = "f78bb15d0a04c78b", made = true }, -- leonidamp_character makes it, right after
		{ id = "casual", label = "Casual", model = "2bca866ce8670f3e" },
		{ id = "city", label = "City", model = "359c45c3dc9c9e9c" },
		{ id = "cuban", label = "Summer", model = "a2ba3ccb97f41210" },
		{ id = "local", label = "Local", model = "3d4b2fc9141785f8" },
		{ id = "hiphop", label = "Hip-hop", model = "f019a3a9eab9c7a6" },
		{ id = "bohemian", label = "Bohemian", model = "7745fe6aa9b161a9" },
		{ id = "business", label = "Business", model = "05fe32fb3876d61d" },
		{ id = "elegant", label = "Elegant", model = "14025792e77e3cf0" },
		{ id = "club", label = "Country club", model = "33306c8f7a86f8f4" },
		{ id = "night", label = "Night out", model = "2f494440329fbce4" },
		{ id = "sport", label = "Sport", model = "71458d0b04b43be6" },
		{ id = "biker", label = "Biker", model = "18d8649a7495b197" },
		{ id = "country", label = "Country", model = "fb806f134509460b" },
		{ id = "fisher", label = "Fishing", model = "acbc61bd43e88850" },
		{ id = "hiker", label = "Outdoors", model = "dd02db0f61e4bb6f" },
		{ id = "artist", label = "Gallery", model = "2ae01ab3bd591774" },
		{ id = "own", label = "Your own clothes", model = "6b13b6b43f959856" }, -- the one leonidamp_clothing can dress
	},
}
