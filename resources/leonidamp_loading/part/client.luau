-- One part of leonidamp_loading's clip (made by tools/loading-clip.mjs: part.luau says which). A
-- resource sends players 6 MiB at most, so a clip of better quality is cut in parts, each on
-- a page of its own, under leonidamp_loading's page. leonidamp_loading says when each part loads, plays,
-- starts at a given time, hides and stops (call "part"); this one tells it when its piece
-- will end and when it started (call "clip"). Told nothing for a few seconds, it goes.

local loaded = false
local heard = 0

local function tell(what, ...)
	if type(call) == "function" then
		pcall(call, "leonidamp_loading", "clip", what, PART, ...)
	end
end

local function stop()
	if loaded then
		loaded = false
		SendNUIMessage({ action = "stop" })
		if type(SetNuiVisible) == "function" then
			SetNuiVisible(false)
		end
	end
end

-- What the page may be told, with what it needs.
local SIMPLE = { play = true, pause = true, hide = true, cancel = true, again = true }

provide("part", function(what, options)
	heard = now()
	if what == "load" then
		if not loaded then
			loaded = true
			if type(SetNuiRect) == "function" then
				SetNuiRect(0, 0, 1, 1, true) -- pinned: over the core's page; leonidamp_loading's, which has the mouse, over it
			end
			if type(SetNuiVisible) == "function" then
				SetNuiVisible(true)
			end
			local fit = if type(options) == "table" and options.fit == "contain" then "contain" else "cover"
			SendNUIMessage({ action = "load", video = "media/part.webm", fit = fit })
		end
	elseif (what == "arm" or what == "leave") and loaded then
		local at = type(options) == "table" and tonumber(options.at)
		if at and at == at then
			SendNUIMessage({ action = what, at = at })
		end
	elseif what == "fade" and loaded then
		local o = if type(options) == "table" then options else {}
		local ms, wait = tonumber(o.ms), tonumber(o.wait)
		SendNUIMessage({
			action = "fade",
			ms = if ms and ms == ms then math.clamp(ms, 0, 10000) else 900,
			wait = if wait and wait == wait then math.clamp(wait, 0, 5000) else 0,
		})
	elseif what == "stop" then
		stop()
	elseif type(what) == "string" and SIMPLE[what] and loaded then
		SendNUIMessage({ action = what })
	end
	return what == "hello" or loaded
end)

-- From the page: when the piece will end (a time of the clock, in milliseconds), and that
-- it started.
RegisterNUICallback("ending", function(data, cb)
	cb({ ok = true })
	local at = type(data) == "table" and tonumber(data.at)
	if at and at == at then
		tell("ending", at)
	end
end)
RegisterNUICallback("started", function(_, cb)
	cb({ ok = true })
	tell("started")
end)

set_interval(1000, function()
	if loaded and now() - heard > 4 then
		stop() -- leonidamp_loading stopped, or went wrong
	end
end)
