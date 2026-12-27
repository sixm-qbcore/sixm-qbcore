-- The arithmetic, without the server: what a recipe is, what one piece takes and gives, what a character may still make.
-- Nothing here waits, saves or keeps a clock, so it is the same after a restart and in the tests.
--
-- The shape of a recipe (`makes`, `count`, `seconds`, `needs`) and the way it is checked when another script brings one are
-- adapted from Phantom Inventory by BlckPhantom (Copyright (c) 2026 Zach Insco, MIT, commit 7d209381, server.luau
-- `add_recipe`; see LICENSE-phantom.txt). Changed: benches, categories, tools, mending, limits, and a reason for each refusal.

Rules = {}

local HOUR = 3600

local function whole(n: any, least: number, most: number): boolean
	return type(n) == "number" and n % 1 == 0 and n >= least and n <= most
end

local function percent(n: any): boolean
	return type(n) == "number" and n > 0 and n <= 100
end

local function plain(name: any, most: number): boolean
	return type(name) == "string" and #name <= most and name:match("^[%w_%-]+$") ~= nil
end

local function round(n: number): number
	return math.floor(n * 100 + 0.5) / 100
end

function Rules.copy(value: any): any
	if type(value) ~= "table" then return value end
	local out = {}
	for k, v in value do out[k] = Rules.copy(v) end
	return out
end

local function materials(list: any)
	if type(list) ~= "table" then return nil end
	local out = {}
	for name, count in list do
		if not plain(name, 40) or not whole(count, 1, 1000) then return nil end
		table.insert(out, { name = name, count = count })
	end
	if #out == 0 or #out > 10 then return nil end
	table.sort(out, function(a, b) return if a.count == b.count then a.name < b.name else a.count > b.count end)
	return out
end

