-- Keep the initial direction while the inventory owns the pointer. Walking
-- moves the camera and its target together without sampling the mouse again.
local REACH = 20
local AWAY, JUMP = 3, 30 -- carried away while standing, or moved in a single frame
local shot, from
local released = false

local function release()
	if from and camera.held() and not Body.cameraBusy() then
		camera.clear(200)
	end
	shot, from = nil, nil
end

local function put(at)
	local x, y, z = at.x + shot.off.x, at.y + shot.off.y, at.z + shot.off.z
	local look = { x = x + shot.ahead.x, y = y + shot.ahead.y, z = z + shot.ahead.z }
	if camera.set({ x = x, y = y, z = z }, look, shot.fov) then
		from = { x = at.x, y = at.y, z = at.z }
	else
		released = true -- an unsupported camera need only be tried once per opening
		release()
	end
end

local function take(at)
	local c = camera.get()
	if not c then return end
	-- Heading zero points north, 90 degrees west.
	local heading, pitch = math.rad(c.heading), math.rad(c.pitch)
	local flat = math.cos(pitch) * REACH
	shot = {
		off = { x = c.x - at.x, y = c.y - at.y, z = c.z - at.z },
		ahead = { x = -math.sin(heading) * flat, y = math.cos(heading) * flat, z = math.sin(pitch) * REACH },
		fov = math.clamp(c.fov or 50, 5, 130),
	}
	put(at)
end

on("tick", function()
	if not Page.inventory() then
		released = false
		if from then release() end
		return
	end
	if released then return end
	if not LeonidaMP.player or not Body.placed or Body.down or Body.cameraBusy()
		or not Page.settings or Page.settings.stillView == false or not Body.onFoot() then
		if from then release() end
		return
	end
	if type(camera) ~= "table" or type(camera.get) ~= "function" or type(camera.set) ~= "function"
		or type(camera.held) ~= "function" or type(camera.clear) ~= "function" then
		return
	end
	local self = me()
	local p = self and player(self.id)
	local at = p and p.pos
	if not at then return release() end
	if not from then
		if not camera.held() then take(at) end
		return
	end
	local distance = LeonidaMP.distance(at, from)
	local walking = Page.walks()
	if not camera.held() or distance > (walking and JUMP or AWAY) then
		released = true
		release()
	elseif walking and distance > 0.001 then
		put(at)
	end
end)
