-- Inventories: what is in a character's pockets, a stash, a trunk.
-- Each is a set of numbered slots. Every change is worked out first and applied
-- whole, so nothing is ever half added or left in two places.

local Inventory = {}
Core.inventory = Inventory

local open = {} -- id -> inventory in memory
-- The same, for as long as anything still holds one: a script that waited while an
-- inventory was put away gets the same table back, never a second copy.
local alive = setmetatable({}, { __mode = "v" })
local loading = {} -- id -> threads waiting for it

local function definition(name: any)
	return type(name) == "string" and Core.shared.items[name] or nil
end

local function new(id: string, options)
	return {
		id = id,
		label = options.label or id,
		slots = options.slots or Config.inventory.slots,
		maxWeight = options.maxWeight or Config.inventory.maxWeight,
		items = {}, -- slot number -> {name, count, metadata}
		owner = options.owner, -- the character whose pockets these are
		viewers = {}, -- player number -> true
		usedAt = now(),
	}
end

local function saved(inv): string
	local list = {}
	for slot, item in inv.items do
		table.insert(list, { slot = slot, name = item.name, count = item.count, metadata = item.metadata, uid = item.uid })
	end
	table.sort(list, function(a, b)
		return a.slot < b.slot
	end)
	return #list == 0 and "[]" or json.encode(list)
end

function Inventory.weight(inv): number
	local total = 0
	for _, item in inv.items do
		local def = definition(item.name)
		total += (def and def.weight or 0) * item.count
	end
	return total
end

function Inventory.count(inv, name: string): number
	local total = 0
	for _, item in inv.items do
		if item.name == name then
			total += item.count
		end
	end
	return total
end

-- {name = count}, as players' mirrors carry it.
function Inventory.totals(inv)
	local out = {}
	for _, item in inv.items do
		out[item.name] = (out[item.name] or 0) + item.count
	end
	return out
end

-- As the page and other resources read it.
function Inventory.public(inv)
	local list = {}
	for slot, item in inv.items do
		local def = definition(item.name)
		table.insert(list, {
			slot = slot,
			name = item.name,
			label = def and def.label or item.name,
			count = item.count,
			weight = (def and def.weight or 0) * item.count,
			description = def and def.description or nil,
			usable = def ~= nil and def.usable,
			drawn = def ~= nil and def.weapon ~= nil and Core.weapons.drawn(inv.owner, def.weapon) or nil,
			metadata = item.metadata,
		})
	end
	table.sort(list, function(a, b)
		return a.slot < b.slot
	end)
	return {
		id = inv.id,
		label = inv.label,
		slots = inv.slots,
		weight = Inventory.weight(inv),
		maxWeight = inv.maxWeight,
		items = list,
	}
end

-- Tells a player what came into their pockets and what left them, all that happened at
-- once in one go. `inv.told`: what they know of; nil while they aren't playing.
local function tell(inv)
	if inv.telling or not inv.told then
		return
	end
	inv.telling = true
	set_timeout(60, function()
		inv.telling = nil
		local source, before = inv.owner and inv.owner.source, inv.told
		if not source or not before then
			return
		end
		local after = Inventory.totals(inv)
		inv.told = after
		local news = {}
		local function look(name: string)
			local by = (after[name] or 0) - (before[name] or 0)
			if by ~= 0 then
				local def = definition(name)
				table.insert(news, { name = name, label = def and def.label or name, by = by })
			end
		end
		for name in after do
			look(name)
		end
		for name in before do
			if not after[name] then
				look(name)
			end
		end
		if #news > 0 then
			table.sort(news, function(a, b)
				return a.label < b.label
			end)
			net.emit(source, "leonidamp:client:items", news)
		end
	end)
end

-- From here on, changes are news to them.
function Inventory.watch(inv)
	inv.told = Inventory.totals(inv)
end

-- Shows it again to whoever is looking, when only its look changed.
function Inventory.refresh(inv)
	for source in inv.viewers do
		Inventory.show(source)
	end
end

local function queue(inv, snapshot: string?)
	if inv.ground then return end
	Core.db.touch("inventory:" .. inv.id, function()
		return "INSERT INTO leonidamp_inventories(id, items, updated_at) VALUES(?, ?, ?) ON CONFLICT(id) DO UPDATE SET items = excluded.items, updated_at = excluded.updated_at",
			{ inv.id, snapshot or saved(inv), os.time() }
	end)
end

local function publish(inv, alreadyShown)
	inv.usedAt = now()
	tell(inv)
	if inv.owner then
		Core.weapons.check(inv.owner)
		Core.characters.update(inv.owner, "items")
	end
	for source in inv.viewers do
		if not alreadyShown or not alreadyShown[source] then Inventory.show(source) end
	end
end

-- A unique slot record travels intact. Transfers never need to change
-- this index and a discarded inventory is free to be collected.
local active = setmetatable({}, { __mode = "v" })

local function serialKey(item)
	local def = definition(item.name)
	if def and def.weapon and not def.stack and item.metadata and item.metadata.serial then
		return "weapon:" .. tostring(item.metadata.serial)
	end
	return nil
end

local function track(item, present)
	if not item.uid then return end
	local value = if present then item else nil
	active["item:" .. item.uid] = value
	local serial = serialKey(item)
	if serial then active[serial] = value end
end

local function remember(inv)
	for _, item in inv.items do
		track(item, true)
	end
end

local function changed(inv)
	queue(inv)
	publish(inv)
end

