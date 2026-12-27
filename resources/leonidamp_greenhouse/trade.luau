-- Peddlers and collectors: places staff put on the map with /place. Prices are config.luau's, and each deal is one exchange
-- of the core, so goods and money move together or not at all.

local say = Text.say

local function names(list): string
	local out = {}
	for name in list do table.insert(out, name) end
	table.sort(out)
	return table.concat(out, ", ")
end

local function listOf(place, lists)
	local stock = type(place.data) == "table" and place.data.stock
	return lists[stock] or lists.main
end

-- Still there after a menu, on their feet.
local function there(p, place): boolean
	return p.source ~= nil and Act.able(p) and LM.character.isNear(p, place, (place.radius or 2) + 3) == true
end

local function ask(p, title: string, most: number): number?
	local form = LM.ui.input(p, { title = title,
		fields = { { name = "count", label = say("howMany"), type = "number", min = 1, max = most, default = 1, required = true } } })
	return form and form.count
end

---------------------------------------------------------------------------
-- Peddlers
---------------------------------------------------------------------------

local function buy(p, _, place, list, item: string, count: number)
	if not there(p, place) then return Act.refuse(p, "unable") end
	if not LM.discord.at(p, place) then return end
	local ok, why = LM.inventory.buy(p, { { name = item, count = count, price = list.prices[item] } }, list.account or "cash", say("buyReason"))
	if ok then return Act.good(p, "bought", { count = count, item = Text.item(item) }) end
	if why == "not_enough_money" then return Act.refuse(p, "poor") end
	Act.explain(p, if why == "timeout" or why == "failed" then "unsure" else why)
end

LM.registry.registerPlaceType("glow_peddler", {
	radius = 2, icon = Config.icons.peddler, colour = "white", ped = "random",
	label = function() return say("peddler") end,
	prompt = function() return say("peddlerPrompt") end,
	description = function() return say("peddlerHelp") end,
	fields = { stock = Config.text.en.stock .. names(Config.peddlers) },
}, function(p, place)
	local list = listOf(place, Config.peddlers)
	if not list then return end
	if not Act.able(p) then return Act.refuse(p, "unable") end
	local items = {}
	for item, price in list.prices do
		table.insert(items, { label = Text.item(item), right = LM.currency(price), value = item })
	end
	table.sort(items, function(a, b) return a.label < b.label end)
	local item = LM.ui.menu(p, { title = say("peddler"), items = items })
	if type(item) ~= "string" or not list.prices[item] then return end
	local count = ask(p, Text.item(item), 100)
	if count then Act.alone(p, nil, buy, place, list, item, count) end
end)

---------------------------------------------------------------------------
-- Collectors
---------------------------------------------------------------------------

-- What they carry that this collector takes.
local function goods(p, list)
	local lines = {}
	for product in list.prices do
		for grade in Config.grades do
			local name = Rules.itemName(product, grade)
			local count = p:itemCount(name)
			if count > 0 then table.insert(lines, { product = product, grade = grade, name = name, count = count }) end
		end
	end
	table.sort(lines, function(a, b) return a.name < b.name end)
	return lines
end

local function sell(p, _, place, list, name: string?, count: number?)
	if not there(p, place) then return Act.refuse(p, "unable") end
	if not LM.discord.at(p, place) then return end
	local lines, takes = {}, {}
	for _, line in goods(p, list) do
		if not name or line.name == name then
			line.count = if name then count else line.count
			table.insert(lines, line)
			table.insert(takes, { name = line.name, count = line.count })
		end
	end
	if #lines == 0 then return Act.refuse(p, "nothing") end
	local total = Rules.worth(lines, list.prices, Config.grades)
	if total < 1 then return Act.refuse(p, "tooLittle") end
	-- The core refuses the whole deal when a single one of these is missing by then.
	local ok, why = LM.inventory.exchange(p, { take = takes, money = total, account = Config.payInto }, say("sellReason"))
	if not ok then
		return Act.explain(p, if why == "timeout" or why == "failed" then "unsure" else why, lines[1].name, lines[1].count)
	end
	Act.good(p, "sold", { money = LM.currency(total) })
	Act.alert(p, "sell")
end

LM.registry.registerPlaceType("glow_collector", {
	radius = 2, icon = Config.icons.collector, colour = "white", ped = "random",
	label = function() return say("collector") end,
	prompt = function() return say("collectorPrompt") end,
	description = function() return say("collectorHelp") end,
	fields = { stock = Config.text.en.stock .. names(Config.collectors) },
}, function(p, place)
	local list = listOf(place, Config.collectors)
	if not list then return end
	if not Act.able(p) then return Act.refuse(p, "unable") end
	local lines = goods(p, list)
	if #lines == 0 then return Act.refuse(p, "nothing") end
	local items = { { label = say("sellAll"), right = LM.currency(Rules.worth(lines, list.prices, Config.grades)), value = "*" } }
	for _, line in lines do
		table.insert(items, { label = `{line.count} x {Text.item(line.name)}`, value = line.name,
			right = LM.currency(Rules.worth({ line }, list.prices, Config.grades)) })
	end
	local name = LM.ui.menu(p, { title = say("collector"), items = items })
	if name == "*" then return Act.alone(p, nil, sell, place, list) end
	if type(name) ~= "string" then return end
	local count = ask(p, Text.item(name), math.max(1, p:itemCount(name)))
	if count then Act.alone(p, nil, sell, place, list, name, count) end
end)
