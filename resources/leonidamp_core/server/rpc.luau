-- What other resources can ask of the core. The SDK wraps each of these; their
-- names and arguments stay as they are once released.
--
-- A method gets the asking resource's name, then its arguments. It returns its
-- results, or nil and a short reason. It may wait.

local Methods = {}
Core.methods = Methods

-- Most methods are about one character, connected or not.
local function with_character(fn)
	return function(from, citizenid, ...)
		local c, why = Core.characters.acquire(citizenid)
		if not c then
			return nil, why
		end
		return fn(from, c, ...)
	end
end

Methods["character.get"] = with_character(function(_, c)
	return Core.characters.mirror(c)
end)

-- Money
Methods["money.add"] = with_character(function(from, c, account, amount, reason)
	return Core.money.add(c, account, amount, reason, from)
end)
Methods["money.remove"] = with_character(function(from, c, account, amount, reason)
	return Core.money.remove(c, account, amount, reason, from)
end)
Methods["money.set"] = with_character(function(from, c, account, amount, reason)
	return Core.money.set(c, account, amount, reason, from)
end)
Methods["money.move"] = with_character(function(from, c, a, b, amount, reason)
	return Core.money.move(c, a, b, amount, reason, from)
end)
Methods["money.transfer"] = function(from, payer, payee, account, amount, reason)
	local a, why = Core.characters.acquire(payer)
	if not a then
		return nil, why
	end
	local b
	b, why = Core.characters.acquire(payee)
	if not b then
		return nil, why
	end
	return Core.money.transfer(a, b, account, amount, reason, from)
end
Methods["money.history"] = with_character(function(_, c, account, limit)
	return Core.money.history(c.citizenid, account, limit)
end)

-- Resource-private recovery check. The queued read waits for previous writes,
-- including both legs of a society transfer. A missing row is inconclusive
-- after journal expiry or a failed write.
Methods["bills.receipt"] = function(from, holder, id, delta, since, reasons, job)
	if from ~= "leonidamp_bills" or type(holder) ~= "string" or type(id) ~= "string"
		or #id ~= 8 or not id:match("^%w+$") or type(delta) ~= "number" or delta == 0
		or type(job) ~= "string" or type(since) ~= "number" or type(reasons) ~= "table" then
		return nil, "invalid_amount"
	end
	local rows = Core.db.all(
		"SELECT delta, reason FROM leonidamp_transactions WHERE holder = ? AND at >= ? AND reason LIKE ?",
		{ holder, since, "%" .. id .. "%" },
		{ holder }
	)
	if not rows then return nil, "database" end
	for _, row in rows do
		for _, reason in reasons do
			if row.delta == delta and row.reason == Core.cleanText(reason, 1, 100) then return true end
		end
	end
	-- A matching company leg with a different translation or share
	-- percentage needs reconciliation. Unrelated personal notes do not.
	if #rows > 0 then
		local company = Core.db.all(
			"SELECT id FROM leonidamp_transactions WHERE holder = ? AND at >= ? AND reason LIKE ? LIMIT 1",
			{ "society:" .. job, since, "%" .. id .. "%" },
			{ "society:" .. job }
		)
		if not company or #company > 0 then return nil, "database" end
	end
	local days = Config.money.keepDays
	if Core.db.lost > 0 or (days > 0 and since <= os.time() - days * 86400) then
		return nil, "database"
	end
	return false
end

-- One grouped read per menu, without transferring employee records or
-- truncating the roster of companies with more than 500 members.
Methods["jobcenter.bosses"] = function(from)
	if from ~= "leonidamp_jobcenter" then return nil, "not_allowed" end
	local rows = Core.db.all("SELECT DISTINCT job, job_grade FROM leonidamp_characters WHERE deleted_at IS NULL", nil, {})
	if not rows then return nil, "database" end
	local result = {}
	for _, row in rows do
		local def = Core.shared.jobs[row.job]
		local grade = def and Core.registry.grade(def.grades, row.job_grade)
		if grade and grade.isBoss then result[row.job] = true end
	end
	return result
end