-- The slots `count` of an item would go to, or nil and why not.
-- {{slot, count, metadata}}, nothing is changed yet.
local function plan(inv, name: string, count: number, metadata, slot: number?)
	local def = definition(name)
	if not def then
		return nil, "unknown_item"
	end
	if Inventory.weight(inv) + def.weight * count > inv.maxWeight then
		return nil, "too_heavy"
	end
	if slot then
		local there = inv.items[slot]
		if slot < 1 or slot > inv.slots then
			return nil, "no_room"
		end
		if there and not (def.stack and there.name == name and Core.same(there.metadata, metadata)) then
			return nil, "no_room"
		end
		if not def.stack and count > 1 then
			return nil, "no_room"
		end
		return { { slot = slot, count = count, metadata = metadata } }
	end
	if def.stack then
		for s = 1, inv.slots do
			local item = inv.items[s]
			if item and item.name == name and Core.same(item.metadata, metadata) then
				return { { slot = s, count = count, metadata = metadata } }
			end
		end
	end
	local steps = {}
	local left = def.stack and 1 or count
	for s = 1, inv.slots do
		if left == 0 then
			break
		end
		if not inv.items[s] then
			table.insert(steps, { slot = s, count = def.stack and count or 1, metadata = metadata })
			left -= 1
		end
	end
	if left > 0 then
		return nil, "no_room"
	end
	return steps
end

local function good_count(count: any): number?
	return type(count) == "number" and LeonidaMP.int(count, 1, 1000000) or nil
end

local function depth_of(value: any, deep: number): number
	if type(value) ~= "table" or deep > 12 then
		return deep
	end
	local most = deep
	for _, v in value do
		most = math.max(most, depth_of(v, deep + 1))
	end
	return most
end

-- Plain data, small and shallow: it is saved inside the whole inventory.
local function good_metadata(metadata: any): boolean
	if metadata == nil then
		return true
	end
	if type(metadata) ~= "table" or depth_of(metadata, 1) > 10 then
		return false
	end
	local ok, text = pcall(json.encode, metadata)
	return ok and #text <= 4000
end

-- A collision while assigning a new number is never proof of a copy.
local function unused(prefix, seen, reserved, generate, length)
	for _ = 1, 4 do
		local value = generate(length)
		local key = prefix .. value
		if not active[key] and not seen[key] and not (reserved and reserved[key]) then return value end
	end
	return nil
end

-- Stage claims locally until the complete row or purchase is accepted.
-- A stack's metadata (including fields named serial) is not an identity.
local function identify(item, seen, reserved)
	local def = definition(item.name)
	if item.uid == nil and (not def or def.stack) then return true end
	if item.count ~= 1 or (def and def.stack) then return nil, "invalid_amount" end
	if item.uid == nil then item.uid = unused("item:", seen, reserved, Core.uniqueId) end
	if type(item.uid) ~= "string" or item.uid == "" then return nil, "invalid_metadata" end
	if def and def.weapon then
		item.metadata = item.metadata or {}
		local serial = item.metadata.serial
		if serial == nil then
			item.metadata.serial = unused("weapon:", seen, reserved, Core.randomCode, 8)
			if not item.metadata.serial or not good_metadata(item.metadata) then return nil, "invalid_metadata" end
		elseif (type(serial) ~= "string" and type(serial) ~= "number") or serial == "" then
			return nil, "invalid_metadata"
		end
	end
	local key, serial = "item:" .. item.uid, serialKey(item)
	if seen[key] or active[key] or (serial and (seen[serial] or active[serial])) then
		return nil, "duplicate"
	end
	seen[key] = true
	if serial then seen[serial] = true end
	return true
end

local function place(inv, name, steps, existing, seen)
	if not existing and not definition(name).stack then
		seen = seen or {}
		for _, step in steps do
			local item = { name = name, count = step.count, metadata = Core.copy(step.metadata) }
			local ok = identify(item, seen)
			if not ok then return nil, "invalid_metadata" end
			step.created = item
		end
	end
	for _, step in steps do
		local there = inv.items[step.slot]
		if there then
			inv.items[step.slot] = { name = there.name, count = there.count + step.count, metadata = there.metadata }
		elseif existing and existing.uid then
			inv.items[step.slot] = existing
		else
			inv.items[step.slot] = step.created or { name = name, count = step.count, metadata = Core.copy(step.metadata) }
		end
	end
	return true
end

function Inventory.canCarry(inv, name, count)
	local n = good_count(count)
	if not n then
		return nil, "invalid_amount"
	end
	local steps, why = plan(inv, name, n)
	if not steps then
		return nil, why
	end
	return true
end

function Inventory.add(inv, name, count, metadata, slot)
	local n = good_count(count)
	if not n then
		return nil, "invalid_amount"
	end
	if not good_metadata(metadata) then
		return nil, "invalid_metadata"
	end
	if metadata and next(metadata) == nil then
		metadata = nil
	end
	local steps, why = plan(inv, name, n, metadata, slot)
	if not steps then
		return nil, why
	end
	local ok, reason = place(inv, name, steps)
	if not ok then return nil, reason end
	for _, step in steps do
		if step.created then track(step.created, true) end
	end
	changed(inv)
	return true
end

local function fill(trial, list)
	local seen = {}
	for _, entry in list do
		local n = good_count(entry.count)
		if not n then
			return nil, "invalid_amount"
		end
		if not good_metadata(entry.metadata) then
			return nil, "invalid_metadata"
		end
		local metadata = entry.metadata
		if metadata and next(metadata) == nil then metadata = nil end
		local steps, why = plan(trial, entry.name, n, metadata)
		if not steps then
			return nil, why
		end
		local ok, reason = place(trial, entry.name, steps, nil, seen)
		if not ok then return nil, reason end
	end
	return true
end

