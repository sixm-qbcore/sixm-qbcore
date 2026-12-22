-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Our own player goes along with an officer, or is put down beside one after a vehicle. Build 196 can make nobody walk
-- to a place, but it can put them there at once (`teleport.to` with `exact`), so it is small moves: they slide.
-- `skin.make` came with those moves. A game without it would answer each one with a trip through the sky: never asked.
local able=type(teleport)=="table" and type(teleport.to)=="function" and type(teleport.busy)=="function"
 and type(skin)=="table" and type(skin.make)=="function"
local NEAR,LOOSE,REACH,RISE,EVERY=1.0,2.0,5,2.5,0.25
local officer,due=nil,0
-- A game with this one also hangs its player on the officer when the server says so: no steps on top of that.
local hangs=type(ped)=="table" and type(ped.attach)=="function"
-- In a vehicle a move would throw them out of it. Not known: as if in one.
local function onFoot()return type(car)=="table" and type(car.health)=="function" and car.health()==nil end
-- One step towards standing beside `id`, on the side they are. Whether they stand there.
local function step(id)
 local mine,theirs=player(me().id),player(id)
 if not (mine and mine.pos and theirs and theirs.pos) or type(theirs.car)=="table"then return false end
 local dx,dy=mine.pos.x-theirs.pos.x,mine.pos.y-theirs.pos.y
 local d=math.sqrt(dx*dx+dy*dy)
 if d<=LOOSE then return true end
 -- Never far, nor to another floor: a move takes no notice of what is in between.
 if d>REACH or math.abs(mine.pos.z-theirs.pos.z)>RISE or not onFoot() or teleport.busy()then return false end
 -- Up: at the officer's height, not in the ground. Down: they fall the little there is, unless it is a staircase.
 local z=math.max(mine.pos.z,theirs.pos.z)
 if mine.pos.z-theirs.pos.z>0.6 then z=theirs.pos.z+0.2 end
 teleport.to(theirs.pos.x+dx*NEAR/d,theirs.pos.y+dy*NEAR/d,z,false,{exact=true})
 return false
end
LM.network.listen("leonidamp_jobs:follow",function(id,hung)
 officer=type(id)=="number" and not (hung==true and hangs) and id or nil
 if officer and not able then officer=nil LM.network.send("leonidamp_jobs:cantFollow")end
end)
-- Free, down or gone: at once, whatever the server says next.
local function check()
 local p=LM.sdk.player
 if not p or not p.metadata.cuffed or p.metadata.isDead then officer=nil end
end
LM.events.on("playerUpdated",check)
LM.events.on("playerUnloaded",function()officer=nil end)
LM.lifecycle.listen("tick",function()
 if not officer or now()<due then return end
 due=now()+EVERY
 step(officer)
end)
LM.network.listen("leonidamp_jobs:beside",function(id)
 if not able or type(id)~="number"then return end
 LM.events.thread(function()
  local till=now()+3 -- they may still be climbing out
  while now()<till and not step(id)do LM.events.wait(200)end
 end)
end)
