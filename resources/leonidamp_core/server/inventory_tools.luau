-- What makes the inventory quick to work with: sorting, moving many things at once, the quick slots with the screen
-- closed, and the tabs other resources add to the screen. There is no second inventory here: every change is one
-- transfer of server/inventory.luau, which checks that exactly the same things are there afterwards.
-- Sorting around the quick slots, and quick slots that work with the screen closed, are after Phantom Inventory by
-- BlckPhantom (MIT, see LICENSE-phantom.txt), written anew for these slots.

local Inventory = Core.inventory
local steps = Inventory.steps
local QUICK = 5 -- the first slots of the pockets: their keys work with the screen closed

local function definition(name: string)
	return Core.shared.items[name]
end

-- Sorting and "put alike" leave the quick slots as the player has laid them out.
local function first_slot(inv): number
	return inv.owner and QUICK + 1 or 1
end

---------------------------------------------------------------------------
-- Sorting
---------------------------------------------------------------------------

local function label_of(entry): string
	return (entry.def and entry.def.label or entry.item.name):lower()
end

local KIND = {}
for i, kind in Core.looks.KINDS do
	KIND[kind] = i
end

-- What comes first in each order; what is equal there goes on by name, then by where it lay.
local ORDERS = {
	kind = function(e)
		return KIND[Core.looks.of(e.item.name).kind]
	end,
	name = function()
		return 0
	end,
	weight = function(e)
		return -(e.def and e.def.weight or 0) * e.item.count
	end,
}

-- Stacks that are the same to the last field become one; anything else only changes its place. Slots beyond the
-- present size, from a time when there were more, stay for the player to empty.
local function sort(draft, _, by: string, first: number)
	local entries = {}
	for slot = first, draft.slots do
		local item = draft.items[slot]
		if item then
			local def = definition(item.name)
			local same = nil
			if def and def.stack and not item.uid then
				for _, e in entries do
					if e.item.name == item.name and not e.item.uid and Core.same(e.item.metadata, item.metadata) then
						same = e
						break
					end
				end
			end
			if same then
				-- A new record: a draft shares the old ones with what is still in force.
				same.item = { name = item.name, count = same.item.count + item.count, metadata = same.item.metadata }
			else
				table.insert(entries, { item = item, def = def, slot = slot })
			end
		end
	end
	for _, e in entries do
		e.rank, e.label = ORDERS[by](e), label_of(e)
	end
	table.sort(entries, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		elseif a.label ~= b.label then
			return a.label < b.label
		elseif a.item.name ~= b.item.name then
			return a.item.name < b.item.name
		end
		return a.slot < b.slot
	end)
	local moved = false
	for i = 0, draft.slots - first do
		local e = entries[i + 1]
		local item = e and e.item or nil
		moved = moved or draft.items[first + i] ~= item
		draft.items[first + i] = item
	end
	if not moved then
		return nil, "sorted"
	end
	return true
end

-- by: "kind", "name" or "weight". Already in order counts as done, and writes nothing.
function Inventory.sort(inv, by: any)
	if not ORDERS[by] then
		return nil, "order"
	end
	local ok, why = Inventory.transact(inv, inv, sort, by, first_slot(inv))
	return ok or why == "sorted" or nil, why
end

---------------------------------------------------------------------------
-- Many at once
---------------------------------------------------------------------------

-- As much of a slot as the other side takes: its whole count, or what the weight still allows of a stack.
local function fitting(to, item)
	local list, why = steps.plan(to, item.name, item.count, item.metadata)
	if list then
		return list, item.count
	end
	local def = definition(item.name)
	if why ~= "too_heavy" or not def.stack or def.weight <= 0 then
		return nil, why
	end
	local n = math.floor((to.maxWeight - Inventory.weight(to)) / def.weight)
	if n < 1 then
		return nil, why
	end
	list, why = steps.plan(to, item.name, n, item.metadata)
	return list, if list then n else why
end