-- Several at once, all or none. list = {{name, count, metadata?}}.
-- `before` runs once everything is known to fit; returning nil and a reason
-- there stops it all (the money of a purchase).
function Inventory.addAll(inv, list, before)
	-- Tried on a copy: later items have to fit beside the earlier ones.
	local trial = { slots = inv.slots, maxWeight = inv.maxWeight, items = table.clone(inv.items) }
	local filled, reason = fill(trial, list)
	if not filled then return nil, reason end
	if before then
		local ok, why = before()
		if not ok then
			return nil, why
		end
	end
	inv.items = trial.items
	remember(inv)
	changed(inv)
	return true
end

-- An empty one that isn't in the database yet: a new character's pockets.
function Inventory.fresh(id: string, options)
	local inv = new(id, options)
	open[id], alive[id] = inv, inv
	return inv
end

local function take(inv, slot: number, count: number)
	local item = inv.items[slot]
	if count >= item.count then
		if inv.id then track(item, false) end -- drafts do not release ownership
		inv.items[slot] = nil
	else
		inv.items[slot] = { name = item.name, count = item.count - count, metadata = item.metadata }
	end
end

-- Takes `count` of an item, from `slot` only if given. With `metadata` too, only
-- if the slot holds exactly that; {} and none are the same.
local function pull(inv, name, count, slot, metadata)
	local n = good_count(count)
	if not n then
		return nil, "invalid_amount"
	end
	if slot then
		local item = inv.items[slot]
		if not item or item.name ~= name or item.count < n then
			return nil, "not_enough_items"
		end
		if metadata ~= nil and not Core.same(item.metadata or {}, metadata) then
			return nil, "not_enough_items"
		end
		take(inv, slot, n)
	else
		if type(name) ~= "string" or Inventory.count(inv, name) < n then
			return nil, "not_enough_items"
		end
		for s = inv.slots, 1, -1 do
			local item = inv.items[s]
			if item and item.name == name and n > 0 then
				local part = math.min(n, item.count)
				take(inv, s, part)
				n -= part
			end
		end
		-- Slots beyond the present size, from a time when it was bigger.
		for s, item in Core.copy(inv.items) do
			if item.name == name and n > 0 then
				local part = math.min(n, item.count)
				take(inv, s, part)
				n -= part
			end
		end
	end
	return true
end

function Inventory.remove(inv, name, count, slot)
	local ok, why = pull(inv, name, count, slot)
	if ok then changed(inv) end
	return ok, why
end

-- Where the item that was in `slot` lies now: there, or where one with exactly the same
-- metadata is. Nil: gone, whatever else of that name there is.
function Inventory.whereIs(inv, name: string, slot: number, metadata): number?
	local function same(item): boolean
		return item ~= nil and item.name == name and Core.same(item.metadata or {}, metadata or {})
	end
	if same(inv.items[slot]) then
		return slot
	end
	local found = nil
	for s, item in inv.items do
		if same(item) and (not found or s < found) then
			found = s
		end
	end
	return found
end

-- One of them goes. Never another stack in its place.
function Inventory.useUp(inv, name: string, slot: number, metadata)
	local from = Inventory.whereIs(inv, name, slot, metadata)
	if not from then
		return nil, "not_enough_items"
	end
	return Inventory.remove(inv, name, 1, from)
end

-- A transfer never edits metadata in place. Share it during planning and
-- replace a slot record when its count changes.
local function draft(inv)
	return { slots = inv.slots, maxWeight = inv.maxWeight, items = table.clone(inv.items) }
end

-- takes = {{name, count, slot?, metadata?}}, gives = {{name, count, metadata?}}.
-- `metadata` in a take pins the stack that was chosen earlier, and needs `slot`:
--   { name = item.name, count = 1, slot = item.slot, metadata = item.metadata or {} }
-- Another stack in that slot by now: nil, "not_enough_items", and nothing changes.
-- Without a slot, or not plain data: nil, "invalid_metadata".
-- Only publish once the other parts of the deal have been applied.
function Inventory.exchange(inv, takes, gives)
	local trial = draft(inv)
	for _, entry in takes do
		local slot = entry.slot
		if slot ~= nil and (type(slot) ~= "number" or not LeonidaMP.int(slot, 1)) then
			return nil, "invalid_amount"
		end
		local metadata = entry.metadata
		if metadata ~= nil and (slot == nil or not good_metadata(metadata)) then
			return nil, "invalid_metadata"
		end
		local ok, why = pull(trial, entry.name, entry.count, slot, metadata)
		if not ok then return nil, why end
	end
	local ok, why = fill(trial, gives)
	if not ok then return nil, why end
	local encoded, snapshot = pcall(saved, trial)
	if not encoded then return nil, "invalid_metadata" end
	queue(inv, snapshot)
	for slot, item in inv.items do
		if item.uid and item ~= trial.items[slot] then track(item, false) end
	end
	inv.items = trial.items
	remember(inv)
	return true
end
Inventory.publish = publish

-- Keep distinct stacks of the same item separate, even when their total
-- weight is identical. Only changed slots need metadata comparisons.
local function conserved(a, b, left, right)
	local changes = {}
	local function count(item, sign)
		if type(item.count) ~= "number" or not LeonidaMP.int(item.count, 1) then
			return false
		end
		local byName = changes[item.name]
		if not byName then
			byName = {}
			changes[item.name] = byName
		end
		for _, entry in byName do
			if entry.uid == item.uid and Core.same(entry.metadata, item.metadata) then
				entry.delta += sign * item.count
				return true
			end
		end
		table.insert(byName, { metadata = item.metadata, uid = item.uid, delta = sign * item.count })
		return true
	end
	local function compare(old, new)
		for slot, item in old.items do
			if item == new.items[slot] then
				if type(item.count) ~= "number" or not LeonidaMP.int(item.count, 1) then return false end
			elseif not count(item, -1) then
				return false
			end
		end
		for slot, item in new.items do
			if item ~= old.items[slot] and not count(item, 1) then
				return false
			end
		end
		return true
	end
	if not compare(a, left) or (a ~= b and not compare(b, right)) then
		return false
	end
	for _, entries in changes do
		for _, entry in entries do
			if entry.delta ~= 0 then return false end
		end
	end
	return true
