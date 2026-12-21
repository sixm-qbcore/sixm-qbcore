-- How each player has arranged their own screen, with /ui or the gear of their pockets. The page does the work
-- (ui/edit.js); here it is kept for the player, whichever character they play, and given back when they join. It is
-- for nobody else's eyes and decides nothing, so what it has to be is small and plain: only what is known is kept.

local Ui = {}
Core.ui = Ui

local PIECES = { "pockets", "container", "card", "status", "money", "drive", "prompt", "notes", "news" }
local NEEDS = { "health", "hunger", "thirst" }

local function one_of(value: any, all: { string }): string?
	return type(value) == "string" and table.find(all, value) and value or nil
end

local function number(value: any, low: number, high: number): number?
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	return math.floor(math.clamp(value, low, high) * 10000 + 0.5) / 10000
end

local function from(value: any)
	return type(value) == "table" and value or {}
end

local function unless_empty(t)
	return next(t) ~= nil and t or nil
end

-- Which blips they want on their map, by kind (client/places.luau): a name and one of three words.
local function map_of(raw)
	local kinds, count = {}, 0
	for key, value in from(raw.kinds) do
		local word = one_of(value, { "off", "on", "always" })
		if word and type(key) == "string" and #key <= 80 and utf8.len(key) and not key:match("%c") and count < 150 then
			kinds[key] = word
			count += 1
		end
	end
	-- `false` would be lost between "not chosen" and "no": only the no is kept.
	return unless_empty({ kinds = unless_empty(kinds), nearest = if raw.nearest == false then false else nil })
end

-- The choices that make sense, in a table of our own; nil when there are none.
function Ui.clean(raw: any)
	raw = from(raw)
	local at, fade, show, colours = {}, {}, {}, {}
	for _, piece in PIECES do
		local p = from(from(raw.at)[piece])
		local x, y, s = number(p[1], 0, 1), number(p[2], 0, 1), number(p[3], 0.6, 1.5)
		if x and y and s then
			at[piece] = { x, y, s }
		end
		fade[piece] = number(from(raw.fade)[piece], 20, 100)
		show[piece] = one_of(from(raw.show)[piece], { "auto", "always", "never" })
	end
	local status, drive = from(raw.status), from(raw.drive)
	for _, need in NEEDS do
		local colour = from(status.colours)[need]
		if type(colour) == "string" and colour:match("^#%x%x%x%x%x%x$") then
			colours[need] = colour:lower()
		end
	end
	return unless_empty({
		layout = one_of(raw.layout, { "stacked", "belt", "sides" }),
		at = unless_empty(at),
		fade = unless_empty(fade),
		show = unless_empty(show),
		status = unless_empty({
			look = one_of(status.look, { "bars", "rings" }),
			row = status.row == true or nil,
			health = status.health == true or nil,
			colours = unless_empty(colours),
		}),
		drive = unless_empty({ style = one_of(drive.style, { "dial", "bars" }), unit = one_of(drive.unit, { "kmh", "mph" }) }),
		map = map_of(from(raw.map)),
	})
end

function Ui.allowed(): boolean
	return Config.ui == nil or Config.ui.customize ~= false
end

local function key(s): string
	return "ui:" .. s.user.id
end

-- Waits. What they chose, or nil.
function Ui.load(s)
	if Ui.allowed() then
		local ok, value = pcall(Core.getSetting, key(s))
		if ok then
			s.ui = Ui.clean(value)
		else
			print("Could not read UI preferences, using server defaults")
		end
	end
end

if type(net.limit) == "function" then
	net.limit("leonidamp:ui:save", 3, 5000)
end
net.on("leonidamp:ui:save", function(source, raw)
	local s = Core.sessions[source]
	if s and s.user and s.init and Ui.allowed() and LeonidaMP.cooldown(source, "ui", 1) then
		s.ui = Ui.clean(raw)
		Core.setSetting(key(s), s.ui)
	end
end)

LeonidaMP.registerCommand("ui", {
	help = "Arrange your own screen: the inventory, the bars, the money, the speedometer, the map",
	playersOnly = true,
}, function(ctx)
	if not Ui.allowed() then
		return ctx.reply(L("ui.off"))
	end
	net.emit(ctx.source, "leonidamp:client:edit")
end)

LeonidaMP.registerCommand("blips", {
	help = "Choose which blips you see on your map",
	playersOnly = true,
}, function(ctx)
	if not Ui.allowed() then
		return ctx.reply(L("ui.off"))
	end
	net.emit(ctx.source, "leonidamp:client:edit", "map")
end)
