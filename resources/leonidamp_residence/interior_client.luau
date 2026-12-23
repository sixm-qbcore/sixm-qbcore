-- Client. Furniture, lamps and the game's own things cleared away. Of "homes interior".
--
-- Two halves. "Seeing" draws the furniture of the homes that are near, in this player's game only, and lets go of what is
-- far. "Decorating" is the mode: a panel to choose from (the page has the mouse), and walking about with a piece in front
-- of you (the game has the mouse, the page only shows the keys). The server decides everything; what is red here is only
-- red so that nobody has to ask first.
--
-- NOT CHECKED IN THE GAME: that world.raycast hits what one looks at, how big and how high each model stands, where a
-- lamp shines, and that a piece of the game comes out by the place where it was hit.

local CHANNEL = Homes.CHANNEL .. "deco:"
local set = { show = 35, most = 300, lights = 24, biggest = 4.5, around = 4, reach = 14 }
local rates = {} -- item id -> {state, rate, lift}

-- Whether this game has these functions of the platform.
local function has(group: any, ...): boolean
	if type(group) ~= "table" then return false end
	for _, fn in { ... } do if type(group[fn]) ~= "function" then return false end end
	return true
end
local canDraw = has(world, "place", "remove")
local canHide = has(world, "hide", "unhide")
local canGhost = has(props, "create", "update", "remove")
local canShine = has(light, "set", "clear")
local canProbe = has(world, "raycast")

local function position()
	local self = me()
	local at = self and player(self.id)
	return at and at.pos, at and at.heading or 0
end
local function away(a, b): number return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

-- {x, y, z} from the smallest to the largest corner of a model, or nil while the game can't say.
local boxes = {}
local function boxOf(model: string)
	if boxes[model] or not has(props, "dimensions") then return boxes[model] end
	local ok, x0, y0, z0, x1, y1, z1 = pcall(props.dimensions, model)
	if ok and type(x0) == "number" and type(z1) == "number" and x1 > x0 and z1 > z0 then
		boxes[model] = { x0 = x0, y0 = y0, z0 = z0, x1 = x1, y1 = y1, z1 = z1 }
	end
	return boxes[model]
end
local function building(model: string): boolean? -- nil: not known
	local b = boxOf(model)
	return if b then math.max(b.x1 - b.x0, b.y1 - b.y0, b.z1 - b.z0) > set.biggest else nil
end

---------------------------------------------------------------------------
-- Seeing
---------------------------------------------------------------------------

local near = {} -- home id -> {tenure, asked, rows = {[id] = row} or nil until the server has answered, parts = {[spot] = part}}
local drawn = {} -- piece id -> {sign, handle}
local pins = {} -- piece id -> {sign, prop}: put down in this session, still the object that was carried
local hidden = {} -- key of world.hide -> true
local waits = 0 -- pieces that are too many for one game
local shining = {} -- piece id -> sign of its light
local carried -- piece id that is in somebody's hands: not drawn
local mode -- what somebody who decorates is at: see "Decorating"
local adopting -- {item, x, y, z, id, prop}: the piece that is on its way to the server

local PER_LOOK = 40 -- objects begun in one look, so that a full home doesn't come in one frame
local PINS = 40

local function rowOf(raw: any)
	if type(raw) ~= "table" or type(raw[1]) ~= "number" or type(raw[2]) ~= "string" then return nil end
	for i = 3, 7 do if type(raw[i]) ~= "number" then return nil end end
	return { id = raw[1], item = raw[2], x = raw[3], y = raw[4], z = raw[5], h = raw[6], light = raw[7] }
end
local function partOf(raw: any)
	if type(raw) ~= "table" or type(raw[1]) ~= "string" or type(raw[2]) ~= "string" then return nil end
	for i = 3, 6 do if type(raw[i]) ~= "number" then return nil end end
	return { spot = raw[1], model = raw[2], x = raw[3], y = raw[4], z = raw[5], radius = raw[6] }
end
local function signOf(row): string return `{row.item} {row.x} {row.y} {row.z} {row.h}` end

local function unpin(id: number)
	if pins[id] then pcall(props.remove, pins[id].prop) end
	pins[id] = nil
end
local function undraw(id: number)
	if drawn[id] then pcall(world.remove, drawn[id].handle) end
	drawn[id] = nil
end