end

local function prepare(a, b, operation, ...)
	local left = draft(a)
	local right = if a == b then left else draft(b)
	local ok, why = operation(left, right, ...)
	if not ok then return nil, why end
	if not conserved(a, b, left, right) then
		print("inventory: rejected transfer with inconsistent quantities")
		return nil, "failed"
	end
	-- Db.touch catches encoding errors per write. Encode both first so a
	-- failure cannot put just one side in the persistence queue.
	local first = saved(left)
	local second = if a ~= b then saved(right) else nil
	queue(a, first)
	if a ~= b then queue(b, second) end
	return left, right
end

-- Piles are private ephemeral inventories, outside the stash registry.
function Inventory.ground(id, onChange)
	local inv = new("ground:" .. id, { label = L("drop.label"), slots = 20, maxWeight = 100000 })
	inv.ground = onChange
	return inv
end

function Inventory.gone(inv)
	for _, item in inv.items do track(item, false) end
	table.clear(inv.items)
	for source in inv.viewers do
		local s = Core.sessions[source]
		local looking = s and s.looking
		inv.viewers[source] = nil
		if looking and looking.other == inv then
			looking.other, looking.token = nil, nil
			Inventory.show(source)
		end
	end
end

local function commit(a, b, operation, ...)
	local ok, left, right = pcall(prepare, a, b, operation, ...)
	if not ok then return nil, "failed" end
	if not left then return nil, right end
	a.items, b.items = left.items, right.items
	if a.ground then a.ground() end
	if b ~= a and b.ground then b.ground() end
	-- Notification failures cannot undo an already queued transfer or
	-- cause the caller to retry it.
	local shown = pcall(publish, a)
	if not shown then print("inventory: source refresh failed") end
	-- One screen includes both inventories. Send it once per viewer.
	if a ~= b and not pcall(publish, b, shown and a.viewers) then print("inventory: target refresh failed") end
	return true
end

-- Moves part or all of a slot, within one inventory or to another. Onto a
-- different item: the two change places, if both fit.
local function move(from, to, from_slot, to_slot, count)
	local item = type(from_slot) == "number" and from.items[from_slot]
	if not item then
		return nil, "not_enough_items"
	end
	local n = good_count(count or item.count)
	if not n or n > item.count then
		return nil, "invalid_amount"
	end
	local target = type(to_slot) == "number" and LeonidaMP.int(to_slot, 1, to.slots)
	if not target or (from == to and from_slot == target) then
		return nil, "no_room"
	end
	local def = definition(item.name)
	if not def then
		return nil, "unknown_item"
	end
	local there = to.items[target]
	local merge = there ~= nil and def.stack and there.name == item.name and Core.same(there.metadata, item.metadata)
	if there and not merge then
		-- A resized inventory permits withdrawal from retired slots, never a swap back into them.
		if from_slot > from.slots or n ~= item.count then
			return nil, "no_room"
		end
		if from ~= to then
			local other = definition(there.name)
			local mine, theirs = def.weight * item.count, (other and other.weight or 0) * there.count
			if
				Inventory.weight(to) - theirs + mine > to.maxWeight
				or Inventory.weight(from) - mine + theirs > from.maxWeight
			then
				return nil, "too_heavy"
			end
		end
		from.items[from_slot], to.items[target] = there, item
	else
		if from ~= to and Inventory.weight(to) + def.weight * n > to.maxWeight then
			return nil, "too_heavy"
		end
		take(from, from_slot, n)
		if merge then
			to.items[target] = { name = there.name, count = there.count + n, metadata = there.metadata }
		else
			to.items[target] = if item.uid then item else { name = item.name, count = n, metadata = Core.copy(item.metadata) }
		end
	end
	return true
end

function Inventory.move(from, from_slot, to, to_slot, count)
	return Core.db.atomic(commit, from, to, move, from_slot, to_slot, count)
end

-- To the first place that takes it, whole or not at all.
local function give(from, to, slot, count)
	local item = type(slot) == "number" and from.items[slot]
	local n = item and good_count(count or item.count)
	if not item or not n or n > item.count then
		return nil, "not_enough_items"
	end
	local steps, why = plan(to, item.name, n, item.metadata)
	if not steps then
		return nil, why
	end
	local name = item.name
	take(from, slot, n)
	place(to, name, steps, item)
	return true
end

function Inventory.give(from, slot, to, count)
	if from == to then return nil, "same_person" end
	return Core.db.atomic(commit, from, to, give, slot, count)
end

-- By name, from whichever slots have it, each with its own metadata.
local function transfer(from, to, name: any, count: any)
	local n = good_count(count)
	if not n then
		return nil, "invalid_amount"
	end
	if type(name) ~= "string" then
		return nil, "not_enough_items"
	end
	local slots, available = {}, 0
	for slot, item in from.items do
		if item.name == name then
			table.insert(slots, slot)
			available += item.count
		end
	end
	if available < n then return nil, "not_enough_items" end
	table.sort(slots)
	local left = n
	for _, slot in slots do
		local item = from.items[slot]
		local part = math.min(left, item.count)
		if not good_metadata(item.metadata) then return nil, "invalid_metadata" end
		local steps, why = plan(to, name, part, item.metadata)
		if not steps then return nil, why end
		place(to, name, steps, item)
		take(from, slot, part)
		left -= part
		if left == 0 then return true end
	end
	return nil, "not_enough_items"
