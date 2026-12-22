-- What LeonidaMP puts in the world around the player: a mark on the ground at places, and the
-- people who stand there. Both are new in LeonidaMP after build 192: without them nothing is
-- drawn here, and the prompt on the screen does its work as before.

World = {}

local has_markers = type(marker) == "table" and type(marker.set) == "function" and type(marker.clear) == "function"
local has_people = type(peds) == "table" and type(peds.place) == "function"
local MARKS, PEOPLE = 16, 16 -- what the game draws at once

local drawn = {} -- the ids of the marks on the ground
local standing = "" -- who stands where, as one text
local there = {} -- the same people: place id -> true
local asked_at = -10
local rows = {} -- their numbers in the game's list, by place id
local poses = {} -- place id -> {act, till}: what the person there was asked to do
local alone = false -- a screen shows the player from near: nobody stands in the picture
net.on("leonidamp:client:alone", function(on)
	alone = on == true
end)

-- The `most` nearest of `list` within `reach` metres.
local function nearest(list, at, reach: number, most: number)
	local near = {}
	for _, place in list do
		local d = LeonidaMP.distance(place, at)
		if d <= reach then
			table.insert(near, { place = place, distance = d })
		end
	end
	table.sort(near, function(a, b)
		return a.distance < b.distance
	end)
	local out = {}
	for i = 1, math.min(#near, most) do
		out[i] = near[i].place
	end
	return out
end

-- Where an admin put the person of a place, off its point: nil when they stand on it.
local function aside(place)
	local s = type(place.pedAt) == "table" and place.pedAt
	return s and type(s.x) == "number" and type(s.y) == "number" and type(s.z) == "number" and s or nil
end

-- Where the person of a place stands: on its point facing its way, or where an admin put them.
local function spot_of(place)
	local s = aside(place)
	if s then
		return { id = place.id, x = s.x, y = s.y, z = s.z, heading = tonumber(s.heading) or 0, ped = place.ped }
	end
	return { id = place.id, x = place.x, y = place.y, z = place.z, heading = place.heading or 0, ped = place.ped }
end

local function mark(list, at)
	local style = Page.settings.markers
	local wanted = {}
	if style and style.enabled then
		for _, place in nearest(list, at, style.distance, MARKS) do
			-- Where someone stands on the point, they are the mark. An admin may have turned this one's off, or made it its own.
			local own = place.marker
			if own ~= false and not (has_people and place.ped and not aside(place)) then
				local id = "place" .. place.id
				wanted[id] = true
				-- A place is where an admin stood: the ground is a metre lower.
				local ok = pcall(marker.set, id, {
					x = place.x,
					y = place.y,
					z = place.z - 0.95,
					kind = own and own.kind or style.kind,
					colour = own and own.colour or style.colour,
					scale = math.clamp((tonumber(style.scale) or 1) * (own and tonumber(own.size) or 1), 0.1, 10),
				})
				if not ok then
					wanted[id] = nil
				end
			end
		end
	end
	for id in drawn do
		if not wanted[id] then
			marker.clear(id)
		end
	end
	drawn = wanted
end

local function stand(list, at)
	local people = {}
	for _, place in list do
		local spot = place.ped and spot_of(place)
		local d = spot and LeonidaMP.distance(spot, at)
		-- Nobody appears in the spot where the player is: only once they have stepped aside.
		if d and not (alone and d < 5) and (there[place.id] or d > 1.2) then
			table.insert(people, spot)
		end
	end
	people = nearest(people, at, 150, PEOPLE)
	-- In the order of their ids: walking past must not change the list, the game makes
	-- everyone in it again when it does.
	table.sort(people, function(a, b)
		return a.id < b.id
	end)
	local out, key, ids = {}, "", {}
	for i, spot in people do
		ids[spot.id] = true
		out[i] = { x = spot.x, y = spot.y, z = spot.z, heading = spot.heading % 360, model = spot.ped }
		key ..= `{spot.x},{spot.y},{spot.z},{spot.heading},{spot.ped};`
	end
	if key == standing or now() - asked_at < 1.5 then
		return
	end
	local numbers = {}
	for i, spot in people do
		numbers[spot.id] = i
	end
	asked_at = now()
	local called, ok = pcall(peds.place, out)
	if called and ok then
		standing, there, rows = key, ids, numbers -- a new list ends every pose: World.draw asks again
	elseif not called then
		standing = key -- a bad value stays bad: don't ask again for it
		print("people at places: " .. tostring(ok))
	end
end

-- The character list shows its people with the same call, which replaces ours: once it is done,
-- those of the places are asked for again.
function World.again()
	standing, there, rows = "?", {}, {}
end

-- The people at places can raise their hands or cower, and be aimed at (after build 196). Only the resource that put
-- them there may ask the game for it, so others ask here, by the number of the place.
local has_acts = has_people and type(peds.act) == "function"
local ACTS = { hands_up = true, cower = true }
local function pose_all()
	for id, pose in poses do
		local over = now() >= pose.till
		if rows[id] then
			pcall(peds.act, rows[id], if over then "stand" else pose.act)
		end
		if over then
			poses[id] = nil
		end
	end
end
if type(provide) == "function" then
	-- "hands_up", "cower", or anything else to stand again. It ends after 5 seconds without being said again. Whether
	-- somebody stands there who can.
	provide("keeperPose", function(id, act)
		if not has_acts or type(id) ~= "number" then
			return false
		end
		if ACTS[act] then
			poses[id] = { act = act, till = now() + 5 }
		elseif poses[id] then
			poses[id].till = now()
		end
		pose_all()
		return rows[id] ~= nil
	end)
	-- The place whose person this player points a gun at, or nil. Their own game's word.
	provide("keeperAimed", function()
		local called, number
		if has_people and type(peds.aimed) == "function" then
			called, number = pcall(peds.aimed)
		end
		for id, row in called and number and rows or {} do
			if row == number then
				return id
			end
		end
		return nil
	end)
end

-- Called with the places this player may use.
function World.draw(list, at)
	if not Page.settings then
		return
	end
	if has_markers then
		mark(at and list or {}, at)
	end
	if has_people and not Preview.on() then
		stand(at and list or {}, at)
		pose_all()
	end
end
