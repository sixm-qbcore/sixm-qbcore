local supported=type(skin)=="table" and type(skin.outfit)=="function" and type(skin.outfit_done)=="function"
local request
local resumeAt,applyAt=-1,-1
local function render()
 if not supported or not request or not LM.players.isLoaded() or now()<resumeAt then return end
 if request.reset and skin.current()==request.key then
  skin.set(request.reset)
  request.reset=nil
  applyAt=now()+.7
  return
 end
 if now()<applyAt or #request.parts==0 or skin.current()~=request.key then return end
 local ok,err=pcall(skin.outfit,{items=request.parts})
 if not ok then print("clothes: "..tostring(err)) request=nil end
end
if type(provide)=="function" then
 provide("lend",function(toggle)
  resumeAt=toggle==true and now()+3 or -1
  return true
 end)
end
LM.network.listen("leonidamp_clothing:wear",function(hash,parts,reset)
 if type(hash)~="string" or #hash>16 or type(parts)~="table" then return end
 if hash=="" then request=nil return end
 local key=("0000000000000000"..hash:lower()):sub(-16)
 local queued=request and request.key==key and request.reset or nil
 request={key=key,parts=parts,reset=reset and hash or queued}
 render()
end)
local function announce()LM.network.send("leonidamp_clothing:hello",supported)end
LM.events.on("playerLoaded",announce)
LM.lifecycle.listen("resource_started",announce)
LM.lifecycle.every(500,render)
LM.events.on("playerUnloaded",function()request=nil resumeAt=-1 applyAt=-1 end)