end

function Inventory.transfer(from, to, name, count)
	if from == to then return nil, "same_person" end
	return Core.db.atomic(commit, from, to, transfer, name, count)
end

-- For server/inventory_tools.luau: many steps as one transfer. `operation(left, right, ...)` works on drafts with the
-- steps below; what it leaves is checked to be the same things and written at once, or nothing happens.
Inventory.steps = { plan = plan, place = place, take = take }
function Inventory.transact(a, b, operation, ...)
	return Core.db.atomic(commit, a, b, operation, ...)
end

function Inventory.setMetadata(inv, slot, metadata)
	local item = type(slot) == "number" and inv.items[slot]
	if not item then
		return nil, "not_enough_items"
	end
	if not good_metadata(metadata) then
		return nil, "invalid_metadata"
	end
	if serialKey(item) then
		local serial = item.metadata.serial
		if metadata and metadata.serial ~= nil and metadata.serial ~= serial then
			return nil, "invalid_metadata"
		end
		metadata = Core.copy(metadata or {})
		metadata.serial = serial
		if not good_metadata(metadata) then return nil, "invalid_metadata" end
	end
	item.metadata = metadata
	changed(inv)
	return true
end

function Inventory.clear(inv)
	for _, item in inv.items do
		track(item, false)
	end
	table.clear(inv.items)
	changed(inv)
	return true
end

-- Only an absent row starts a new inventory. Never publish a partial
-- decode: the next save would replace the unreadable entries on disk.
local function fetch(id, options)
	local row, reason = Core.db.one("SELECT items FROM leonidamp_inventories WHERE id = ?", { id }, { "inventory:" .. id })
	if reason then return nil end
	local inv = new(id, options or {})
	if not row then return inv end
	local text = row.items
	-- JSON null becomes nil in Luau. Check for a final null explicitly,
	-- and for holes in the rest of the array during iteration.
	if type(text) ~= "string" or not text:match("^%s*%[") or text:match("null%s*%]%s*$") then
		return nil
	end
	local list = json.decode(text)
	local index, upgrade, duplicate, other = 0, false, false, false
	local seen, slots, reserved = {}, {}, {}
	local function unreadable(item)
		return nil, `{tostring(item.name)} in slot {tostring(item.slot)}`
	end
	-- A legacy record may precede an already numbered one in the same row.
	for _, item in list do
		if type(item) ~= "table" then return nil end
		if type(item.uid) == "string" then reserved["item:" .. item.uid] = true end
		if type(item.metadata) == "table" then
			local serial = serialKey(item)
			if serial then reserved[serial] = true end
		end
	end
	for key, item in list do
		index += 1
		if key ~= index or type(item.name) ~= "string" or item.name == "" then
			return unreadable(item)
		end
		local slot = LeonidaMP.int(item.slot, 1)
		local count = LeonidaMP.int(item.count, 1)
		if not slot or not count or slots[slot] or not good_metadata(item.metadata) then
			return unreadable(item)
		end
		-- Keep unavailable definitions and slots beyond a reduced capacity.
		slots[slot] = true
		local record = { name = item.name, count = count, metadata = item.metadata, uid = item.uid }
		-- The owner changed `stack` of this item since: a numbered one that stacks now loses its number, and several in a
		-- slot of what doesn't stack any more stay as they lie until somebody moves them.
		local def = definition(item.name)
		local pile = def ~= nil and not def.stack and count > 1
		if def and def.stack and record.uid ~= nil then
			record.uid, other = nil, true
		elseif pile then
			record.uid, other = nil, other or item.uid ~= nil
		end
		local originalSerial = serialKey(record)
		local ok, why = true, nil
		if not pile then
			ok, why = identify(record, seen, reserved)
		end
		if ok then
			inv.items[slot] = record
			if record.uid ~= item.uid or originalSerial ~= serialKey(record) then upgrade = true end
		elseif why == "duplicate" then
			duplicate = true
		else
			return unreadable(item)
		end
	end
	if duplicate or upgrade or other then
		local snapshot = saved(inv)
		Core.db.atomic(function()
			if duplicate or other then
				-- Preserve the original row for recovery in the same transaction.
				Core.db.append("INSERT INTO leonidamp_meta(key, value) VALUES(?, ?) ON CONFLICT DO NOTHING",
					{ "inventory-backup:" .. Core.uniqueId() .. ":" .. id, text })
			end
			queue(inv, snapshot)
		end)
		if duplicate then print("inventory: isolated duplicate items and queued a backup of the original row") end
	end
	remember(inv)
	return inv
end

-- Waits. The inventory `id`, from memory or the database. A character's
-- pockets ("player:<citizen id>") are loaded with the character.
function Inventory.acquire(id: string, options)
	local inv = open[id] or alive[id]
	open[id] = inv
	if inv then
		inv.usedAt = now()
		if options and not inv.owner then
			inv.label = options.label or inv.label
			inv.slots = options.slots or inv.slots
			inv.maxWeight = options.maxWeight or inv.maxWeight
		end
		return inv
	end
	if loading[id] then
		return LeonidaMP.await(function(resolve)
			table.insert(loading[id], resolve)
		end)
	end
	local waiting = {}
	loading[id] = waiting
	local ok, result, what = pcall(fetch, id, options)
	local why
	if ok and result then
		inv = result
		open[id], alive[id] = inv, inv
	else
		print(`inventory: failed to load stored items, leaving the row unchanged: "{id}"{ok and what and ", " .. what or ""}`)
		why = "database"
	end
	loading[id] = nil
	for _, resolve in waiting do
		resolve(inv, why)
	end
	return inv, why