-- Recheck the current place and character after a confirmation dialog.
Methods["jobcenter.change"] = function(from, source, citizen, old, id, name, level, reach)
	local session = Core.sessions[source]
	local c = session and session.character
	local p = Core.places.get(id)
	local at = player(source)
	local def = Core.shared.jobs[name]
	local grade = def and Core.registry.grade(def.grades, level)
	if from ~= "leonidamp_jobcenter" or not grade or grade.isBoss or not c
		or c.citizenid ~= citizen or c.job.name ~= old or c.metadata.cuffed or c.metadata.isDead
		or not p or p.type ~= "jobcenter" or not at or at.zone ~= 0 or not at.pos
		or (p.data.job and p.data.job ~= c.job.name) or (p.data.gang and p.data.gang ~= c.gang.name)
		or LeonidaMP.distance(at.pos, p) > math.max(reach, (tonumber(p.data.radius) or 0) + 3) then
		return nil, "not_allowed"
	end
	return Core.characters.setJob(c, name, level)
end

-- Job, gang, group, data
Methods["job.set"] = with_character(function(_, c, name, grade)
	return Core.characters.setJob(c, name, grade)
end)
Methods["job.duty"] = with_character(function(_, c, on_duty)
	return Core.characters.setDuty(c, on_duty)
end)
Methods["job.members"] = function(_, job)
	return Core.characters.members(job)
end
Methods["gang.set"] = with_character(function(_, c, name, grade)
	return Core.characters.setGang(c, name, grade)
end)
Methods["group.set"] = with_character(function(_, c, group)
	return Core.characters.setGroup(c, group)
end)
Methods["model.set"] = with_character(function(_, c, model)
	return Core.characters.setModel(c, model)
end)
Methods["meta.set"] = with_character(function(_, c, key, value)
	return Core.characters.setMeta(c, key, value)
end)
Methods["meta.add"] = with_character(function(_, c, key, delta, min, max)
	return Core.characters.addMeta(c, key, delta, min, max)
end)

-- Items
Methods["item.add"] = with_character(function(_, c, name, count, metadata)
	return Core.inventory.add(c.inventory, name, count, metadata)
end)
Methods["item.remove"] = with_character(function(_, c, name, count, slot)
	return Core.inventory.remove(c.inventory, name, count, slot)
end)
Methods["item.canCarry"] = with_character(function(_, c, name, count)
	return Core.inventory.canCarry(c.inventory, name, count)
end)

Methods["item.transfer"] = function(_, giver, taker, name, count)
	local a, why = Core.characters.acquire(giver)
	if not a then
		return nil, why
	end
	local b
	b, why = Core.characters.acquire(taker)
	if not b then
		return nil, why
	end
	if a == b then
		return nil, "same_person"
	end
	return Core.inventory.transfer(a.inventory, b.inventory, name, count)
end

-- An inventory by id: "player:<citizen id>" or a stash's own name.
local function any_inventory(id: any)
	if type(id) ~= "string" or #id < 1 or #id > 80 then
		return nil, "not_found"
	end
	local citizenid = id:match("^player:(.+)$")
	if citizenid then
		local c, why = Core.characters.acquire(citizenid)
		return c and c.inventory, why
	end
	return Core.inventory.acquire(id)
end

Methods["inventory.get"] = function(_, id)
	local inv, why = any_inventory(id)
	if not inv then
		return nil, why
	end
	return Core.inventory.public(inv)
end
Methods["inventory.add"] = function(_, id, name, count, metadata)
	local inv, why = any_inventory(id)
	if not inv then
		return nil, why
	end
	return Core.inventory.add(inv, name, count, metadata)
end
Methods["inventory.remove"] = function(_, id, name, count, slot)
	local inv, why = any_inventory(id)
	if not inv then
		return nil, why
	end
	return Core.inventory.remove(inv, name, count, slot)
end
Methods["inventory.setMetadata"] = function(_, id, slot, metadata)
	local inv, why = any_inventory(id)
	if not inv then
		return nil, why
	end
	return Core.inventory.setMetadata(inv, slot, metadata)
end
Methods["inventory.clear"] = function(_, id)
	local inv, why = any_inventory(id)
	if not inv then
		return nil, why
	end
	return Core.inventory.clear(inv)
