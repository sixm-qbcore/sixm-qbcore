-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Shows the heist the player is in: what is left under their money, the marks on the ground, the prompt at a spot.
-- What goes back is only "this one". The timer exists while there is a heist, and at no other time.
local ground = type(marker) == "table" and type(marker.set) == "function" and type(marker.clear) == "function"
local NAME = "leonidamp_heists"
local state, timer
local prompting, shown, said = false, {}, nil

local function point(v)
	return type(v) == "table" and type(v.x) == "number" and type(v.y) == "number" and type(v.z) == "number"
end

local function marks()
	for i in shown do
		local spot = state and state.spots[i]
		if not spot or not spot.ready then
			marker.clear("spot" .. i)
			shown[i] = nil
		end
	end
	for i, spot in state and state.spots or {} do
		if ground and spot.ready and not shown[i] then
			shown[i] = pcall(marker.set, "spot" .. i, { x = spot.x, y = spot.y, z = spot.z - 0.95, scale = 0.7, colour = "red" }) or nil
		end
	end
end

local function nearest()
	local self = me()
	local at = self and player(self.id)
	at = at and at.pos
	local best, least = nil, state.reach
	for i, spot in at and state.spots or {} do
		local far = LM.sdk.distance(at, spot)
		if spot.ready and (far < least or (not best and far <= least)) then best, least = i, far end
	end
	return best
end

local paneled = 0
local function panel()
	paneled = now()
	local card = { title = state.title, text = state.text, done = state.done, count = state.count, seconds = math.max(0, state.till - now()) }
	-- Another resource has the panel, or there is no page: said once for each change.
	if LM.core.task(NAME, card) == true then return end
	local line = `{card.title}: {card.text}`
	if line ~= said then
		said = line
		ui.notify(line, 5000)
	end
end

local function step()
	if not state then return end
	if now() - paneled >= 1 then panel() end
	local index = nearest()
	if not index then
		if prompting then LM.core.prompt(NAME, false) end
		prompting = false
		return
	end
	prompting = true
	if LM.core.prompt(NAME, state.spots[index].label) == true then
		LM.network.send("leonidamp_heists:work", state.run, index)
	end
end

local function over()
	if not state then return end
	state, said = nil, nil
	clear_timer(timer)
	timer = nil
	marks()
	if prompting then LM.core.prompt(NAME, false) end
	prompting = false
	LM.core.task(NAME, false)
end

LM.network.listen("leonidamp_heists:state", function(s)
	if type(s) ~= "table" or type(s.spots) ~= "table" or type(s.run) ~= "number" then return over() end
	for _, spot in s.spots do
		if not point(spot) then return over() end
	end
	s.till, s.reach = now() + (tonumber(s.seconds) or 0), tonumber(s.reach) or 2
	state = s
	marks()
	panel()
	timer = timer or set_interval(150, step)
end)

-- The person behind the counter stands there because of the core, so the core passes on what they do. After build 196.
local acts = type(peds) == "table" and type(peds.act) == "function"
local aims = type(peds) == "table" and type(peds.aimed) == "function"
local keepers, posing = {}, nil -- place id -> {act, till}
local function pose()
	for id, k in table.clone(keepers) do
		if now() >= k.till then keepers[id] = nil end
		LM.core.keeperPose(id, keepers[id] and k.act or false)
	end
	if next(keepers) == nil and posing then
		clear_timer(posing)
		posing = nil
	end
end
if acts then
	LM.network.listen("leonidamp_heists:keeper", function(id, act, seconds)
		if type(id) ~= "number" then return end
		if act ~= "hands_up" and act ~= "cower" then
			if keepers[id] then keepers[id].till = 0 end
		else
			keepers[id] = { act = act, till = now() + math.clamp(tonumber(seconds) or 0, 1, 3600) }
			posing = posing or set_interval(2000, pose) -- the core forgets one that isn't said again
		end
		pose()
	end)
end
-- A gun pointed at them for a while, once until it is lowered.
if aims then
	local hold, at, since, told = nil, nil, 0, false
	LM.network.listen("leonidamp_heists:aim", function(seconds)
		if type(seconds) ~= "number" or hold then return end
		hold = seconds
		LM.lifecycle.every(250, function()
			local raised = type(ped) ~= "table" or type(ped.aiming) ~= "function" or ped.aiming() == true
			local id = if raised and not state and LM.players.isLoaded() then LM.core.keeperAimed() else nil
			id = type(id) == "number" and id or nil
			if id ~= at then at, since, told = id, now(), false end
			if id and not told and now() - since >= hold then
				told = true
				LM.network.send("leonidamp_heists:aimed", id)
			end
		end)
	end)
end
if acts or aims then
	LM.lifecycle.listen("resource_started", function() LM.network.send("leonidamp_heists:aim") end)
end
LM.events.on("playerUnloaded", over)
LM.lifecycle.listen("resource_stopping", over)
