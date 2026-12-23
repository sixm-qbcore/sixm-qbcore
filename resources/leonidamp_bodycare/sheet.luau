-- What a player sees of a body, their own or that of somebody next to them, and what they press there.
-- `healthOpen` and its kin at the end are for the inventory screen.

local say, EVENT = Body.say, Body.EVENT
local viewers = {} -- player number -> {p, other, last}

local WORDS = { "title", "whole", "light", "heavy", "bleeding", "health", "bandage", "kit", "kitHelp", "none", "people", "close", "pick",
	"head", "chest", "left_arm", "right_arm", "left_leg", "right_leg" }

-- The wounded around `p`, by player number. Only who has a wound is measured: they are few, the players are many.
local function wounded(p, reach: number)
	local list = {}
	local here = p.source and player(p.source)
	if not here or not here.pos then
		return list
	end
	for _, b in Body.all() do
		local other = b.who
		if next(b.wounds) and other ~= p and Body.up(other) then
			local there = player(other.source)
			if there and there.zone == here.zone and LM.sdk.distance(here.pos, there.pos) <= reach then
				table.insert(list, other)
			end
		end
	end
	table.sort(list, function(a, c) return a.source < c.source end)
	return list
end

local function view(p, other)
	local b = Body.of(other)
	local parts = {}
	for _, part in Rules.PARTS do
		local wound = b.wounds[part]
		table.insert(parts, { id = part, level = if wound then Rules.level(wound) else "whole", bleeding = wound ~= nil and wound.bleeding })
	end
	local people = {}
	for _, near in wounded(p, Config.care.reach) do
		if near ~= other and #people < 6 then
			table.insert(people, { id = near.source, name = near.fullname })
		end
	end
	if other ~= p then
		table.insert(people, 1, { id = p.source, name = say("me") })
	end
	local share = Body.health(other.source)
	local count = {}
	for _, kind in { "bandage", "kit" } do
		local n = p:itemCount(Care.item(kind))
		count[kind] = { n = n, text = say("left", { count = n }) }
	end
	return {
		name = if other == p then say("mine") else other.fullname,
		health = share and math.floor(share + 0.5),
		parts = parts,
		people = people,
		items = count,
		note = if next(b.wounds) then nil elseif other == p then say("fine") else say("fineOther", { name = other.fullname }),
	}
end

local function close(source: number)
	if viewers[source] then
		viewers[source] = nil
		LM.network.send(source, EVENT .. "page", false)
	end
end

local function refresh(source: number, v)
	if not Body.up(v.p) or not Body.of(v.other) or v.other.metadata.isDead or not Care.close(v.p, v.other) then
		return close(source)
	end
	local state = view(v.p, v.other)
	local text = json.encode(state)
	if text ~= v.last then
		v.last = text
		LM.network.send(source, EVENT .. "page", { state = state })
	end
end

local RTL = { ar = true, he = true, fa = true, ur = true }

local function open(p, other): boolean
	if not Config.enabled then
		p:notify(say("off"), "info")
		return false
	elseif not Body.up(p) or not Body.of(p) then
		p:notify(say("unable"), "error")
		return false
	elseif not Body.of(other) or not Care.close(p, other) then
		p:notify(say("tooFar"), "error")
		return false
	elseif other.metadata.isDead then
		p:notify(say("isDown", { name = other.fullname }), "warning")
		return false
	end
	local words = {}
	for _, key in WORDS do
		words[key] = say(key)
	end
	local state = view(p, other)
	viewers[p.source] = { p = p, other = other, last = json.encode(state) }
	LM.network.send(p.source, EVENT .. "page", { words = words, theme = LM.sdk.shared.config.theme, state = state,
		dir = if RTL[LM.locale(Config.locale)] then "rtl" else "ltr" })
	return true
end

-- The same without the page.
local function plain(p, other)
	local b = Body.of(other)
	if not b then
		return
	end
	local items = {}
	local function row(kind: string, label: string, text: string?, part: string?)
		local n = p:itemCount(Care.item(kind))
		table.insert(items, { label = label, description = text, icon = if kind == "kit" then "medkit" else "bandage",
			right = if n > 0 then say("left", { count = n }) else say("none"), disabled = n == 0, value = { kind = kind, part = part } })
	end
	for _, part in Rules.PARTS do
		local wound = b.wounds[part]
		if wound then
			row("bandage", say(part), say(Rules.level(wound)) .. if wound.bleeding then ", " .. say("bleeding"):lower() else "", part)
		end
	end
	if #items == 0 then
		return p:notify(if other == p then say("fine") else say("fineOther", { name = other.fullname }), "info")
	end
	row("kit", say("kit"), say("kitHelp"))
	local chosen = LM.ui.menu(p, { title = if other == p then say("mine") else other.fullname, items = items, timeout = 60 })
	if chosen then
		Care.treat(p, other, chosen.kind, chosen.part)
	end
