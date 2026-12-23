-- What the inventory screen shows of an item besides its name: what kind of thing it is, how rare, how worn, and where
-- somebody would wear or hold it. All of it can be said in the item's definition (`kind`, `rarity`, `gear`); for the
-- rest there is a good guess here, so that older configs and other resources' items look right without a change.
-- The ranks of rarity and the gear places are after Phantom Inventory by BlckPhantom (MIT, see LICENSE-phantom.txt).

local Looks = {}
Core.looks = Looks

Looks.KINDS = { "food", "drink", "care", "weapon", "gear", "other" } -- in the order things are sorted in
Looks.RARITIES = { "common", "uncommon", "rare", "epic", "legendary" }
Looks.PLACES = { "phone", "radio", "backpack", "mask", "armour", "tool" }

local RARE = {
	lockpick = "uncommon", radio = "uncommon", handcuffs = "uncommon", medkit = "uncommon", machete = "uncommon", pistol = "uncommon",
	defib = "rare", repairkit = "rare", molotov = "rare", flashbang = "rare", binoculars = "uncommon", gemstone = "rare",
	rifle = "epic", grenade = "epic", stickybomb = "epic", goldwatch = "epic", goldbar = "epic",
}

-- The first line one of whose words is in the item's name says its kind; the narrow words come first.
local WORDS = {
	{ "gear", "fishing", "phone", "radio", "flashlight", "toolbox", "repair", "lockpick", "jerrycan", "pickaxe" },
	{ "weapon", "ammo", "rounds", "bullet", "magazine", "pistol", "rifle", "shotgun", "carbine", "revolver", "taser", "gun",
		"sidearm", "marksman", "longrange", "scatter_", "compact_", "support_", "launch_", "shock_", "knife", "machete", "dagger", "grenade", "bomb", "molotov", "explosive" },
	{ "care", "bandage", "gauze", "medkit", "first_aid", "firstaid", "defib", "pill", "painkiller", "antibiotic" },
	{ "drink", "water", "cola", "soda", "juice", "lemonade", "coffee", "beer", "wine", "whisk", "vodka", "tequila" },
	{ "food", "bread", "sandwich", "burger", "taco", "pizza", "hotdog", "donut", "apple", "orange", "banana", "mango", "fish", "shrimp", "meal" },
	{ "gear", "rope", "cuff", "tool", "wrench", "hammer", "crowbar", "drill", "light", "binocular", "backpack", "daypack", "haulbag",
		"duffel", "mask", "vest", "armour", "armor", "helmet", "tape" },
}
local GEAR = {
	{ "phone", "phone" }, { "radio", "radio", "walkie" }, { "backpack", "backpack", "daypack", "haulbag", "duffel" },
	{ "mask", "mask", "balaclava" }, { "armour", "vest", "armour", "armor" },
}

local function match(name: string, lines): string?
	local low = name:lower()
	for _, line in lines do
		for i = 2, #line do
			if low:find(line[i], 1, true) then
				return line[1]
			end
		end
	end
	return nil
end

local function guess(name: string, def)
	local use = Core.registry.uses[name]
	local kind
	if def.weapon then
		local w = Config.weaponHashes[def.weapon]
		kind = w and w.lethal and "weapon" or "gear"
	elseif use and (use.hunger or use.thirst) then
		kind = (use.hunger or 0) >= (use.thirst or 0) and "food" or "drink"
	elseif use and use.health then
		kind = "care"
	end
	return kind or match(name, WORDS) or "other"
end

-- {kind, rarity, gear}. Kept until the item is registered again: its definition is another table then.
local known = setmetatable({}, { __mode = "k" })
function Looks.of(name: string)
	local def = Core.shared.items[name]
	if not def then
		return { kind = "other", rarity = "common" }
	end
	local looks = known[def]
	if not looks then
		looks = {
			kind = table.find(Looks.KINDS, def.kind) and def.kind or guess(name, def),
			rarity = table.find(Looks.RARITIES, def.rarity) and def.rarity or RARE[name] or "common",
			gear = table.find(Looks.PLACES, def.gear) and def.gear or match(name, GEAR),
		}
		known[def] = looks
	end
	return looks
end

-- What is left of one thing, 0 to 100, when its data says so: `durability`, or `left` as the tools of leonidamp_farm.
function Looks.condition(metadata: any): number?
	if type(metadata) ~= "table" then
		return nil
	end
	local n = metadata.durability
	if type(n) ~= "number" then
		n = metadata.left
	end
	if type(n) ~= "number" or n ~= n then
		return nil
	end
	return math.clamp(math.floor(n + 0.5), 0, 100)
end

-- The places on a body and what is there now. A view: everything stays in the pockets, or with the resource that keeps it.
--   state: "hand", "worn", "carried" (in the pockets), "none"
function Looks.gear(source: number, c)
	local slots, found, held = {}, {}, nil
	for slot in c.inventory.items do
		table.insert(slots, slot)
	end
	table.sort(slots)
	for _, slot in slots do
		local item = c.inventory.items[slot]
		local def = Core.shared.items[item.name]
		if def then
			local place = Looks.of(item.name).gear
			local line = { slot = slot, name = item.name, label = def.label, condition = Looks.condition(item.metadata) }
			if place and not found[place] then
				found[place] = line
			end
			if def.weapon and not held and Core.weapons.held(c, def.weapon) then
				held = line
			end
		end
	end
	-- Their bag is kept by leonidamp_backpacks, their clothes by leonidamp_clothing: neither has to be there.
	local ok, kind = pcall(call, "leonidamp_backpacks", "wearing", source)
	local bag = ok and type(kind) == "string" and Core.shared.items[kind]
	local clothes = c.metadata.clothes
	local out = {}
	for i, place in Looks.PLACES do
		local line = if place == "tool" then held else found[place]
		if place == "backpack" and bag then
			line = { name = kind, label = bag.label, state = "worn" }
		elseif place == "mask" and type(clothes) == "table" and clothes.face then
			line = { name = "mask", state = "worn" }
		elseif line then
			line.state = if place == "tool" then "hand" else "carried"
		else
			line = { state = "none" }
		end
		line.place = place
		out[i] = line
	end
	return out
end
