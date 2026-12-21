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
 for _,index in order do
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
local function block(on)
 if on==locked or type(input.block)~="function"then return end
 locked=on
 pcall(input.block,"INPUT_VEH_EXIT",on)
end
local function sync()block(LM.sdk.player and LM.sdk.player.metadata.cuffed and true or false)end
local function reset()
 if pending and supported then seat.put(nil)end
 pending=nil
 block(false)
end
LM.events.on("playerLoaded",sync)
LM.events.on("playerUpdated",sync)
LM.events.on("playerUnloaded",reset)
LM.lifecycle.listen("resource_stopping",reset)
