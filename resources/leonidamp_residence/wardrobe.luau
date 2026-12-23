-- Server. Outfits kept at home. Of "homes".
--
-- An outfit is what a character wore when they kept it: only what they had paid for can be in it. It goes back into the same
-- two places the character's clothes are kept in, "clothes" (leonidamp_clothing) and "look" (leonidamp_character).

local say, q = Homes.say, Homes.q
-- The parts of a look that are clothes. The rest is the person: face, hair, body.
local GARMENTS = { "top", "jacket", "dress", "legs", "shoes", "gloves", "hat", "glasses", "mask", "neck", "piercing", "watch", "bracelet", "ring" }

local function worn(p)
	local out, look, clothes = {}, p:getMeta("look"), p:getMeta("clothes")
	if type(look) == "table" then
		out.look = {}
		for _, key in GARMENTS do out.look[key] = look[key] end
	end
	if type(clothes) == "table" then out.clothes = table.clone(clothes) end
	return if out.look or out.clothes then out else nil
end

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for key, value in a do
		if not same(value, b[key]) then return false end
	end
	for key in b do
		if a[key] == nil then return false end
	end
	return true
end
-- Clothes that were paid for and are in no outfit: putting something else on would end them.
local function unkept(p, list): boolean
	local now_ = worn(p)
	if not now_ then return false end
	for _, outfit in list do
		if same(outfit.worn, now_) then return false end
	end
	return true
end

-- Waits.
local function load(p)
	local rows = Homes.read("SELECT slot, name, worn FROM leonidamp_residence_outfits WHERE citizenid = ? ORDER BY slot", p.citizenid)
	if not rows then return nil end
	local list = {}
	for _, row in rows do
		local ok, value = pcall(json.decode, row.worn)
		table.insert(list, { slot = tonumber(row.slot), name = row.name, worn = if ok and type(value) == "table" then value else {} })
	end
	return list
end

-- Waits. Both parts in one change of the core, or neither; then their game is asked to dress them again.
local function wear(p, outfit)
	local meta = {}
	if type(outfit.worn.look) == "table" and type(p:getMeta("look")) == "table" then
		local look = table.clone(p:getMeta("look"))
		for _, key in GARMENTS do look[key] = outfit.worn.look[key] end
		meta.look = look
	end
	if type(outfit.worn.clothes) == "table" then meta.clothes = outfit.worn.clothes end
	if next(meta) == nil then return nil, "no_wardrobe" end
	local ok = p:exchange({ meta = meta }, say("outfits"))
	if not ok then return nil, "no_wardrobe" end
	if p.source then LM.network.send(p.source, Homes.CHANNEL .. "dress") end
	return true
end

-- Waits. `valid`: whether they still stand there and may.
function Homes.wardrobe(p, home, valid)
	while valid() do
		local list = load(p)
		if not list then return nil, "database" end
		if not valid() then return nil, "too_far" end
		local rows = {}
		if #list < Config.outfits then rows[1] = { label = say("outfitSave"), value = "save", icon = "check" } end
		for _, outfit in list do table.insert(rows, { label = outfit.name, value = outfit }) end
		local pick = p:menu({ title = say("outfits"), subtitle = home.name, items = rows })
		if not pick then return true end
		if not valid() then return nil, "too_far" end
		if pick == "save" then
			local now_ = worn(p)
			if not now_ then return nil, "no_wardrobe" end
			local form = p:input({ title = say("outfitSave"), fields = { { name = "name", label = say("outfitName"), min = 1, max = 24, required = true } } })
			local name = form and Homes.cleaned(form.name, 1, 24)
			if not name then continue end
			if not valid() then return nil, "too_far" end
			now_ = worn(p)
			local fresh = now_ and load(p)
			if not fresh then return nil, "database" end
			if #fresh >= Config.outfits then return nil, "full" end
			local slot = 1
			for _, outfit in fresh do slot = math.max(slot, outfit.slot + 1) end
			if not Homes.write({ q("INSERT INTO leonidamp_residence_outfits(citizenid, slot, name, worn) VALUES(?, ?, ?, ?)", p.citizenid, slot, name, json.encode(now_)) }) then
				return nil, "database"
			end
			LM.ui.notify(p, say("outfitKept", { name = name }), "success")
			continue
		end
		local what = p:menu({ title = pick.name, items = { { label = say("outfitWear"), value = "wear" }, { label = say("outfitDrop"), value = "drop" } } })
		if not what then continue end
		if not valid() then return nil, "too_far" end
		if what == "wear" and unkept(p, list) then
			if not p:confirm(pick.name, say("askWear", { name = pick.name })) then continue end
			if not valid() then return nil, "too_far" end
		end
		if what == "wear" then
			local ok, why = wear(p, pick)
			if not ok then return nil, why end
			LM.ui.notify(p, say("outfitWorn", { name = pick.name }), "success")
			return true
		end
		if not Homes.write({ q("DELETE FROM leonidamp_residence_outfits WHERE citizenid = ? AND slot = ?", p.citizenid, pick.slot) }) then return nil, "database" end
		LM.ui.notify(p, say("outfitGone", { name = pick.name }))
	end
	return nil, "too_far"
end