end

-- Whoever looks at a body sees a change of it at once.
Body.onChange(function(b)
	for source, v in table.clone(viewers) do
		if v.other == b.who then
			refresh(source, v)
		end
	end
end)
LM.events.on("playerUpdated", function(p, key)
	local v = key == "items" and p.source and viewers[p.source]
	if v then
		refresh(p.source, v)
	end
end)
-- Each page once a second, but not all in one breath: a tenth of them at a time, by the last digit of the player number.
local turn = 0
LM.lifecycle.every(100, function()
	turn = (turn + 1) % 10
	for source, v in table.clone(viewers) do
		if source % 10 == turn then
			refresh(source, v)
		end
	end
end)
LM.events.on("playerDown", function(p) close(p.source) end)
LM.events.on("playerUnloaded", function(_, _, source) viewers[source] = nil end)

-- From the page. Whom it is about is what the server showed last, never what the game says.
LM.network.limit(EVENT .. "do", 12, 3000)
LM.network.listen(EVENT .. "do", function(source, what, a, b)
	local v = viewers[source]
	local p = LM.player(source)
	if not v or v.p ~= p then
		return
	end
	if what == "close" then
		viewers[source] = nil
	elseif what == "menu" then
		-- Their game can't show the page: the core's own menu instead.
		viewers[source] = nil
		LM.events.thread(plain, p, v.other)
	elseif what == "look" then
		local other = LM.sdk.int(a, 1) and LM.player(a)
		if other then
			open(p, other)
		end
	elseif what == "treat" and (a == "kit" or (a == "bandage" and Rules.isPart(b))) then
		-- The page goes: the bar is the core's, and they can walk away from it.
		local other = v.other
		close(source)
		LM.events.thread(function()
			local body = Body.of(other)
			if Care.treat(p, other, a, b) and next(body.wounds) and Body.of(other) == body and Body.up(p) and Body.up(other) and Care.close(p, other) then
				open(p, other) -- there is more to do
			end
		end)
	end
end)

LM.events.registerCommand(Config.command, {
	playersOnly = true,
	help = function() return say("help") end,
	args = { { name = "player", type = "player", optional = true } },
}, function(ctx, args)
	open(ctx.player, args.player or ctx.player)
end)

-- open(source, other?): the page, for a menu, a key or an inventory of another script. True, or false: they were told why.
provide("open", function(source, other)
	local p = LM.player(source)
	local of = if other == nil then p else LM.player(other)
	return p ~= nil and of ~= nil and open(p, of)
end)

-- The nearest wounded person.
provide("openNearest", function(source)
	local p = LM.player(source)
	if not p then
		return false
	end
	local best, far = nil, math.huge
	for _, other in wounded(p, Config.care.reach) do
		local d = LM.sdk.distance(p:position(), other:position())
		if d < far then
			best, far = other, d
		end
	end
	if not best then
		p:notify(say("nobody"), "info")
		return false
	end
	return open(p, best)
end)

-- The Health tab of the core's inventory ---------------------------------------
-- The inventory screen draws it, after Phantom Inventory's page; this gives the numbers and does the work. Their own body
-- only: somebody else's is on the page above.

local tabs = {} -- player number -> {p, last}

-- Their page counts in percent of a part that is well, and calls the chest a torso.
local TAB_PARTS = { head = "head", torso = "chest", left_arm = "left_arm", right_arm = "right_arm", left_leg = "left_leg", right_leg = "right_leg" }

local function tab_view(p)
	local b = Body.of(p)
	local parts, bleeding = {}, false
	for id, part in TAB_PARTS do
		local wound = b.wounds[part]
		local level = if wound then Rules.level(wound) else "whole"
		bleeding = bleeding or (wound ~= nil and wound.bleeding)
		parts[id] = { part = part, label = say(part), left = 100 - (if wound then wound.points else 0), level = level, text = say(level),
			bleeding = wound ~= nil and wound.bleeding }
	end
	local entity = player(p.source)
	local share = Body.health(p.source)
	local items = {}
	for _, kind in { "bandage", "kit" } do
		local n = p:itemCount(Care.item(kind))
		items[kind] = { item = Care.item(kind), label = say(kind), count = n, able = n > 0 and next(b.wounds) ~= nil }
	end
	return {
		title = say("title"), parts = parts, items = items,
		health = { label = say("health"), value = share and math.floor(share + 0.5) },
		-- As the game says it, in its own number: how much a full vest is was not checked in the game.
		armour = { label = say("armour"), value = entity and type(entity.armour) == "number" and math.floor(entity.armour + 0.5) or nil },
		words = { bleeding = say("bleeding"), kitHelp = say("kitHelp"), pick = say("pick") },
		tip = if bleeding then say("tip") elseif next(b.wounds) then nil else say("fine"),
	}
