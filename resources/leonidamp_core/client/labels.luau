-- Names over points of the world, drawn by the page in the look of the core prompt rather than by the platform's
-- nameplate painter. Another resource gives its list; here each frame puts them where the camera sees them.
-- Without the page it answers false, and the resource draws its own (label.set).

WorldLabels = {}

local LEASE = 3 -- seconds a list stays unless it is given again: a resource that stops leaves nothing behind
local MOST, EACH = 64, 32 -- labels in all, and for one resource
local EVERY = 1 / 30 -- the page hears of positions this often at most
local FAR = 4 -- half-heights from the middle: past it, off any screen (32:9 is 3.6)

local lists = {} -- resource name -> {till, labels = {{x, y, z, text, range}}}
local order = {} -- the labels as the page has them, in that order
local listed = "" -- their texts, as one text: what the page was last given
local placed = false
local sent_at, projected, dirty = -1, -1, false

-- Where `p` is on the screen seen from `cam` ({x, y, z, pitch, heading, fov}, degrees, heading 0 north and 90 west,
-- pitch up positive, fov the height of the picture). In half-heights of the screen from its middle, right and up
-- positive, and the distance ahead; nil when behind the camera.
function WorldLabels.project(cam, p): (number?, number?, number?)
	local h, v = math.rad(cam.heading), math.rad(cam.pitch)
	local sh, ch, sv, cv = math.sin(h), math.cos(h), math.sin(v), math.cos(v)
	local dx, dy, dz = p.x - cam.x, p.y - cam.y, p.z - cam.z
	local ahead = -sh * cv * dx + ch * cv * dy + sv * dz
	if ahead < 0.3 then
		return nil
	end
	local right = ch * dx + sh * dy
	local up = sh * sv * dx - ch * sv * dy + cv * dz
	local scale = 1 / (ahead * math.tan(math.rad(math.clamp(cam.fov or 50, 5, 130)) / 2))
	return right * scale, up * scale, ahead
end

-- How solid a label is at `d` metres: all of it, then fading over the last quarter of its range.
function WorldLabels.alpha(d: number, range: number): number
	if d > range then
		return 0
	end
	return math.clamp((range - d) / (range / 4), 0, 1)
end

local function clean(list)
	local out = {}
	for _, l in list do
		if #out >= EACH then
			break
		end
		local x, y, z = type(l) == "table" and tonumber(l.x), type(l) == "table" and tonumber(l.y), type(l) == "table" and tonumber(l.z)
		local text = type(l) == "table" and type(l.text) == "string" and l.text:gsub("%c", " ") or ""
		if x and y and z and math.abs(x) < 100000 and math.abs(y) < 100000 and math.abs(z) < 100000 and text ~= "" and utf8.len(text) then
			local stop = utf8.offset(text, 65)
			table.insert(out, { x = x, y = y, z = z, text = stop and text:sub(1, stop - 1) or text, range = math.clamp(tonumber(l.range) or 20, 1, 50) })
		end
	end
	return out
end

if type(provide) == "function" then
	-- call("leonidamp_core", "worldLabels", "my_job", {{x, y, z, text, range?}}): true when the page draws them.
	-- Say it again at least every three seconds; false takes them away at once.
	provide("worldLabels", function(name, list)
		if type(name) ~= "string" or name == "" or #name > 64 then
			return false
		end
		local labels = type(list) == "table" and clean(list) or nil
		if not lists[name] and not next(labels or {}) then return false end
		lists[name] = labels and #labels > 0 and { till = now() + LEASE, labels = labels } or nil
		dirty = true
		return Page.works and lists[name] ~= nil and type(camera) == "table" and type(camera.get) == "function"
	end)
end

local function position()
	local self = me()
	local p = self and player(self.id)
	return p and p.pos
end

local function hidden(): boolean
	return not Page.works or not LeonidaMP.player or Page.clear() or (type(IsTitleOverlayOpen) == "function" and IsTitleOverlayOpen() == true)
end

local function reset()
	table.clear(lists)
	dirty = true
end
net.on("leonidamp:client:again", reset)
net.on("leonidamp:client:unload", reset)

local function rebuild()
	table.clear(order)
	local owners, texts = {}, {}
	for name in lists do table.insert(owners, name) end
	table.sort(owners)
	for _, name in owners do
		for _, label in lists[name].labels do
			if #order == MOST then break end
			table.insert(order, label)
			table.insert(texts, label.text)
		end
	end
	local key = table.concat(texts, "\n")
	if key ~= listed then
		listed, placed = key, false
		Page.show("worldLabels", { list = texts })
	end
	dirty = false
end

local last = {}
on("tick", function()
	if not dirty and #order == 0 then return end
	local t = now()
	if t - projected < EVERY then return end
	projected = t
	for name, group in lists do
		if t >= group.till then
			lists[name] = nil
			dirty = true
		end
	end
	if dirty then rebuild() end
	if #order == 0 then table.clear(last) return end
	local cam = not hidden() and type(camera) == "table" and type(camera.get) == "function" and camera.get() or nil
	local from = cam and (position() or cam)
	local changed = not placed or t - sent_at >= 1
	for i, label in order do
		local x, y, a = 0, 0, 0
		if cam then
			local sx, sy = WorldLabels.project(cam, label)
			if sx and math.abs(sx) < FAR and math.abs(sy) < 1.5 then
				x, y = math.round(sx * 1000) / 1000, math.round(sy * 1000) / 1000
				a = math.round(WorldLabels.alpha(LeonidaMP.distance(label, from), label.range) * 20) / 20
			end
		end
		local k = i * 3
		changed = changed or last[k-2] ~= x or last[k-1] ~= y or last[k] ~= a
		last[k-2], last[k-1], last[k] = x, y, a
	end
	if changed then
		for i = #last, #order * 3 + 1, -1 do last[i] = nil end
		placed, sent_at = true, t
		Page.send({ action = "worldLabelsAt", at = table.clone(last) })
	end
end)
