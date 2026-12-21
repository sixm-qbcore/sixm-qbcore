-- What the HUD shows at the wheel. The page draws it (ui/drive.js); here it is found out.
--
-- The platform gives a script no speed, no revs and no gear. The speed is the way the player has gone in the last
-- quarter of a second: that is what a speedometer measures too. Revs and gear are only shown when another script
-- says them (vehicleHud, below), and never guessed from the speed.

local able = type(car) == "table" and type(car.model) == "function"

-- Vehicles that aren't driven on a road, by their model. One that isn't here is shown as a car.
local KINDS = {
	-- No engine: the speed, and nothing else.
	pedal = [[
		70d54e4d43616bcb c90b5928e300da7f b8a9409bd69c586c c6886898e7aae4af 7f6580222551992e 590417b30b283c70
		3b2b126772b99471 b65a13c589daa389
	]],
	boat = [[
		10880fec5b245c35 56a1339ab42cc155 0af5430c4343839e c82c4abaac7897a2 7929be798b1d0469 e8c66ff6f335d9c2
		eb823ea1daee0460 253f459366e7dc59 ca0d7cd291657c2a c5bd523449a93c6f 14b868d41cbf2b96 743d62fabe07d567
		4788466d317ac90c bacefd457e065833 32c29d59d28acf7a 786497c08fd081f8 9b5ffa9d722ef2d7 00408eadca42bef4
		1d607a69053f1e1d 22e9ae3cd4dc5eff 5c11a6e01395a464 59428f74a4ff74e6 af87f68524660d3c eed924e131e0f119
		1894b0c683e7e218 fa7e8f53297907dc 132aa45ae110fedb 13be53d008ce965f
	]],
	air = [[
		964e35f77d2e6f77 7261f9eaa39b720e a71a14de62abc578 1b71d2901009eb57 82db2b6c2c21a79a d1ac77f0e14dbc67
		a10bb1f7eda7d841 afbe251620daf34d a44599a225b944ee 01707a893e970344 a63baa8e11cbbcff 82626dc593d0a997
		719e595bd68e4625 c4b9356855245200 f9c61f0e90752bed 67a1cbfe0addfd54 e083106878133705 a12d0adfb58e0bc1
		27169b29eb40b641 785d0aefe4dfabbb 6c0088be0b1440a1 58fc7079f9a30aba 8be72b3190f3264e
	]],
}
local kind_of = {}
for kind, models in KINDS do
	for model in models:gmatch("%x+") do
		kind_of[model] = kind
	end
end

---------------------------------------------------------------------------
-- To the page: only what changed, ten times a second at most
---------------------------------------------------------------------------

local said = { open = false } -- what is never sent was never true
local told = {} -- fuel, odometer and the like, from those who know

local function show(values)
	local patch, any = { action = "drive" }, false
	for key, value in values do
		if said[key] ~= value then
			said[key], patch[key], any = value, value, true
		end
	end
	if any then
		Page.drive(patch, said)
	end
end

-- What other scripts know of the vehicle this player sits in. They say it when it changes, and say false
-- when it is over.
local TYPES = { fuel = "number", odometer = "number", rpm = "number", gear = "number", engine = "boolean", belt = "boolean" }
local function learn(values): boolean
	if type(values) ~= "table" then
		return false
	end
	for key, type_ in TYPES do
		local value = values[key]
		if value == false and type_ == "number" then
			told[key] = false
		elseif type(value) == type_ and value == value then
			told[key] = value
		end
	end
	return true
end
net.on("leonidamp:client:vehicle", learn)
LeonidaMP.on("playerUnloaded", function()
	table.clear(told)
end)
if type(provide) == "function" then
	provide("vehicleHud", learn)
end

---------------------------------------------------------------------------
-- The speed
---------------------------------------------------------------------------

local SPAN = 0.25 -- seconds it is measured over
local FASTEST = 200 -- metres a second: someone who went faster than that was moved
local trail = {} -- places of the last moments, the oldest first

-- In km/h; nil until there is enough to go by.
local function measure(pos): number?
	local last, t = trail[#trail], now()
	if last and (t - last.at > 1 or LeonidaMP.distance(last, pos) > FASTEST * math.max(t - last.at, 0.02) + 1) then
		table.clear(trail)
	end
	table.insert(trail, { x = pos.x, y = pos.y, z = pos.z, at = t })
	while #trail > 2 and t - trail[2].at >= SPAN do
		table.remove(trail, 1)
	end
	local first = trail[1]
	if t - first.at < SPAN * 0.6 then
		return nil
	end
	return LeonidaMP.distance(first, pos) / (t - first.at) * 3.6
end

---------------------------------------------------------------------------
-- In and out of vehicles
---------------------------------------------------------------------------

local settings = nil -- init.drive; nil: not wanted
local model, next_look, next_say, speed = nil, 0, 0, 0

function Page.driveSettings(s)
	settings = type(s) == "table" and s.enabled ~= false and s or nil
end

local function close()
	model, speed = nil, 0
	table.clear(trail)
	show({ open = false })
end

local function read(fn)
	if type(fn) == "function" then
		return fn()
	end
	return nil
end

-- What changes now and then. Only the driver's game can read the lights.
local function look(kind: string)
	local lights, health = read(car.lights), read(car.health)
	local wheels, key = kind == "car", Page.settings.keys.hud
	if not lights and settings.passengers == false and type(car.lights) == "function" then
		return close()
	end
	show({
		open = true,
		kind = kind,
		body = kind ~= "pedal" and health and math.floor(health.body * 100 + 0.5) or false,
		headlights = wheels and lights and lights.headlights == true or false,
		beams = wheels and lights and lights.high_beams == true or false,
		indicators = wheels and lights and lights.indicators or "off",
		locked = wheels and read(car.key_locked) == true,
		fuel = kind ~= "pedal" and told.fuel or false,
		odometer = kind ~= "pedal" and told.odometer or false,
		engine = told.engine ~= false,
		belt = told.belt ~= false,
		peek = key ~= nil and key ~= "" and input.down(key),
	})
end

on("tick", function()
	if not able or not settings or not LeonidaMP.player or not Page.works then
		if said.open then
			close()
		end
		return
	end
	local t = now()
	if t >= next_look then
		next_look = t + 0.2
		model = car.model()
		if model then
			look(kind_of[model:lower()] or "car")
		end
	end
	if not model then
		if said.open then
			close()
		end
		return
	end
	local self = me()
	local p = self and player(self.id)
	if not p or not p.pos then
		return
	end
	speed = measure(p.pos) or speed
	if t < next_say or not said.open then
		return
	end
	next_say = t + 0.1
	-- A number that hangs between two would flicker: it moves once it is clearly another.
	local rounded = if speed < 1.5 then 0 elseif math.abs(speed - (said.speed or 0)) > 0.7 then math.floor(speed + 0.5) else said.speed
	show({
		speed = rounded or 0,
		height = said.kind == "air" and math.floor(p.pos.z + 0.5) or false,
		rpm = told.rpm or false,
		gear = told.gear or false,
	})
end)