local function many(from, to, only_alike: boolean, first: number, report)
	local alike, slots = {}, {}
	for _, item in to.items do
		alike[item.name] = true
	end
	for slot, item in from.items do
		if slot >= first and (not only_alike or alike[item.name]) then
			table.insert(slots, slot)
		end
	end
	table.sort(slots)
	for _, slot in slots do
		local item = from.items[slot]
		local list, n = fitting(to, item)
		if list and steps.place(to, item.name, list, item) then
			steps.take(from, slot, n)
			report.moved += 1
			report.left += n < item.count and 1 or 0
		else
			report.left += 1
			report.why = n
		end
	end
	if report.moved == 0 then
		return nil, report.why or "nothing_to_move"
	end
	return true
end

-- Everything in `from`, or only what `to` has some of already, as far as it fits. {moved, left}: in stacks.
function Inventory.moveMany(from, to, only_alike: boolean)
	if from == to then
		return nil, "same_person"
	end
	local report = { moved = 0, left = 0 }
	local ok, why = Inventory.transact(from, to, many, only_alike, only_alike and first_slot(from) or 1, report)
	if not ok then
		return nil, why
	end
	return report
end

---------------------------------------------------------------------------
-- The bag they wear, beside the pockets
---------------------------------------------------------------------------

-- leonidamp_backpacks says what is on somebody's back and keeps the right to say no: while a bag is being taken off,
-- handed over or taken away its answer is nothing. It is asked again at every move, and the character's own data must
-- agree, so nothing can go into a bag that is somebody else's by now. The bag stays a stash like before.
local function worn(source: number, c)
	local ok, bag = pcall(call, "leonidamp_backpacks", "wornBag", source)
	if not ok or type(bag) ~= "table" or type(bag.id) ~= "string" then
		return nil
	end
	local mark = c.metadata[bag.key]
	return type(mark) == "table" and mark.id == bag.mark and bag or nil
end

local function without_bag(source: number, looking)
	if looking.bag then
		looking.bag.viewers[source] = nil
		looking.bag = nil
	end
end

function Inventory.wornBag(source: number, s)
	local looking = s.looking
	if not looking.bag then
		return nil
	end
	local bag = worn(source, s.character)
	if not bag or bag.id ~= looking.bag.id then
		without_bag(source, looking)
		return nil
	end
	return looking.bag
end

function Inventory.bagScreen(source: number, s)
	local inv = Inventory.wornBag(source, s)
	return inv and Inventory.screen(inv, "bag") or nil
end

-- Waits for the database when nobody has looked into it for a while.
local function with_bag(source: number, looking)
	local s = Core.sessions[source]
	local bag = s and s.looking == looking and worn(source, s.character)
	if not bag or (looking.bag and looking.bag.id == bag.id) or (looking.other and looking.other.id == bag.id) then
		return
	end
	local inv = Inventory.acquire(bag.id, { label = bag.label, slots = bag.slots, maxWeight = bag.maxWeight })
	s = Core.sessions[source]
	if not inv or not s or s.looking ~= looking then
		return
	end
	local still = worn(source, s.character)
	if still and still.id == bag.id then
		looking.bag = inv
		inv.viewers[source] = true
		Inventory.show(source)
	end
end

---------------------------------------------------------------------------
-- What is around: the ground, the trunk behind them, the glove box before them
---------------------------------------------------------------------------

local function around(source: number)
	local p = player(source)
	local ok, near = pcall(call, "leonidamp_carstorage", "near", source)
	near = ok and type(near) == "table" and near or {}
	return {
		ground = Core.drops.enabled() and p ~= nil and type(p.car) ~= "table",
		trunk = near.rear == true,
		glovebox = near.cabin == true,
		car = p ~= nil and type(p.car) == "table",
	}
end
function Inventory.around(source: number, looking)
	if not looking.around or now() - looking.around.at > 0.9 then
		looking.around = { at = now(), near = around(source) }
	end
	return looking.around.near
end

-- Everything on the screen that nobody's move changes: they walked to a pile or a car, somebody dropped something here,
-- they put a bag on. Once a second, and right after they dropped something themselves.
function Inventory.tend(source: number)
	local s = Core.sessions[source]
	local looking = s and s.looking
	if not looking or not s.character then
		return
	end
	local before, bag = looking.around and looking.around.near, looking.bag
	looking.around = nil
	local near = Inventory.around(source, looking)
	Inventory.wornBag(source, s)
	local pile, spot = nil, nil
	if looking.ground and not looking.other then
		pile, spot = Core.drops.near(source)
	end
	if pile then
		looking.other, looking.at, looking.zone, looking.reach = pile.inv, spot.at, spot.zone, spot.reach
		looking.token = "ground-" .. pile.id
		pile.inv.viewers[source] = true
	end
	local changed = pile ~= nil or bag ~= looking.bag
	for key, value in near do
		changed = changed or not before or before[key] ~= value
	end
	if changed then
		Inventory.show(source)
	end
	if not looking.bag then
		LeonidaMP.thread(with_bag, source, looking)
	end
