-- What a phone asks about homes and cars, without any screen: homes.luau draws with it, and an app with a page of its own can
-- answer its page with it. Nothing is decided here. leonidamp_residence looks at right, place, price and state, each time.
--
-- PhoneEstate(unlocked) -> functions fn(player, ...). All but `ready` wait, and answer
--     value                     or     nil, reason, words (in the server's language; nil when there is nothing to say)
-- Everything after `player` may come straight from a game: it is checked. `unlocked(player)`: has a phone in hand and may use it.
-- As callbacks for a page:  for _, name in {"list", "card", ...} do LM.events.registerCallback("estate_" .. name, estate[name]) end

local HOST = "leonidamp_residence"
local PATIENCE = 12000 -- ms for an answer, less than a game waits for its callback. A payment that takes longer is settled there
local BESIDE = 4 -- metres, for the list of people. leonidamp_residence measures again
local MOST = 12 -- people in it

-- What a phone may ask for. The rest of what leonidamp_residence knows needs somebody standing at the place.
local ACTS = { buy = true, rent = true, pay = true, sell = true, leave = true, lock = true, key = true, rights = true, unkey = true, offer = true, rename = true }
local CARS = { bring = true, key = true, unkey = true }

PhoneEstate = function(unlocked)
	local self = {}

	-- What the resource can say at once. Nil: it doesn't run, or has nothing to say to them.
	local function told(name: string, ...)
		local ok, value = pcall(call, HOST, name, ...)
		return if ok and type(value) == "table" then value else nil
	end
	function self.ready(): boolean
		local state = told("summary")
		return state ~= nil and state.ready == true
	end
	-- Waits. "missing": nobody answers this question, now or in this version.
	local function ask(p, what: string, args)
		for try = 1, 2 do
			local value, why, words = LM.events.await(function(done)
				local ok, taken, no, text = pcall(call, HOST, "phoneAsk", p.source, p.citizenid, what, args, done)
				if not ok or taken ~= true then return done(nil, if text then no else "missing", text) end
				LM.lifecycle.after(PATIENCE, function() done(nil, "unsure") end)
				return
			end)
			if value ~= nil then return value end
			-- A list that was read a moment ago. Never what changes something.
			if why ~= "slow" or what == "act" or what == "car" or try == 2 then return nil, why or "other", words end
			LM.events.wait(400)
		end
		return
	end
	local function id_of(id: any): boolean return type(id) == "number" and LM.sdk.int(id, 1) ~= nil end
	local function on_map(n: any): boolean return type(n) == "number" and math.abs(n) <= 100000 end -- nor NaN
	-- Every function: only for somebody with a phone in hand.
	local function open(name: string, fn)
		self[name] = function(p, ...)
			if not unlocked(p) then return nil, "no_phone" end
			return fn(p, ...)
		end
	end

	open("list", function(p)
		local state = self.ready() and told("phoneStatus", p.source, p.citizenid)
		if not state then return nil, "missing" end
		local rights = {}
		for _, one in told("homesOf", p.source) or {} do rights[one.id] = one.rights end
		for _, one in state.mine do one.rights = rights[one.id] or {} end
		return state
	end)
	open("card", function(p, id)
		if not id_of(id) then return nil, "invalid" end
		return ask(p, "card", { id = id })
	end)
	open("act", function(p, action, id, args)
		if type(action) ~= "string" or not ACTS[action] or not id_of(id) then return nil, "invalid" end
		return ask(p, "act", { action = action, id = id, args = if type(args) == "table" then args else {} })
	end)
	open("cars", function(p) return ask(p, "cars", {}) end)
	open("car", function(p, action, id, args)
		if type(action) ~= "string" or not CARS[action] or not id_of(id) then return nil, "invalid" end
		return ask(p, "car", { action = action, id = id, args = if type(args) == "table" then args else {} })
	end)
	-- Who stands beside them, for a key or an offer.
	open("people", function(p)
		if not LM.events.cooldown(p.source, "estate_people", 0.5) then return nil, "slow" end
		local list = {}
		for _, them in LM.players.nearbyPlayers(p.source, BESIDE) do
			if #list < MOST then table.insert(list, { source = them.source, name = them.fullname }) end
		end
		return list
	end)
	-- Asked of their own game, through leonidamp_residence: true says it was asked, a notice says what came of it.
	open("go", function(p, what, a, b)
		if not self.ready() then return nil, "missing" end
		if what == "way" or what == "open" then
			if not id_of(a) then return nil, "invalid" end
			b = if what == "open" and type(b) == "string" and #b <= 20 then b else nil
		elseif what == "spot" then
			if not on_map(a) or not on_map(b) then return nil, "invalid" end
		elseif what == "lock" then
			if a ~= nil and not id_of(a) then return nil, "invalid" end
			b = nil
		elseif what == "offers" or what == "cars" then
			a, b = nil, nil
		else
			return nil, "invalid"
		end
		emit("leonidamp:phone:homes", p.source, p.citizenid, what, a, b)
		return true
	end)

	-- The name of a garage as people know it. A home's is kept as "Home 12.3"; nil when that home is no longer theirs.
	function self.garage(name: string, citizenid: string): string?
		if not name:match("^Home %d+%.%d+$") then return name end
		local ok, label = pcall(call, HOST, "garageOf", name, citizenid)
		return if ok and type(label) == "string" then label else nil
	end
	return self
end
