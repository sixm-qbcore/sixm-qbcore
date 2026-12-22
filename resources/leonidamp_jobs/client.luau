local supported=type(car)=="table" and type(car.health)=="function" and type(seat)=="table" and type(seat.put)=="function" and type(seat.leave)=="function"
local pending,locked=nil,false
local function report(id,why)LM.network.send("leonidamp_jobs:seat",id,why)end
local function aboard()return car.health()~=nil end
local function waitUntil(id,deadline,target)
 while pending==id and now()<deadline and aboard()~=target do LM.events.wait(200)end
 return aboard()==target
end
local function board(id,endAt,seconds,vehicle,order)
 local handle=type(NetToVeh)=="function" and NetToVeh(vehicle) or 0
 local seats={}
 -- How many passengers it takes, when the game can say. Without a back bench the seat beside the driver comes first.
 local room=handle~=0 and type(GetVehicleMaxNumberOfPassengers)=="function" and tonumber(GetVehicleMaxNumberOfPassengers(handle)) or nil
 if room==0 then room=nil end -- it does not know this vehicle
 local front=room and room<3 and table.find(order,0)
 if front then
  order=table.clone(order)
  table.insert(order,1,table.remove(order,front))
 end
 for _,index in order do
  if room and index>=room then continue end
  if handle==0 or type(IsVehicleSeatFree)~="function" or IsVehicleSeatFree(handle,index)then table.insert(seats,index)end
 end
 if #seats==0 then seat.put(nil)return "full"end
 local share=math.max(3,seconds/#seats)
 local reason
 for _,index in seats do
  if pending~=id or now()>=endAt then break end
  local ok,started,err=pcall(seat.put,vehicle,index,math.ceil(share))
  if ok and started then
   reason=nil
   if waitUntil(id,math.min(endAt,now()+share),true)then break end
  else reason=ok and err or tostring(started)end
 end
 if pending==id then
  seat.put(nil)
  if not aboard()then return reason or "not seated in time"end
 end
end
local function exitVehicle(id,endAt)
 seat.put(nil)
 local why
 while pending==id and aboard() and now()<endAt do
  local ok,err=seat.leave()
  why=not ok and err or nil
  waitUntil(id,math.min(endAt,now()+(ok and 4 or .5)),false)
 end
 if aboard()then return why or "still inside" end
end
local function register(key,handler)
 LM.network.listen("leonidamp_jobs:"..key,function(id,duration,vehicle,order)
  if not supported then return report(id,"missing")end
  pending=id
  LM.events.thread(function()
   local err=handler(id,now()+duration,duration,vehicle,order)
   if pending~=id then return end
   pending=nil
   if err then report(id,err)end
  end)
 end)
end
register("putIn",board)
register("takeOut",exitVehicle)
-- In handcuffs, beside what the core keeps from them (attack, aim, punch, grapple, wheel, jump, enter). A resource
-- may hold 16 controls, so the list goes from what matters most. The game may still ignore one.
local rules=(Config or {}).cuffs or {}
local HOLD={"INPUT_VEH_EXIT"}
if rules.walk==false then
 for _,name in {"INPUT_MOVE_UD","INPUT_MOVE_LR","INPUT_MOVE_UP_ONLY"}do table.insert(HOLD,name)end
end
if rules.controls~=false then
 for _,name in {"INPUT_MELEE_ATTACK_LIGHT","INPUT_MELEE_ATTACK_HEAVY","INPUT_MELEE_BLOCK","INPUT_INTERACT_LOCKON",
  "INPUT_INTERACT_LOCKON_NEG","INPUT_INTERACT_LOCKON_POS","INPUT_INTERACT_LOCKON_Y","INPUT_INTERACT_LOCKON_A",
  "INPUT_INTERACT_LOCKON_NEG_ALTERNATE","INPUT_PICKUP","INPUT_CONTEXT_A","INPUT_SELECT_NEXT_WHEEL","INPUT_COVER",
  "INPUT_SPRINT","INPUT_INTERACT_LOCKON_VEH"}do
  if #HOLD<16 then table.insert(HOLD,name)end
 end
end
local function block(on)
 if on==locked or type(input.block)~="function"then return end
 locked=on
 for _,name in HOLD do pcall(input.block,name,on)end
end
-- A pose (Config.cuffs.pose), standing and on foot. It takes the whole body, so only for those who can't walk.
local pose=rules.walk==false and type(rules.pose)=="table" and type(anim)=="table" and type(anim.play)=="function" and rules.pose
local posed=false
local function stance(p)
 if not pose then return end
 local want=p~=nil and p.metadata.cuffed and not p.metadata.isDead and not (supported and aboard()) and true or false
 if posed and not want then pcall(anim.stop,1,pose.dict,pose.clip)end
 if want and not (posed and anim.playing())then
  local ok,err=pcall(anim.play,pose.dict,pose.clip,{mode="loop"})
  if not ok then print("handcuffs pose: "..tostring(err)) pose=nil want=false end
 end
 posed=want
end
local function sync()
 local p=LM.sdk.player
 block(p and p.metadata.cuffed and true or false)
 stance(p)
end
if pose then LM.lifecycle.every(1000,sync)end
local function reset()
 if pending and supported then seat.put(nil)end
 pending=nil
 block(false)
 stance(nil)
end
LM.events.on("playerLoaded",sync)
LM.events.on("playerUpdated",sync)
LM.events.on("playerUnloaded",reset)
LM.lifecycle.listen("resource_stopping",reset)