end
Methods["inventory.openStash"] = function(_, source, id, options)
	if type(source) ~= "number" then
		return nil, "offline"
	end
	local s, character = Core.inventory.hands(source)
	if not s then return nil, character end
	options = type(options) == "table" and options or {}
	local inv, why = any_inventory(id)
	if not inv then
		return nil, why
	end
	local current, live = Core.inventory.hands(source)
	if not current then return nil, live end
	if current ~= s or live ~= character then return nil, "offline" end
	if not inv.owner then
		inv.label = Core.cleanText(options.label, 1, 60) or inv.label
		inv.slots = LeonidaMP.int(options.slots, 1, 200) or inv.slots
		inv.kind = (options.kind == "trunk" or options.kind == "glovebox") and options.kind or nil -- how the screen names it
		inv.maxWeight = LeonidaMP.int(options.maxWeight, 1, 1000000000) or inv.maxWeight
	end
	if character.inventory == inv then
		return nil, "same_person"
	end
	if inv.owner and not inv.owner.source then
		return nil, "offline" -- nobody goes through the pockets of someone who isn't there
	end
	-- guard = {resource, export}: asked with the player's number before every transfer. Anything but true shuts it.
	local guard = options.guard
	if guard ~= nil and (type(guard) ~= "table" or type(guard.resource) ~= "string" or type(guard.export) ~= "string") then
		return nil, "failed"
	end
	return Core.inventory.open(source, inv, nil, nil, guard)
end

-- Goods for money. The goods are known to fit before the money moves, and both
-- are saved together.
Methods["shop.buy"] = with_character(function(from, c, cart, account, reason)
	if type(cart) ~= "table" or #cart == 0 or #cart > 50 then
		return nil, "invalid_amount"
	end
	local total = 0
	for _, line in cart do
		local count = type(line) == "table" and type(line.count) == "number" and LeonidaMP.int(line.count, 1, 10000)
		local price = count and type(line.price) == "number" and LeonidaMP.int(line.price, 0, Config.money.max)
		if not price then
			return nil, "invalid_amount"
		end
		total += count * price
	end
	if total > Config.money.max then
		return nil, "invalid_amount"
	end
	local ok, why = Core.db.atomic(Core.inventory.addAll, c.inventory, cart, function()
		if total == 0 then
			return true
		end
		return Core.money.remove(c, account, total, reason, from)
	end)
	if not ok then
		return nil, why
	end
	return total
end)

