-- Server. Homes and the other resources. Of "homes".
--
-- Each link is optional: without the other resource, or while it starts again, homes go on. Whatever is asked from outside
-- goes through the same checks as from a player's game. The lines in leonidamp_quickmenu and the button in leonidamp_staff
-- stand in those two; they use the command and homesOf().

-- Waits. What of others stands in an outline: {places = {label, ...}, plants = how many}. For staff who draw one.
function Homes.inTheWay(inside: any)
	local found = { places = {}, plants = 0 }
	if type(inside) ~= "table" or type(inside.corners) ~= "table" or not inside.corners[1] then return found end
	for _, place in LM.registry.getPlaces(nil) or {} do
		if place.type ~= "homeoffice" and Homes.isInside(inside, place) then table.insert(found.places, place.label) end
	end
	local x, y, far = 0, 0, 0
	for _, c in inside.corners do x, y = x + c.x / #inside.corners, y + c.y / #inside.corners end
	local middle = { x = x, y = y, z = (inside.bottom + inside.top) / 2 }
	for _, c in inside.corners do far = math.max(far, LM.sdk.distance(middle, { x = c.x, y = c.y, z = inside.top })) end
	local ok, ids = pcall(call, "leonidamp_greenhouse", "objects", middle, math.min(far, 1000))
	for _, id in if ok and type(ids) == "table" then ids else {} do
		local known, plant = pcall(call, "leonidamp_greenhouse", "object", id)
		if known and type(plant) == "table" and Homes.isInside(inside, plant) then found.plants += 1 end
	end
	return found
end

-- call("leonidamp_residence", "homeOn", {x=, y=, z=}) -> id, name of the home that place is in, or nil
provide("homeOn", function(at)
	local home = Homes.homeAt(at)
	if not home then return nil end
	return home.id, home.name
end)

-- call("leonidamp_residence", "homeInfo", id) -> what anybody may know of a home, or nil. Whether somebody lives there, not who.
provide("homeInfo", function(id)
	local home = Homes.get(id)
	if not home or Homes.state(home) == "closed" then return nil end
	local door = home.doors[1]
	return { id = home.id, name = home.name, area = home.area, kind = home.kind, state = Homes.state(home), price = home.price, rent = home.rent,
		x = door.x, y = door.y, z = door.z, locked = Homes.isLocked(home) == true }
end)

-- For the phone, on the server: the callbacks of server.luau with their checks and pauses. `call` can't wait, so the answer
-- comes once through done(value, reason, words).
provide("phoneAsk", function(source, citizenid, what, a, answer)
	local p = LM.player(source)
	if not p or p.citizenid ~= citizenid or type(a) ~= "table" or type(answer) ~= "function" then return nil, "invalid", Homes.why("invalid") end
	local fn = ({
		card = function() return Homes.askCard(p, a.id) end,
		act = function() return Homes.act(p, a.action, a.id, a.args) end,
		cars = function() return Homes.askCars(p, nil) end,
		car = function() return Homes.askCar(p, a.action, a.id, a.args) end,
	})[what]
	if not fn then return nil, "invalid", Homes.why("invalid") end
	LM.events.thread(function()
		local ok, value, why = pcall(fn)
		if not ok then
			print(`phoneAsk {tostring(what)}: {tostring(value)}`)
			value, why = nil, "other"
		end
		pcall(answer, value, why, if value == nil then Homes.why(why) else nil) -- the phone may have stopped meanwhile
	end)
	return true
end)
