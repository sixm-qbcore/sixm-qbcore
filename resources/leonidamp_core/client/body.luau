-- The character in the game: putting them where they were, as who they were, and
-- what happens when they go down.

Body = { down = false, placed = false, gen = 0 }

local has_health = type(health) == "table" and type(health.revive) == "function"
local respawn_at = nil -- when they may give up waiting

local function wait_for(check, seconds: number): boolean
	local till = now() + seconds
	while now() < till do
		if check() then
			return true
		end
		LeonidaMP.wait(250)
	end
	return false
end

-- What the move to the scene and the spawn did, in the server's window.
local function trace(text: string)
	net.emit("leonidamp:body:trace", text)
end

local function here()
	local self = me()
	local p = self and player(self.id)
	return p and p.pos
end

-- Moves them to `at`, asking again when the platform refused (it says why on screen
-- only). True once they stand within a few metres of it.
-- `tries`: right after joining, the game refuses moves for a while (the character is
-- still held, the ground under it not loaded yet), so the first scene tries longer.
-- `still`: false once the move is no longer wanted (they pressed Play meanwhile).
-- Whether they sit in a car (`car.health` is nil on foot, and for a wrecked car).
local function in_car(): boolean
	return type(car) == "table" and type(car.health) == "function" and car.health() ~= nil
end

function Body.onFoot(): boolean
	return not in_car() and not (type(noclip) == "table" and type(noclip.on) == "function" and noclip.on() == true)
end

