-- Local shortcuts only. Existing commands and inventory retain their server checks.
local key = "f1"
local pages = {
	{ "Personal", {
		{"Phone", "phone", "phone"}, {"Inventory", "bag", "inventory"},
		{"ID card", "id", "id"}, {"Emotes", "star", "emotes"},
		{"Taxi", "car", "taxi"}, {"Bills", "paper", "bills"}, {"Duty", "work", "duty"},
	} },
	{ "City", {
		{"Ads", "send", "ads"}, {"Players", "people", "players"},
		{"Radio info", "radio", "radio"}, {"Car keys", "key", "keys"},
		{"Map icons", "pin", "blips"}, {"Edit UI", "gear", "ui"}, {"Road HUD", "move", "frhud"},
	} },
	{ "Gestures", {
		{"Injured", "bandage", "e hurt"}, {"Greet", "people", "e greet_friends"},
		{"Dance", "star", "e dance_hiphop_med"}, {"Sit", "person", "e sit_curb"},
		{"Shocked", "light", "e hurt_electric"}, {"Sleeping", "clock", "e lie_facedown_sleep"},
		{"Stop", "cross", "e stop"},
	} },
	{ "Phone & money", {
		{"Banking","bank","phone bank"}, {"Garage","car","phone garage"},
		{"Jobs","work","phone jobs"}, {"Dispatch","alert","phone dispatch"},
		{"Contacts","people","phone contacts"}, {"Messages","send","phone messages"},
		{"Give cash","cash","quick givecash"},
	} },
	{ "Vehicle", {
		{"Fuel level","fuel","fuel"}, {"Fuel stop","drop","quick fuel"},
		{"Workshop","tool","quick workshop"}, {"Repair kit","toolbox","item:repairkit"},
		{"Dealership","car","quick dealership"}, {"Impound","lock","quick impound"},
		{"Licensing","id","quick school"},
	} },
	{ "Around town", {
		{"Shops","shop","quick shop"}, {"Clothing","shirt","quick clothing"},
		{"Casino","star","quick casino"}, {"Job center","work","quick jobcenter"},
		{"Bank / ATM","bank","quick bank"}, {"Garages","car","quick garage"},
		{"Nearby","pin","interact"},
	} },
	{ "Work", {
		{"Delivery","parcel","quick delivery"}, {"My route","pin","delivery"},
		{"Farm","leaf","quick farm"}, {"My work","work","work"},
		{"Fishing","fish","quick fishing"}, {"Fish sale","shop","quick market"},
		{"Business","wallet","quick business"},
	} },
	{ "Voice & social", {
		{"Whisper","mic","voicerange whisper"}, {"Normal","mic","voicerange normal"},
		{"Shout","mic","voicerange shout"}, {"Tune radio","radio","item:radio"},
		{"Roll dice","parcel","roll"}, {"Flip coin","cash","coin"}, {"Ad tools","send","phone ads"},
	} },
	{ "Tools", {
		{"Jerrycan","fuel","item:jerrycan"}, {"Lockpick","pick","item:lockpick"},
		{"Tie","rope","item:rope"}, {"Untie","split","untie"},
		{"Jail time","clock","jailtime"}, {"End test","cross","quick stoptest"},
		{"My info","person","whoami"},
	} },
	{ "Support", {
		{"Help","info","help"}, {"Report","alert","report"}, {"Bug report","tool","bug"},
		{"Clear chat","trash","clear"}, {"HUD inset","move","quick hudzone"},
		{"Settings","gear","settings"}, {"Switch","people","quick logout"},
	} },
}

local law = { "Police", {
	{"Cuff","cuffs","quick cuff"}, {"Uncuff","key","quick uncuff"},
	{"Search","pick","quick search"}, {"Fine","cash","quick fine"},
	{"Seat","car","quick putin"}, {"Remove","person","quick takeout"},
	{"Police","work","quick law"},
} }
local medical = { "Medical", {
	{"Revive","heart","quick rescue"}, {"Treat","bandage","quick treat"},
	{"Defib","medkit","item:defib"}, {"Issue bill","paper","bill"},
	{"Supplies","bag","quick armoury"}, {"Fleet","car","quick fleet"},
	{"Dispatch","alert","phone dispatch"},
} }

local function role()
	local job = LeonidaMP.player.job
	if job.onDuty then
		if job.type == "law" then return law end
		if job.type == "medical" then return medical end
	end
end


local serial, current = 0, 1
local function allowed()
	local p = LeonidaMP.player
	return p and Page.works and Page.settings and not Body.down and not Page.clear()
		and not (p.metadata and (p.metadata.isDead or p.metadata.cuffed))
		and not (type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen())
end

-- Whether they have a home or a key to one, as leonidamp_residence said when the menu was last opened. The ring has room
-- for seven: "My home" stands in the place of the map's icons, which are a page of "Edit UI" as well.
local home = false