-- What should be there: {row, ...}, the home one is in first, then the nearest. Not more than `most`.
local function wanted(at)
	local order, list = {}, {}
	for id, home in near do
		local view = Homes.nearby[id]
		if home.rows and view and view.inside then
			table.insert(order, { home = home, d = if Homes.inside == id then -1 else Catalogue.away(view.inside, at) })
		end
	end
	table.sort(order, function(a, b) return a.d < b.d end)
	for _, one in order do
		local rows = {}
		for _, row in one.home.rows do
			local item, rate = Catalogue.items[row.item], rates[row.item]
			if item and (item.model or item.lamp) and row.id ~= carried and not (rate and rate.state == "gone") then
				row.d = away(row, at)
				table.insert(rows, row)
			end
		end
		if #list + #rows > set.most then table.sort(rows, function(a, b) return a.d < b.d end) end
		for i = 1, math.min(#rows, set.most - #list) do table.insert(list, rows[i]) end
	end
	local all = 0
	for _, one in order do for _ in one.home.rows do all += 1 end end
	waits = math.max(0, all - set.most)
	return list
end

-- world.place makes no object where another of the same model stands within 2 m, unless it made that one too. What this
-- player has just put down is still the carried object, so its twins beside it are made in the same way.
local function besidePin(row): boolean
	for _, pin in pins do if pin.item == row.item and away(pin, row) < 2.5 then return true end end
	return false
end
local function spec(row, more)
	local out = { model = Catalogue.items[row.item].model, x = row.x, y = row.y, z = row.z }
	for k, v in more do out[k] = v end
	return out
end
local function pin(row, prop)
	pins[row.id] = { sign = signOf(row), prop = prop, item = row.item, x = row.x, y = row.y, z = row.z }
end

local function draw(rows)
	local keep, begun = {}, 0
	for _, row in rows do if Catalogue.items[row.item].model then keep[row.id] = row end end
	for id, one in table.clone(drawn) do if not keep[id] or one.sign ~= signOf(keep[id]) or pins[id] then undraw(id) end end
	for id, one in table.clone(pins) do
		local row = keep[id]
		if not row then
			unpin(id)
		elseif one.sign ~= signOf(row) then
			pcall(props.update, one.prop, { x = row.x, y = row.y, z = row.z, rz = row.h })
			pin(row, one.prop)
		end
	end
	for _, row in rows do
		if begun >= PER_LOOK then break end
		if keep[row.id] and not drawn[row.id] and not pins[row.id] then
			begun += 1
			if next(pins) and besidePin(row) then
				local ok, prop = pcall(props.create, spec(row, { rz = row.h, kind = "object" }))
				if ok and prop then pin(row, prop) end
			else
				local ok, handle = pcall(world.place, spec(row, { heading = row.h, solid = true, frozen = true, distance = set.show + 25 }))
				if ok and handle then drawn[row.id] = { sign = signOf(row), handle = handle } end
			end
		end
	end
end

local function shine(rows, at)
	local lamps = {}
	for _, row in rows do
		local item = Catalogue.items[row.item]
		if item.lamp and Catalogue.light(row.light) then table.insert(lamps, row) end
	end
	table.sort(lamps, function(a, b) return a.d < b.d end)
	local keep = {}
	for i = 1, math.min(#lamps, set.lights) do
		local row = lamps[i]
		local _, tone, level = Catalogue.light(row.light)
		local sign = signOf(row) .. row.light
		if shining[row.id] ~= sign then
			local ok, kept = pcall(light.set, "lamp" .. row.id, { x = row.x, y = row.y, z = row.z + Catalogue.BULB[Catalogue.items[row.item].lamp],
				colour = Catalogue.TONES[tone], range = Catalogue.RANGE, intensity = Catalogue.LEVELS[level] })
			if not ok or not kept then continue end
			shining[row.id] = sign
		end
		keep[row.id] = true
	end
	for id in table.clone(shining) do
		if not keep[id] then
			pcall(light.clear, "lamp" .. id)
			shining[id] = nil
		end
	end
end

local function hide()
	local keep = {}
	for id, home in near do
		for spot, part in home.parts do
			-- Each game looks for itself: a wall stays, whatever the server was told.
			if building(part.model) == false then
				local key = `{id}|{spot}`
				keep[key] = true
				if not hidden[key] then
					local ok, done = pcall(world.hide, key, { model = part.model, x = part.x, y = part.y, z = part.z, radius = part.radius })
					hidden[key] = ok and done == true or nil
				end
			end
		end
	end
	for key in table.clone(hidden) do
		if not keep[key] then
			pcall(world.unhide, key)
			hidden[key] = nil
		end
	end
end

local rows = {} -- what is drawn now, with the distance `d` of the last look
local function look()
	local at = position()
	if not at or not canDraw then return end
	for id, view in Homes.nearby do
		local home = near[id]
		if view.inside and (Homes.inside == id or Catalogue.away(view.inside, at) <= set.show) then
			if not home or home.tenure ~= view.tenure then
				home = { tenure = view.tenure, parts = {}, asked = -math.huge }
				near[id] = home
			end
			if not home.rows and now() - home.asked > 10 then
				home.asked = now()
				LM.network.send(CHANNEL .. "want", id)
			end
		end
	end
	for id in table.clone(near) do
		local view = Homes.nearby[id]
		if not view or not view.inside or (Homes.inside ~= id and Catalogue.away(view.inside, at) > set.show + 20) then
			near[id] = nil
			LM.network.send(CHANNEL .. "drop", id)
		end
	end
	rows = wanted(at)
	draw(rows)
	if canShine then shine(rows, at) end
	if canHide then hide() end
end
LM.lifecycle.every(500, look)

local function list(raw: any): any return if type(raw) == "table" then raw else {} end
LM.network.listen(CHANNEL .. "home", function(id, tenure, first, rawRows, rawParts)
	local home = near[id]
	if not home then return end
	if first or not home.rows then home.rows, home.parts = {}, {} end
	for _, raw in list(rawRows) do
		local row = rowOf(raw)
		if row then home.rows[row.id] = row end
	end
	for _, raw in list(rawParts) do
		local part = partOf(raw)
		if part then home.parts[part.spot] = part end
	end
end)
LM.network.listen(CHANNEL .. "put", function(id, raw)
	local home, row = near[id], rowOf(raw)
	if not home or not home.rows or not row then return end
	home.rows[row.id] = row
	local mine = adopting
	if mine and mine.prop and mine.item == row.item and (mine.id == nil or mine.id == row.id) and away(mine, row) < 0.02 then
		adopting, carried = nil, nil
		undraw(row.id)
		pin(row, mine.prop)
		if mode and mode.ghost and mode.ghost.prop == mine.prop then mode.ghost.prop = nil end -- nobody's to throw away now
		pcall(props.update, mine.prop, { x = row.x, y = row.y, z = row.z, rz = row.h, alpha = 255, collision = true })
		local n, oldest = 0, math.huge
		for pid in pins do n, oldest = n + 1, math.min(oldest, pid) end
		if n > PINS then unpin(oldest) end
	end
	look()
end)
LM.network.listen(CHANNEL .. "gone", function(id, pid)
	local home = near[id]
	if home and home.rows then home.rows[pid] = nil end
	look()
end)
LM.network.listen(CHANNEL .. "parts", function(id, new, back)
	local home = near[id]
	if not home then return end
	for _, raw in list(new) do
		local part = partOf(raw)
		if part then home.parts[part.spot] = part end
	end
	for _, spot in list(back) do home.parts[spot] = nil end
	look()
end)
LM.network.listen(CHANNEL .. "off", function(id)
	if near[id] then near[id].rows, near[id].parts, near[id].asked = {}, {}, now() end
	look()
end)
local function learn(raw)
	for _, r in list(raw) do
		if type(r) == "table" and Catalogue.items[r[1]] then rates[r[1]] = { state = r[2], rate = r[3], lift = r[4] } end
	end
end
LM.network.listen(CHANNEL .. "setup", function(settings, raw)
	for key in set do if type(list(settings)[key]) == "number" then set[key] = settings[key] end end
	learn(raw)
end)
LM.lifecycle.after(1000, function() LM.network.send(CHANNEL .. "hello") end)

---------------------------------------------------------------------------
-- Decorating
---------------------------------------------------------------------------

-- mode = {id, trying, view = "panel"|"look"|"carry", state = the server's view, busy, note, ghost, aim = piece id}
-- ghost = {item, id (nil: to buy), prop, turn, up, dx, dy, still = {x, y, z, h} or nil, at = where it is, ok, why}
local sent = "" -- the last live line, so that the page hears only of changes
local snap = true
local STEP, FINE = 0.05, 0.01
local HANDS = { "attack", "aim", "punch", "grapple", "wheel", "enter", "INPUT_COVER" }
local PADS = { "up", "down", "left", "right", "a", "b", "x", "y", "lb", "rb", "ls", "rs" }

function Homes.decorating() return mode and (mode.id or 0) or nil end

local function page(message) pcall(SendNUIMessage, { interior = message, theme = message.theme, motion = message.motion }) end -- the kit looks for these two there
-- False when the game has no page to give the mouse to: its browser didn't start, or broke.
local function focus(on: boolean): boolean
	if type(SetNuiFocus) ~= "function" then return false end
	local ok, done = pcall(SetNuiFocus, on, on)
	return ok and done ~= false
end
local loaded = false -- the page has been there once

local function clean(on: boolean) if type(call) == "function" then LM.core.clearScreen(resource, on) end end

-- While they walk: the mouse is ours, and the controller's buttons, which the arrow keys stand for too (the game's phone).
local held = false
local function hold(on: boolean)
	if on == held then return end
	held = on
	if has(input, "block") then for _, name in HANDS do pcall(input.block, name, on, "deco") end end
	if has(input, "hide_pad") then for _, name in PADS do pcall(input.hide_pad, name, on) end end
end

local function say(note: string?, bad: boolean?)
	if not mode then return end
	mode.note = note
	page({ note = note or "", bad = bad == true })
end

local function pull()
	local s = mode.state
	local at = position()
	page({ state = s, view = mode.view, waits = waits, here = at and { x = at.x, y = at.y, z = at.z } })
end

local endView, unpart -- below
local function show(view: string)
	if view ~= "panel" then endView() end
	if view ~= "look" then unpart() end
	mode.view = view
	local mouse = view == "panel" or view == "fine"
	focus(mouse)
	hold(not mouse)
	sent = ""
	page({ view = view })
end

local function axis(): number -- the direction of the home's first wall, which "snap" goes by
	local view = mode.id and Homes.nearby[mode.id]
	local c = view and view.inside and view.inside.corners
	return if c then math.deg(math.atan2(c[2].y - c[1].y, c[2].x - c[1].x)) else 0
end
local function round(n: number, step: number): number
	if step >= 1 then return math.floor(n / step + 0.5) * step end
	local parts = math.floor(1 / step + 0.5) -- divided, so that 0.1 stays 0.1
	return math.floor(n * parts + 0.5) / parts
end

-- The ray of the camera: where from, and the way it looks.
local function eye()
	local c = has(camera, "get") and camera.get()
	if not c then return nil end
	local p, h = math.rad(c.pitch), math.rad(c.heading)
	return c, { x = -math.sin(h) * math.cos(p), y = math.cos(h) * math.cos(p), z = math.sin(p) }
end
local function hitOf(c, dir, far: number)
	if not canProbe then return nil end
	local ok, hit = pcall(world.raycast, { x = c.x, y = c.y, z = c.z }, { x = c.x + dir.x * far, y = c.y + dir.y * far, z = c.z + dir.z * far })
	return if ok and type(hit) == "table" then hit else nil
end

-- Where the carried piece goes: what one looks at, or in front of the feet when the game can't say what that is.
local function aimed(item)
	local at, heading = position()
	if not at then return nil end
	local h = math.rad(heading)
	local spot = { x = at.x - math.sin(h) * 1.5, y = at.y + math.cos(h) * 1.5, z = at.z - 0.92 }
	local c, dir = eye()
	local hit = c and hitOf(c, dir, 18)
	if not hit or away(hit, at) > set.reach then return spot end
	local n = hit.normal or { x = 0, y = 0, z = 1 }
	spot = { x = hit.x, y = hit.y, z = hit.z }
	if item.on == "wall" then
		if math.abs(n.z) < 0.5 then
			spot.x, spot.y, spot.face = spot.x + n.x * 0.02, spot.y + n.y * 0.02, math.deg(math.atan2(-n.x, n.y))
		end
	elseif not item.model then
		spot.x, spot.y, spot.z = spot.x + n.x * 0.1, spot.y + n.y * 0.1, spot.z + n.z * 0.1 -- a light point: just off what it hangs on
	elseif item.on ~= "ceiling" and n.z < 0.6 then
		-- A wall: on the floor in front of it.
		spot.x, spot.y = spot.x + n.x * 0.3, spot.y + n.y * 0.3
		local ok, z = pcall(function() return has(world, "ground") and world.ground(spot.x, spot.y, spot.z + 0.3) or nil end)
		if ok and type(z) == "number" and math.abs(z - at.z) < 4 then spot.z = z end
	end
	return spot
end

local function follow(g)
	local item = Catalogue.items[g.item]
	local spot = g.still
	if not spot then
		local raw = aimed(item)
		if not raw then return end
		spot = { x = raw.x, y = raw.y, z = raw.z + (rates[g.item] and rates[g.item].lift or 0), h = raw.face or 0 }
		if snap and item.model and not item.on then
			local a = math.rad(axis())
			local u, v = round(spot.x * math.cos(a) + spot.y * math.sin(a), 0.1), round(-spot.x * math.sin(a) + spot.y * math.cos(a), 0.1)
			spot.x, spot.y = u * math.cos(a) - v * math.sin(a), u * math.sin(a) + v * math.cos(a)
		end
	end
	local at = { x = round(spot.x + g.dx, 0.001), y = round(spot.y + g.dy, 0.001), z = round(spot.z + g.up, 0.001), h = round((spot.h + g.turn) % 360, 0.1) % 360 }
	g.spot = spot
	local why
	if mode.id then
		local view, me_ = Homes.nearby[mode.id], position()
		if not view or not Homes.isInside(view.inside, at) then
			why = "deco_outside"
		elseif me_ and away(me_, at) > set.reach then
			why = "deco_far"
		else
			for _, row in rows do if row.item == g.item and row.id ~= g.id and away(row, at) < 0.3 then why = "deco_close" end end
		end
	end
	local old = g.at
	g.at, g.why = at, why
	local alpha = if why then 90 else 210
	if not old or old.x ~= at.x or old.y ~= at.y or old.z ~= at.z or old.h ~= at.h or g.alpha ~= alpha then
		g.alpha = alpha
		if g.prop then
			pcall(props.update, g.prop, { x = at.x, y = at.y, z = at.z, rz = at.h, alpha = alpha })
		elseif not item.model then
			-- A light point: the light itself is what one carries.
			if canShine then pcall(light.set, "carried", { x = at.x, y = at.y, z = at.z, colour = Catalogue.TONES[2], range = Catalogue.RANGE, intensity = Catalogue.LEVELS[2] }) end
			if has(marker, "set") then pcall(marker.set, "carried", { x = at.x, y = at.y, z = at.z, colour = "white", scale = 0.2 }) end
		else
			local ok, prop = pcall(props.create, { model = item.model, kind = "object", x = at.x, y = at.y, z = at.z, rz = at.h, alpha = alpha, collision = false })
			g.prop = ok and prop or nil
		end
	end
end

local function letGo()
	local g = mode and mode.ghost
	if not g then return end
	if g.prop then
		local row = g.id and near[mode.id] and near[mode.id].rows and near[mode.id].rows[g.id]
		if g.pinned and row then
			pcall(props.update, g.prop, { x = row.x, y = row.y, z = row.z, rz = row.h, alpha = 255, collision = true })
			pin(row, g.prop)
		else
			pcall(props.remove, g.prop)
		end
	end
	if canShine then pcall(light.clear, "carried") end
	if has(marker, "clear") then pcall(marker.clear, "carried") end
	mode.ghost, carried = nil, nil
	look()
end

-- item to buy, or the piece `row` of the home to move. `stored`: that piece comes out of the store.
local function carry(name: string, row, stored: number?)
	letGo()
	if not Catalogue.items[name] then return end
	local c = eye()
	local g = { item = name, id = row and row.id or stored, dx = 0, dy = 0, up = 0, turn = if row then row.h elseif c then round(c.heading + 180, 15) % 360 else 0 }
	if Catalogue.items[name].on == "wall" and not row then g.turn = 0 end
	if row then
		-- It starts where it stands, and moves once they look or step.
		g.still, g.turn = { x = row.x, y = row.y, z = row.z, h = 0 }, row.h
		g.from = c and { heading = c.heading, pitch = c.pitch }
		carried = row.id
		if pins[row.id] then
			g.prop, g.pinned = pins[row.id].prop, true
			pcall(props.update, g.prop, { collision = false })
			pins[row.id] = nil
		else
			undraw(row.id)
		end
	end
	mode.ghost, mode.aim = g, nil
	follow(g)
	show("carry")
	page({ carry = { item = name, id = g.id or 0 } })
end

local stop
-- Waits. The server takes 40 questions in 5 seconds from one game and is silent about more, so the next one waits here.
local asked = {}
local function question(...)
	while #asked >= 30 and now() - asked[1] < 5.2 do LM.events.wait(100) end
	table.insert(asked, now())
	if #asked > 30 then table.remove(asked, 1) end
	return LM.events.callback(...)
end
-- Waits. One thing at a time; the server's new view, or its reason on the page.
local function ask(done: string?, name: string, ...)
	if not mode or mode.busy then return false end
	local mine = mode
	mine.busy = true
	page({ busy = true })
	local value, why = question("deco_" .. name, ...)
	mine.busy = nil
	if mode ~= mine then return false end
	page({ busy = false })
	if value then
		if type(value) == "table" then mine.state = value end
		pull()
		if done then say(Homes.say(done)) end
		return true
	end
	say(Homes.why(why), true)
	return false
end

local function put()
	local g = mode.ghost
	if not g or not g.at or mode.busy then return end
	if g.why then
		page({ shake = true })
		return say(Homes.why(g.why), true)
	end
	local at, item, before = g.at, Catalogue.items[g.item], g.still
	g.still = { x = at.x - g.dx, y = at.y - g.dy, z = at.z - g.up, h = at.h - g.turn } -- it waits there for the answer
	adopting = { item = g.item, id = g.id, x = at.x, y = at.y, z = at.z, prop = g.prop }
	local ok
	if g.id then ok = ask(nil, "move", mode.id, g.id, at) else ok = ask("deco_done_buy", "buy", mode.id, g.item, at, item.price) end
	adopting = nil
	if not mode or mode.ghost ~= g then return end
	if ok then
		letGo()
		show("look")
	else
		g.still = before
	end
end

-- The piece one looks at: the nearest box on the ray, but not one behind a wall.
local function pointed()
	local c, dir = eye()
	if not c then return nil end
	local hit, best, most = hitOf(c, dir, 18), nil, 18
	if hit then most = away(hit, c) + 0.5 end
	local home = near[mode.id]
	for id, row in home and home.rows or {} do
		local item = Catalogue.items[row.item]
		if not item then continue end
		local b = item.model and boxOf(item.model) or not item.model and { x0 = -0.15, y0 = -0.15, z0 = -0.15, x1 = 0.15, y1 = 0.15, z1 = 0.15 } or { x0 = -0.4, y0 = -0.4, z0 = 0, x1 = 0.4, y1 = 0.4, z1 = 0.8 }
		local h = math.rad(row.h)
		local ox, oy = c.x - row.x, c.y - row.y
		local from = { ox * math.cos(h) + oy * math.sin(h), -ox * math.sin(h) + oy * math.cos(h), c.z - row.z }
		local way = { dir.x * math.cos(h) + dir.y * math.sin(h), -dir.x * math.sin(h) + dir.y * math.cos(h), dir.z }
		local low, high = { b.x0, b.y0, b.z0 }, { b.x1, b.y1, b.z1 }
		local a, z = 0, most
		for i = 1, 3 do
			if math.abs(way[i]) < 1e-6 then
				if from[i] < low[i] or from[i] > high[i] then a = math.huge end
			else
				local t0, t1 = (low[i] - from[i]) / way[i], (high[i] - from[i]) / way[i]
				a, z = math.max(a, math.min(t0, t1)), math.min(z, math.max(t0, t1))
			end
		end
		if a <= z then best, most = id, a end
	end
	return best
end

local function pieceState(id: number)
	for _, p in mode.state and mode.state.pieces or {} do if p[1] == id then return p end end
	return nil
end
local function rowNear(id: number)
	local home = mode.id and near[mode.id]
	return home and home.rows and home.rows[id]
end

local function lamp(id: number, part: string)
	local row = rowNear(id)
	if not row or not Catalogue.items[row.item] or not Catalogue.items[row.item].lamp then return say(Homes.why("deco_lamp"), true) end
	local on, tone, level = Catalogue.light(row.light)
	if part == "on" then on = not on elseif part == "tone" then tone = tone % #Catalogue.TONES + 1 else level = level % #Catalogue.LEVELS + 1 end
	ask(nil, "light", mode.id, id, (if on then 100 else 0) + tone * 10 + level)
end

local function sell(id: number)
	local p = pieceState(id)
	if not p then return end
	if p[5] < 0 then return say(Homes.why("deco_not_yours"), true) end
	if mode.sure ~= id then
		-- The key twice: the first time it only asks.
		mode.sure = id
		local made = Catalogue.items[p[2]] and Catalogue.items[p[2]].fromItem
		say(if made then `{Homes.say("deco_take_down")}. {Homes.say("deco_sure")}` else `{Homes.say("deco_sell")} {LM.currency(p[5])}. {Homes.say("deco_sure")}`)
		LM.lifecycle.after(3000, function() if mode and mode.sure == id then mode.sure = nil end end)
		return
	end
	mode.sure = nil
	ask("deco_done_sell", "sell", mode.id, id, p[5])
end

-- Things of the game itself around `at`, the nearest first, and why there are none. Only what surely isn't the building.
-- hit: the place one looks at; what is found there goes by that place, since only the shape is sure to be there.
-- small: metres. kind: a model. Without either the lamps of the house stay.
local function clearable(radius: number, at, more: { hit: boolean?, small: number?, kind: string? })
	local ok, parts = pcall(function() return has(world, "parts") and world.parts(radius, at) or nil end)
	local view, me_ = Homes.nearby[mode.id], position()
	local found, seen, why = {}, {}, "deco_nothing"
	for _, p in if ok then list(parts) else {} do
		if p.kind ~= 12 or type(p.model) ~= "string" or (more.kind and p.model ~= more.kind) then continue end
		local spot = if more.hit then at else p.x and p
		if not spot or not Homes.isInside(view.inside, spot) then continue end
		local b = boxOf(p.model)
		if building(p.model) ~= false then
			why = "deco_big"
			continue
		end
		local size = math.max(b.x1 - b.x0, b.y1 - b.y0, b.z1 - b.z0)
		if (more.small and size > more.small) or (not more.hit and not more.kind and Catalogue.fixtures[p.model]) then continue end
		local door = false
		for _, d in list(view.doors) do if away(d, spot) < 1 then door = true end end
		local key_ = `{p.model} {round(spot.x, 0.01)} {round(spot.y, 0.01)} {round(spot.z, 0.01)}`
		if door or seen[key_] then continue end
		if not more.hit and not more.kind and (spot.z < me_.z - 1.3 or spot.z > me_.z + 2) then continue end -- another floor
		seen[key_] = true
		table.insert(found, { model = p.model, x = spot.x, y = spot.y, z = spot.z, d = if p.x then away(p, at) else size, size = size })
	end
	table.sort(found, function(a, b) return a.d < b.d end)
	return found, why
end
local function lookedAt()
	local c, dir = eye()
	local hit = c and hitOf(c, dir, 18)
	return hit and { x = hit.x, y = hit.y, z = hit.z }
end
-- The things at the place one looks at, and which of them is meant. The same key again goes to the next.
local function step()
	local at, old = lookedAt(), mode.part
	if not at then return end
	if old and away(old.at, at) < 0.4 then
		old.i = old.i % #old.list + 1
	else
		local found, why = clearable(0.6, at, { hit = true })
		if #found == 0 then return say(Homes.why(why), true) end
		mode.part = { at = at, list = found, i = 1 }
	end
	if has(marker, "set") then pcall(marker.set, "part", { x = mode.part.at.x, y = mode.part.at.y, z = mode.part.at.z, colour = "red", scale = 0.2 }) end
end
function unpart()
	if not mode.part then return end
	mode.part = nil
	if has(marker, "clear") then pcall(marker.clear, "part") end
end
local function clear(what: string)
	if not canHide then return say(Homes.why("deco_old"), true) end
	local at, found, why = position(), {}, "deco_nothing"
	if what == "aimed" or what == "kind" then
		local part = mode.part and mode.part.list[mode.part.i]
		local hit = lookedAt()
		if not part and hit then
			found, why = clearable(0.2, hit, { hit = true })
			part = found[1]
		end
		unpart()
		found = { part }
		if part and what == "kind" then
			-- All of its kind in this home, wherever they stand.
			local c = Homes.nearby[mode.id].inside
			local x, y, far = 0, 0, 0
			for _, corner in c.corners do x, y = x + corner.x / #c.corners, y + corner.y / #c.corners end
			local middle = { x = x, y = y, z = (c.bottom + c.top) / 2 }
			for _, corner in c.corners do far = math.max(far, away({ x = corner.x, y = corner.y, z = c.top }, middle)) end
			local all = clearable(math.min(50, far + 1), middle, { kind = part.model })
			for _, other in all do if away(other, part) > 0.5 then table.insert(found, other) end end
		end
	elseif at then
		found, why = clearable(set.around, { x = at.x, y = at.y, z = at.z }, { small = if what == "small" then 0.8 else nil })
	end
	if #found == 0 then return say(Homes.why(why), true) end
	local out = {}
	for i = 1, math.min(#found, 60) do out[i] = { model = found[i].model, x = found[i].x, y = found[i].y, z = found[i].z } end
	ask("deco_done_hide", "hide", mode.id, out)
end

---------------------------------------------------------------------------
-- A closer view: the piece turns in front of the player while the panel stays
---------------------------------------------------------------------------

function endView()
	local v = mode and mode.show
	if not v then return end
	mode.show = nil
	pcall(props.remove, v.prop)
	pcall(camera.clear, 300)
end
local function viewOf(name: string)
	endView()
	local item = Catalogue.items[name]
	local at, heading = position()
	if not item or not item.model or not at or not has(camera, "set", "clear") then return end
	local b = boxOf(item.model) or { x0 = -0.5, y0 = -0.5, z0 = 0, x1 = 0.5, y1 = 0.5, z1 = 1 }
	local size = math.max(b.x1 - b.x0, b.y1 - b.y0, b.z1 - b.z0)
	local far, h = size * 1.5 + 0.6, math.rad(heading)
	local fx, fy, rx, ry = -math.sin(h), math.cos(h), math.cos(h), math.sin(h)
	local spot = { x = at.x + fx * far, y = at.y + fy * far, z = at.z - 0.92 - math.min(b.z0, 0) }
	local ok, prop = pcall(props.create, { model = item.model, kind = "object", x = spot.x, y = spot.y, z = spot.z, rz = (heading + 150) % 360, collision = false })
	if not ok or not prop then return end
	-- Beside the middle, since the panel covers the right of the screen.
	local side, middle = far * 0.32, spot.z + (b.z0 + b.z1) / 2
	local shown = pcall(camera.set, { x = at.x + rx * side, y = at.y + ry * side, z = middle + size * 0.35 }, { x = spot.x + rx * side, y = spot.y + ry * side, z = middle }, 50, 300)
	if not shown then return pcall(props.remove, prop) end
	mode.show = { prop = prop, turn = (heading + 150) % 360, time = now() }
end

---------------------------------------------------------------------------
-- Trying models (staff)
---------------------------------------------------------------------------

local function rated(name: string) return rates[name] or { state = "on", rate = 0, lift = 0 } end
local function try(name: string)
	carry(name)
	mode.trying = name
end
local function rate(name: string, more)
	local r = table.clone(rated(name))
	for k, v in more do r[k] = v end
	if mode.busy then return end
	mode.busy = true
	local ok, why = question("deco_rate", name, r)
	if not mode then return end
	mode.busy = nil
	if not ok then return say(Homes.why(why), true) end
	rates[name] = r
	page({ rates = { { name, r.state, r.rate, r.lift } } })
end
local NEXT = { on = "unsold", unsold = "gone", gone = "on" }

---------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------

-- What was used last, so that the page names the right buttons.
local function device(what: string)
	if mode and mode.device ~= what then
		mode.device = what
		page({ device = what })
	end
end
-- True when the key goes down, and again and again while it is held.
local since = {}
local function key(name: string, repeats: boolean?): boolean
	if input.pressed(name) then
		since[name] = now() + 0.35
		device("keys")
		return true
	end
	if repeats and since[name] and input.down(name) and now() >= since[name] then
		since[name] = now() + 0.06
		return true
	end
	return false
end
-- The same for the controller. The sticks have no press of their own in input.pad_pressed.
local padNow, padWas = {}, {}
local function readPad()
	padWas = padNow
	padNow = has(input, "pad") and input.pad() or {}
end
local function button(name: string, repeats: boolean?): boolean
	local pressed
	if name == "ls" or name == "rs" then
		pressed = padNow[name] == true and padWas[name] ~= true
	else
		pressed = has(input, "pad_pressed") and input.pad_pressed(name) == true
	end
	local id = "pad " .. name
	if pressed then
		since[id] = now() + 0.35
		device("pad")
		return true
	end
	if repeats and since[id] and padNow[name] == true and now() >= since[id] then
		since[id] = now() + 0.06
		return true
	end
	return false
end
local function trigger(name: string): boolean
	local id = "pad " .. name
	if (tonumber(padNow[name]) or 0) < 0.5 then return false end
	if (tonumber(padWas[name]) or 0) < 0.5 then
		since[id] = now() + 0.35
		device("pad")
		return true
	end
	if since[id] and now() >= since[id] then
		since[id] = now() + 0.06
		return true
	end
	return false
end
local function start(fn, ...) LM.events.thread(fn, ...) end

local function turnBy(g, by: number, small: boolean)
	local step = if small then 1 elseif snap then 15 else 5
	if snap and not small and not Catalogue.items[g.item].on then
		local a = axis()
		g.turn = (a + round(g.turn - a, step) + by * step) % 360
	else
		g.turn = (g.turn + by * step) % 360
	end
end
-- A step beside, seen from the camera. It holds the piece still: the view would take it along otherwise.
local function nudge(g, ahead: number, side: number)
	local c = eye()
	local h = math.rad(if snap then axis() + round((c and c.heading or 0) - axis(), 90) else (c and c.heading or 0))
	if not g.still then g.still = table.clone(g.spot) end
	g.dx += -math.sin(h) * ahead + math.cos(h) * side
	g.dy += math.cos(h) * ahead + math.sin(h) * side
	g.from = nil
end

local function carryKeys(g)
	local small = input.down("shift")
	local step = if small then FINE else STEP
	local wheel = has(input, "wheel") and input.wheel() or 0
	if wheel ~= 0 then device("keys") end
	if wheel ~= 0 then turnBy(g, if wheel > 0 then 1 else -1, small) end
	if key("pageup", true) then g.up += step end
	if key("pagedown", true) then g.up -= step end
	if button("x", true) then g.up += step end
	if button("y", true) then g.up -= step end
	-- The triggers: LB with the d-pad is LeonidaMP's own (spawn menu, chat).
	if trigger("rt") then turnBy(g, 1, small) end
	if trigger("lt") then turnBy(g, -1, small) end
	-- The arrow keys stand for the d-pad in some runners: one step for both.
	if key("up", true) or button("up", true) then nudge(g, step, 0) end
	if key("down", true) or button("down", true) then nudge(g, -step, 0) end
	if key("right", true) or button("right", true) then nudge(g, 0, step) end
	if key("left", true) or button("left", true) then nudge(g, 0, -step) end
	if key("end") or button("rs") then g.still, g.from, g.dx, g.dy, g.up = nil, nil, 0, 0, 0 end
	if key("g") then snap = not snap end
	-- A piece picked up stays until the view moves on.
	if g.from then
		local c = eye()
		if c and (math.abs((c.heading - g.from.heading + 180) % 360 - 180) > 1.5 or math.abs(c.pitch - g.from.pitch) > 1.5) then
			g.still, g.from = nil, nil
			if Catalogue.items[g.item].on == "wall" then g.turn = 0 end -- it turns with the wall from here on
		end
	end
end

-- The side panel for fine steps: the piece stands still, and the page has the mouse.
local function fine(g)
	if not g.still then g.still = table.clone(g.spot) end
	g.from = nil
	show("fine")
end

-- Waits. The bench opens in the place of the mode.
local function work(home: number, id: number)
	local ok, why = question("deco_work", home, id)
	if not ok then
		if mode then return say(Homes.why(why), true) end
		return LM.events.notify(Homes.why(why), 5000)
	end
	stop()
end

local function lookKeys()
	if key("r") then return start(clear, if input.down("shift") then "kind" else "aimed") end
	if button("down") then return start(clear, "aimed") end
	if key("o") or button("right") then return step() end
	if key("z") or button("left") then return start(ask, "deco_done_undo", "undo", mode.id) end
	local id = mode.aim
	local row = id and rowNear(id)
	if not row then return end
	if key("mouse1") or button("a") then return carry(row.item, row) end
	if key("c") or button("y") then return carry(row.item) end
	if key("b") or button("x") then return start(ask, "deco_done_store", "store", mode.id, id) end
	if key("delete") then return start(sell, id) end
	if key("e") and Catalogue.items[row.item].bench then return start(work, mode.id, id) end
	if key("l") or button("up") then return start(lamp, id, "on") end
	if key("k") then return start(lamp, id, "tone") end
	if key("j") then return start(lamp, id, "level") end
end

local function tryKeys(g)
	local small = input.down("shift")
	if key("pageup", true) or button("up", true) then g.up += if small then FINE else STEP end
	if key("pagedown", true) or button("down", true) then g.up -= if small then FINE else STEP end
	local wheel = has(input, "wheel") and input.wheel() or 0
	if wheel ~= 0 then g.turn = (g.turn + (if wheel > 0 then 15 else -15)) % 360 end
	if key("end") then g.still = if g.still then nil else table.clone(g.spot) end
	local by = if key("right") or button("right") then 1 elseif key("left") or button("left") then -1 else 0
	local lift = math.clamp(round(rated(g.item).lift + g.up, 0.01), -3, 3)
	if key("mouse1") or button("a") then start(rate, g.item, { rate = 1, lift = lift }) by = 1 end
	if key("mouse2") or button("x") then start(rate, g.item, { rate = 2, lift = lift }) by = 1 end
	if key("delete") or button("y") then start(rate, g.item, { state = NEXT[rated(g.item).state], lift = lift }) end
	if by ~= 0 then
		for i, item in Catalogue.list do
			if item.id == g.item then
				local to = (i - 1 + by) % #Catalogue.list + 1
				if not Catalogue.list[to].model then to = (to - 1 + by) % #Catalogue.list + 1 end
				return try(Catalogue.list[to].id)
			end
		end
	end
end

-- What the strip at the bottom shows, sent only when it changes.
local function live()
	local out
	if (mode.view == "carry" or mode.view == "fine") and mode.ghost and mode.ghost.at then
		local g = mode.ghost
		out = { item = g.item, id = g.id or 0, angle = math.floor(g.at.h + 0.5) % 360, height = math.floor(g.up * 100 + 0.5), snap = snap,
			still = g.still ~= nil and g.from == nil, why = g.why and Homes.why(g.why) or "" }
		if mode.trying then
			local ok, state = pcall(function() return g.prop and has(props, "state") and props.state(g.prop) or nil end)
			local b = boxOf(Catalogue.items[g.item].model or "")
			out.made = if ok and type(state) == "string" then state else if g.prop then "pending" else "failed"
			out.size = b and string.format("%.2f × %.2f × %.2f m", b.x1 - b.x0, b.y1 - b.y0, b.z1 - b.z0) or ""
		end
	elseif mode.view == "look" then
		local row = mode.aim and rowNear(mode.aim)
		local p = row and pieceState(row.id)
		local part = mode.part
		if part then
			out = { id = 0, part = part.i, of = #part.list, size = string.format("%.1f m", part.list[part.i].size) }
		else
			out = if row then { item = row.item, id = row.id, light = row.light, worth = p and p[5] or -1,
				bench = if Catalogue.items[row.item].bench then true else nil } else { id = 0 }
		end
	else
		return
	end
	local sign = json.encode(out)
	if sign ~= sent then
		sent = sign
		page({ live = out })
	end
end

-- A menu of the core that leaves the player free has the same keys, and goes first. The core says whether one is open; an
-- older one doesn't, and the player's answer goes to the server alone: there it is ours to see it come, while we have the
-- keys, and to see the key that answers it.
local menu, core, asked = nil, nil, 0 -- id of the one that came; what the core said, and when
LM.network.listen("leonidamp:ui:menu", function(id)
	menu = if mode and (mode.view == "look" or mode.view == "carry") then id else nil
	asked = 0
end)
LM.network.listen("leonidamp:ui:close", function(id) if id == menu then menu = nil end end)
local function answering(): boolean
	if now() - asked > 0.1 then
		asked = now()
		local _, _, open_ = LM.core.prompt(resource .. ":deco", false)
		core = if type(open_) == "boolean" then open_ else nil
	end
	if core ~= nil then
		menu = nil
		return core
	end
	if menu == nil then return false end
	for _, name in { "enter", "backspace", "escape" } do if input.pressed(name) then menu = nil end end
	if has(input, "pad_pressed") and (input.pad_pressed("a") or input.pad_pressed("b")) then menu = nil end
	return true
end

local lastAim, lastLive = 0, 0
LM.lifecycle.listen("tick", function()
	if not mode then return end
	readPad()
	local v = mode.show
	if v and not v.still and now() - v.time > 0.03 then
		v.turn = (v.turn + (now() - v.time) * 35) % 360
		v.time = now()
		pcall(props.update, v.prop, { rz = v.turn })
	end
	if mode.view == "panel" then -- the page hears the controller itself
		menu = nil
		return
	end
	if mode.view == "fine" then
		if not mode.busy and mode.ghost then follow(mode.ghost) end
		if now() - lastLive > 0.08 then
			lastLive = now()
			live()
		end
		return
	end
	if answering() or (has(input, "overlay_busy") and input.overlay_busy()) then return end
	if key("tab") or (mode.view == "look" and button("rb")) then
		if not mode.trying then letGo() end
		return show("panel")
	end
	if key("backspace") or button("b") then
		if mode.view == "carry" and not mode.trying then
			letGo()
			return show("look")
		end
		return stop()
	end
	local g = mode.ghost
	if mode.view == "carry" and g then
		if mode.trying then
			tryKeys(g)
			g = mode.ghost
		elseif not mode.busy then
			carryKeys(g)
			if key("f") or button("ls") then return fine(g) end
			if key("mouse1") or button("a") then
				follow(g)
				start(put)
			elseif key("mouse2") then
				letGo()
				show("look")
			end
		end
		if mode and mode.ghost == g and not mode.busy then follow(g) end
	elseif mode.view == "look" then
		if now() - lastAim > 0.1 then
			lastAim = now()
			mode.aim = pointed()
			if mode.part then
				local at = lookedAt()
				if not at or away(at, mode.part.at) > 0.4 then unpart() end
			end
		end
		if not mode.busy then lookKeys() end
	end
	if mode and now() - lastLive > 0.08 then
		lastLive = now()
		live()
	end
end)

---------------------------------------------------------------------------
-- In and out of the mode
---------------------------------------------------------------------------

function stop()
	if not mode then return end
	letGo()
	endView()
	unpart()
	mode, adopting, menu = nil, nil, nil
	Homes.busy = false
	hold(false)
	focus(false)
	clean(false)
	page({ close = true })
end

-- Hurt, tied up or in jail: the server refuses everything, and the keys belong to the core then.
local function fit(): boolean
	local p = LM.sdk and LM.sdk.player
	if not p then return LM.sdk == nil end
	local m = p.metadata or {}
	return not m.isDead and not m.cuffed and not m.leonidamp_jail
end
local function open(trying: boolean, look_)
	if not fit() then return stop() end
	-- Before anything is taken away from the player: can the page come at all?
	if (type(IsNuiReady) == "function" and not IsNuiReady() and not loaded) or not focus(true) then
		stop()
		return LM.events.notify(Homes.why("deco_page"), 5000)
	end
	mode.opened, mode.look = now(), look_
	local items = {}
	for i, item in Catalogue.list do items[i] = { item.id, item.room, item.price, if item.lamp then 1 else 0, if item.model then 1 else 0, item.bench or "" } end
	for _, one in Catalogue.made do table.insert(items, { one.id, one.room, 0, if one.lamp then 1 else 0, 1, "" }) end
	local shared = LM.sdk and LM.sdk.shared and LM.sdk.shared.config or {}
	local list_ = {}
	for id, r in rates do table.insert(list_, { id, r.state, r.rate, r.lift }) end
	Homes.busy = true
	clean(true)
	page({ open = true, trying = trying, words = Homes.texts("deco_"), rooms = Catalogue.rooms, items = items, rates = list_,
		sign = shared.currency or "$", theme = look_.theme or "dark", motion = look_.motion or "full", dir = look_.dir, lang = LM.locale(Homes.locale),
		fine = true, kinds = true, device = mode.device or "keys", state = mode.state, here = (position()), waits = waits, tab = mode.tab, house = mode.house })
	show("panel")
end

-- For the page of the home, by the button "Decorate". In a thread or not. tab: "shop", "placed", "stored", "lights", "game"
-- (clearing) or "cleaner".
function Homes.decorate(id: number, tab: string?)
	if mode then return end
	if not canDraw or not canGhost or not has(camera, "get") then return LM.events.notify(Homes.why("deco_old"), 5000) end
	mode = { id = id, view = "panel", busy = true, tab = tab }
	local mine = mode
	start(function()
		local state, why = question("deco_open", id)
		if mode ~= mine then return end
		mine.busy = nil
		if type(state) ~= "table" then
			mode = nil
			return LM.events.notify(Homes.why(why), 5000)
		end
		mine.state = state
		local style = LM.events.callback("page_look")
		if Homes.household then mine.house = Homes.household(id) end
		if mode ~= mine then return end
		open(false, if type(style) == "table" then style else {})
	end)
end
LM.network.listen(CHANNEL .. "start", function(id) if type(id) == "number" then Homes.decorate(id) end end)
LM.network.listen(CHANNEL .. "try", function()
	if mode then return end
	if not canGhost then return LM.events.notify(Homes.why("deco_old"), 5000) end
	local mine = { trying = Catalogue.list[1].id, view = "panel", busy = true }
	mode = mine
	start(function()
		local style = LM.events.callback("page_look")
		if mode ~= mine then return end
		mine.busy = nil
		open(true, if type(style) == "table" then style else {})
	end)
end)
LM.network.listen(CHANNEL .. "rates", function(raw)
	learn(raw)
	if mode then page({ rates = list(raw) }) end
end)

local POST = {
	["end"] = function() stop() end,
	look = function()
		if not mode.trying then return show("look") end
		if mode.ghost then show("carry") else try(mode.trying) end
	end,
	choose = function(name) if mode.trying then try(name) elseif not (rates[name] and rates[name].state ~= "on") then carry(name) end end,
	keep = function(name, n) if Catalogue.items[name] then ask("deco_done_buy", "buy", mode.id, name, nil, Catalogue.items[name].price, n) end end,
	view = function(name) if name then viewOf(name) else endView() end end,
	-- Turned by hand, or held for who wants no motion.
	spin = function(by)
		local v = mode.show
		if not v or type(by) ~= "number" then return end
		v.still, v.turn = true, (v.turn + by) % 360
		pcall(props.update, v.prop, { rz = v.turn })
	end,
	-- View "fine": steps by the mouse. ahead, side and up in metres, turn in degrees.
	nudge = function(by)
		local g = mode.ghost
		if mode.view ~= "fine" or not g or type(by) ~= "table" then return end
		local function part(name: string, most: number): number
			local n = by[name]
			return if type(n) == "number" and n == n then math.clamp(n, -most, most) else 0
		end
		nudge(g, part("ahead", 1), part("side", 1))
		g.up += part("up", 1)
		g.turn = (g.turn + part("turn", 180)) % 360
	end,
	snap = function() snap = not snap end,
	put = function() if mode.view == "fine" and mode.ghost then follow(mode.ghost) put() end end,
	back = function() if mode.view == "fine" then show("carry") end end,
	drop = function() if mode.view == "fine" then letGo() show("look") end end,
	lights = function(on) ask(nil, "lights", mode.id, on) end,
	house = function(what, value) if Homes.householdAct then Homes.householdAct(mode.id, what, value) end end,
	take = function(id)
		local p = pieceState(id)
		if not p then return end
		if p[3] == 1 then
			local row = rowNear(id)
			if row then carry(row.item, row) end
		else
			carry(p[2], nil, id)
		end
	end,
	store = function(id) ask("deco_done_store", "store", mode.id, id) end,
	-- The page has asked "sure?" itself.
	sell = function(id, price) ask("deco_done_sell", "sell", mode.id, id, price) end,
	sell_all = function(_, price) ask("deco_done_sell", "sell_all", mode.id, price) end,
	light = function(id, code) ask(nil, "light", mode.id, id, code) end,
	undo = function() ask("deco_done_undo", "undo", mode.id) end,
	around = function(what) clear(if what == "small" then "small" else "around") end,
	show = function(spot) ask("deco_done_show", "show", mode.id, spot) end,
	rate = function(name, more) if mode.trying and Catalogue.items[name] and type(more) == "table" then rate(name, more) end end,
}
if type(RegisterNUICallback) == "function" then
	RegisterNUICallback("deco", function(d, reply)
		reply({ ok = true })
		if not mode or type(d) ~= "table" or type(d.what) ~= "string" or not POST[d.what] or (mode.busy and d.what ~= "end") then return end
		start(POST[d.what], d.a, d.b)
	end)
end

local lost, lostAt = 0, 0
LM.lifecycle.every(700, function()
	if not mode then return end
	if not fit() then return stop() end
	clean(true)
	if mode.id and mode.state then
		local view = Homes.nearby[mode.id]
		if Homes.inside ~= mode.id or not view or not (view.rights and view.rights.decorate) then return stop() end
	end
	if mode.opened and not loaded and now() - mode.opened > 6 then
		stop()
		return LM.events.notify(Homes.why("deco_page"), 5000)
	end
	if mode.opened and (mode.view == "panel" or mode.view == "fine") and type(IsNuiFocused) == "function" and not IsNuiFocused()
		and not (has(input, "overlay_busy") and input.overlay_busy()) then
		-- Taken from us once is the console or the like. Again and again is a page that is broken: then the player goes first.
		if now() - lostAt > 10 then lost = 0 end
		lost, lostAt = lost + 1, now()
		if lost > 2 or not focus(true) then
			stop()
			LM.events.notify(Homes.why("deco_page"), 5000)
		end
	end
end)
-- The page came (back): it knows nothing of what is open.
LM.lifecycle.listen("nui_ready", function(again)
	loaded = true
	if not again or not mode or not mode.opened then return end
	letGo()
	open(mode.trying ~= nil, mode.look or {})
end)

local function leave()
	stop()
	for id in table.clone(drawn) do undraw(id) end
	for id in table.clone(pins) do unpin(id) end
	near, rows = {}, {}
	if canShine then shine({}, nil) end
	if canHide then hide() end
end
LM.network.listen("leonidamp:client:unload", leave)
LM.lifecycle.listen("resource_stopping", leave)

---------------------------------------------------------------------------
-- A lamp or a bench one stands at, for everybody who may come in: the core's prompt, and lines of Focus
---------------------------------------------------------------------------

-- Waits.
local function switch(id: number, row, code: number)
	local ok, why = question("deco_light", id, row.id, code)
	if not ok then LM.events.notify(Homes.why(why), 5000) end
end
-- The lamps and benches of the home one is in, when one may use them: {row, ...}.
local function useful()
	local id = not mode and not Homes.busy and Homes.inside
	local view, home = id and Homes.nearby[id], id and near[id]
	local out = {}
	if not view or not view.rights or not view.rights.enter or not home or not home.rows then return nil, out, view end
	for _, row in home.rows do
		local item = Catalogue.items[row.item]
		if item and ((item.lamp and set.lights > 0) or item.bench) then table.insert(out, row) end
	end
	return id, out, view
end

local prompted = false
LM.lifecycle.every(150, function()
	local id, list_, view = useful()
	local at = id and position()
	local best, least = nil, 1.6
	for _, row in at and list_ or {} do
		-- On the ground: a pendant hangs over one's head.
		local d = math.sqrt((row.x - at.x) ^ 2 + (row.y - at.y) ^ 2)
		if d < least and math.abs(row.z - at.z) < 3 then best, least = row, d end
	end
	for _, place in best and list(view.places) or {} do if type(place) == "table" and place.x and away(place, at) < 2 then best = nil end end
	for _, door in best and list(view.doors) or {} do if away(door, at) < 2 then best = nil end end
	if not best then
		if prompted then LM.core.prompt(resource .. ":lamp", false) end
		prompted = false
		return
	end
	prompted = true
	local bench = Catalogue.items[best.item].bench
	if LM.core.prompt(resource .. ":lamp", Homes.say(if bench then "deco_key_work" elseif best.light >= 100 then "deco_prompt_off" else "deco_prompt_on")) == true then
		if bench then start(work, id, best.id) else start(switch, id, best, best.light + (if best.light >= 100 then -100 else 100)) end
	end
end)

local FOCUS = "leonidamp_spotlight"
local lines = {} -- id of a line -> what it was made of
local function chosen(_, choice)
	local data = type(choice) == "table" and choice.data
	local id, _, _ = useful()
	local row = type(data) == "table" and id == data.home and near[id].rows[data.piece]
	if not row then return end
	local what = choice.option
	if what == "work" then return start(work, id, row.id) end
	local on, tone, level = Catalogue.light(row.light)
	if on == nil then return end
	if what == "tone" then tone = tone % #Catalogue.TONES + 1 elseif what == "level" then level = level % #Catalogue.LEVELS + 1 else on = not on end
	start(switch, id, row, (if on then 100 else 0) + tone * 10 + level)
end
local function focusing()
	if type(call) ~= "function" then return end
	local id, list_, view = useful()
	local want, at = {}, position()
	if id and at then
		for _, row in list_ do row.d = away(row, at) end
		table.sort(list_, function(a, b) return a.d < b.d end)
		for i = 1, math.min(24, #list_) do
			local row = list_[i]
			local item = Catalogue.items[row.item]
			local options = {}
			if item.bench then
				table.insert(options, { id = "work", label = Homes.say("deco_key_work"), icon = "tool" })
			else
				table.insert(options, { id = "switch", label = Homes.say(if row.light >= 100 then "deco_focus_off" else "deco_focus_on"), icon = "info" })
				if view.rights.decorate then
					table.insert(options, { id = "tone", label = Homes.say("deco_focus_tone"), icon = "info" })
					table.insert(options, { id = "level", label = Homes.say("deco_focus_level"), icon = "info" })
				end
			end
			local z = row.z + (if item.lamp then Catalogue.BULB[item.lamp] else 0.6)
			want[`deco:{id}:{row.id}`] = { sign = `{signOf(row)} {row.light // 100} {#options}`, spec = { id = `deco:{id}:{row.id}`, kind = "zone",
				at = { x = row.x, y = row.y, z = z }, radius = 0.6, distance = 2.5, title = Homes.say("deco_item_" .. row.item), options = options, handler = chosen,
				data = { home = id, piece = row.id } } }
		end
	end
	for key_ in table.clone(lines) do
		if not want[key_] then
			call(FOCUS, "remove", key_)
			lines[key_] = nil
		end
	end
	for key_, one in want do
		if lines[key_] == one.sign then continue end
		if call(FOCUS, "add", one.spec) ~= true then return end -- it doesn't run, or takes no more: tried again
		lines[key_] = one.sign
	end
end
LM.lifecycle.every(1500, focusing)
LM.lifecycle.listen("leonidamp:spotlight:ready", function() table.clear(lines) end)
LM.lifecycle.listen("other_resource_started", function(name) if name == FOCUS then table.clear(lines) end end)
LM.lifecycle.listen("resource_stopping", function() for key_ in lines do call(FOCUS, "remove", key_) end end)