-- Out of the car they sit in, first: the platform cancels a move with a car it doesn't
-- share at once (the game's own car from the save, where they may join). True once on foot.
local can_leave = type(seat) == "table" and type(seat.leave) == "function"
local function out_of_car(): boolean
	if not in_car() then
		return true
	end
	if not can_leave then
		return false
	end
	-- The game's own way out: a moment's animation, under the fade.
	local ok, why = seat.leave()
	if not ok then
		trace("getting out of the car: " .. tostring(why))
		return false
	end
	if wait_for(function()
		return not in_car()
	end, 6) then
		return true
	end
	trace("getting out of the car: still in it")
	return false
end

-- A move in one cut: never the game's sky camera (up, across, down, with its sound),
-- which only made the wait longer behind the loading screen. Older games ignore it.
-- `sky`: with that camera, for a trip seen from the clouds and no loading screen.
local function jump(x: number, y: number, z: number, sky: boolean?)
	if sky then
		teleport.to(x, y, z)
	else
		teleport.to(x, y, z, false, { direct = true })
	end
end

-- Whether they stand at `at`: a few metres across (`most`), and not still above it on the way.
local function near(at, p, most: number?): boolean
	local m = most or 6
	return p ~= nil and math.abs(p.x - at.x) < m and math.abs(p.y - at.y) < m and math.abs(p.z - at.z) < 4
end

-- A trip long enough for the clouds. Shorter, they are there at once.
local function far(at): boolean
	local p = here()
	return p == nil or math.abs(p.x - at.x) > 60 or math.abs(p.y - at.y) > 60
end

-- How far above its place the camera waits, in metres, while a loading screen asks for quiet
-- (Body.quiet): 0 otherwise.
local raised = 0

-- Whether the view is on them again. A direct move holds the view still where they
-- left until they stand at the end, and no camera of ours shows before it hands back.
local function view_on_them(): boolean
	if raised > 0 or type(camera) ~= "table" or type(camera.get) ~= "function" then
		return true -- raised: the view is kept away on purpose, and covered
	end
	local c, p = camera.get(), here()
	return not c or not p or (math.abs(c.x - p.x) < 20 and math.abs(c.y - p.y) < 20 and math.abs(c.z - p.z) < 20)
end

-- `soon`: done once they stand there and see themselves. The platform still holds the move for some
-- seconds after (checking the ground carries them), which only matters when their
-- look changes next: a new ped then would end the move and take them back.
-- `sky`: seen from the clouds; runs once the move has begun, so what hid the wait can go.
local function go_to(at, tries: number?, still: (() -> boolean)?, soon: boolean?, sky: (() -> ())?): boolean
	local most = tries or 3
	-- A move of a few metres has to be seen too: from 6 metres away they would count as there already,
	-- and stay in the picture when the platform refused the move (it is busy for a while after another).
	local from = here()
	local room = from and math.clamp(math.max(math.abs(from.x - at.x), math.abs(from.y - at.y)) * 0.4, 1, 6) or 6
	for try = 1, most do
		if still and not still() then
			return false
		end
		-- Never a move with the car: the platform cancels it and puts them back in the seat.
		if out_of_car() and (not still or still()) then
			jump(at.x, at.y, at.z, sky ~= nil)
		end
		LeonidaMP.wait(500)
		if still and not still() then return false end
		if sky and teleport.busy() then
			sky()
		end
		wait_for(function()
			return (still and not still()) or not teleport.busy() or (soon and near(at, here(), room) and view_on_them())
		end, 60)
		local p = here()
		if p and math.abs(p.x - at.x) < room and math.abs(p.y - at.y) < room then
			return true
		end
		if try == 1 or try == most then
			trace(string.format("move %d to %.0f, %.0f did not get there (at %s)", try, at.x, at.y,
				p and string.format("%.0f, %.0f, %.0f", p.x, p.y, p.z) or "?"))
		end
		LeonidaMP.wait(1000)
	end
	return false
end

-- The platform writes a model as 16 hex digits.
local function full(model: string): string
	return string.rep("0", 16 - #model) .. model:lower()
end

-- The key of a look (8 hex digits), where the platform can give one and make a ped with it.
local has_preset = skin ~= nil and type(skin.preset) == "function"
local function preset_of(text: any): string?
	return has_preset and type(text) == "string" and #text == 8 and text:match("^%x+$") and text:lower() or nil
end

-- They look like `model`, and with that exact look when `preset` is given.
local function looks(model: string, preset: string?): boolean
	return skin.current() == full(model) and (not preset or skin.preset() == preset)
end

-- The look to have. The platform makes a new ped only some seconds after the last
-- change was done, and drops one asked sooner: a change waits here for its turn, so
-- going through the list never leaves someone looking like another character.
Look = { readyAt = 0, paused = false }
local SPACING = 8.5 -- the platform's 8 s, and a little
local wanted = nil -- {model, preset?}
local seen, asked_at = nil, nil

function Look.want(model: string?, preset: string?)
	wanted = model and { model = model, preset = preset } or nil
end

-- Whether the look wanted is the one on, and seconds before the next change may be asked.
function Look.status(): (boolean, number)
	local on_ = not wanted or (skin ~= nil and looks(wanted.model, wanted.preset))
	return on_, math.max(0, math.ceil(Look.readyAt - now()))
end

set_interval(200, function()
	if not skin then
		return
	end
	local key = tostring(skin.current()) .. ":" .. tostring(has_preset and skin.preset() or "")
	if seen ~= nil and key ~= seen then
		Look.readyAt, asked_at = now() + SPACING, nil
		-- A new ped under a still camera can leave the picture black: the camera again.
		Body.recamera()
	end
	seen = key
	local w = wanted
	if Look.paused or not w or looks(w.model, w.preset) or now() < Look.readyAt then
		return
	end
	if asked_at and now() - asked_at < 10 then
		return -- one asked is under way, or was dropped: again after a while
	end
	asked_at = now()
	if w.preset then
		skin.set(w.model, w.preset)
	else
		skin.set(w.model)
	end
end)

-- Becomes `model` with its look, waiting for the platform's turn. Up to 30 s.
local function become(model: string, preset: string?, still: () -> boolean)
	Look.want(model, preset)
	wait_for(function()
		return not still() or looks(model, preset)
	end, 30)
	if still() then Look.want(nil) end
end

-- Becomes `model` made of `pieces` (a character from the creator). False where that can't be done.
local function become_made(model: string, pieces, still: () -> boolean): boolean
	if type(skin.make) ~= "function" or type(skin.made) ~= "function" then
		return false
	end
	local started = false
	wait_for(function()
		if not still() then return true end
		local called, ok, why = pcall(skin.make, model, pieces)
		started = called and ok == true
		-- Asked again only when it was too soon after the last change.
		return started or not still() or not called or (why ~= "too soon" and why ~= "changing already")
	end, 15)
	if not started then
		return false
	end
	wait_for(function()
		return not still() or skin.made() ~= "making"
	end, 20)
	local state, why = skin.made()
	if state ~= "made" then
		trace("their own look: " .. tostring(why))
	end
	return state == "made"
end

-- The screen black and back (the platform's fade; nothing on one without it).
local function fade(to: number, ms: number)
	if type(screen) == "table" and type(screen.fade) == "function" then
		screen.fade(to, ms)
	end
end
Body.fade = fade

-- Where someone choosing stands, and the camera on them (the server's `scene`).
local scene_on = false
local scene_gen = 0
local scene_now = nil -- the scene shown, for Body.recamera

local function scene_camera(sc)
	local h = math.rad(tonumber(sc.heading) or 0)
	local c = sc.camera
	-- The game's heading: 0 looks north (+y), counter-clockwise: ahead is (-sin, cos).
	local ax, ay = -math.sin(h), math.cos(h)
	-- Seen from the camera, its left is (cos, sin): moved that way, they stand right of the middle.
	local sx, sy = math.cos(h) * c.side, math.sin(h) * c.side
	local at = { x = sc.at.x + ax * c.distance + sx, y = sc.at.y + ay * c.distance + sy, z = sc.at.z + c.height }
	local look = { x = sc.at.x + sx, y = sc.at.y + sy, z = sc.at.z + 0.3 }
	return at, look, c.fov
end

local function place_camera(sc)
	local at, look, fov = scene_camera(sc)
	at.z += raised
	look.z += raised
	return camera.set(at, look, fov)
end

-- The loading screen and the character scene use the same camera as the inventory.
function Body.cameraBusy(): boolean
	return scene_on or raised > 0
end

-- The scene's camera made again: dropped and set, so the game renders it afresh.
function Body.recamera()
	if scene_on and scene_now and type(camera) == "table" and camera.held() then
		camera.clear(0)
		place_camera(scene_now)
	end
end

-- No script can silence the game. So while a loading screen covers the picture, the camera
-- waits `height` metres above its place, where the people and cars of the street are too far
-- to hear. The world below stays loaded: the game loads it around the player. Said again and
-- again while it lasts, for a camera the game took back; 0 puts it where it belongs.
function Body.quiet(height: number)
	if type(camera) ~= "table" or type(camera.set) ~= "function" or type(camera.held) ~= "function" then
		return
	end
	if height == raised and (raised == 0 or camera.held()) then
		return
	end
	raised = height
	if scene_on and scene_now then
		place_camera(scene_now)
	elseif raised > 0 then
		local p = here()
		if p then
			camera.set({ x = p.x, y = p.y, z = p.z + raised }, { x = p.x, y = p.y + 10, z = p.z + raised })
		end
	elseif camera.held() then
		camera.clear(0)
	end
end

-- The loading screen goes: one shot, from high above and looking down at whoever stands in
-- the scene, to the scene's own camera in `ms`. The street is heard as it comes nearer. The
-- list waits out of sight until the camera is there, or until the screen is gone (Body.land).
local arriving = false
local arrival = 0 -- tells one from the next

function Body.arrive(ms: number)
	if type(camera) ~= "table" or type(camera.set) ~= "function" or type(camera.held) ~= "function" then
		return
	end
	if not scene_on or not scene_now then
		-- No list: they stand where they play, and the game has its camera back.
		if raised > 0 and camera.held() then
			raised = 0
			camera.clear(ms)
		end
		return
	end
	raised = 0
	local at, look, fov = scene_camera(scene_now)
	local dx, dy = at.x - look.x, at.y - look.y
	local d = math.max(math.sqrt(dx * dx + dy * dy), 0.1)
	-- Still covered: a cut to where the shot starts, above and behind the camera's place.
	camera.set({ x = at.x + dx / d * 50, y = at.y + dy / d * 50, z = at.z + 110 }, look, math.min(fov + 20, 90))
	Page.loading(true, true)
	arriving = true
	arrival += 1
	local mine = arrival
	LeonidaMP.thread(function()
		LeonidaMP.wait(100)
		if mine ~= arrival or not arriving then
			return
		end
		camera.set(at, look, fov, math.max(0, ms - 100))
		LeonidaMP.wait(ms)
		if mine == arrival then
			Body.land()
		end
	end)
end

-- There, or the rest of the shot cut short: the list is shown.
function Body.land()
	if not arriving then
		return
	end
	arriving = false
	if scene_on and scene_now then
		local at, look, fov = scene_camera(scene_now)
		camera.set(at, look, fov, 400) -- from wherever it is by now
		Page.loading(false)
	end
end

-- The character pointed at, standing on the scene's spot as a person of its own (the
-- platform's placed people), with their look. Their own player waits out of the picture,
-- so going through the list changes no model: the one change comes with Play.
local can_preview = type(peds) == "table" and type(peds.place) == "function"
local previewing = false -- this scene shows people, not their own player
Preview = {}
local preview_wanted = nil -- {model, preset?, roll?}
local preview_shown = ""
-- The look the game picked for a person shown without one (a new character's outfit at
-- random), once it can be read: {model, roll, preset}. `roll` tells one pick from the next.
local can_read = can_preview and type(peds.presets) == "function"
local preview_placed = nil -- what stands there now: {model, preset?, roll?}
-- What the game said stands there just before the last place, and whether it has said
-- since that the new one is being made: until then `peds.presets` may still be the
-- person from before (a new character got the look of the one shown before it).
local placed_before, placed_made = nil, false
Preview.read = nil

local function key_of(w): string
	return w and (w.model .. ":" .. (w.preset or "") .. ":" .. (w.roll or "") .. ":" .. (w.pieces and table.concat(w.pieces, " ") or "")) or ""
end

-- Whether the person pointed at stands there now: asked for, and made by the game
-- (`peds.presets` has false for one still being made).
function Preview.ready(): boolean
	if preview_wanted == nil or key_of(preview_wanted) ~= preview_shown then
		return false
	end
	if preview_wanted.pieces then
		local states = peds.states()
		if states[1] == "failed" then
			-- A piece the game doesn't have: the body they have without them.
			trace("preview: not all their pieces are there")
			preview_wanted.pieces = nil
		end
		return states[1] == "here"
	end
	if type(peds.presets) ~= "function" then
		return true
	end
	local ok, looks = pcall(peds.presets)
	local got = ok and type(looks) == "table" and looks[1]
	if type(got) ~= "string" then
		Preview.fresh(got)
		return false
	end
	-- A person with a look of its own is that look. Other clothes on the same person put
	-- them on in place: no new person, so `fresh` would never say so.
	if preview_wanted.preset then
		return got == preview_wanted.preset
	end
	return Preview.fresh(got)
end

-- Whether `got` (the look standing there) is the person placed last, not the one before.
function Preview.fresh(got: any): boolean
	if got == false then
		placed_made = true -- being made: what comes next is the new one
		return false
	end
	return placed_made or (type(got) == "string" and got ~= placed_before)
end

-- Whether a person was pointed at and isn't in sight yet: being made, or out of sight
-- while its clothes go on.
function Preview.waiting(): boolean
	return preview_wanted ~= nil and not Preview.ready()
end

function Preview.on(): boolean
	return can_preview and previewing and scene_on and scene_now ~= nil
end

-- `roll`: a person in a look at random, a new one for each roll (with no preset).
-- `pieces`: a character from the creator, made of these instead.
local can_make = can_preview and type(peds.states) == "function"
function Preview.want(model: string?, preset: string?, roll: number?, pieces: { string }?)
	preview_wanted = model and { model = full(model), preset = preset_of(preset), roll = roll, pieces = can_make and pieces or nil } or nil
end

-- Whether a new character's outfit can be picked at random and kept.
function Preview.outfits(): boolean
	return can_read and Preview.on()
end

-- The character pointed at in the list: shown as a person while the scene shows people,
-- put on their own player otherwise. Kept until the scene is ready, which decides.
local pointed = nil
function Body.point(model: string, preset: string?, roll: number?, pieces: { string }?)
	pointed = { model = model, preset = preset, roll = roll, pieces = pieces }
	if Preview.on() then
		Preview.want(model, preset, roll, pieces)
	elseif not Look.paused then
		Look.want(model, preset)
	end
end

set_interval(250, function()
	if not can_preview then
		return
	end
	local sc = Preview.on() and scene_now or nil
	local w = sc and preview_wanted or nil
	local key = key_of(w)
	if key == preview_shown then
		-- Shown without a look of its own: read the one the game picked, once it stands.
		local p = preview_placed
		if can_read and p and not p.preset and p.roll and not (Preview.read and Preview.read.roll == p.roll) then
			local ok, looks = pcall(peds.presets)
			local got = ok and type(looks) == "table" and looks[1]
			if Preview.fresh(got) and type(got) == "string" then
				Preview.read = { model = p.model, roll = p.roll, preset = got }
			end
		end
		return
	end
	local ok, done = pcall(function()
		if not w then
			return peds.clear()
		end
		-- A new roll is a new person to the platform: the heading moves by a hair (a
		-- thousandth of a degree), which nobody sees, so the game picks a look again.
		local heading = (tonumber(sc.heading) or 0) + (w.preset and 0 or (w.roll or 0) % 100 * 0.001)
		local person = { x = sc.at.x, y = sc.at.y, z = sc.at.z, heading = heading, model = w.model }
		if w.pieces then
			person.pieces = w.pieces
		elseif w.preset then
			person.preset = w.preset
		end
		local was = type(peds.presets) == "function" and select(2, pcall(peds.presets))
		local placed = peds.place({ person })
		if placed then
			placed_before = type(was) == "table" and was[1] or nil
			placed_made = false
		end
		return placed
	end)
	if not ok then
		trace("preview: " .. tostring(done))
		preview_shown = key -- the same again would fail the same way
	elseif done then
		preview_shown = key
		preview_placed = w
		World.again()
	end -- refused (changed less than a second ago): again on a later tick
end)

-- Where their own player waits while people are shown: the server's `wait`, or a
-- couple of metres behind the camera, which looks the other way.
local function wait_spot(sc)
	if type(sc.wait) == "table" then
		return sc.wait
	end
	local h = math.rad(tonumber(sc.heading) or 0)
	local back = sc.camera.distance + 2
	return { x = sc.at.x - math.sin(h) * back, y = sc.at.y + math.cos(h) * back, z = sc.at.z }
end

function Body.scene(sc)
	if scene_on or type(sc) ~= "table" or type(sc.at) ~= "table" or type(sc.camera) ~= "table" then
		return -- already there: the list was only redrawn
	end
	scene_gen += 1
	local gen = scene_gen
	-- No new look while they are moved and the camera is set: a ped made in between
	-- left the picture black.
	Look.paused = true
	-- A step away (after a /logout): a blink, and no words.
	Page.loading(true, Body.gen > 0 and not far(sc.at))
	LeonidaMP.thread(function()
		fade(1, 250)
		LeonidaMP.wait(300)
		if gen ~= scene_gen then
			return
		end
		-- The move first, the camera after: the game loads the world around the camera, and
		-- the platform moves nobody whose ground isn't loaded. The fade hides the trip.
		local function still(): boolean
			return gen == scene_gen
		end
		-- With people shown, they wait out of the picture; where that fails (no ground
		-- there), on the spot themselves, and the list puts looks on them as before.
		local tried = can_preview and teleport ~= nil
		-- From the clouds: black only until the move begins, the list kept out of sight.
		-- Not right after joining: the game takes the view back for itself at that time.
		local sky = sc.sky and Body.gen > 0 and far(sc.at) and function()
			Page.loading(true, true)
			fade(0, 400)
		end or nil
		previewing = tried and go_to(wait_spot(sc), 14, still, true, sky)
		local there = previewing or not teleport or go_to(sc.at, tried and 3 or 14, still, nil, sky)
		if gen ~= scene_gen then
			return
		end
		trace(previewing and "scene: people shown, waiting out of the picture" or "scene: their own look shown")
		if not previewing and type(ped) == "table" and type(ped.face) == "function" then
			local ok, why = ped.face(tonumber(sc.heading) or 0)
			if not ok then
				trace("turning: " .. tostring(why))
			end
		end
		if there and type(camera) == "table" then
			local ok, why = place_camera(sc)
			if not ok then
				trace("camera: " .. tostring(why))
			end
		end
		trace(there and "scene ready" or "scene: never got there, the game's camera stays")
		scene_on, scene_now = there, there and sc or nil
		if pointed and Preview.on() then
			Preview.want(pointed.model, pointed.preset, pointed.roll, pointed.pieces)
		elseif pointed then
			Look.want(pointed.model, pointed.preset)
		end
		-- The screen opens on the scene itself: the camera there (the move's still view
		-- hands it over a moment late), and the person shown standing in it.
		if there and type(camera) == "table" and type(camera.get) == "function" then
			local want = scene_camera(sc)
			wait_for(function()
				local c = camera.get()
				return c ~= nil and math.abs(c.x - want.x) < 1 and math.abs(c.y - want.y) < 1
			end, 3)
		end
		if Preview.on() and pointed then
			wait_for(Preview.ready, 4)
		end
		LeonidaMP.wait(400) -- a person just made settles on their feet
		if gen == scene_gen then
			Look.paused = false
			Page.loading(false)
			fade(0, 700)
		end
	end)
end

-- They chose: black until they stand where they play. Asked back if the server says no.
function Body.leaving()
	if scene_now and scene_now.sky then
		return -- the scene stays in sight until the camera goes up
	end
	Page.loading(true)
	fade(1, 250)
end
function Body.stay()
	Page.loading(false)
	if scene_on then
		fade(0, 400)
	end
end

local function hold(on_: boolean)
	local settings = Page.settings
	if has_health and settings and settings.death then
		health.hold(on_)
	end
end

-- Each spawn has a number: one still under way when they leave it (a /logout while
-- it moves them) stops at its next step, and never puts the wrong ped back.
net.on("leonidamp:client:spawn", function(where)
	Body.gen += 1
	scene_gen += 1 -- a scene still being set up stops too
	local step = scene_on and where.position ~= nil and not far(where.position)
	local sky = scene_on and scene_now ~= nil and scene_now.sky == true and where.position ~= nil and not step
	if step then
		Page.loading(true, true)
	end
	local function leave_scene()
		Look.paused, scene_now = false, nil
		previewing, preview_wanted, pointed = false, nil, nil
		preview_placed, Preview.read = nil, nil
	end
	if not sky then
		leave_scene()
	end
	local gen = Body.gen
	local function current(): boolean
		return gen == Body.gen
	end
	LeonidaMP.thread(function()
		if not current() then return end
		Body.placed = false
		local dark = not sky and (scene_on or where.position ~= nil)
		local made = false
		local function dress()
			made = type(where.pieces) == "table" and become_made(where.model, where.pieces, current)
			if not made and current() then
				become(where.model, preset_of(where.preset), current)
			end
		end
		if sky then
			-- The person chosen stands there while their own player, out of the picture,
			-- becomes them; then up into the clouds. No black screen, nothing to wait for.
			Page.loading(true, true)
			Look.paused = false
			if where.model and skin then
				dress()
			end
			if not current() then
				return
			end
		elseif dark then
			fade(1, 250)
			LeonidaMP.wait(300)
			if not current() then return end
		end
		-- The camera goes before the move (see Body.scene), under the fade.
		if type(camera) == "table" and camera.held() then
			camera.clear(0)
			if sky then
				-- LeonidaMP hands the view back a moment later, and would take it from the
				-- sky camera too if that had gone up meanwhile.
				LeonidaMP.wait(250)
			end
		end
		-- Their look first, still out of everyone's sight: a new ped during the move
		-- would end it and take them back. Then the move, done once they stand there.
		if not sky and where.model and skin then
			dress()
		end
		if not current() then
			return
		end
		if where.position and teleport then
			go_to(where.position, 10, current, not where.dead, sky and function() end or nil)
		end
		if not current() then
			return
		end
		if sky then
			leave_scene()
		end
		scene_on = false
		Body.placed = true
		hold(true)
		-- The look they have now, for the server to keep when it has none yet.
		local now_preset = not made and where.model and has_preset and skin.current() == full(where.model) and skin.preset() or nil
		net.emit("leonidamp:spawned", where.id, now_preset, made)
		trace(`spawn {where.id} done`)
		if where.dead and has_health then
			health.set(0)
		end
		Page.loading(false)
		if dark then
			LeonidaMP.wait(300)
			if current() then fade(0, 800) end
		end
	end)
end)

-- `/startspot`: the server knows where they stand, not the way they face.
net.on("leonidamp:body:askHeading", function()
	local self = me()
	local p = self and player(self.id)
	if p and p.heading then
		net.emit("leonidamp:body:heading", p.heading)
	end
end)

-- The platform lets a death go after a model change or a new character: ask again.
set_interval(3000, function()
	if LeonidaMP.player and Body.placed then
		hold(true)
	end
end)

-- The game's own controls, kept from it (LeonidaMP after build 192). Unlike HoldKeys, the
-- chat, menus and the rest of the keyboard go on working.
local FIGHT = { "attack", "aim", "punch", "grapple", "wheel", "jump", "enter" }
local HANDS = { "attack", "aim", "punch", "grapple", "wheel", "enter" }
local WALK = { "INPUT_MOVE_UD", "INPUT_MOVE_LR", "INPUT_MOVE_UP_ONLY" }
local reasons = {} -- control -> {why = true}

function Body.block(why: string, controls, on_: boolean)
	if type(input.block) ~= "function" then
		return
	end
	for _, control in controls do
		local r = reasons[control] or {}
		local before = next(r) ~= nil
		r[why] = on_ or nil
		reasons[control] = r
		if before ~= (next(r) ~= nil) then
			pcall(input.block, control, not before)
		end
	end
end

-- Leave movement, running and jumping available while clicks go to the inventory.
function Body.hands(why: string, on_: boolean)
	Body.block(why, HANDS, on_)
end

-- Keeps them on the ground: they can't move, and lie down if a pose for it is known.
local function lie()
	HoldKeys("down", true)
	Body.block("down", WALK, true)
	Body.block("down", FIGHT, true)
	Anim.play("down")
end

local function stand()
	HoldKeys("down", false)
	Body.block("down", WALK, false)
	Body.block("down", FIGHT, false)
	Anim.stop()
end

-- Keep keyboard and voice available. Releasing this claim leaves other
-- controls in place while the character is down or in handcuffs.
local function freeze(on_)
	Body.block("frozen", WALK, on_ == true)
	Body.block("frozen", FIGHT, on_ == true)
end
net.on("leonidamp:body:freeze", freeze)

-- In handcuffs, or tied up (`cuffed` is then "rope"): they walk, and that is all.
local function follow_cuffs()
	local p = LeonidaMP.player
	Body.block("cuffs", FIGHT, p ~= nil and p.metadata.cuffed and true or false)
end
LeonidaMP.on("playerLoaded", follow_cuffs)
LeonidaMP.on("playerUpdated", follow_cuffs)

-- Weapons that left their pockets. The game refuses in a car or while they are dead, so
-- it is asked again for a while; the server doesn't let such a weapon hurt anyone.
-- `after`: seconds to leave it alone first. One taken in the hand again meanwhile stays.
local armed = {} -- weapon as a number -> {id, hash, seen, have, away}: to throw, and not thrown yet
local unsure = {} -- the same: ordered away before it was known whether the last one was thrown
local taking = {} -- weapon number -> active removal request
local watch_throws

-- A fresh equip cancels a previous body's delayed removal of this weapon.
net.on("weapons:apply", function(hash)
	local number = type(hash) == "string" and tonumber(hash, 16)
	if number then
		taking[number] = nil
	end
end)

net.on("leonidamp:body:disarm", function(hashes, after)
	if type(weapon) ~= "table" or type(weapon.remove) ~= "function" or type(hashes) ~= "table" then
		return
	end
	watch_throws() -- one that has just left the hand was thrown, not put away
	local pending = {}
	for _, hash in hashes do
		local number = type(hash) == "string" and tonumber(hash, 16)
		if number then
			pending[number] = hash
			taking[number] = pending
			-- What is still to be found out isn't lost, and taking it off is part of that.
			if armed[number] and armed[number].away then
				unsure[number] = armed[number]
			end
			armed[number] = nil
		end
	end
	LeonidaMP.thread(function()
		if type(after) == "number" then
			LeonidaMP.wait(math.clamp(after, 0, 10) * 1000)
		end
		-- A refused removal must not hold up the rest of the sweep.
		for attempt = 1, 20 do
			for number, hash in pending do
				if taking[number] ~= pending then
					pending[number] = nil
					continue
				end
				-- Let the throw watcher resolve a last item before trying to remove it.
				if not unsure[number] then
					local called, ok, why = pcall(weapon.remove, hash)
					if not called or ok or why == "not carried" or why == "bare hands" then
						pending[number] = nil
						taking[number] = nil
					end
				end
				if attempt == 20 then
					taking[number] = nil
				end
			end
			if not next(pending) or attempt == 20 then
				return
			end
			LeonidaMP.wait(3000)
		end
	end)
end)

-- Things to throw. The game tells nobody of a throw: it shows in what is left. The server
-- takes the item when it hears of one, and believes nothing else from here.
local can_watch = type(weapon) == "table" and type(weapon.current) == "function" and type(weapon.remove) == "function"
	and type(ammo) == "table" and type(ammo.count) == "function"
local can_cut = can_watch and type(ammo.set) == "function" -- after build 196
local STICKY = 0x25eae03c -- left as it is: whether one that waits goes off without another in the hand isn't known
local last_thrown = nil -- the last one told of
local AWAY = 1.5 -- seconds out of the hand before it counts as gone: the throw itself takes a moment

net.on("leonidamp:body:armed", function(hash, id)
	local number = type(hash) == "string" and tonumber(hash, 16)
	if not number then
		return
	end
	taking[number] = nil
	unsure[number] = nil -- another is on the body now: looking for the one before would take it
	if can_watch and id ~= last_thrown then
		-- Used again before it was thrown: what is left is still compared with the last look.
		local before = armed[number]
		if before and before.id == id then
			before.away = nil
		else
			armed[number] = { id = id, hash = hash }
		end
	end
end)

local function thrown(number: number, arm)
	armed[number], unsure[number], last_thrown = nil, nil, arm.id
	net.emit("leonidamp:body:thrown", arm.id)
end

-- A PS5 answers `weapon.remove` from a list of what is carried that is up to some seconds old, and
-- says that it took what had long been thrown. A number that no weapon has shows how old it is: it is
-- "not ready" until a list newer than the question has come, and on a PC never. Each question has
-- a number of its own.
local last_question = 0
local function question(): string
	last_question = last_question % 0xFFFF + 1
	return string.format("%08x", last_question)
end

-- The body they have: another one doesn't carry what this one did.
local function body_now(): string?
	local called, model = pcall(function() return skin.current() end)
	return called and model or nil
end

-- One at a time: a PS5 remembers only the last thing it was asked for and hadn't.
local function next_to_look_for(all): (number?, any)
	local number, first = nil, nil
	for n, arm in all do
		if not first or arm.away.turn < first.away.turn then
			number, first = n, arm
		end
	end
	return number, first
end

-- Whether the last one, out of the hand since `away.at`, was thrown: true or false, nil while that
-- isn't known. One that wasn't is taken off. `all`: every one that isn't known.
local function look_for(arm, all): boolean?
	local away = arm.away
	local due = now() - away.at >= AWAY
	if now() < (away.again or 0) then
		return nil
	end
	if due and not away.due then
		away.due, away.question = true, question()
	end
	local function ask(hash: string): (boolean, string?)
		local asked, ok, why = pcall(weapon.remove, hash)
		if not asked then
			return false, "failed"
		end
		if why == "dead" or why == "no player" then
			-- They get a new body, and what isn't on that one wasn't therefore thrown.
			for _, other in all do
				other.away.down = true
			end
		end
		return ok == true, why
	end
	local _, why = ask(away.question)
	if not due or why == "not ready" or why == "dead" or why == "no player" or why == "in car" or why == "not in free roam" then
		return nil
	end
	-- The list is a new one, and what isn't on it is gone: "not ready" says only that here.
	local ok
	ok, why = ask(arm.hash)
	if ok then
		return false
	elseif why == "not carried" or why == "not ready" then
		return not away.down and arm.body == body_now()
	end
	-- Not now: from the beginning, after the others.
	away.due, away.again, away.turn = nil, now() + 0.5, now()
	return nil
end

function watch_throws()
	if next(armed) == nil and next(unsure) == nil then
		return
	end
	local called, hash = pcall(weapon.current)
	local held = called and type(hash) == "string" and tonumber(hash, 16) or nil
	local looking = table.clone(unsure)
	if held then
		for number, arm in table.clone(armed) do
			if held == number then
				local counted, have = pcall(ammo.count)
				have = counted and type(have) == "number" and have or nil
				-- The game hands out several, and one item is one throw: the others go before they can be thrown.
				if can_cut and number ~= STICKY and have and have > 1 and have > (arm.have or 1) and (arm.cuts or 0) < 3 then
					arm.cuts = (arm.cuts or 0) + 1
					local called_too, _, left = pcall(ammo.set, 1, arm.hash)
					if called_too and type(left) == "number" then
						have, arm.have = left, left
					end
				end
				if have and arm.have and have < arm.have then
					thrown(number, arm)
				else
					arm.seen, arm.away, arm.have, arm.body = true, nil, have or arm.have, body_now()
				end
			elseif arm.seen and (arm.have or 1) <= 1 then
				-- The last one: thrown, or put away. With more, what is left tells it when it is back in the hand.
				arm.away = arm.away or { at = now(), turn = now(), question = question() }
				looking[number] = arm
			end
		end
	end
	local number, arm = next_to_look_for(looking)
	if not number then
		return
	end
	local was = look_for(arm, looking)
	if was then
		thrown(number, arm)
	elseif was == false then
		if armed[number] == arm then
			armed[number] = nil
			net.emit("leonidamp:body:stowed", arm.id)
		else
			unsure[number] = nil
		end
	end
end

-- Before the server puts another one in the hand. The time it left the hand tells one question from the next.
net.on("leonidamp:body:check", function(id)
	watch_throws()
	local since = nil
	for _, list in { armed, unsure } do
		for _, arm in list do
			if arm.id == id and arm.away then
				since = arm.away.at
			end
		end
	end
	net.emit("leonidamp:body:checked", id, since ~= nil, since)
end)
if can_watch then
	set_interval(100, function()
		watch_throws()
	end)
end

net.on("leonidamp:body:clearStreet", function(at, radius, id)
	local count = 0
	if type(car) == "table" and type(car.clear_street) == "function" and type(radius) == "number" then
		LeonidaMP.thread(function()
			-- 32 at most each time, and 100 metres.
			for _ = 1, 6 do
				local called, n = pcall(car.clear_street, math.clamp(radius, 1, 100), at)
				if not called or type(n) ~= "number" or n == 0 then
					break
				end
				count += n
				LeonidaMP.wait(200)
			end
			if id then
				net.emit("leonidamp:street:cleared", id, count)
			end
		end)
	elseif id then
		net.emit("leonidamp:street:cleared", id, 0)
	end
end)

net.on("leonidamp:body:heading", function(id)
	local self = me()
	local p = self and player(self.id)
	net.emit("leonidamp:heading", id, p and p.heading)
end)

-- They just died: up again before the game does it its own way, and on the ground for us.
net.on("leonidamp:body:noclip", function(enabled)
	if type(noclip) ~= "table" or type(noclip.set) ~= "function" then
		return Page.notify({ text = "Update your LeonidaMP client to use noclip.", type = "warning" })
	end
	noclip.set(enabled == true)
	Page.notify({ text = enabled and "Noclip on · Space up, Ctrl down, Shift faster" or "Noclip off", type = "info" })
end)

net.on("leonidamp:body:lift", function()
	if not has_health then
		return
	end
	local gen = Body.gen
	LeonidaMP.thread(function()
		LeonidaMP.wait(1200) -- the fall
		for _ = 1, 14 do
			if gen ~= Body.gen then return end
			if health.revive() then
				break
			end
			LeonidaMP.wait(400)
		end
		if gen == Body.gen and Body.down then
			lie()
		end
	end)
end)

-- The death screen as last shown: shown again with the other button when the player changes
-- between the keyboard and a controller.
local death_shown = nil

net.on("leonidamp:client:death", function(d)
	if d.visible then
		Body.down = true
		respawn_at = now() + d.seconds
		d.key = Page.keyLabel("interact")
		death_shown = d
		Page.dismiss()
		Page.show("death", d)
		if not Page.works then
			ui.notify("You are down. Wait for help.", 8000)
		end
	else
		Body.down, respawn_at, death_shown = false, nil, nil
		stand()
		Page.hide("death", { visible = false })
	end
end)

Page.onInput(function()
	if death_shown and respawn_at then
		death_shown.key = Page.keyLabel("interact")
		death_shown.seconds = math.max(0, respawn_at - now())
		Page.show("death", death_shown)
	end
end)

on("tick", function()
	if respawn_at and now() >= respawn_at and Page.pressed("interact") then
		respawn_at = now() + 5 -- asked; again in a moment if nothing came of it
		net.emit("leonidamp:respawn")
	end
end)

net.on("leonidamp:body:revive", function(at)
	if not has_health then
		return
	end
	local gen = Body.gen
	LeonidaMP.thread(function()
		-- Still dead for the game: both at once. Else they were only lying there.
		for _ = 1, 4 do
			if gen ~= Body.gen then return end
			local ok = if at then health.revive(at.x, at.y, at.z) else health.revive()
			if ok then
				return
			end
			LeonidaMP.wait(250)
		end
		if gen ~= Body.gen then return end
		health.set(100000)
		if at and teleport then
			jump(at.x, at.y, at.z)
		end
	end)
end)

-- For the staff: another look, until they choose a character or ask for their own.
net.on("leonidamp:body:look", function(model, preset)
	if skin and type(model) == "string" and model:match("^%x+$") then
		preset = preset_of(preset)
		if preset then
			skin.set(model, preset)
		else
			skin.set(model)
		end
	end
end)

-- `/repair`: only the game of who drives can. `words`: what to say, by how it went.
net.on("leonidamp:body:repair", function(words)
	local ok = false
	if type(car) == "table" and type(car.repair) == "function" then
		ok = car.repair() == true
	end
	if type(words) == "table" then
		Page.notify({ text = tostring(ok and words.done or words.no), type = ok and "success" or "warning" })
	end
end)

-- Both /wp and coordinates without a height ask the game to find ground on foot.
local function to_ground(x: number, y: number)
	LeonidaMP.thread(function()
		if out_of_car() then
			teleport.to(x, y, 0, true, { direct = true })
		end
	end)
end

net.on("leonidamp:body:ground", function(at)
	if teleport and type(at) == "table" and type(at.x) == "number" and type(at.y) == "number" then
		to_ground(at.x, at.y)
	end
end)

-- `/wp`. `none`: what to say when there is no waypoint.
net.on("leonidamp:body:waypoint", function(none)
	local x, y
	if type(waypoint) == "function" then
		x, y = waypoint()
	end
	if not x or not teleport then
		return Page.notify({ text = tostring(none), type = "warning" })
	end
	to_ground(x, y)
end)

net.on("leonidamp:body:heal", function()
	if has_health then
		health.set(100000) -- the platform stops at the character's own maximum
	end
end)

-- floor: percent of their full health it never takes them below, if any.
net.on("leonidamp:body:hurt", function(percent, floor)
	if not has_health or Body.down or not LeonidaMP.player or type(percent) ~= "number" or percent ~= percent then return end
	local current, maximum
	if type(health.read) == "function" then
		current, maximum = health.read()
	elseif type(PlayerPedId) == "function" and type(GetPedMaxHealth) == "function" and type(GetEntityHealth) == "function" then
		local ped = PlayerPedId()
		current, maximum = GetEntityHealth(ped), GetPedMaxHealth(ped)
	end
	if not current or current <= 0 or not maximum or maximum <= 0 then return end
	local least = if type(floor) == "number" and floor > 0 then math.ceil(maximum * math.min(floor, 100) / 100) else 0
	if least > 0 and current <= least then return end
	health.set(math.max(least, math.floor(current - maximum * math.clamp(percent, 1, 100) / 100)))
end)

net.on("leonidamp:body:kill", function()
	if has_health then
		health.set(0)
	end
end)

net.on("leonidamp:body:teleport", function(at)
	if teleport and type(at) == "table" then
		jump(at.x, at.y, at.z)
	end
end)

-- The car they sit in is being taken away. Out of it at once where the platform can;
-- otherwise a short move, which puts whoever moves by script down on foot in a car
-- the platform shares (one it doesn't share cancels the move).
net.on("leonidamp:body:getOut", function()
	if can_leave then
		LeonidaMP.thread(out_of_car)
		return
	end
	local self = me()
	local p = self and player(self.id)
	if teleport and p and p.pos then
		jump(p.pos.x + 2.5, p.pos.y, p.pos.z + 0.3)
	end
end)

LeonidaMP.on("playerUnloaded", function()
	Body.gen += 1 -- a spawn still under way stops
	Look.want(nil)
	Preview.want(nil)
	pointed = nil
	Body.down, Body.placed, respawn_at = false, false, nil
	stand()
	Body.block("cuffs", FIGHT, false)
	freeze(false)
	hold(false)
	Page.dismiss()
	Page.hide("death", { visible = false })
end)
