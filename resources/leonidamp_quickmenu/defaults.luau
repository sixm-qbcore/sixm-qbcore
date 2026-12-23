-- For a config.luau from an earlier version, which an update leaves as its owner made it: what has come since. A value
-- that is there always wins. Change config.luau, not this file.
for language, words in {
	en = { home = "My home", warrant = "Warrant for this home", homerescue = "Rescue in this home" },
	fr = { home = "Mon logement", warrant = "Mandat pour ce logement", homerescue = "Secours dans ce logement" },
} do
	local own = Config.text[language]
	for key, value in if own then words else {} do
		if own[key] == nil then own[key] = value end
	end
end
