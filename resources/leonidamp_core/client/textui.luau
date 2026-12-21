-- The same menus and forms without the browser page: drawn by the platform's own
-- text panel, worked with the keys. For games where the page can't open (no
-- WebView2, some Linux setups), so nobody is locked out of a server.

TextUI = {}

local open = nil -- {id, title, rows..., done}

local function close()
	if not open then
		return
	end
	open = nil
	HoldKeys("menu", false)
	MenuKeys.take("text", false)
	input.text(false)
	ui.hide("left")
end

local function finish(value)
	local id = open and open.id
	close()
	if id then
		net.emit("leonidamp:ui:result", id, value)
	end
end

function TextUI.isOpen(): boolean
	return open ~= nil
end

-- The menu on screen, as its script described it.
function TextUI.menuOpen()
	return open and open.kind == "menu" and open.def or nil
end

-- Closed for a reason of ours, and the script that asked is told.
function TextUI.dismiss()
	finish(false)
end

local function word(key: string, english: string): string
	local locale = Page.settings and Page.settings.locale
	return locale and locale[key] or english
end

local WIDTH, VISIBLE = 46, 14

local function cut(text: any, length: number): string
	text = tostring(text or "")
	local stop = utf8.offset(text, length + 1)
	return stop and text:sub(1, stop - 1) or text
end

