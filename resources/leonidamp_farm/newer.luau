-- What config.luau and words.luau got after 0.4.2. An update leaves those two files as their owner has them, so what they
-- lack is filled in here, and nothing they have is touched. To change one of these, write it in config.luau or words.luau.

local settings = { crewCall = 15, spotRoom = 3.5 }

local words = {
	en = {
		joinCrewHelp = "With {names}. Leaves within {time}",
		crewOf = "Crew of {count}",
		getOut = "Not from a vehicle: get out first.",
		getIn = "That takes a vehicle: get in one first.",
		spotsTaken = "There is no room for the work vehicle: someone or something stands on every spot. Clear one and try again.",
		fields = { by = "Done on foot or in a vehicle" },
		options = { foot = "On foot", vehicle = "In a vehicle", both = "Either way" },
	},
	fr = {
		joinCrewHelp = "Avec {names}. Part d'ici {time}",
		crewOf = "Équipe de {count}",
		getOut = "Pas depuis un véhicule : descendez d'abord.",
		getIn = "Il faut un véhicule pour ça : montez d'abord.",
		spotsTaken = "Pas de place pour le véhicule de travail : quelqu'un ou quelque chose occupe chaque emplacement. Libérez-en un et réessayez.",
		fields = { by = "À faire à pied ou en véhicule" },
		options = { foot = "À pied", vehicle = "En véhicule", both = "L'un ou l'autre" },
	},
}

local function fill(have, more)
	for key, value in more do
		if have[key] == nil then
			have[key] = value
		elseif type(value) == "table" and type(have[key]) == "table" then
			fill(have[key], value)
		end
	end
end
fill(Config, settings)
for language, more in words do
	-- An owner may have taken a language out.
	if Config.text[language] then
		fill(Config.text[language], more)
	end
end