-- Label, what it does, and its picture when it is another one.
local function action(entry)
	local job = LeonidaMP.player.job
	if entry[3] == "blips" and home then return "My home", "home", "home" end
	if entry[3] == "phone" and Page.callMode=="incoming" then return "Answer", "answer" end
	if entry[3] == "phone contacts" and Page.callMode and Page.callMode~="idle" then
		return Page.callMode=="incoming" and "Decline" or "Hang up","hangup"
	end
	if entry[3]=="help" and LeonidaMP.player.group and LeonidaMP.player.group~="user" then
		return "Staff & help","quick staff"
	end
	if entry[3] == "duty" then
		if job.name == "unemployed" then return "My details", "whoami" end
		return job.onDuty and "Off duty" or "On duty", "duty"
	end
	if entry[3] == "taxi" and job.name == "taxi" and job.onDuty then return "Fares", "fares" end
	return entry[1], entry[3]
end

local function display(index)
	local page, items = pages[index] or role(), {}
	if not page then return display(1) end
	for _, entry in page[2] do
		local label, _, icon = action(entry)
		table.insert(items, {label = label, icon = icon or entry[2]})
	end
	table.insert(items, {label = "Previous", icon = "left"})
	table.insert(items, {label = "Next", icon = "right"})
	table.insert(items, {label = "Exit", icon = "cross"})
	serial += 1
	current = index
	Page.show("menu", {
		open = true, radial = index, id = "radial-" .. serial, title = page[1],
		subtitle = string.format("%02d / %02d", index, #pages + (role() and 1 or 0)), items = items,
	}, true)
end

function Page.radialSelect(index, slot)
	if allowed() and (slot == 8 or slot == 9) then
		return display(1 + (index - 1 + (if slot == 8 then -1 else 1)) % (#pages + (role() and 1 or 0)))
	end
	Page.hide("menu")
	local page = pages[index] or role()
	local entry = page and page[2][slot]
	if not entry or not allowed() or Page.isOpen() then return end
	local _, command = action(entry)
	if command == "interact" then
		Places.radialUse()
	elseif command:sub(1,5)=="item:" then
		net.emit("leonidamp:inv:use",command:sub(6))
	elseif command == "inventory" then
		net.emit("leonidamp:inv:open")
	else
		execute(command)
	end
end

function Page.refreshRadial()
	if Page.radialOpen() and allowed() then display(current) end
end
LeonidaMP.on("playerUpdated", function(field)
	if field == "job" then Page.refreshRadial() end
end)

local function toggle()
	if Page.radialOpen() then return Page.hide("menu") end
	if not Page.works or Page.isOpen() or IsNuiFocused() then return end
	if type(input.overlay_busy) == "function" and input.overlay_busy() then return end
	local p=LeonidaMP.player
	if p and p.metadata and p.metadata.cuffed=="rope" and not p.metadata.isDead then
		return execute("struggle")
	end
	if allowed() then
		net.emit("leonidamp:radial:home")
		display(1)
	end
end
net.on("leonidamp:radial:home", function(has)
	if home ~= (has == true) then
		home = has == true
		Page.refreshRadial()
	end
end)

register_command("radial", toggle, {help = "Open quick actions (F1)"})
on("tick", function()
	if Page.radialOpen() and not allowed() then Page.hide("menu") return end
	if key ~= "" and input.pressed(key) then toggle() return end
	if Page.radialOpen() then
		for i=1,#pages do
			if input.pressed(tostring(i%10)) then display(i) return end
		end
	end
end)
LeonidaMP.on("playerUnloaded", function()
	home = false
	if Page.radialOpen() then Page.hide("menu") end
end)


-- Responses only point to existing RP routes. No free-form command strings.
net.on("leonidamp:radial:place",function(id)
	if type(id)=="number" and allowed() then net.emit("leonidamp:place:use",id) end
end)
net.on("leonidamp:radial:margin",function(n)
	if type(n)=="number" and n>=0 and n<=100 and n%1==0 then execute("hudzone "..n) end
end)
local targets={cuff=true,uncuff=true,putin=true,takeout=true,search=true,rescue=true,treat=true}
local licences={driver=true,truck=true,bike=true,weapon=true}
net.on("leonidamp:radial:target",function(name,id,extra,mode)
	if not allowed() or type(id)~="string" or not id:match("^[A-Z0-9]+$") then return end
	if targets[name] then execute(name.." "..id)
	elseif (name=="givecash" or name=="fine") and type(extra)=="number" and extra>0 and extra%1==0 then
		execute(name.." "..id.." "..extra)
	elseif name=="licence" and (mode=="give" or mode=="remove") and licences[extra] then
		execute("licence "..mode.." "..id.." "..extra)
	end
end)