end

local function tab_refresh(source: number, t)
	if not Body.up(t.p) or not Body.of(t.p) then
		tabs[source] = nil
		return emit("leonidamp:bodycare:health", source, { closed = true })
	end
	local all = tab_view(t.p)
	local text = json.encode(all)
	if text ~= t.last then
		t.last = text
		emit("leonidamp:bodycare:health", source, all)
	end
end

Body.onChange(function(b)
	local t = b.who.source and tabs[b.who.source]
	if t and t.p == b.who then
		tab_refresh(b.who.source, t)
	end
end)
LM.events.on("playerUpdated", function(p, key)
	local t = key == "items" and p.source and tabs[p.source]
	if t then
		tab_refresh(p.source, t)
	end
end)
LM.lifecycle.every(1000, function()
	for source, t in table.clone(tabs) do
		tab_refresh(source, t)
	end
end)
LM.events.on("playerDown", function(p)
	if tabs[p.source] then
		tab_refresh(p.source, tabs[p.source])
	end
end)
LM.events.on("playerUnloaded", function(_, _, source) tabs[source] = nil end)

-- healthOpen(source): the tab is shown. True, or nil and "inactive_character", "closed" (switched off) or "unable" (down).
-- From now on leonidamp:bodycare:health (source, all) says how it is: at once, and whenever something changes.
provide("healthOpen", function(source)
	local p = LM.player(source)
	if not Config.enabled then
		return nil, "closed"
	elseif not Body.of(p) then
		return nil, "inactive_character"
	elseif not Body.up(p) then
		return nil, "unable"
	end
	local t = { p = p }
	tabs[source] = t
	set_timeout(0, function() -- after the answer
		if tabs[source] == t then
			tab_refresh(source, t)
		end
	end)
	return true
end)

-- healthAct(source, "treat", "bandage", part) or (source, "treat", "kit"). A part is named as in either page. Whatever comes
-- from a game may be passed on as it is. True when it is taken up: the core's bar follows, and the player is told how it went.
provide("healthAct", function(source, what, kind, part)
	local t = tabs[source]
	local p = LM.player(source)
	if not t or t.p ~= p then
		return nil, "closed"
	end
	part = if type(part) == "string" then TAB_PARTS[part] or part else nil
	if what ~= "treat" or (kind ~= "kit" and not (kind == "bandage" and Rules.isPart(part))) then
		return nil, "invalid"
	end
	LM.events.thread(Care.treat, p, p, kind, part)
	return true
end)

provide("healthClose", function(source)
	local was = tabs[source] ~= nil
	tabs[source] = nil
	return was
end)

-- Other ways in, each only while its resource runs ----------------------------

local function offer(resource_: string, export: string, spec)
	if Config.enabled and LM.sdk.isReady then
		pcall(call, resource_, export, spec) -- not there, or without this export: the command still opens the page
	end
end

local function lines()
	local function line(id: string, label: string, icon: string, order: number, export: string)
		offer("leonidamp_quickmenu", "register", { id = id, label = say(label), icon = icon, menu = "actions", order = order,
			target = { resource = resource, export = export } })
	end
	line("bodycare", "mine", "heart", 13, "open")
	line("bodycare_tend", "tend", "bandage", 14, "openNearest")
end

-- On somebody they look at. leonidamp_spotlight checks the distance and that it is a player; open() checks both again.
local function glance()
	offer("leonidamp_spotlight", "add", { id = "bodycare", kind = "player", distance = Config.care.reach, title = say("title"),
		options = { { id = "look", label = say("look"), icon = "bandage" } },
		handler = function(source, picked)
			local p, other = LM.player(source), LM.player(picked.what.player)
			if p and other then
				open(p, other)
			end
		end })
end

local function everywhere()
	lines()
	glance()
end
LM.events.on("ready", everywhere)
LM.lifecycle.listen("resource_started", function()
	everywhere()
	emit("leonidamp:bodycare:ready")
end)
LM.lifecycle.listen("leonidamp:quickmenu:ready", lines)
LM.lifecycle.listen("leonidamp:spotlight:ready", glance)