-- A list with one row lit, scrolled so it stays in view.
local function draw_list(title: string, subtitle: string?, items, at: number, keys: string?)
	local rows = { { band = "title", spans = { { 1, cut(title, WIDTH - 2) } } } }
	if subtitle then
		table.insert(rows, { band = "head", spans = { { 1, cut(subtitle, WIDTH - 2), "dim" } } })
	end
	local first = math.clamp(at - VISIBLE // 2, 1, math.max(1, #items - VISIBLE + 1))
	for i = first, math.min(#items, first + VISIBLE - 1) do
		local item = items[i]
		local spans = { { 1, cut(item.label, WIDTH - 14), item.disabled and "dim" or "text" } }
		if item.right then
			table.insert(spans, { WIDTH - 12, cut(item.right, 12), "value" })
		end
		table.insert(rows, { band = i == at and "selected" or "plain", spans = spans })
	end
	local about = items[at] and items[at].description
	if about then
		table.insert(rows, { band = "rule", spans = { { 1, cut(about, WIDTH - 2), "dim" } } })
	end
	if keys then
		table.insert(rows, { band = "rule", spans = { { 1, cut(keys, WIDTH - 2), "dim" } } })
	end
	if not ui.show("left", WIDTH, rows) then
		return false
	end
	return true
end

local function draw_menu()
	local def = open.def
	local keys = `{word("key_accept", "Enter")}: {word("menu_select", "Select")}`
	if def.back then
		keys ..= `   {word("key_erase_long", "Backspace")}: {word("menu_back", "Back")}`
	end
	keys ..= `   {word("key_back", "Esc")}: {word("menu_close", "Close")}`
	draw_list(def.title, def.subtitle, def.items, open.at, keys)
end

function TextUI.menu(id: string, def)
	if open then
		finish(false)
	end
	if #def.items == 0 then
		ui.notify(def.title)
		return net.emit("leonidamp:ui:result", id, false)
	end
	local at = math.clamp(tonumber(def.at) or 1, 1, #def.items)
	open = { id = id, kind = "menu", def = def, at = at }
	if def.hold or not MenuKeys.able() then
		HoldKeys("menu", true)
	else
		MenuKeys.take("text", true)
	end
	draw_menu()
end

-- One field after another.
local function draw_field()
	local f = open.def.fields[open.field]
	if not f then
		local rows = {
			{ band = "title", spans = { { 1, cut(open.def.title, WIDTH - 2) } } },
			{ band = "plain", spans = { { 1, cut(open.def.text or "", WIDTH - 2) } } },
			{ band = "rule", spans = { { 1, "Enter: yes    Esc: no", "dim" } } },
		}
		return ui.show("left", WIDTH, rows)
	end
	if f.type == "select" then
		local items = {}
		for i, o in f.options or {} do
			items[i] = { label = o.label }
		end
		return draw_list(open.def.title, f.label, items, open.at)
	end
	local shown = f.type == "check" and (open.text == "yes" and "[x]" or "[ ]") or open.text .. "_"
	ui.show("left", WIDTH, {
		{ band = "title", spans = { { 1, cut(open.def.title, WIDTH - 2) } } },
		{ band = "head", spans = { { 1, cut(f.label, WIDTH - 2) } } },
		{ band = "selected", spans = { { 1, cut(shown, WIDTH - 2), "value" } } },
		{ band = "rule", spans = { { 1, f.type == "check" and "Space: change    Enter: next" or "Enter: next    Esc: cancel", "dim" } } },
	})
end

local function begin_field()
	local f = open.def.fields[open.field]
	open.at = 1
	open.text = f and f.default ~= nil and tostring(f.default) or ""
	if f and f.type == "check" then
		open.text = f.default == true and "yes" or ""
	end
	local typing = f ~= nil and f.type ~= "select" and f.type ~= "check"
	input.text(typing)
	draw_field()
end

function TextUI.dialog(id: string, def)
	if open then
		finish(false)
	end
	def.fields = def.fields or {}
	open = { id = id, kind = "dialog", def = def, field = 1, values = {} }
	HoldKeys("menu", true)
	begin_field()
end

local function next_field()
	local f = open.def.fields[open.field]
	if f then
		local value: any = open.text
		if f.type == "select" then
			local o = (f.options or {})[open.at]
			value = o and o.value
		elseif f.type == "check" then
			value = open.text == "yes"
		elseif f.type == "number" then
			value = tonumber(open.text)
		end
		if f.required and (value == nil or value == "") then
			return
		end
		open.values[f.name] = value
		open.field += 1
	end
	if open.field > #open.def.fields then
		return finish(open.values)
	end
	begin_field()
end

function TextUI.close(id: string?)
	if open and (id == nil or open.id == id) then
		close()
	end
end

-- "Your turn" for things that only show for a moment.
function TextUI.progress(id: string, def)
	ui.notify(def.label, def.ms)
	set_timeout(def.ms, function()
		net.emit("leonidamp:ui:result", id, true)
	end)
end

on("tick", function()
	if not open then
		return
	end
	if open.kind == "menu" then
		local items = open.def.items
		for _, key in MenuKeys.read() do
			if key == "up" or key == "down" then
				open.at = (open.at - 1 + (key == "down" and 1 or -1)) % #items + 1
				draw_menu()
			elseif key == "accept" and not items[open.at].disabled then
				return finish(open.at)
			elseif key == "back" then
				return finish(open.def.back and "back" or false)
			elseif key == "close" then
				return finish(false)
			end
		end
		return
	end
	local list = (open.def.fields[open.field] or {}).type == "select" and open.def.fields[open.field].options or nil
	if list and #list > 0 then
		local move = input.action_pressed("down") and 1 or input.action_pressed("up") and -1 or 0
		if move ~= 0 then
			open.at = (open.at - 1 + move) % #list + 1
			draw_field()
		end
	end
	local f = open.def.fields[open.field]
	if f and f.type ~= "select" and f.type ~= "check" then
		local typed = input.typed()
		for _, code in utf8.codes(typed) do
			if code == 13 then
				return next_field()
			elseif code == 27 then
				return finish(false)
			elseif code == 8 then
				local at = utf8.offset(open.text, -1)
				open.text = at and open.text:sub(1, at - 1) or ""
			elseif code >= 32 and #open.text < 200 then
				open.text ..= utf8.char(code)
			end
		end
		if typed ~= "" then
			draw_field()
		end
		return
	end
	if f and f.type == "check" and input.pressed("space") then
		open.text = open.text == "yes" and "" or "yes"
		draw_field()
	elseif input.action_pressed("accept") then
		next_field()
	elseif input.action_pressed("back") then
		finish(false)
	end
end)

on("resource_stopping", close)
