-- The words, the items, and what can be made at each kind of bench: the recipes of config.luau and those of other resources.

Text = {}
local function words() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local say = LM.messages(words, Config.text.en)
Text.say, Text.words = say, words

function Text.entry(list: string, key: string)
	return (words()[list] or {})[key] or Config.text.en[list][key]
end

function Text.item(name: string): string
	local item = LM.sdk.shared.items[name]
	return item and item.label or name
end

for name, def in Config.items do
	LM.registry.registerItem(name, {
		weight = def.weight, stack = def.stack, use = def.use,
		label = function() return Text.entry("items", name)[1] end,
		description = function() return Text.entry("items", name)[2] end,
	})
end

Recipes = {}
local list, byId = {}, {} -- in the order they are shown; id -> recipe
local added = 0

for _, problem in Rules.check(Config) do print("config.luau: " .. problem) end
for _, spec in Config.recipes do
	local recipe = Rules.recipe(spec, Config)
	if recipe and not byId[recipe.id] then
		byId[recipe.id] = recipe
		table.insert(list, recipe)
	end
end

-- A weapon or its rounds. The core says what is a weapon, leonidamp_arsenal what are rounds.
local refused = {}
local function weapon(name: string): boolean
	local item = LM.sdk.shared.items[name]
	local is
	if item and item.weapon then
		is = not table.find(Config.harmless, item.weapon)
	else
		local ok, known = pcall(call, "leonidamp_arsenal", "supported", name)
		is = ok and known ~= nil
	end
	if is and not refused[name] then
		refused[name] = true
		print(`no bench makes "{name}": it is a weapon or its rounds`)
	end
	return is
end

function Recipes.get(id: any)
	return type(id) == "string" and byId[id] or nil
end

function Recipes.label(recipe): string
	if recipe.label then return recipe.label end
	local item = Text.item(recipe.makes or recipe.mends)
	return if recipe.mends then say("mend", { item = item }) else item
end

-- Whether it can be made at this kind of bench on this server now.
function Recipes.usable(recipe, kind: string): boolean
	if byId[recipe.id] ~= recipe or not recipe.benches[kind] then return false end
	for _, name in Rules.itemsOf(recipe) do
		if not LM.sdk.shared.items[name] then return false end
	end
	return not weapon(recipe.makes or recipe.mends)
end

function Recipes.at(kind: string)
	local found = {}
	for _, recipe in list do
		if Recipes.usable(recipe, kind) then table.insert(found, recipe) end
	end
	return found
end

-- Whose recipe it is: the platform says who calls. Without that function the recipe names its resource, which has to run.
local function owner_of(spec): string?
	if type(invoking) == "function" then return invoking() end
	local name = spec.resource
	if type(name) ~= "string" or name == resource or #name > 60 or not name:match("^[%w_%-]+$") then return nil end
	local _, why = call(name, "leonidamp_is_it_there")
	return if type(why) == "string" and why:find("is not running", 1, true) then nil else name
end

-- True and the id it has here, or nil and why. The same id again takes the place of the one before.
function Recipes.add(spec: any)
	local owner = type(spec) == "table" and owner_of(spec)
	if not owner then return nil, "bad_resource" end
	local recipe, why = Rules.recipe(spec, Config)
	if not recipe then return nil, why end
	recipe.id = owner .. ":" .. spec.id
	recipe.owner = owner
	if spec.perHour == nil then recipe.perHour = Config.added.perHour end
	local old = byId[recipe.id]
	if old then
		list[table.find(list, old)] = recipe
	elseif added >= Config.added.most then
		return nil, "full"
	else
		added += 1
		table.insert(list, recipe)
	end
	byId[recipe.id] = recipe
	return true, recipe.id
end

function Recipes.dropOwner(owner: string)
	for _, recipe in table.clone(list) do
		if recipe.owner == owner then
			byId[recipe.id] = nil
			table.remove(list, table.find(list, recipe))
			added -= 1
		end
	end
end