-- A recipe as the rest works with it, or nil and why: "bad_id", "bad_bench", "bad_category", "bad_item", "bad_count",
-- "bad_seconds", "bad_needs", "bad_tool", "bad_limit", "bad_label", "bad_requires".
function Rules.recipe(spec: any, config)
	if type(spec) ~= "table" or not plain(spec.id, 40) then return nil, "bad_id" end
	local benches, list = {}, if type(spec.bench) == "table" then spec.bench else { spec.bench }
	for _, kind in list do
		if type(kind) ~= "string" or not config.benches[kind] then return nil, "bad_bench" end
		benches[kind] = true
	end
	if next(benches) == nil then return nil, "bad_bench" end
	if not table.find(config.categories, spec.category) then return nil, "bad_category" end
	if (spec.makes == nil) == (spec.mends == nil) or not plain(spec.makes or spec.mends, 40) then return nil, "bad_item" end
	if spec.mends and (not percent(spec.by) or spec.count ~= nil) then return nil, "bad_count" end
	if spec.makes and spec.count ~= nil and not whole(spec.count, 1, 100) then return nil, "bad_count" end
	if not whole(spec.seconds, 1, HOUR) then return nil, "bad_seconds" end
	local needs = materials(spec.needs)
	if not needs then return nil, "bad_needs" end
	local tool = spec.tool
	if tool ~= nil then
		if type(tool) ~= "table" or not plain(tool.item, 40) or not percent(tool.wear) or tool.item == spec.mends then return nil, "bad_tool" end
		tool = { item = tool.item, wear = tool.wear }
	end
	for _, line in needs do
		if line.name == spec.makes or line.name == spec.mends or (tool and line.name == tool.item) then return nil, "bad_needs" end
	end
	if spec.perHour ~= nil and not whole(spec.perHour, 0, 1000) then return nil, "bad_limit" end
	if spec.label ~= nil and (type(spec.label) ~= "string" or not utf8.len(spec.label) or utf8.len(spec.label) > 60
		or not spec.label:match("%S") or spec.label:match("%c")) then return nil, "bad_label" end
	if spec.requires ~= nil and (type(spec.requires) ~= "string" or #spec.requires > 64 or not spec.requires:match("%S")) then return nil, "bad_requires" end
	return {
		id = spec.id, benches = benches, category = spec.category, makes = spec.makes, mends = spec.mends, by = spec.by,
		count = if spec.makes then spec.count or 1 else 1, seconds = spec.seconds, needs = needs, tool = tool,
		perHour = spec.perHour or 0, label = spec.label, requires = spec.requires,
	}
end

function Rules.itemsOf(recipe)
	local names = { recipe.makes or recipe.mends }
	for _, line in recipe.needs do table.insert(names, line.name) end
	if recipe.tool then table.insert(names, recipe.tool.item) end
	return names
end

-- What is left of a thing that wears, in percent. leonidamp_farm keeps its pickaxe the same way.
function Rules.left(metadata: any): number
	local left = type(metadata) == "table" and tonumber(metadata.left)
	return if left and left == left then math.clamp(left, 0, 100) else 100
end

-- The pockets by name: {have = {name = count}, slots = {name = {item, ...}}}, the most worn first.
function Rules.pockets(items: any)
	local have, slots = {}, {}
	for _, item in if type(items) == "table" then items else {} do
		have[item.name] = (have[item.name] or 0) + item.count
		if not slots[item.name] then slots[item.name] = {} end
		table.insert(slots[item.name], item)
	end
	for _, list in slots do
		table.sort(list, function(a, b)
			local x, y = Rules.left(a.metadata), Rules.left(b.metadata)
			return if x == y then a.slot < b.slot else x < y
		end)
	end
	return { have = have, slots = slots }
end

---------------------------------------------------------------------------
-- Limits
---------------------------------------------------------------------------

-- Pieces still allowed in this hour and the seconds until it starts again. Nil: no limit.
function Rules.allowance(recipe, book, at: number)
	if recipe.perHour == 0 then return nil end
	local line = book.made[recipe.id]
	if not line or at - line.at >= HOUR or line.at > at then return recipe.perHour, 0 end
	return math.max(0, recipe.perHour - line.n), HOUR - (at - line.at)
end

-- One more piece in the book. Lines of an hour that is over go.
function Rules.count(recipe, book, at: number)
	for id, line in table.clone(book.made) do
		if at - line.at >= HOUR or line.at > at then book.made[id] = nil end
	end
	if recipe.perHour == 0 then return end
	local line = book.made[recipe.id] or { n = 0, at = at }
	book.made[recipe.id] = { n = line.n + 1, at = line.at }
end

-- What a character's metadata holds, whatever is in there.
function Rules.book(raw: any)
	local book = { step = 0, made = {}, shelf = {} }
	if type(raw) ~= "table" then return book end
	book.step = if whole(raw.step, 0, 2 ^ 50) then raw.step else 0
	for id, line in if type(raw.made) == "table" then raw.made else {} do
		if type(id) == "string" and type(line) == "table" and whole(line.n, 0, 1e6) and whole(line.at, 0, 2 ^ 50) then
			book.made[id] = { n = line.n, at = line.at }
		end
	end
	for _, entry in if type(raw.shelf) == "table" then raw.shelf else {} do
		if type(entry) == "table" and type(entry.name) == "string" and whole(entry.count, 1, 1e6) then table.insert(book.shelf, Rules.copy(entry)) end
	end
	return book
end

---------------------------------------------------------------------------
-- One piece
---------------------------------------------------------------------------

local function worn(pockets, name: string)
	local item = (pockets.slots[name] or {})[1]
	return if item and Rules.left(item.metadata) < 100 then item else nil
end

local function pinned(item)
	return { name = item.name, count = 1, slot = item.slot, metadata = item.metadata or {} }
end

local function with_left(item, left: number)
	local metadata = Rules.copy(item.metadata) or {}
	metadata.left = if left >= 100 then nil else round(left)
	return { name = item.name, count = 1, metadata = metadata }
end

-- What keeps a piece from being made: nil, or a text and its values.
function Rules.obstacle(recipe, pockets): (string?, any)
	if recipe.mends and not worn(pockets, recipe.mends) then return "nothingWorn", { item = recipe.mends } end
	if recipe.tool and not pockets.slots[recipe.tool.item] then return "noTool", { item = recipe.tool.item } end
	for _, line in recipe.needs do
		if (pockets.have[line.name] or 0) < line.count then return "missing", { item = line.name, count = line.count } end
	end
	return nil
end

-- What one piece takes and gives: take, back (the tool, unless it broke), product, broke. Ask Rules.obstacle first.
function Rules.piece(recipe, pockets)
	local take, back, broke = {}, {}, nil
	if recipe.tool then
		local item = pockets.slots[recipe.tool.item][1]
		table.insert(take, pinned(item))
		local left = Rules.left(item.metadata) - recipe.tool.wear
		if left > 0.001 then table.insert(back, with_left(item, left)) else broke = item.name end
	end
	local product
	if recipe.mends then
		local item = worn(pockets, recipe.mends)
		table.insert(take, pinned(item))
		product = with_left(item, Rules.left(item.metadata) + recipe.by)
	else
		product = { name = recipe.makes, count = recipe.count }
	end
	for _, line in recipe.needs do table.insert(take, { name = line.name, count = line.count }) end
	return { take = take, back = back, product = product, broke = broke }
end

-- How many pieces the pockets are good for.
function Rules.most(recipe, pockets): number
	local most = math.huge
	for _, line in recipe.needs do most = math.min(most, (pockets.have[line.name] or 0) // line.count) end
	if recipe.tool then
		local pieces = 0
		for _, item in pockets.slots[recipe.tool.item] or {} do pieces += math.ceil(Rules.left(item.metadata) / recipe.tool.wear - 0.001) end
		most = math.min(most, pieces)
	end
	if recipe.mends then
		local pieces = 0
		for _, item in pockets.slots[recipe.mends] or {} do pieces += math.ceil((100 - Rules.left(item.metadata)) / recipe.by - 0.001) end
		most = math.min(most, pieces)
	end
	return most
end

-- What is wrong with the settings, in words for the owner. Empty: nothing.
function Rules.check(config)
	local wrong = {}
	local function need(ok, text) if not ok then table.insert(wrong, text) end end
	need(type(config.reach) == "number" and config.reach > 0 and config.reach <= 20, "reach is above 0 and at most 20")
	need(whole(config.queue, 1, 50), "queue is a whole number from 1 to 50")
	need(whole(config.room, 0, 1000), "room is a whole number from 0")
	need(whole(config.shelf, 1, 40), "shelf is a whole number from 1 to 40")
	need(type(config.settle) == "number" and config.settle > 0, "settle is above 0")
	need(whole(config.added.most, 0, 500) and whole(config.added.perHour, 0, 1000), "added: most and perHour are whole numbers from 0")
	local seen = {}
	for i, spec in config.recipes do
		local recipe, why = Rules.recipe(spec, config)
		local id = type(spec) == "table" and tostring(spec.id) or tostring(i)
		need(recipe ~= nil, `recipe {id}: {why}`)
		need(not seen[id], `recipe {id}: the id is there twice`)
		seen[id] = true
	end
	return wrong
end
