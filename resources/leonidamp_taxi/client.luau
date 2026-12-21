local pins=type(map)=="table" and type(map.marks)=="function"
local ground=type(marker)=="table" and type(marker.set)=="function" and type(marker.clear)=="function"
local version=0
local function render(point)
 version+=1
 local ticket=version
 if ground then
  marker.clear("spot")
  if point then pcall(marker.set,"spot",{scale=3,x=point.x,y=point.y,z=point.z-.95})end
 end
 if not pins then return end
 local problem
 for _,style in {"place","after"}do
  local entries={}
  if point then
   local stop=utf8.offset(point.label,33) or #point.label+1
   entries[1]={label=point.label:sub(1,stop-1),kind=style,x=point.x,y=point.y,z=point.z}
  end
  local ok,err=pcall(map.marks,entries)
  if ok then return end
  problem=err
 end
 if point and tostring(problem):find("marks left",1,true)then
  LM.lifecycle.after(5000,function()if version==ticket then render(point)end end)
 end
end
local function clear()render(nil)end
LM.network.listen("leonidamp_taxi:spot",function(value)render(type(value)=="table" and value or nil)end)
LM.events.on("playerUnloaded",clear)
LM.lifecycle.listen("resource_stopping",clear)
LM.lifecycle.listen("resource_started",function()LM.network.send("leonidamp_taxi:hello",pins or ground)end)