local function validList(list)
	if type(list) ~= "table" or #list > 50 then return false end
	local count = 0
	for key, entry in list do
		if type(key) ~= "number" or not LeonidaMP.int(key, 1, #list) or type(entry) ~= "table" then
			return false
		end
		count += 1
	end
	return count == #list
end

local function notify(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then print("exchange refresh failed", err) end
end

Methods["exchange"] = with_character(function(from, c, deal, reason)
	if type(deal) ~= "table" then return nil, "invalid_amount" end
	local takes = if deal.take == nil then {} else deal.take
	local gives = if deal.give == nil then {} else deal.give
	if not validList(takes) or not validList(gives) then return nil, "invalid_amount" end
	local delta = if deal.money == nil then 0 else deal.money
	local account = if deal.account == nil then "cash" else deal.account
	if delta ~= 0 then
		if type(delta) ~= "number" or not Core.amount(math.abs(delta)) then return nil, "invalid_amount" end
		local ok, why = Core.money.check(c, account, delta)
		if not ok then return nil, why end
	end
	local part = deal.society
	if part ~= nil then
		if type(part) ~= "table" or not Core.amount(part.amount) then return nil, "invalid_amount" end
		local ok, why = Core.society.check(part.name, part.amount)
		if not ok then return nil, why end
	end
	local metadata, encoded
	if deal.meta ~= nil then
		if type(deal.meta) ~= "table" then return nil, "invalid_metadata" end
		for key, value in deal.meta do
			local ok, why = Core.characters.checkMeta(key, value)
			if not ok then return nil, why end
			if not Core.same(c.metadata[key], value) then
				metadata = metadata or table.clone(c.metadata)
				metadata[key] = value
			end
		end
		if metadata then
			local ok, text = pcall(json.encode, metadata)
			if not ok then return nil, "invalid_metadata" end
			encoded = text
		end
	end
	local items = #takes + #gives > 0
	local note = Core.cleanText(reason, 1, 100) or "unspecified"
	-- No yields or notifications between the last check and the last write.
	local committed, why = Core.db.atomic(function()
		if items then
			local ok, err = Core.inventory.exchange(c.inventory, takes, gives)
			if not ok then return nil, err end
		end
		if delta ~= 0 then Core.money.put(c, account, delta, note, from, true) end
		if part then Core.society.put(part.name, part.amount, note, from, true) end
		if metadata then
			c.metadata = metadata
			Core.characters.save(c, encoded)
		end
		return true
	end)
	if not committed then return nil, why end
	if items then notify(Core.inventory.publish, c.inventory) end
	if delta ~= 0 then notify(Core.money.notify, c, account, delta, note) end
	if part then notify(Core.society.refresh, part.name) end
	if metadata then notify(Core.characters.update, c, "metadata") end
	return true
end)

-- Use the live sessions at the commit point. The item and restraint
-- belong to different characters, so an ordinary one-person deal cannot
-- protect both from a disconnect or a simultaneous police action.
Methods["rope.change"] = function(from, action, source, owner, other, target, options)
	if from ~= "leonidamp_rope" or type(options) ~= "table" then return nil, "invalid_amount" end
	local a, b = Core.sessions[source], Core.sessions[other]
	local actor, person = a and a.character, b and b.character
	if not actor or actor.citizenid ~= owner or not person or person.citizenid ~= target
		or actor.metadata.isDead then return nil, "not_found" end
	local tie = action == "tie"
	if tie then
		if person.metadata.cuffed or (not options.consent and not person.metadata.isDead) then return nil, "changed" end
	elseif person.metadata.cuffed ~= "rope" then
		return nil, "changed"
	end
	if action == "struggle" then
		if actor ~= person then return nil, "changed" end
		return Core.characters.setMeta(person, "cuffed", false)
	end
	local p, q = player(source), player(other)
	if actor == person or actor.metadata.cuffed or not p or not q or not p.pos or not q.pos
		or p.zone ~= q.zone or p.car or (tie and q.car)
		or LeonidaMP.distance(p.pos, q.pos) > options.range then return nil, "too_far" end
	if action == "cut" then
		if Core.inventory.count(actor.inventory, options.knife) == 0 then return nil, "not_found" end
	elseif not tie and action ~= "untie" then
		return nil, "invalid_amount"
	end
	local metadata = table.clone(person.metadata)
	metadata.cuffed = tie and "rope" or false
	local encoded = json.encode(metadata)
	local changed = false
	local ok, why = Core.db.atomic(function()
		if tie or (action == "untie" and options.refund) then
			local items = { { name = options.item, count = 1 } }
			local moved, reason = Core.inventory.exchange(actor.inventory, tie and items or {}, tie and {} or items)
			if not moved and tie then return nil, reason end
			-- Full pockets must never prevent freeing someone.
			changed = moved == true
		end
		person.metadata = metadata
		Core.characters.save(person, encoded)
		return true
	end)
	if not ok then return nil, why end
	if changed then notify(Core.inventory.publish, actor.inventory) end
	notify(Core.characters.update, person, "metadata")
	return true, changed
end

-- Shared accounts
Methods["society.balance"] = function(_, name)
	return Core.society.balance(name)
end
Methods["society.add"] = function(from, name, amount, reason)
	return Core.society.change(name, amount, 1, reason, from)
end
Methods["society.remove"] = function(from, name, amount, reason)
	return Core.society.change(name, amount, -1, reason, from)
end
Methods["society.deposit"] = function(from, name, citizenid, account, amount, reason)
	local c, why = Core.characters.acquire(citizenid)
	if not c then
		return nil, why
	end
	return Core.society.exchange(name, c, account, amount, true, reason, from)
end
Methods["society.withdraw"] = function(from, name, citizenid, account, amount, reason)
	local c, why = Core.characters.acquire(citizenid)
	if not c then
		return nil, why
	end
	return Core.society.exchange(name, c, account, amount, false, reason, from)
end
-- A resource that asks for the account of its own name wants to know whether everything it did before is on the
-- disk, whoever it was about (leonidamp_backpacks, leonidamp_carstorage, leonidamp_residence).
Methods["society.history"] = function(from, name, limit)
	if type(name) ~= "string" then
		return nil, "unknown_society"
	end
	return Core.money.history("society:" .. name, nil, limit, name == from)
end

-- Vehicles
Methods["vehicle.list"] = with_character(function(_, c)
	return Core.vehicles.list(c.citizenid)
end)
Methods["vehicle.create"] = with_character(function(_, c, model, options)
	return Core.vehicles.create(c, model, options)
end)
Methods["vehicle.buy"] = with_character(function(from, c, model, price, account, options)
	local n = type(price) == "number" and LeonidaMP.int(price, 0, Config.money.max)
	if not n then
		return nil, "invalid_amount"
	end
	return Core.vehicles.create(c, model, options, n, account, from)
end)
Methods["vehicle.recall"] = function(_, id, garage)
	return Core.vehicles.recall(id, garage)
end
Methods["vehicle.move"] = function(_, id, garage, owner)
	return Core.vehicles.move(id, garage, owner)
end
Methods["vehicle.get"] = function(_, id)
	return Core.vehicles.get(id)
end
Methods["vehicle.byPlate"] = function(_, plate)
	return Core.vehicles.byPlate(plate)
end
Methods["vehicle.takeOut"] = function(_, source, id, options)
	if type(source) ~= "number" then
		return nil, "offline"
	end
	return Core.vehicles.takeOut(source, id, options)
end
Methods["vehicle.store"] = function(_, source, garage, id)
	if type(source) ~= "number" then
		return nil, "offline"
	end
	return Core.vehicles.store(source, garage, id)
end
Methods["vehicle.impound"] = function(_, id, fee, note)
	return Core.vehicles.impound(id, fee, note)
end
Methods["vehicle.release"] = function(_, id, garage)
	return Core.vehicles.release(id, garage)
end
Methods["vehicle.transfer"] = function(_, id, to)
	local c, why = Core.characters.acquire(to)
	if not c then
		return nil, why
	end
	return Core.vehicles.transfer(id, c.citizenid)
end
Methods["vehicle.delete"] = function(_, id)
	return Core.vehicles.delete(id)
end

-- Body
Methods["body.revive"] = function(_, source, position)
	return Core.life.revive(source, position)
end
Methods["body.heal"] = function(_, source)
	return Core.life.heal(source)
end
Methods["body.hurt"] = function(_, source, percent, floor)
	return Core.life.hurt(source, percent, floor)
end
Methods["body.teleport"] = function(_, source, position)
	return Core.life.teleport(source, position)
end

-- Registering
Methods["registry.item"] = function(_, name, def)
	return Core.registry.item(name, def)
end
Methods["registry.job"] = function(_, name, def)
	return Core.registry.job(name, def)
end
Methods["registry.gang"] = function(_, name, def)
	return Core.registry.gang(name, def)
end
Methods["registry.usable"] = function(_, name)
	return Core.registry.usable(name)
end
Methods["place.type"] = function(from, type_, def)
	return Core.places.register(type_, def, from)
end
Methods["place.add"] = function(_, def)
	return Core.places.add(def)
end
Methods["place.remove"] = function(_, id)
	return Core.places.remove(id)
end
Methods["place.list"] = function(_, type_)
	return Core.places.list(type_)
end

---------------------------------------------------------------------------

-- Reserve before an offline character lookup can yield. A repeated envelope
-- shares the original reply channel. Keep only IDs, never deal contents.
local active, recent, ring = {}, {}, {}
local cursor = 1
local function finish(key)
	active[key] = nil
	local old = ring[cursor]
	if old then recent[old] = nil end
	ring[cursor], recent[key] = key, true
	cursor = cursor % 4096 + 1
end

on("leonidamp:rpc", function(from, id, method, ...)
	local reply = "leonidamp:rpc:" .. tostring(from)
	if not Core.ready then
		return emit(reply, id, false, "not_ready")
	end
	local fn = Methods[method]
	if not fn then
		print(`{from} asked for "{method}", which this version of the core doesn't have`)
		return emit(reply, id, false, "unknown_method")
	end
	local key
	if method == "exchange" then
		if type(from) ~= "string" or type(id) ~= "string" or #id == 0 or #id > 128 then
			return emit(reply, id, false, "invalid_amount")
		end
		key = from .. "\0" .. id
		if active[key] or recent[key] then return end
		active[key] = true
	end
	LeonidaMP.thread(function(...)
		local r = table.pack(pcall(fn, from, ...))
		if key then finish(key) end
		if not r[1] then
			print(`error in {method}, asked by {from}: {r[2]}`)
			emit(reply, id, false, "failed")
		elseif r[2] == nil and r.n > 2 and r[3] ~= nil then
			emit(reply, id, false, r[3])
		else
			emit(reply, id, true, table.unpack(r, 2, r.n))
		end
	end, ...)
end)

on("leonidamp:hello", function(from)
	if not Core.ready then
		return -- it will hear `leonidamp:ready`
	end
	local list = {}
	for _, s in Core.sessions do
		if s.character then
			table.insert(list, Core.characters.mirror(s.character))
		end
	end
	emit("leonidamp:sync:" .. tostring(from), Core.version, list, Core.shared)
end)
