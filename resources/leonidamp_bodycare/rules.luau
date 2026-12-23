-- What a hit, time and a bandage do to a body. Only numbers and tables here: no player, no network, no clock.
-- The six parts, and finding one from the game's bone, are adapted from Phantom Inventory by BlckPhantom
-- (Zach Insco), commit 7d209381, MIT: see LICENSE-phantom.txt. The rest is LeonidaMP's own.
--
-- A body is a table of its wounds, by part: {points, bleeding, clot, mend}. No entry: unhurt.
--   points: percent of full health lost there, 1 to 100. clot, mend: seconds until it stops, or gets better.

Rules = { PARTS = { "head", "chest", "left_arm", "right_arm", "left_leg", "right_leg" } }

local known = {}
for _, part in Rules.PARTS do
	known[part] = true
end

function Rules.isPart(part: any): boolean
	return type(part) == "string" and known[part] == true
end

-- The game's number for a bone, from its name: the sum in the runtime's crates/larp-net/src/bones.rs.
local function bone_tag(name: string): number
	local h = 0
	for i = 1, #name do
		h = bit32.band(h * 16 + name:upper():byte(i), 0xFFFFFFFF)
		local high = bit32.band(h, 0xF0000000)
		h = bit32.band(bit32.bxor(h, bit32.rshift(high, 24)), 0x0FFFFFFF)
	end
	return h % 0xFE8F + 0x170
end
Rules.boneTag = bone_tag

local bones = {}
for part, names in
	{
		head = { "Head", "Neck0", "Neck1" },
		chest = { "Spine0", "Spine1", "Spine2", "Spine3", "Spine4", "Pelvis", "L_Clavicle", "R_Clavicle" },
		left_arm = { "L_UpperArm", "L_Forearm", "L_Hand" },
		right_arm = { "R_UpperArm", "R_Forearm", "R_Hand" },
		left_leg = { "L_Thigh", "L_Calf", "L_Foot" },
		right_leg = { "R_Thigh", "R_Calf", "R_Foot" },
	}
do
	for _, name in names do
		bones[bone_tag("SKEL_" .. name)] = part
	end
end

-- Where the game doesn't say, or says a bone nobody here knows, it is the chest: a wound there has no effect of its own.
function Rules.partOf(bone: any): string
	return bones[bone] or "chest"
end

local function whole(value: any, least: number, most: number): number
	local n = tonumber(value)
	return if n and n == n then math.clamp(math.floor(n + 0.5), least, most) else least
end

function Rules.level(wound): string
	return if wound.points >= Config.wounds.heavy then "heavy" else "light"
end

local function rest(wound)
	local heavy = Rules.level(wound) == "heavy"
	wound.mend = (if heavy then Config.mending.heavy else Config.mending.light) * 60
	wound.clot = if wound.bleeding and not heavy then Config.bleeding.stops * 60 else 0
end

-- One hit, or all of one moment on one part. `percent`: of full health. `bleeds`: true starts it.
-- What is new: "wound" or "worse", and whether it began to bleed. Nil for a scratch.
function Rules.hurt(body, part: string, percent: number, bleeds: boolean?)
	local wound = body[part]
	if percent <= 0 or (not wound and percent < Config.wounds.light) then
		return nil, false
	end
	local before = wound and Rules.level(wound)
	local bled = wound ~= nil and wound.bleeding
	wound = wound or { points = 0, bleeding = false }
	wound.points = whole(wound.points + percent, 1, 100)
	local level = Rules.level(wound)
	wound.bleeding = bled or bleeds == true or (level == "heavy" and Config.bleeding.heavy)
	rest(wound)
	body[part] = wound
	return if not before then "wound" elseif before ~= level then "worse" else "same", wound.bleeding and not bled
end

-- A bandage. False when there is nothing to bandage.
function Rules.dress(body, part: string, skilled: boolean): boolean
	local wound = body[part]
	if not wound then
		return false
	end
	if Rules.level(wound) == "light" or skilled then
		body[part] = nil
		return true
	end
	wound.points = math.max(1, math.ceil(Config.wounds.heavy / 2))
	wound.bleeding = false
	rest(wound)
	return true
end

-- A copy with that part bandaged, or with no wounds at all without a part, as it is kept: `false` for nobody's wounds.
function Rules.after(body, part: string?, skilled: boolean)
	local out = {}
	if part then
		for name, wound in body do
			out[name] = table.clone(wound)
		end
		Rules.dress(out, part, skilled)
	end
	return if next(out) then out else false
end

-- Whether two bodies as they are kept (a table, or `false`) have the same wounds. Time passes, so clocks don't count.
function Rules.same(a: any, b: any): boolean
	for _, part in Rules.PARTS do
		local x, y = if a then a[part] else nil, if b then b[part] else nil
		if (x == nil) ~= (y == nil) or (x and (x.points ~= y.points or x.bleeding ~= y.bleeding)) then
			return false
		end
	end
	return true
end

function Rules.bleeds(body): boolean
	for _, wound in body do
		if wound.bleeding then
			return true
		end
	end
	return false
end

-- `seconds` pass. What the bleeding costs, in percent, and whether anything a player sees has changed.
function Rules.age(body, seconds: number): (number, boolean)
	local loss, changed = 0, false
	for part, wound in table.clone(body) do
		local heavy = Rules.level(wound) == "heavy"
		if wound.bleeding then
			loss += if heavy then Config.bleeding.deep else Config.bleeding.light
			if wound.clot > 0 then
				wound.clot = math.max(0, wound.clot - seconds)
				if wound.clot == 0 then
					wound.bleeding = false
					changed = true
				end
			end
		end
		-- A wound that bleeds doesn't close.
		if wound.mend > 0 and not wound.bleeding then
			wound.mend = math.max(0, wound.mend - seconds)
			if wound.mend == 0 then
				changed = true
				if heavy then
					Rules.dress(body, part, false)
				else
					body[part] = nil
				end
			end
		end
	end
	return math.min(loss, Config.bleeding.most), changed
end

-- What was saved, made safe: another version or another script may have written it.
function Rules.clean(saved: any)
	local body = {}
	if type(saved) ~= "table" then
		return body
	end
	for _, part in Rules.PARTS do
		local w = saved[part]
		if type(w) == "table" and tonumber(w.points) and w.points > 0 then
			local wound = { points = whole(w.points, 1, 100), bleeding = w.bleeding == true }
			rest(wound)
			wound.clot = if wound.clot > 0 then whole(w.clot, 1, wound.clot) else 0
			wound.mend = if wound.mend > 0 then whole(w.mend, 1, wound.mend) else 0
			body[part] = wound
		end
	end
	return body
end

-- For other scripts and for pages: {head = {level = "light", bleeding = true}}.
function Rules.describe(body)
	local out = {}
	for part, wound in body do
		out[part] = { level = Rules.level(wound), bleeding = wound.bleeding }
	end
	return out
end

-- Shares what someone lost among the parts that were hit. `hits`: part -> what the shooters' games claimed.
-- More than was claimed is somebody else's doing (hunger, a fall); less went into a vest, or never arrived.
function Rules.share(hits, claimed: number, lost: number)
	local real, out = math.min(claimed, lost), {}
	if real > 0 and claimed > 0 then
		for part, amount in hits do
			out[part] = real * amount / claimed
		end
	end
	return out
end
