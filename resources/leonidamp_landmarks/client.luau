local PINNED = "pink" -- the one colour of pin the game keeps at the edge of the small map (seen on build 196)
local CLOSER = 50 -- metres another place must be nearer by to take over, so that two don't swap back and forth
local SURE = 100 -- marks LeonidaMP takes from one resource, unless server.toml says more
local ALL = math.huge

local ICONS_STAY = type(peds) == "table" and type(peds.act) == "function"

local function words(id: string)
	local own = Config.text[LM.locale(Config.locale)] or Config.text.en
	return own[id] or Config.text.en[id] or { id, id }
end

local kinds = {} -- {id, icon, colour, now, pins, marks}
for id, kind in Config.kinds do
	local always = if kind.always == nil then Config.always else kind.always
	local k = {
		id = id, icon = kind.icon, colour = kind.colour, marks = {},
		now = if not kind.on then "off" elseif always == "all" then "always" else "on", -- until the player chooses
		pins = if always == "all" then 1 else tonumber(always) or 0, -- of the nearest, when it is on
	}
	for _, at in kind.at do
		table.insert(k.marks, { x = at[1], y = at[2], z = 5, kind = "place", own = at[3], icon = kind.icon, colour = kind.colour })
	end
	table.insert(kinds, k)
end
table.sort(kinds, function(a, b)
	return a.id < b.id
end)

-- What the player chose in the Map tab of /ui, and where they are.
local chosen, nearest = {}, true
local at, open = nil, false -- open: the big map is
local most = ALL

local function state(k): string
	return chosen[k.id] or k.now
end

-- Rank pins per category, retaining a small lead for an existing pin.
local function project()
    local visible = {}
    for _, group in kinds do
        local mode = state(group)
        if mode == "off" then continue end
        local budget = if mode == "always" then ALL elseif nearest and at then group.pins else 0
        local title = words(group.id)[1]
        local priority = {}
        for index, point in group.marks do
            local distance = index
            if at then
                local dx, dy = at.x-point.x, at.y-point.y
                distance = math.sqrt(dx*dx + dy*dy)
            end
            point.label = point.own or title
            point.far = distance
            point.rank = distance + index/1000000 - (if point.pinned then CLOSER else 0)
            table.insert(visible, point)
            if budget > 0 then table.insert(priority, point) end
            point.pinned, point.colour = false, group.colour
        end
        table.sort(priority, function(a,b) return a.rank < b.rank end)
        for n=1,math.min(#priority, budget) do
            priority[n].pinned = true
            if not open then priority[n].colour = PINNED end
        end
    end
    return visible
end

-- Keep the same draw order even when the runtime grants fewer slots.
local function frame(points)
    local omit = {}
    if most < #points then
        local sorted = table.clone(points)
        table.sort(sorted,function(a,b)
            if a.far ~= b.far then return a.far < b.far end
            return a.x < b.x
        end)
        for n=most+1,#sorted do omit[sorted[n]]=true end
    end
    local batch, signature = {}, {}
    for _,point in points do
        if omit[point] then continue end
        table.insert(batch,point)
        table.insert(signature, `{point.x} {point.y} {point.icon} {point.colour} {point.label}`)
    end
    return batch, table.concat(signature,"|")
end

-- They stay until this resource stops. The map may not be there yet while the player is joining.
local shown, retryAt = nil, nil
local function hidden()
	if type(map.game_icons_hidden) == "function" then
		return map.game_icons_hidden()
	end
	return Config.legacyHidden == true
end

local function clear()
	if shown then pcall(map.marks, {}) end
	shown, at, chosen, nearest, most, retryAt = nil, nil, {}, true, ALL, nil
	for _, k in kinds do
		for _, m in k.marks do m.pinned = false end
	end
end
local function show()
    if not hidden() then return clear() end
    if retryAt and retryAt <= now() then retryAt,most=nil,ALL end
    local user=me()
    local entity=user and player(user.id)
    if entity and entity.pos then at=entity.pos end
    local points=project()
    while true do
        local batch,key=frame(points)
        if key==shown then return end
        local accepted,status=pcall(map.marks,batch)
        if accepted then
            if status==true then shown=key end
            return
        end
        local slots=tonumber(tostring(status):match("at most (%d+) %a+ marks left"))
        if slots and slots<#batch then
            most,retryAt=slots,now()+12
        elseif most==ALL and #batch>SURE then
            most=SURE
        else
            shown=key
            print("the map's marks were refused: "..tostring(status))
            return
        end
    end
end

local function choose(c)
	if type(c) == "table" then
		chosen, nearest = type(c.kinds) == "table" and c.kinds or {}, c.nearest ~= false
	end
end

if type(map) == "table" and type(map.marks) == "function" then
	-- The core has the menu: it gets our kinds and says what the player chose.
	local function tell()
		if not hidden() then
			if shown then clear() end
			return
		end
		if not LM.players.isLoaded() then
			return
		end
		if type(call) == "function" then
			local offer = {}
			for _, k in kinds do
				table.insert(offer, { id = k.id, label = words(k.id)[2], icon = k.icon, colour = k.colour, count = #k.marks, now = k.now })
			end
			table.sort(offer, function(a, b)
				return a.label < b.label
			end)
			local title = (Config.text[LM.locale(Config.locale)] or Config.text.en).title
			choose((LM.core.blipKinds("leonidamp_landmarks", title, offer)))
		end
		show()
	end
	if type(provide) == "function" then
		provide("blipsChosen", function(c)
			choose(c)
			show()
		end)
	end
	LM.events.on("playerUnloaded", clear)
	LM.lifecycle.listen("resource_stopping", clear)
	LM.lifecycle.every(2000, tell)
	if ICONS_STAY and type(IsTitleOverlayOpen) == "function" then
		LM.lifecycle.every(100, function()
			local now_open = IsTitleOverlayOpen() == true
			if now_open ~= open and LM.players.isLoaded() then
				open = now_open
				show()
			end
		end)
	end
end