end

function Inventory.drop(id: string)
	open[id] = nil
end

-- A slot is a place, and what lies there can change while a press is on its way: somebody sorts, or takes it. So each
-- thing on a player's screen has a mark of what it is, the same for the same thing in any amount, and a press brings it
-- back. It says nothing of the data behind it. An older page sends none.
local salt = math.random(1, 0x7FFFFFFF)
local marks = setmetatable({}, { __mode = "k" }) -- metadata -> its text; a changed one is another table
local function plain(value: any): string
	if type(value) ~= "table" then
		return typeof(value) .. ":" .. tostring(value)
	end
	local keys = {}
	for key in value do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for i, key in keys do
		keys[i] = tostring(key) .. "=" .. plain(value[key])
	end
	return "{" .. table.concat(keys, ",") .. "}"
end
local function mark_of(item): string
	local data = ""
	if item.uid then
		data = tostring(item.uid)
	elseif item.metadata then
		data = marks[item.metadata] or plain(item.metadata)
		marks[item.metadata] = data
	end
	local text, h = item.name .. "|" .. data, salt
	for i = 1, #text do
		h = bit32.bxor(h, text:byte(i))
		h = (h * 403 + bit32.lshift(h, 24)) % 4294967296 -- 16777619 = 2^24 + 403, in numbers a double holds
	end
	return string.format("%08x", h)
end
-- Whether `slot` still holds what the player saw there.
local function still(inv, slot: any, mark: any): boolean
	local item = type(slot) == "number" and inv.items[slot]
	return mark == nil or (item and mark_of(item) == mark) or false
end

-- Only the game gets this projection. Trusted resources still use
-- Inventory.public, including its original metadata and storage key.
local displayKeys
local function screen(inv, token)
	if not displayKeys then
		displayKeys = { name = true, dob = true, citizenid = true, serial = true, plate = true }
		for key in Core.pageText() do
			local field = key:match("^meta_(.+)$")
			if field then displayKeys[field] = true end
		end
	end
	local view = Inventory.public(inv)
	view.id = token
	if view.label == inv.id then view.label = "" end
	for _, item in view.items do
		local looks = Core.looks.of(item.name)
		item.kind = looks.kind
		item.mark = mark_of(inv.items[item.slot])
		item.gear = looks.gear
		item.stack = Core.shared.items[item.name] ~= nil and Core.shared.items[item.name].stack or nil
		item.rarity = looks.rarity ~= "common" and looks.rarity or nil
		item.condition = Core.looks.condition(item.metadata)
		local fields
		if item.metadata then
			for key, value in item.metadata do
				if displayKeys[key] and (type(value) == "string" or type(value) == "number") then
					fields = fields or {}
					fields[key] = value
				end
			end
		end
		item.metadata = fields
		if item.drawn then
			item.held = Core.weapons.held(inv.owner, definition(item.name).weapon) or nil
		end
		view.slots = math.max(view.slots, item.slot)
	end
	view.slots = math.min(500, view.slots)
	return view
end

local function within(source, looking)
	local me = player(source)
	if not me or not me.pos then return false end
	local owner = looking.other.owner
	if owner then
		local them = owner.source and player(owner.source)
		return them and them.pos and them.zone == me.zone and LeonidaMP.distance(me.pos, them.pos) <= 8
	end
	if looking.other.ground and type(me.car) == "table" then return false end
	return me.zone == looking.zone and LeonidaMP.distance(me.pos, looking.at) <= (looking.reach or 8)
end

local function session(source: number)
	local s = Core.sessions[source]
	local meta = s and s.character and s.character.metadata
	if not meta then return nil, "offline" end
	if meta.cuffed then return nil, "cuffed" end
	if meta.isDead then return nil, "is_down" end
	return s, s.character
end
Inventory.hands = session

-- The ground beside the pockets: whoever walks on just doesn't see that pile any more.
local function walked_on(source, looking): boolean
	local other = looking.other
	if not looking.ground or not other or not other.ground or within(source, looking) then return false end
	other.viewers[source] = nil
	looking.other, looking.token = nil, nil
	return true
end

local function valid(source, looking)
	if walked_on(source, looking) and session(source) then
		Inventory.show(source)
		return Core.sessions[source].looking == looking
	end
	return session(source) and (not looking.other or looking.remote or within(source, looking))
end

-- Compare the sorted recipients without building a new view for each
-- viewer. Positions are read just once per player on a watch tick.
local function recipientsChanged(source, previous, roster, positions)
	local me = positions[source]
	local n = 0
	if me and me.pos then
		for _, p in roster do
			local other = positions[p.source]
			if other and p.source ~= source and other.zone == me.zone
				and LeonidaMP.distance(me.pos, other.pos) <= Config.money.giveDistance then
				n += 1
				local before = previous[n]
				if not before or before.id ~= p.source or before.name ~= p.fullname then return true end
			end
		end
	end
	return n ~= #previous
end

function Inventory.look()
	local roster, positions
	for source, s in Core.sessions do
		local looking = s.looking
		if looking then
			if not valid(source, looking) then
				Inventory.close(source)
			elseif looking.near then
				if not roster then
					roster, positions = LeonidaMP.getPlayers(), {}
					for _, p in roster do positions[p.source] = player(p.source) end
				end
				if recipientsChanged(source, looking.near, roster, positions) then Inventory.show(source) end
			end
		end
	end
