-- Gestures for work, by a short name: {dictionary, clip, words}. {sex} becomes male or female. A step may also name one of
-- leonidamp_core's (config/anims.luau), or any clip of the game as "dictionary:clip". /emotes shows many: their names for the
-- game are in leonidamp_emotes/emotes.luau.

-- Most were made for men only: everyone plays those.
local function scene(place: string, both: boolean?): string
	return `ambient@scenarios@{place}@{both and "{sex}" or "male"}_a@average@base`
end

Gestures = {
	pickup = { scene("carry@pickup@box@1"), "base", "pickup" },
	putdown = { scene("carry@putdown@box@1"), "base", "putdown" },
	sack = { scene("carry@pickup@sack@concrete"), "base", "sack" },
	hammer = { scene("stand@hammer@wall"), "base", "hammer" },
	ground = { scene("kneel@hammer@ground"), "base", "ground" },
	drill = { scene("stand@drill@wall"), "base", "drill" },
	jackhammer = { scene("prop@jackhammer@ground"), "base", "jackhammer" },
	repair = { scene("prop@generator@repair"), "base", "repair" },
	inspect = { scene("stand@inspect", true), "base", "inspect" },
	write = { scene("stand@clipboard@inventory"), "base", "write" },
	toolbox = { scene("squat@browse@toolbox"), "base", "toolbox" },
	search = { scene("prop@dumpster@rummage"), "base", "search" },
	hose = { scene("stand@hose@driveway"), "base", "hose" },
	sweep = { scene("stand@sweep@withpushbroom"), "base", "sweep" },
	clean = { scene("stand@clean@table"), "base", "clean" },
	computer = { scene("stand@counter@computer", true), "base", "computer" },
	cook = { scene("prop@bbqgas@cook@burgers"), "base", "cook" },
	rake = { scene("stand@rake"), "base", "rake" },
}

GestureOrder = {
	"pickup", "putdown", "sack", "hammer", "ground", "drill", "jackhammer", "repair", "inspect", "write", "toolbox",
	"search", "hose", "sweep", "clean", "computer", "cook", "rake",
}