end
set_interval(1000, function()
	for source, s in Core.sessions do
		if s.looking then
			Inventory.tend(source)
		end
	end
end)

---------------------------------------------------------------------------
-- The pages Health and Crafting: leonidamp_bodycare and leonidamp_craftbench give the numbers and do the work, the
-- screen draws. Neither has to be there: without it there is no such page.
---------------------------------------------------------------------------

local PAGES = {
	health = { resource = "leonidamp_bodycare", event = "leonidamp:bodycare:health", open = "healthOpen", act = "healthAct", close = "healthClose" },
	crafting = { resource = "leonidamp_craftbench", event = "leonidamp:craftbench:hands", open = "handsOpen", act = "handsAct", close = "handsClose" },
}

local running = {} -- page -> whether its resource answers; nil: not asked since something started or stopped
function Inventory.pages(source: number)
	local out = {}
	for id, page in PAGES do
		if running[id] == nil then
			local s = Core.sessions[source]
			if s and s.looking and s.looking.feeds and s.looking.feeds[id] then
				running[id] = true
			else
				-- Closing what isn't open says false. Not running says nothing.
				local ok, answer = pcall(call, page.resource, page.close, source)
				running[id] = ok and answer ~= nil
			end
		end
		out[id] = running[id]
	end
	return out
end
-- One of the two started or stopped: whoever has the screen open sees its page come or go. Who had that page open has
-- it again, and the other page isn't touched.
local function look_again(id: string)
	running[id] = nil
	set_timeout(300, function()
		running[id] = nil
		for source, s in Core.sessions do
			local looking = s.looking
			if looking then
				local had = looking.feeds and looking.feeds[id]
				if had then
					looking.feeds[id] = nil
				end
				Inventory.show(source)
				if had or id == "health" then
					Inventory.feed(source, id)
				end
			end
		end
	end)
end
for _, name in { "other_resource_started", "other_resource_stopping" } do
	on(name, function(resource_)
		for id, page in PAGES do
			if page.resource == resource_ then
				look_again(id)
			end
		end
	end)
end

-- Its owner goes on telling us how it is until `close`.
function Inventory.feed(source: number, id: string)
	local s = Core.sessions[source]
	local looking = s and s.looking
	if not looking or (looking.feeds and looking.feeds[id]) then
		return
	end
	looking.feeds = looking.feeds or {}
	looking.feeds[id] = true
	local ok, taken = pcall(call, PAGES[id].resource, PAGES[id].open, source)
	if not ok or not taken then
		looking.feeds[id] = nil
	end
end
for id, page in PAGES do
	on(page.event, function(source, view)
		local s = type(source) == "number" and Core.sessions[source]
		local looking = s and s.looking
		if looking and looking.feeds and looking.feeds[id] and type(view) == "table" then
			if view.closed then
				looking.feeds[id] = nil
			end
			net.emit(source, "leonidamp:client:inventoryTab", { id = id, view = view })
		end
	end)
end

-- Called by Inventory.open and Inventory.close.
function Inventory.opened(source: number, looking)
	LeonidaMP.thread(with_bag, source, looking)
	Inventory.feed(source, "health") -- the body in the middle shows it, whatever page is open
end
function Inventory.closed(source: number, looking)
	without_bag(source, looking)
	for id in looking.feeds or {} do
		pcall(call, PAGES[id].resource, PAGES[id].close, source)
	end
	looking.feeds = nil
end

---------------------------------------------------------------------------
-- From players' games
---------------------------------------------------------------------------

if type(net.limit) == "function" then
	local limits = { sort = 4, bulk = 4, hot = 5, tab = 6, look = 4, bag = 4, page = 6, act = 12 }
	for action, count in limits do
		net.limit("leonidamp:inv:" .. action, count, 1000)
	end
end