end

-- What the player has on screen: their pockets, and `other` beside them.
function Inventory.show(source: number)
	local s = Core.sessions[source]
	if not s or not s.character or not s.looking then
		return
	end
	local looking = s.looking
	if not valid(source, looking) then
		Inventory.close(source)
		return
	end
	local near = {}
	for _, p in LeonidaMP.nearbyPlayers(source, Config.money.giveDistance) do
		table.insert(near, { id = p.source, name = p.fullname })
	end
	looking.near = near
	net.emit(source, "leonidamp:client:inventory", {
		open = true,
		player = screen(s.character.inventory, "pockets"),
		bag = Inventory.bagScreen(source, s),
		name = s.character.fullname,
		drop = Core.drops.enabled(),
		other = looking.other and screen(looking.other, looking.token) or nil,
		kind = looking.other and (looking.other.ground and "ground" or looking.other.kind or "stash") or nil,
		nearby = near,
		gear = Core.looks.gear(source, s.character),
		tabs = Core.inventoryTabs.list(),
		near = Inventory.around(source, looking),
		pages = Inventory.pages(source),
	})
end

local opening = 0
function Inventory.open(source: number, other, remote: boolean?, location, guard)
	local s, character = session(source)
	if not s then return nil, character end
	local looking = { other = other, remote = remote == true, guard = guard }
	if other then
		local me = player(source)
		if not me or not me.pos then return nil, "offline" end
		if location then
			looking.at, looking.zone, looking.reach = location.at, location.zone, location.reach
		else
			looking.at, looking.zone = me.pos, me.zone
		end
		if not looking.remote and not within(source, looking) then return nil, "too_far" end
		opening += 1
		looking.token = "other-" .. opening
	end
	Inventory.close(source, true)
	s.looking = looking
	s.character.inventory.viewers[source] = true
	if other then other.viewers[source] = true end
	Inventory.show(source)
	Inventory.opened(source, looking)
	-- For whoever watches over a stash they opened: it is on this screen now, or, with nil, none is.
	emit("leonidamp:stashOpened", source, other and not other.ground and other.id or nil)
	return true
end

function Inventory.close(source: number, quiet: boolean?)
	local s = Core.sessions[source]
	if not s or not s.looking then
		return
	end
	local other = s.looking.other
	Inventory.closed(source, s.looking)
	s.looking = nil
	if s.character then
		s.character.inventory.viewers[source] = nil
	end
	if other then
		other.viewers[source] = nil
	end
	if not quiet then
		net.emit(source, "leonidamp:client:inventory", { open = false })
	end
end

-- Stashes nobody has touched for a while leave memory; they are in the database.
function Inventory.sweep()
	local t = now()
	local gone = {}
	for id, inv in open do
		if not inv.owner and next(inv.viewers) == nil and t - inv.usedAt > 600 then
			table.insert(gone, id)
		end
	end
	for _, id in gone do
		open[id] = nil
	end
end

---------------------------------------------------------------------------
-- From players' games. Nothing here is believed: the server has the slots.
---------------------------------------------------------------------------

local function refuse(source: number, why: string?)
	if why then
		Core.tell(source, "error." .. why, nil, "error")
	end
	Inventory.show(source)
end

if type(net.limit) == "function" then
	local limits = { open = 5, close = 10, move = 20, use = 5, give = 5, drop = 5, destroy = 10 }
	for action, count in limits do
		net.limit("leonidamp:inv:" .. action, count, 1000)
	end
	on("net_limited", function(source, name)
		local action = type(name) == "string" and name:match("^leonidamp:inv:(%w+)$")
		if action == "close" then
			Inventory.close(source, true)
		elseif limits[action] then
			Inventory.show(source)
		end
	end)
end

net.on("leonidamp:inv:open", function(source)
	local s = session(source)
	if s and LeonidaMP.cooldown(source, "inventory", 0.3) then
		Inventory.open(source, nil)
	end
end)

net.on("leonidamp:inv:close", function(source)
	Inventory.close(source, true)
end)

-- Whoever opened it for them may look again each time whether they still may.
local function guarded(source: number, looking): boolean
	local guard = looking.guard
	return guard == nil or call(guard.resource, guard.export, source) == true
end
on("leonidamp:discord:permissionsChanged", function(source)
	local s = Core.sessions[source]
	if s and s.looking and not guarded(source, s.looking) then Inventory.close(source) end
end)

-- "player" or "other", for this player, as long as they stand where they opened it.
local function side(s, source: number, which: any)
	if which == "player" then
		return s.character.inventory
	end
	local looking = s.looking
	if which == "bag" then
		return looking and Inventory.wornBag(source, s)
	end
	if which ~= "other" or not looking or not looking.other then
		return nil
	end
	if not guarded(source, looking) then
		Inventory.close(source)
		Core.tell(source, "error.not_allowed", nil, "error")
		return nil
	end
	if not within(source, looking) then
		if looking.remote then
			refuse(source, "too_far")
		elseif walked_on(source, looking) then
			Inventory.show(source)
		else
			Inventory.close(source)
		end
		return nil
	end
	return looking.other
end
-- For server/inventory_tools.luau, which has the bulk moves and the quick slots.
Inventory.screen, Inventory.side, Inventory.refuse = screen, side, refuse

