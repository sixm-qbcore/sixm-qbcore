-- The arithmetic, without the server: what a plant is at a given second, what a recipe takes, what a sale is worth.
-- Nothing here waits, saves or keeps a clock, so it is the same after a restart and in the tests.

Rules = {}

-- Seconds of the server's clock for so many minutes of the config.
function Rules.span(minutes: number, clock: number): number
	return math.max(1, math.floor(minutes * 60 / clock + 0.5))
end

function Rules.itemName(product: string, grade: number): string
	return product .. "_" .. grade
end

local function bits(n: number): number
	local count = 0
	while n > 0 do
		count += n % 2
		n //= 2
	end
	return count
end

function Rules.quality(def, tended: number): number
	local share = math.min(bits(tended), def.windows) / def.windows
	return math.floor(def.base + (100 - def.base) * share + 0.5)
end

function Rules.gradeOf(quality: number, grades): number
	local best = 1
	for i, grade in grades do
		if quality >= grade.at then best = i end
	end
	return best
end

-- A plant of `def` put down at `born` and tended in the windows `tended` (one bit each), at the second `at`.
function Rules.plant(def, born: number, tended: number, at: number, clock: number)
	local whole = Rules.span(def.minutes, clock)
	local age = math.max(0, at - born) -- a clock set back doesn't make it younger than new
	local ripe = age >= whole
	local over = if ripe and def.wither > 0 then age - whole - Rules.span(def.wither, clock) else -1
	local quality = Rules.quality(def, tended)
	local window = if ripe then nil else math.min(def.windows - 1, age * def.windows // whole)
	return {
		stage = if ripe then def.looks else 1 + math.min(def.looks - 1, age * def.looks // whole),
		ripe = ripe and over < 0,
		withered = over >= 0,
		witheredFor = math.max(0, over),
		left = math.max(0, whole - age),
		window = window,
		wants = window ~= nil and math.floor(tended / 2 ^ window) % 2 == 0,
		quality = quality,
		crop = math.floor(def.crop[1] + (def.crop[2] - def.crop[1]) * quality / 100 + 0.5),
	}
end

-- What `runs` of a recipe take from pockets where have(item) is a count, and the grade that comes out.
-- Nil, the item and the count when something is missing.
function Rules.craft(recipe, runs: number, have, products, grades)
	local takes, sum, graded = {}, 0, 0
	for _, line in recipe.uses do
		local item, need = line[1], line[2] * runs
		local left = need
		if products[item] then
			for grade = #grades, 1, -1 do
				local name = Rules.itemName(item, grade)
				local part = math.min(left, have(name))
				if part > 0 then
					table.insert(takes, { name = name, count = part })
					sum += grade * part
					graded += part
					left -= part
				end
			end
		elseif have(item) >= need then
			table.insert(takes, { name = item, count = need })
			left = 0
		end
		if left > 0 then return nil, item, need end
	end
	return takes, if graded > 0 then sum // graded else 1
end

-- lines = {{product, grade, count}}. One rounding for the whole sale, downwards: in pieces it never pays more.
function Rules.worth(lines, prices, grades): number
	local total = 0
	for _, line in lines do
		total += line.count * prices[line.product] * grades[line.grade].value
	end
	return total // 100
end

-- What is wrong with the settings, in words for the owner. Empty: nothing.
function Rules.check(config)
	local wrong = {}
	local function need(ok, text) if not ok then table.insert(wrong, text) end end
	local function count(n, least) return type(n) == "number" and n >= least and n % 1 == 0 and n < math.huge end
	local function known(item) return config.products[item] ~= nil or config.items[item] ~= nil end
	need(type(config.clock) == "number" and config.clock > 0 and config.clock < math.huge, "clock is a number above 0")
	for _, name in { "clearHours", "deletedHours", "abandonedDays" } do
		need(type(config[name]) == "number" and config[name] >= 0, `{name} is 0 or more`)
	end
	need(type(config.sweep) == "number" and config.sweep >= 1, "sweep is 1 or more")
	need(config.gap >= 2, "gap is 2 or more")
	need(#config.grades > 0 and config.grades[1].at == 0, "the first grade starts at 0")
	for id, def in config.species do
		need(config.items[def.spore] ~= nil, `species.{id}: unknown spore`)
		need(config.products[def.makes] ~= nil, `species.{id}: makes one of products`)
		need(def.minutes > 0 and def.wither >= 0, `species.{id}: minutes above 0, wither 0 or more`)
		need(count(def.looks, 1) and count(def.windows, 1) and def.windows <= 30, `species.{id}: looks from 1, windows from 1 to 30`)
		need(count(def.crop[1], 1) and count(def.crop[2], def.crop[1]), `species.{id}: crop from 1`)
	end
	for id, def in config.benches do
		need(config.items[def.item] ~= nil, `benches.{id}: unknown item`)
		for _, name in def.blends do need(config.blends[name] ~= nil, `benches.{id}: no blend {name}`) end
	end
	for id, def in config.blends do
		need(config.products[def.makes] ~= nil and count(def.count, 1) and count(def.most, 1), `blends.{id}: makes, count and most`)
		for _, line in def.uses do need(known(line[1]) and count(line[2], 1), `blends.{id}: unknown item {line[1]}`) end
	end
	for id, list in config.peddlers do
		for item, price in list.prices do need(config.items[item] ~= nil and count(price, 0), `peddlers.{id}: {item}`) end
	end
	for id, list in config.collectors do
		for item, price in list.prices do need(config.products[item] ~= nil and count(price, 0), `collectors.{id}: {item}`) end
	end
	return wrong
end