net.on("leonidamp:inv:sort", function(source, which, by)
	local s = Inventory.hands(source)
	local inv = s and s.looking and Inventory.side(s, source, which)
	if not inv then
		return
	end
	local ok, why = Inventory.sort(inv, by)
	if not ok and why ~= "order" then
		Inventory.refuse(source, why)
	end
end)

-- "all": what lies in the container, into their pockets. "alike": what the other side has some of already.
net.on("leonidamp:inv:bulk", function(source, from, what)
	local s = Inventory.hands(source)
	if not s or not s.looking or (what ~= "alike" and (what ~= "all" or from ~= "other")) then
		return
	end
	local a = Inventory.side(s, source, from)
	local b = a and Inventory.side(s, source, from == "player" and "other" or "player")
	if not a or not b then
		return
	end
	local report, why = Inventory.moveMany(a, b, what == "alike")
	if not report then
		return Inventory.refuse(source, why)
	end
	Core.debug(`inventory: #{source} moved {report.moved} stacks from {a.id} to {b.id}`)
	if report.left > 0 then
		Core.tell(source, "item.left_over", { count = report.left }, "warning")
	end
end)

-- What stands beside the pockets. The trunk and the glove box are leonidamp_carstorage's: it checks and opens them.
net.on("leonidamp:inv:look", function(source, kind)
	local s = Inventory.hands(source)
	if not s then
		return
	elseif kind == "trunk" or kind == "glovebox" then
		pcall(call, "leonidamp_carstorage", kind == "trunk" and "openRear" or "openCabin", source)
	elseif kind == "ground" then
		local pile, spot = Core.drops.near(source)
		if not Inventory.open(source, pile and pile.inv or nil, false, spot) then
			return net.emit(source, "leonidamp:client:inventory", { open = false })
		end
		s.looking.ground = Core.drops.enabled()
	end
end)

-- What can be done with the bag on their back is leonidamp_backpacks' menu.
net.on("leonidamp:inv:bag", function(source)
	if Inventory.hands(source) and LeonidaMP.cooldown(source, "bagmenu", 0.5) then
		pcall(call, "leonidamp_backpacks", "openMenu", source)
	end
end)
net.on("leonidamp:inv:page", function(source, id)
	local s = Inventory.hands(source)
	if s and s.looking and PAGES[id] then
		Inventory.feed(source, id)
	end
end)
net.on("leonidamp:inv:act", function(source, id, ...)
	local s = Inventory.hands(source)
	local page = s and s.looking and s.looking.feeds and s.looking.feeds[id] and PAGES[id]
	if page then
		pcall(call, page.resource, page.act, source, ...)
	end
end)

-- One of the first five slots, with the screen closed: what is in it is used as from the screen, and the five show for
-- a moment, so that the player sees what the key did.
net.on("leonidamp:inv:hot", function(source, index)
	local s, c = Inventory.hands(source)
	local slot = type(index) == "number" and LeonidaMP.int(index, 1, QUICK)
	if not s or not slot then
		return
	end
	local list = {}
	for _, item in Inventory.screen(c.inventory, "pockets").items do
		if item.slot <= QUICK then
			table.insert(list, { slot = item.slot, name = item.name, label = item.label, count = item.count, rarity = item.rarity, condition = item.condition })
		end
	end
	net.emit(source, "leonidamp:client:quick", { slot = slot, items = list })
	LeonidaMP.thread(Inventory.useSlot, source, slot)
end)

---------------------------------------------------------------------------
-- Tabs and buttons of other resources: "Tabs of your own" in the documentation of the inventory
---------------------------------------------------------------------------

local Tabs = {}
Core.inventoryTabs = Tabs
local MOST = 8
local tabs = {} -- id -> {id, label, icon, button, order, owner}
local shared_list = {}

function Tabs.list()
	return shared_list
end

local function again()
	shared_list = {}
	for _, tab in tabs do
		table.insert(shared_list, { id = tab.id, label = tab.label, icon = tab.icon, button = tab.button or nil, order = tab.order })
	end
	table.sort(shared_list, function(a, b)
		return if a.order ~= b.order then a.order < b.order else a.id < b.id
	end)
	for source, s in Core.sessions do
		if s.looking then
			Inventory.show(source)
		end
	end
end

local function word(value: any, most: number): string?
	return Core.cleanText(value, 1, most)
