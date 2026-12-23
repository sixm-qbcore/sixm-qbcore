-- What is kept about a character: pieces made this hour, and finished pieces that didn't fit into their pockets.
--
-- It is in the character's own metadata, so the core moves the materials, the product and this book in one exchange and
-- saves them together. There is no moment in which a crash finds one without the other, and no database of our own.
-- `step` goes up by one with each exchange. When the core gives no answer, it tells whether that exchange took place.

Book = {}
local KEY = "leonidamp_craftbench"
local books = {} -- citizen id -> book
local busy = {} -- citizen id -> true: an exchange is under way

local function playing(p): boolean
	return LM.players.getPlayerByCitizenId(p.citizenid) == p
end

-- Waits. As the core has it: the mirror of a player can be a moment behind.
local function read(citizenid: string)
	local who, why = LM.sdk.call("character.get", citizenid)
	if who then return Rules.book(type(who.metadata) == "table" and who.metadata[KEY]) end
	return nil, why
end

-- Waits the first time. Nil while it can't be said.
function Book.of(p)
	local id = p.citizenid
	if books[id] then return books[id] end
	if busy[id] then return nil end
	local book = read(id)
	if books[id] then return books[id] end
	if not book or busy[id] or not playing(p) then return nil end
	books[id] = book
	return book
end

-- Waits until the core says whether the exchange of this step took place.
local function settled(citizenid: string, step: number)
	while true do
		LM.events.wait(Config.settle * 1000)
		local book, why = read(citizenid)
		if book then return book.step == step, book end
		if why == "not_found" then return false, nil end
	end
end

local function exchange(p, deal, new, late): (boolean, string?)
	deal.meta = { [KEY] = new }
	local ok, why = LM.inventory.exchange(p, deal, Text.say("reason"))
	if ok then
		books[p.citizenid] = new
		return true
	end
	if why ~= "timeout" and why ~= "failed" then return false, why end
	if late then late() end
	local made, book = settled(p.citizenid, new.step)
	books[p.citizenid] = book
	return made, if made then nil else "failed"
end

-- Waits. The items of `deal` and `change(book)`, both or neither. True, or false and the core's reason. `late` is called
-- when the core doesn't answer; then this waits on.
function Book.write(p, deal, change, late): (boolean, string?)
	local id = p.citizenid
	local old = books[id]
	if not old or busy[id] then return false, "busy" end
	local new = Rules.copy(old)
	new.step += 1
	change(new)
	busy[id] = true
	local fine, ok, why = pcall(exchange, p, deal, new, late)
	busy[id] = nil
	-- Whoever has gone meanwhile reads it anew when they come back.
	if not fine or not playing(p) then books[id] = nil end
	if not fine then error(ok, 0) end
	return ok, why
end

LM.events.on("playerUnloaded", function(p)
	if not busy[p.citizenid] then books[p.citizenid] = nil end
end)