net.on("leonidamp:inv:move", function(source, from, from_slot, to, to_slot, count, mark)
	local s = session(source)
	if not s or not good_count(count) then
		return
	end
	local a, b = side(s, source, from), side(s, source, to)
	if not a or not b then
		return
	end
	if not still(a, from_slot, mark) then
		return refuse(source, "not_enough_items")
	end
	local ok, why
	if to_slot == 0 and a ~= b then
		ok, why = Inventory.give(a, from_slot, b, count)
	else
		ok, why = Inventory.move(a, from_slot, b, to_slot, count)
	end
	if not ok then
		refuse(source, why)
	elseif a ~= b then
		Core.debug(`inventory: #{source} moved from {a.id} to {b.id}`)
	end
end)

-- `bag`: out of the worn bag instead of the pockets, here and in the two below.
local function own(s, source: number, bag: any)
	return if bag == "bag" then side(s, source, "bag") else s.character.inventory
end

net.on("leonidamp:inv:drop", function(source, slot, count, bag, mark)
	local s, c = session(source)
	if not s or not s.looking or not valid(source, s.looking) or not good_count(count) then return end
	local from = own(s, source, bag)
	if not from then return refuse(source) end
	if not still(from, slot, mark) then return refuse(source, "not_enough_items") end
	local ok, why = Core.drops.put(source, c, slot, count, from)
	if not ok then refuse(source, why) end
end)

net.on("leonidamp:inv:destroy", function(source, slot, count, bag, mark)
	local s = session(source)
	local from = s and own(s, source, bag)
	if not from then
		return
	end
	if not still(from, slot, mark) then
		return refuse(source, "not_enough_items")
	end
	local item = type(slot) == "number" and from.items[slot]
	if item then
		local ok, why = Inventory.remove(from, item.name, count, slot)
		if not ok then
			refuse(source, why)
		end
	end
end)

net.on("leonidamp:inv:give", function(source, slot, count, target, bag, mark)
	local s, c = session(source)
	local them = type(target) == "number" and Core.sessions[target]
	local other = them and them.character
	if not s or not other or source == target or not good_count(count) then
		return
	end
	local mine, theirs = player(source), player(target)
	if not mine or not theirs or not mine.pos or not theirs.pos or mine.zone ~= theirs.zone or LeonidaMP.distance(mine.pos, theirs.pos) > Config.money.giveDistance + 1 then
		return refuse(source, "too_far")
	end
	local from = own(s, source, bag)
	local item = from and type(slot) == "number" and from.items[slot]
	if not item then
		return
	elseif not still(from, slot, mark) then
		return refuse(source, "not_enough_items")
	end
	local label = (definition(item.name) or { label = item.name }).label
	local n = count
	local ok, why = Inventory.give(from, slot, other.inventory, count)
	if not ok then
		return refuse(source, why)
	end
	Core.tell(source, "item.gave", { count = n, item = label, name = other.fullname }, "success")
	Core.tell(target, "item.got", { count = n, item = label, name = c.fullname }, "info")
end)

local shortcutItems={jerrycan=true,radio=true,lockpick=true,repairkit=true,rope=true,defib=true}
-- In a thread: one to throw may have to wait for an answer.
local function use_slot(source, slot)
	local s, c = session(source)
	if not s or not LeonidaMP.cooldown(source, "use", 0.5) then
		return
	end
	if shortcutItems[slot] then
		local wanted=slot
		for index,entry in c.inventory.items do
			if entry.name==wanted and entry.count>0 then slot=index break end
		end
		if slot==wanted then
			net.emit(source,"leonidamp:ui:notify",{type="info",text="Required item missing: "..wanted})
			return
		end
	end
	local item = type(slot) == "number" and c.inventory.items[slot]
	local def = item and definition(item.name)
	if not def or not def.usable then
		return
	end
	local remaining = item.count
	local use = Core.registry.uses[item.name]
	if use and use.health and Core.life.treatsKit(source, item.name) then
		return
	end
	if use then
		if use.weapon then
			if Core.weapons.held(c, use.weapon) then
				Core.weapons.putAway(source, use.weapon)
				return
			end
			-- One to throw is paid for when it is thrown: see server/weapons.luau. Whether the
			-- last one was, their game may have to say first, and much can change meanwhile.
			local known = Core.weapons.settled(source, use.weapon)
			local s_now, c_now = session(source)
			if s_now ~= s or c_now ~= c then
				return
			elseif not known then
				return refuse(source, "busy")
			end
			local there = c.inventory.items[slot]
			if not there or there.name ~= item.name or not Core.same(there.metadata or {}, item.metadata or {}) then
				return refuse(source, "not_enough_items")
			end
			item, remaining = there, there.count
			local ok, why = Core.weapons.equip(source, use.weapon, { name = item.name, slot = slot, metadata = item.metadata, keep = use.keep })
			if not ok then
				return refuse(source, why)
			end
		end
		if not use.keep and not Core.weapons.thrown(use.weapon) then
			local removed, why = Inventory.remove(c.inventory, item.name, 1, slot)
			if not removed then return refuse(source, why) end
			remaining -= 1
		end
		if use.anim or use.hunger or use.thirst then
			Core.anims.play(source, use.anim or ((use.hunger or 0) >= (use.thirst or 0) and "eat" or "drink"))
		end
		for _, need in { "hunger", "thirst" } do
			if use[need] then
				Core.characters.addMeta(c, need, use[need], 0, 100)
			end
		end
		if use.health then
			Core.life.fullHealth(source)
		end
	end
	emit("leonidamp:itemUsed", source, { name = item.name, slot = slot, count = remaining, metadata = item.metadata })
end
Inventory.useSlot = use_slot
net.on("leonidamp:inv:use", function(source, slot, mark)
	local s = mark ~= nil and session(source)
	if s and not still(s.character.inventory, slot, mark) then
		return refuse(source, "not_enough_items")
	end
	LeonidaMP.thread(use_slot, source, slot)
end)