end
local function id_ok(id: any): boolean
	return type(id) == "string" and #id <= 32 and id:match("^[%w_-]+$") ~= nil
end

function Tabs.add(spec: any, owner: string)
	if type(spec) ~= "table" or not id_ok(spec.id) or spec.id == "pockets" or spec.id == "worn" or not word(spec.label, 20) then
		return nil, "a tab needs a plain id and a short label"
	end
	local before = tabs[spec.id]
	if before and before.owner ~= owner then
		return nil, `the tab {spec.id} belongs to {before.owner}`
	elseif not before and #shared_list >= MOST then
		return nil, `there are {MOST} tabs already`
	end
	tabs[spec.id] = {
		id = spec.id, label = word(spec.label, 20), icon = word(spec.icon, 32), button = spec.button == true,
		order = LeonidaMP.int(spec.order, 0, 1000) or 100, owner = owner,
	}
	again()
	return true
end

function Tabs.remove(id: any, owner: string): boolean
	local tab = type(id) == "string" and tabs[id]
	if not tab or tab.owner ~= owner then
		return false
	end
	tabs[id] = nil
	again()
	return true
end

local TONES = { "good", "warn", "bad" }
local FIGURE = { "head", "torso", "left_arm", "right_arm", "left_leg", "right_leg" }
local function share(value: any): number?
	return type(value) == "number" and value == value and math.clamp(value, 0, 1) or nil
end
local function tone(value: any): string?
	return table.find(TONES, value) and value or nil
end

-- Plain words and numbers only, and not too many: this goes to a player's game as it is.
local function clean(view: any)
	if type(view) ~= "table" then
		return nil
	end
	local out = { text = word(view.text, 200), rows = {} }
	if type(view.figure) == "table" then
		out.figure = {}
		for _, part in FIGURE do
			out.figure[part] = tone(view.figure[part])
		end
	end
	for i, row in if type(view.rows) == "table" then view.rows else {} do
		if i > 24 then
			break
		elseif type(row) == "table" and word(row.label, 60) then
			local button = type(row.button) == "table" and id_ok(row.button.id) and word(row.button.label, 30)
			table.insert(out.rows, {
				label = word(row.label, 60), value = word(row.value, 60), icon = word(row.icon, 32), bar = share(row.bar), tone = tone(row.tone),
				button = button and { id = row.button.id, label = button, disabled = row.button.disabled == true or nil } or nil,
			})
		end
	end
	return out
end

function Tabs.show(source: any, id: any, view: any, owner: string): boolean
	local tab = type(id) == "string" and tabs[id]
	local s = type(source) == "number" and Core.sessions[source]
	local shown = tab and tab.owner == owner and s and s.looking and s.looking.tab == id and clean(view)
	if not shown then
		return false
	end
	net.emit(source, "leonidamp:client:inventoryTab", { id = id, view = shown })
	return true
end

-- The player turned to a tab (`button` nil), or pressed a button of it: `leonidamp:inventory:tab`(source, id, button),
-- an event of the server's. Each resource looks whether the id is one of its own.
net.on("leonidamp:inv:tab", function(source, id, button)
	local s = Inventory.hands(source)
	local looking = s and s.looking
	if not looking then
		return
	end
	local tab = type(id) == "string" and tabs[id]
	if tab and not tab.button then
		looking.tab = id
	elseif not tab then
		looking.tab = nil
		return
	end
	if button == nil or id_ok(button) then
		emit("leonidamp:inventory:tab", source, id, button)
	end
end)

if type(provide) == "function" then
	-- Whose tab it is: who calls. Through LM.core the call comes from leonidamp_bridge, so the caller's name goes last.
	local function owner(name: any): string
		local by = invoking()
		return if by == "leonidamp_bridge" and type(name) == "string" then name else by
	end
	provide("inventoryTab", function(spec, name)
		return Tabs.add(spec, owner(name))
	end)
	provide("inventoryTabRemove", function(id, name)
		return Tabs.remove(id, owner(name))
	end)
	provide("inventoryTabShow", function(source, id, view, name)
		return Tabs.show(source, id, view, owner(name))
	end)
end
on("other_resource_stopping", function(name)
	for id, tab in table.clone(tabs) do
		if tab.owner == name then
			Tabs.remove(id, name)
		end
	end
end)
