-- The menus, in the core's own menu. Each choice asks Bench.may again before it shows or does anything.

if not Config.enabled then
	return
end

local say = Bench.say

local function show(p, def)
	if not Bench.may(p) then
		return nil
	end
	local value, item = LM.ui.menu(p, def)
	if value == nil then
		return nil
	elseif not Bench.may(p) then
		if p.source and LM.player(p.source) == p then
			LM.ui.notify(p, say("notAllowed"), "error")
		end
		return nil
	end
	return value, item
end

local function plain(label: string, value: any, about: string?)
	return { label = label, right = tostring(value), description = about, icon = "info", disabled = true }
end

local function list(names): string
	return if #names > 0 then table.concat(names, ", ") else "-"
end

local function resource_menu(p, r)
	local restartable = Bench.canRestart(r.name)
	local value = show(p, {
		title = r.name, subtitle = say(r.runs and "runs" or "stopped"),
		items = {
			{ label = say(if not restartable then "protected" elseif r.runs then "restart" else "startIt"), icon = restartable and "gear" or "lock", value = "restart", disabled = not restartable },
			plain(say("version"), r.version or say("noVersion")),
			plain(say("depends"), #r.needs, list(r.needs)),
			plain(say("commands"), #r.commands, list(r.commands):sub(1, 300)),
			plain(say("errorCount"), Bench.errorsOf(r.name)),
		},
	})
	if value ~= "restart" or not restartable then
		return
	end
	if LM.ui.confirm(p, say("sure", { name = r.name }), say("sureAbout")) then
		local text, kind = Bench.restart(p, r.name)
		LM.ui.notify(p, text, kind)
	end
end

local function resources_menu(p)
	while Bench.may(p) do
		local rows = {}
		for _, r in Bench.resources() do
			table.insert(rows, {
				label = r.name, value = r.name, row = r, right = say(r.runs and "runs" or "stopped"),
				icon = if #r.missing > 0 then "alert" elseif r.runs then "check" else "cross",
				description = #r.missing > 0 and say("needs", { list = list(r.missing) }) or nil,
			})
		end
		local _, item = show(p, { title = say("resources"), items = rows })
		if not item then
			return
		end
		resource_menu(p, item.row)
	end
end

local function errors_menu(p)
	while Bench.may(p) do
		local rows = { { label = say(Bench.watches(p) and "watchOff" or "watchOn"), icon = "alert", value = "watch" } }
		local errors = Bench.errors()
		for _, e in errors do
			table.insert(rows, { label = e.name, right = `{e.count}x`, icon = "alert", value = "error", error = e, description = Redact(e.text, 120) })
		end
		if #errors == 0 then
			table.insert(rows, { label = say("none"), icon = "check", disabled = true })
		else
			table.insert(rows, { label = say("forgetAll"), icon = "trash", value = "forget" })
		end
		local value, item = show(p, { title = say("errors"), items = rows })
		if value == nil then
			return
		elseif value == "watch" then
			Bench.watch(p, not Bench.watches(p))
		elseif value == "forget" then
			Bench.forget(nil)
		else
			local e = item.error
			if show(p, { title = e.name, subtitle = say(e.side), items = {
				{ label = say("times", { n = e.count, t = Bench.clock(e.last) }), icon = "clock", description = e.text, disabled = true },
				{ label = say("forget"), icon = "trash", value = "forget" },
			} }) == "forget" then
				Bench.forget(e)
			end
		end
	end
end

local function runtime_menu(p)
	local r = Bench.runtime()
	if show(p, { title = say("runtime"), items = {
		{ label = say("print"), icon = "paper", value = "print", description = say("printAbout") },
		plain(say("core"), r.core or "-"),
		plain(say("sdk"), r.sdk),
		plain(say("players"), r.players),
		plain(say("characters"), r.characters),
		plain(say("commandCount"), r.commands),
		plain(say("senders"), r.senders),
		plain(say("uptime"), `{r.uptime // 60} min`),
		plain(say("can"), #r.present, list(r.present)),
		plain(say("cannot"), #r.absent, list(r.absent)),
	} }) == "print" then
		Bench.printResources(p)
		LM.ui.notify(p, say("printed"), "info")
	end
end

local function perf_menu(p)
	LM.ui.notify(p, say("measuring", { n = Config.perf.seconds }), "info")
	local m = Bench.measure(p)
	if not m then
		return LM.ui.notify(p, say("measureBusy"), "warning")
	end
	local function ms(n: number): string
		return string.format("%.2f", n)
	end
	show(p, { title = say("perf"), subtitle = say("samples", { n = m.n }), items = {
		plain(say("timer", { n = Config.perf.every }), "", say("timerValue", { avg = ms(m.avg), p95 = ms(m.p95), max = ms(m.max) })),
		plain(say("callTime"), "", say("callValue", { us = ms(m.call), n = Config.perf.calls })),
		plain(say("request"), m.request and say("requestValue", { ms = ms(m.request) }) or say("requestFailed")),
	} })
end

local function tests_menu(p)
	local rows = {}
	for _, t in Bench.tests() do
		table.insert(rows, { label = t.label, description = t.about, right = t.owner, icon = "tool", value = t.id, test = t })
	end
	if #rows == 0 then
		return LM.ui.notify(p, say("noTests"), "info")
	end
	local _, item = show(p, { title = say("tests"), items = rows })
	if item then
		local text, kind = Bench.runTest(p, item.test)
		LM.ui.notify(p, text, kind)
	end
end

local open = { resources = resources_menu, errors = errors_menu, runtime = runtime_menu, perf = perf_menu, tests = tests_menu }

LM.events.registerCommand(Config.command, {
	permission = Config.permission, playersOnly = true, help = function() return say("help") end,
}, function(ctx)
	local p = ctx.player
	while Bench.may(p) do
		local up = 0
		for _, r in Bench.resources() do
			up += r.runs and 1 or 0
		end
		local value = show(p, {
			title = say("title"), subtitle = say("subtitle", { n = up, e = #Bench.errors(), t = Bench.clock(Bench.began) }),
			items = {
				{ label = say("resources"), description = say("resourcesAbout"), icon = "work", value = "resources" },
				{ label = say("errors"), description = say("errorsAbout"), icon = "alert", value = "errors" },
				{ label = say("runtime"), description = say("runtimeAbout"), icon = "info", value = "runtime" },
				{ label = say("perf"), description = say("perfAbout", { n = Config.perf.seconds }), icon = "clock", value = "perf" },
				{ label = say("tests"), description = say("testsAbout"), icon = "tool", value = "tests" },
			},
		})
		if not value then
			return
		end
		open[value](p)
	end
end)
