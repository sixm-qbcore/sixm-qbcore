-- Saying hello, and keeping the HUD in step with the character.

-- Asked every few seconds until there is a character or a list to choose from: the
-- server may still be opening its database, or have trouble with it.
local settled = false
local function hello()
	if settled then
		return
	end
	local session = type(roster_session) == "function" and roster_session() or {}
	net.emit("leonidamp:hello:player", session.mode == "story")
end

on("resource_started", hello)

-- Enter a single command as this player, through its usual permission checks.
net.on("leonidamp:client:run", function(name)
	if type(name) == "string" and #name <= 32 and name:match("^[%w_%-]+$") and type(execute) == "function" then
		execute(name)
	end
end)

set_interval(3000, hello)
net.on("leonidamp:client:characters", function(message)
	settled = settled or message.open == true
end)
net.on("leonidamp:client:load", function()
	settled = true
end)
net.on("leonidamp:client:unload", function()
	settled = false
end)
-- The server side started again, and knows nobody yet.
net.on("leonidamp:client:again", function()
	settled = false
	Page.hide("inventory")
	hello()
end)

local function paused()
	return type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen() == true
end

local function hud_from(p)
	local self = me()
	return {
		characterLoaded = true,
		visible = not paused(),
		id = self and self.id,
		fullname = p.fullname,
		job = p.job.label,
		grade = p.job.grade.label,
		onDuty = p.job.onDuty,
		gang = p.gang.name ~= "none" and p.gang.label or "",
		cash = p.money.cash,
		bank = p.money.bank,
		dirty = p.money.dirty,
		hunger = math.floor(tonumber(p.metadata.hunger) or 100),
		thirst = math.floor(tonumber(p.metadata.thirst) or 100),
	}
end

local zone = 0
local function follow()
	local p = LeonidaMP.player
	local wanted = tonumber(p.metadata.hudZone) or 0
	if wanted ~= zone and Page.settings then
		zone = wanted
		Page.init()
	end
	Page.hud(hud_from(p))
end
LeonidaMP.on("playerLoaded", follow)
LeonidaMP.on("playerUpdated", follow)
-- A boss sees what their company has; false: nothing to show.
net.on("leonidamp:client:society", function(balance)
	Page.hud({ society = type(balance) == "number" and balance or false })
end)
local reported
local function report(value)
	if not LeonidaMP.player or not value or value ~= value or math.abs(value) == math.huge then return end
	local percent = math.clamp(math.floor(value + 0.5), 0, 100)
	if reported ~= percent then
		reported = percent
		Page.hud({ health = percent })
	end
end
if type(provide) == "function" then
	provide("vitals", function(values)
		if type(values) ~= "table" then return end
		report(tonumber(values.health))
		if type(values.bleeding) == "boolean" and LeonidaMP.player then
			Page.hud({ bleeding = values.bleeding })
		end
	end)
end

-- A stopped voice resource must not leave a microphone lit.
local speakingUntil = 0
if type(provide) == "function" then
	provide("voicePulse", function()
		if LeonidaMP.player then
			speakingUntil = now() + 0.35
			Page.hud({ speaking = true })
		end
	end)
end
LeonidaMP.on("playerUnloaded", function()
	speakingUntil, reported = 0, nil
	-- Invalidate the patch cache so even identical balances are sent on the next load.
	Page.hud({
		characterLoaded = false, visible = false, health = false, bleeding = false, stamina = false, vision = false, speaking = false, peek = false,
		cash = false, bank = false, dirty = false, society = false,
	})
end)
set_interval(100, function()
	if speakingUntil > 0 and now() >= speakingUntil then
		speakingUntil = 0
		Page.hud({ speaking = false })
	end
end)

-- Native HUD replacements expire automatically if this client stops polling.
-- Earlier clients keep their original bars and do not send invented readings.
if type(hud) == "table" and type(hud.meters) == "function" then
	local replacing = false
	local function release()
		if replacing then
			hud.meters(false)
			replacing = false
		end
	end
	LeonidaMP.on("playerUnloaded", release)
	on("resource_stopping", release)
	set_interval(200, function()
		if not LeonidaMP.player or not Page.works or not Page.settings or Page.settings.hudMode == "off"
			or paused() or Page.clear() then
			release()
			return
		end
		local stamina, focus = hud.meters(true)
		replacing = true
		local valid = type(stamina) == "number" and stamina >= 0 and stamina <= 100
		local known = focus == "active" or focus == "ready" or focus == "off"
		Page.hud({ stamina = valid and math.floor(stamina + 0.5) or false, vision = known and focus or false })
	end)
end

-- Out of the way of the game's own map and menus.
set_interval(300, function()
	if Page.refreshTask then Page.refreshTask() end
	if LeonidaMP.player and type(health) == "table" and type(health.read) == "function" then
		local current, maximum = health.read()
		if current and maximum and maximum > 0 then report(current * 100 / maximum) end
	end
end)

-- Held down: everything the HUD has, for a look.
on("tick", function()
	if Page.settings then
		local key = Page.settings.keys.hud
		Page.hud({ visible = LeonidaMP.player ~= nil and not paused(), peek = LeonidaMP.player ~= nil and key ~= nil and key ~= "" and input.down(key) })
	end
end)

on("tick", function()
	-- The page only has the pointer while walking.
	if Page.walks() then
		if (Page.pressed("inventory") or input.pressed("escape")) and IsNuiFocused() then
			Page.closeInventory()
		end
		return
	end
	if LeonidaMP.player and Page.settings and not Body.down and Page.pressed("inventory") and not Page.isOpen() and not Page.clear()
		and not (type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen())
	then
		net.emit("leonidamp:inv:open")
	end
end)
