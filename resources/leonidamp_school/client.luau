local function has(api,name)return type(api)=="table" and type(api[name])=="function" end
local ground=has(marker,"set") and has(marker,"clear")
local pins=has(map,"marks")
local tablet=type(SendNUIMessage)=="function" and type(SetNuiFocus)=="function"
local driving,opened=nil,false
local function emitSchool(key,...)LM.network.send("leonidamp_school:"..key,...)end
local function receive(key,fn)LM.network.listen("leonidamp_school:"..key,fn)end
local function guide(point)
 local list={}
 if ground then marker.clear("check")end
 if type(point)=="table" then
  if ground then pcall(marker.set,"check",{scale=5,x=point.x,y=point.y,z=point.z-.95})end
  if pins then
   local endAt=utf8.offset(point.label,33) or #point.label+1
   list[1]={kind="next",label=point.label:sub(1,endAt-1),x=point.x,y=point.y,z=point.z}
  end
 end
 if pins then pcall(map.marks,list)end
end
local function release()
 if driving and has(seat,"put")then pcall(seat.put,nil)end
 driving=nil
 guide(nil)
end
receive("spot",guide)
receive("test",function(id,threshold)
 if not id then return release()end
 driving={id=id,threshold=tonumber(threshold)}
 if has(seat,"put")then pcall(seat.put,id,-1,20)end
end)
receive("out",function(id)
 if type(id)=="number" and (not driving or driving.id==id) and has(seat,"leave")then pcall(seat.leave)end
end)
LM.lifecycle.every(1000,function()
 if not driving or not driving.threshold or not has(car,"health")then return end
 local meter=car.health()
 local before=driving.body
 driving.body=meter and meter.body or nil
 if before and driving.body and before-driving.body>=driving.threshold then emitSchool("knock")end
end)
local function close()
 if opened then SetNuiFocus(false,false)opened=false end
 if tablet then SendNUIMessage({close=true})end
end
receive("tablet",function(data)
 if not tablet then return end
 if type(data)~="table" then return close()end
 SendNUIMessage(data)
 if not opened then SetNuiFocus(true,true)opened=true end
end)
if tablet then
 local actions={
  ready=function()emitSchool("page")end,
  leave=function()close()emitSchool("leave")end,
  answer=function(d)emitSchool("answer",type(d)=="table" and d.id,type(d)=="table" and d.at)end
 }
 for name,callback in actions do
  RegisterNUICallback(name,function(d,reply)reply({ok=true})callback(d)end)
 end
 LM.lifecycle.every(700,function()
  if not opened or type(IsNuiFocused)~="function" or IsNuiFocused()then return end
  if not has(input,"overlay_busy") or not input.overlay_busy()then SetNuiFocus(true,true)end
 end)
end
local function cleanup()close()release()end
LM.events.on("playerUnloaded",cleanup)
LM.lifecycle.listen("resource_stopping",cleanup)
LM.lifecycle.listen("resource_started",function()
 emitSchool("hello",pins or ground)
 if tablet then SendNUIMessage({close=true})end
end)
