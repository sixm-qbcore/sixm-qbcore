-- Tests for the workbench (leonidamp_workbench). To have some in your own resource, copy this file and write your own `tests`.
-- A test gets the player who chose it, may wait, and passes unless it raises an error. What it returns is shown.
-- Leave nothing behind: give back what you took, take back what you gave.

if not Config.enabled then
	print("off: set enabled = true in config.luau to use it")
	return
end

local tests = {
	{ id = "notice", label = "A notice", about = "Shows one, and passes", run = function(p)
		LM.ui.notify(p, "This is what a notice looks like.", "info")
	end },
	{ id = "item", label = "Give and take one bottle of water", about = "The count is the same afterwards", run = function(p)
		local before = LM.inventory.itemCount(p, "water")
		local given, why = LM.inventory.addItem(p, "water", 1)
		assert(given, "not given: " .. tostring(why))
		local taken
		taken, why = LM.inventory.removeItem(p, "water", 1)
		assert(taken, "not taken back: " .. tostring(why))
		LM.events.wait(200)
		local after = LM.inventory.itemCount(p, "water")
		assert(after == before, `{before} before, {after} after`)
		return `{after} before and after.`
	end },
	{ id = "fails", label = "One that fails", about = "To see what that looks like", run = function()
		error("on purpose", 0)
	end },
}

local function register()
	local list = {}
	for i, t in tests do
		list[i] = { id = t.id, label = t.label, about = t.about }
	end
	call("leonidamp_workbench", "addTrials", resource, list) -- nil when it doesn't run: then there is nobody to tell
end
LM.lifecycle.listen("resource_started", register)
LM.lifecycle.listen("leonidamp:workbench:ready", register)

provide("runTrial", function(id, source, run)
	local p = type(source) == "number" and LM.player(source)
	if not p or not LM.roles.can(p, Config.permission) then
		return false
	end
	for _, t in tests do
		if t.id == id then
			-- An answer must come at once, and a test may wait: it says later how it went.
			LM.events.thread(function()
				local ok, said = pcall(t.run, p)
				emit("leonidamp:workbench:result", resource, run, ok, said ~= nil and tostring(said) or nil)
			end)
			return true
		end
	end
	return false
end)
