-- Written for LeonidaMP. The same file is in leonidamp_backpacks and leonidamp_carstorage: change both.
--
-- The core can't take a stash off somebody's screen, so an empty one of a single gram is opened in its place. Things
-- without weight, such as chips, still fit into it. Whatever falls in there is given back:
--
--   1. the character's metadata says what is owed and from which box
--   2. the box is emptied
--   3. the things go into the pockets, and the note away, in one change of the core
--
-- The core writes all three to the same database in this order, so whatever a crash leaves is the state after one of
-- them, and doing 2 and 3 again finishes it. Nobody can reach a box in the meantime: each character has two, and the
-- one being emptied is not used.
--
-- That has to be certain: what somebody takes out between reading and emptying a box would be there twice. This copy
-- knows what it has shown itself, but not what the one before a restart did. So until a player's view is known, a box
-- that has something in it is read only after the other one took its place on their screen. The core has one view for
-- each player, and it opens a stash in the same moment in which it is loaded, so once it has answered a question about
-- a box, every request to open that box from before has been carried out.

Standin = {}

local EMPTY = { slots = 1, maxWeight = 1 }

-- prefix: of the stash ids. key: of the metadata. event: tells their game that it is shut. label: a function.
function Standin.new(o: { prefix: string, key: string, event: string, label: () -> string })
	local self = {}
	local rpc = LM.sdk.call
	local shown = {} -- citizen id -> box on their screen, put there by this copy
	local known = {} -- citizen id -> true: whether something is owed has been read, so `barred` is right
	local settled = {} -- citizen id -> true: what the copy before this one asked the core to open has been opened
	local sure = {} -- citizen id -> true: no box but `shown` can be on their screen
	local met = {} -- citizen id -> the player object
	local coming = {} -- citizen id -> {box -> how many times the core is being asked for it now}
	local barred = {} -- citizen id -> box that is being emptied
	local owing = {} -- citizen id -> true: try again
	local working = {} -- citizen id -> true, or "again" when it was asked for meanwhile

	local function stash(citizenid: string, box: number): string
		return o.prefix .. citizenid .. (if box == 2 then ":2" else "")
	end
	local function note_of(metadata: any)
		local note = type(metadata) == "table" and metadata[o.key]
		return if type(note) == "table" and (note.box == 1 or note.box == 2) and type(note.items) == "table" then note else nil
	end
	local function free(p): number
		local note = note_of(p.metadata)
		return if (barred[p.citizenid] or (note and note.box)) == 1 then 2 else 1
	end
	local function options()
		return { label = o.label(), slots = EMPTY.slots, maxWeight = EMPTY.maxWeight }
	end
	local function in_use(citizenid: string, box: number): boolean
		return shown[citizenid] == box or (coming[citizenid] ~= nil and (coming[citizenid][box] or 0) > 0)
	end

	-- Waits. The character as the core has it.
	local function fetch(citizenid: string)
		local c, why = rpc("character.get", citizenid)
		if c and not known[citizenid] then
			-- The first answer may come before a last change of the copy before this one, if the core was just loading
			-- them for it. The second can't.
			c, why = rpc("character.get", citizenid)
			local note = c and note_of(c.metadata)
			if note and not barred[citizenid] then
				barred[citizenid] = note.box
			end
			known[citizenid] = c ~= nil or nil
		end
		return c, why
	end

	-- Waits. Needed once before anything is opened that `open` or `stopping` may have to replace.
	function self.meet(p): boolean
		return known[p.citizenid] == true or fetch(p.citizenid) ~= nil
	end

	-- Waits. True when what `note` says is in their pockets.
	local function settle(citizenid: string, note): boolean
		if in_use(citizenid, note.box) then
			return false
		end
		barred[citizenid] = note.box
		if not rpc("inventory.clear", stash(citizenid, note.box)) then
			return false
		end
		local give = {}
		for _, item in note.items do
			table.insert(give, { name = item.name, count = item.count, metadata = item.metadata })
		end
		if not rpc("exchange", citizenid, { give = give, meta = { [o.key] = false } }, "given back") then
			return false -- no room, or no answer: the note stays, and so does the bar
		end
		barred[citizenid] = nil
		return true
	end

	-- Waits. True when nothing is owed.
	local function rescue(citizenid: string): boolean
		local c, why = fetch(citizenid)
		if not c then
			return why == "not_found"
		end
		local note = note_of(c.metadata)
		local p = LM.players.getPlayerByCitizenId(citizenid)
		if p and not sure[citizenid] then
			local first, second = rpc("inventory.get", stash(citizenid, 1)), rpc("inventory.get", stash(citizenid, 2))
			if not first or not second then
				return false
			end
			settled[citizenid] = true
			if not note and next(first.items) == nil and next(second.items) == nil then
				return shown[citizenid] == nil
			end
			local other = if note then 3 - note.box elseif next(first.items) ~= nil then 2 else 1
			if not self.open(p, other) or LM.player(p.source) ~= p then
				return false
			end
			sure[citizenid] = true
		end
		if note and not settle(citizenid, note) then
			return false
		end
		local all = true
		for box = 1, 2 do
			if in_use(citizenid, box) then
				all = false
				continue
			end
			barred[citizenid] = box
			local inside = rpc("inventory.get", stash(citizenid, box))
			if not inside then
				barred[citizenid] = nil
				return false
			end
			local items = {}
			for _, item in inside.items do
				table.insert(items, { name = item.name, count = item.count, metadata = item.metadata })
			end
			if #items > 0 then
				local promise = { box = box, items = items }
				local ok, no = rpc("exchange", citizenid, { meta = { [o.key] = promise } }, "given back")
				if not ok then
					if no ~= "timeout" then
						barred[citizenid] = nil
					end
					return false
				elseif not settle(citizenid, promise) then
					return false
				end
			end
			barred[citizenid] = nil
		end
		return all
	end

	local function look(citizenid: string)
		owing[citizenid] = true
		if working[citizenid] then
			working[citizenid] = "again"
			return
		end
		working[citizenid] = true
		LM.events.thread(function()
			local ok, done
			repeat
				working[citizenid] = true
				ok, done = pcall(rescue, citizenid)
			until not ok or working[citizenid] ~= "again"
			working[citizenid] = nil
			if not ok then
				error(done, 0)
			elseif done then
				owing[citizenid] = nil
			end
		end)
	end

	-- Waits. Puts the empty one in place of whatever `p` has open. What the core answers.
	function self.open(p, which: number?)
		if not self.meet(p) then
			return nil, "database"
		end
		local id, box = p.citizenid, which or free(p)
		local now_ = coming[id] or {}
		coming[id] = now_
		now_[box] = (now_[box] or 0) + 1
		local done, ok, why = pcall(p.openStash, p, stash(id, box), options())
		while done and why == "timeout" do
			-- It may still open. The core answers this only when the box is loaded, and by then it has.
			local _, no = rpc("inventory.get", stash(id, box))
			if no ~= "timeout" then
				break
			end
		end
		now_[box] -= 1
		if (now_[1] or 0) == 0 and (now_[2] or 0) == 0 then
			coming[id] = nil
		end
		if not done then
			error(ok, 0)
		end
		if ok or why == "timeout" then
			if p.source and LM.player(p.source) == p then
				shown[id] = box
				LM.network.send(p.source, "leonidamp:client:inventory", { open = false })
				LM.network.send(p.source, o.event)
			else
				look(id)
			end
		end
		return ok, why
	end

	-- For on("resource_stopping"): `people` have something open that nobody would watch over any more. The core answers
	-- after this copy is gone, so the next one shuts their screens.
	function self.stopping(people)
		local list, seen = {}, {}
		local function add(source: number)
			if not seen[source] then
				seen[source] = true
				table.insert(list, source)
			end
		end
		for _, p in people do
			if p.source and not seen[p.source] and known[p.citizenid] then
				p:openStash(stash(p.citizenid, free(p)), options(), function() end)
			end
			if p.source then
				add(p.source)
			end
		end
		for id in shown do
			local p = LM.players.getPlayerByCitizenId(id)
			if p and p.source then
				add(p.source)
			end
		end
		player_data.set(0, o.key .. ":open", list)
	end

	LM.network.listen("leonidamp:inv:close", function(source)
		local p = LM.player(source)
		if not p then
			return
		end
		local id = p.citizenid
		if shown[id] or not sure[id] then
			-- The core has shut whatever it was.
			shown[id] = nil
			sure[id] = sure[id] or settled[id]
			look(id)
		end
	end)
	LM.events.on("playerUnloaded", function(p)
		local id = p.citizenid
		shown[id], met[id], sure[id] = nil, nil, true
		look(id)
	end)
	-- Also said at the start, of everyone who plays already and may have anything open.
	LM.events.on("playerLoaded", function(p)
		if met[p.citizenid] ~= p then
			met[p.citizenid] = p
			shown[p.citizenid] = nil
		end
		look(p.citizenid)
	end)
	LM.lifecycle.every(5000, function()
		for id in table.clone(owing) do
			if LM.players.getPlayerByCitizenId(id) then
				look(id)
			else
				owing[id] = nil -- looked at when they come back
			end
		end
	end)

	-- A restart loads this copy before the old one stops, so what it left is not looked up at once.
	LM.lifecycle.after(700, function()
		local left = player_data.get(0, o.key .. ":open")
		player_data.set(0, o.key .. ":open", nil)
		for _, source in if type(left) == "table" then left else {} do
			local p = LM.player(source)
			if p then
				LM.network.send(source, "leonidamp:client:inventory", { open = false })
				LM.network.send(source, o.event)
			end
		end
		for _, p in LM.players.getPlayers() do
			look(p.citizenid)
		end
	end)
	return self
end
