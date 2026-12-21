local pins=type(map)=="table" and type(map.marks)=="function"
local ground=type(marker)=="table" and type(marker.set)=="function" and type(marker.clear)=="function"
local active={}
local function refresh(data)
 for _,key in active do marker.clear(key) end
 table.clear(active)
 local points={}
 if type(data)=="table" then
  for key,d in data do
   if ground and pcall(marker.set,key,{x=d.x,y=d.y,z=d.z-.95,scale=1.6}) then table.insert(active,key) end
   if pins then
    local endAt=utf8.offset(d.label,33) or #d.label+1
    points[key]={label=string.sub(d.label,1,endAt-1),kind=d.first and "next" or "place",x=d.x,y=d.y,z=d.z}
   end
  end
 end
 if pins and not pcall(map.marks,points) then
  for _,pin in points do pin.kind="after" end
  pcall(map.marks,points)
 end
end
LM.events.on("playerUnloaded",function()refresh(nil)end)
LM.network.listen("leonidamp_delivery:stops",refresh)
LM.lifecycle.listen("resource_started",function()LM.network.send("leonidamp_delivery:hello",pins or ground)end)
