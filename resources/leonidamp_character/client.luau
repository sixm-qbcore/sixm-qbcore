local function supports(obj,key)return type(obj)=="table" and type(obj[key])=="function" end
local enabled=supports(skin,"make") and supports(skin,"made") and supports(peds,"place") and supports(peds,"states")
 and supports(ped,"hide") and supports(camera,"set") and type(SendNUIMessage)=="function"
local active,wearing
local previewing,placed=false,false
local function release()
 peds.clear()
 ped.hide(false)
end
local function visible(hide)
 if type(call)=="function" then LM.core.clearScreen("leonidamp_character",hide)end
end
local function location()
 local user=me()
 local actor=user and player(user.id)
 if actor then return actor.pos,actor.heading or 0 end
end
local function position(s)
 local wide=s.view=="body"
 local offset=wide and 2.6 or 1.55
 local fov=math.clamp((wide and 50 or 26)*s.scale,14,60)
 local shift=.152*offset*math.tan(math.rad(fov*.5))*16/9
 local a=math.rad(s.origin)
 local x=s.pos.x+math.cos(a)*shift
 local y=s.pos.y+math.sin(a)*shift
 local z=s.pos.z+(s.sex=="m" and .655 or .535)
 local eye={x=x-math.sin(a)*offset,y=y+math.cos(a)*offset,z=z+(wide and -.3 or .02)}
 camera.set(eye,{x=x,y=y,z=z+(wide and -.72 or -.03)},fov,250)
end
local function pose(s)
 local actor={heading=s.heading,model=Pieces.model(s.sex),pieces=Pieces.list(s.sex,s.preview),
  x=s.pos.x,y=s.pos.y,z=s.pos.z}
 return peds.place({actor})
end
local function desired(s)
 local data=s.compare and s.original or s.look
 if s.light then return Pieces.light(s.sex,data)end
 return table.clone(data)
end
local function equal(a,b)
 if not a then return false end
 for k,v in a do if b[k]~=v then return false end end
 for k in b do if a[k]==nil then return false end end
 return true
end
local function preview()
 if previewing then return end
 previewing=true
 LM.events.thread(function()
  while active do
   local s=active
   local nextLook=desired(s)
   if equal(s.drawn,nextLook) then break end
   s.preview=nextLook
   while active==s and not pose(s)do
    LM.events.wait(50)
    s.preview=desired(s)
   end
   local started,waiting=now(),false
   while active==s do
    LM.events.wait(50)
    local state=peds.states()
    local elapsed=now()-started
    if state[1]=="here" then break end
    if elapsed>12 or state[1]=="failed" then print("Character preview unavailable")break end
    if elapsed>3 and not equal(desired(s),s.preview)then break end
    if elapsed>.6 and not waiting then
     waiting=true
     SendNUIMessage({action="look",waiting="face"})
    end
   end
   if waiting then SendNUIMessage({action="look"})end
   s.drawn=s.preview
  end
  previewing=false
 end)
end
local function build(token)
 for i=1,80 do
  if wearing~=token or active then return false end
  local ok,err=skin.make(token.model,token.parts)
  if ok then break end
  if err~="too soon" and err~="changing already" then return false end
  LM.events.wait(250)
 end
 while wearing==token and not active do
  LM.events.wait(100)
  local status=skin.made()
  if status~="making" then return status=="made" end
 end
 return false
end
local function apply(sex,look)
 local token={model=Pieces.model(sex),parts=Pieces.list(sex,look)}
 wearing=token
 LM.events.thread(function()
  for i=1,3 do
   if wearing~=token or active then return end
   if build(token)then break end
   LM.events.wait(3000)
  end
  if wearing==token and not active then release()camera.clear(400)end
 end)
end
local function tabs(m)
 local result,keys={},{}
 local sheets=type(Sheets)=="table" and Sheets[m.sex] or {}
 for _,tab in Pieces.tabs do
  if tab.only and tab.only~=m.sex then continue end
  if m.prices and tab.id~="extras" and tab.id~="outfit" then continue end
  local entries={}
  for _,k in tab.parts do
   if k~="face" and not Looks[m.sex].parts[k]then continue end
   table.insert(keys,k)
   table.insert(entries,{id=k,label=m.words[k],sheet=sheets[k],price=m.prices and (m.prices[k] or 0) or nil,
    focus=Pieces.low[k] and "body" or nil,side=Pieces.side[k],none=Pieces.optional(k),kind=Pieces.kind[k] or "tiles"})
  end
  if #entries>0 then
   table.insert(result,{parts=entries,id=tab.id,icon=tab.icon,label=m.words[tab.id],focus=tab.focus,short=tab.short,light=tab.light})
  end
 end
 return result,keys
end
local function dismiss(saved)
 if not active then return end
 active=nil
 visible(false)
 SendNUIMessage({action="close"})
 SetNuiFocus(false,false)
 SetNuiPersistent(false)
 if not saved then camera.clear(300)release()end
end
local function open(m)
 dismiss(false)
 local pos,heading=location()
 if not pos then return end
 wearing=nil
 active={sex=m.sex,look=m.look,original=table.clone(m.look),pos=pos,origin=heading,heading=heading,scale=1,view="face"}
 visible(true)
 ped.hide(true)
 position(active)
 SetNuiPersistent(true)
 local categories,keys=tabs(m)
 for _,chunk in Pieces.stock(m.sex,keys,m.drop)do SendNUIMessage({action="stock",parts=chunk})end
 SendNUIMessage({action="open",name=m.name,look=m.look,theme=m.theme,catalogue=categories,
  strings=m.words.page,pay=m.prices and m.words.pay or nil,ready=m.ready,leave=m.leave})
 SetNuiFocus(true,true)
 preview()
end
local function receive(event,handler)LM.network.listen("leonidamp_character:"..event,handler)end
receive("open",function(m)
 if enabled and type(m)=="table" and Looks[m.sex] then LM.events.thread(open,m)end
end)
receive("note",function(text)
 if active and type(text)=="string" then SendNUIMessage({action="note",text=text})end
end)
receive("close",function(sex,look)
 dismiss(sex~=nil and look~=nil)
 if sex and look then apply(sex,look)elseif not sex then wearing=nil end
end)
receive("wear",function(sex,look)
 if not enabled or active or not Looks[sex] then return end
 if placed then placed=false wearing={}else apply(sex,look)end
end)
local function align(s,side)
 if (s.side or 0)==side then return end
 s.side=side
 s.heading=(s.origin+side)%360
 if s.preview then pose(s)end
end
local handlers={}
function handlers.change(s,data)
 s.look=Pieces.checked(s.sex,data.look,nil,data.part)
 if type(data.look)=="table" and (data.look.jacket~=s.look.jacket or data.look.dress~=s.look.dress)then
  SendNUIMessage({action="look",look=s.look})
 end
 local hash=type(data.part)=="string" and s.look[data.part]
 local side=hash and Pieces.sideOf(s.sex,data.part,hash)
 if side then align(s,side)end
 preview()
end
function handlers.before(s,data)s.compare=data.on==true preview()end
function handlers.turn(s,data)
 s.heading=(s.heading+(tonumber(data.by) or 0))%360
 if s.preview then pose(s)end
end
function handlers.zoom(s,data)
 s.scale=math.clamp(s.scale*(tonumber(data.by)==1 and 1.12 or .89),.5,1.4)
 position(s)
end
function handlers.focus(s,data)
 s.view=data.on=="body" and "body" or "face"
 s.light=data.light==true
 s.scale=1
 align(s,tonumber(data.side) or 0)
 position(s)
 preview()
end
function handlers.leave()LM.network.send("leonidamp_character:leave")end
function handlers.done(s,data)LM.network.send("leonidamp_character:done",Pieces.checked(s.sex,data.look))end
if enabled then
 for name,handler in handlers do
  RegisterNUICallback(name,function(payload,reply)
   reply("ok")
   if active and type(payload)=="table" then handler(active,payload)end
  end)
 end
end
LM.lifecycle.every(300,function()
 if not active then return end
 visible(true)
 local pos=location()
 if not pos then return end
 local old=active.pos
 if math.abs(pos.x-old.x)+math.abs(pos.y-old.y)+math.abs(pos.z-old.z)>.12 then
  active.pos=pos
  position(active)
  active.drawn=nil
  preview()
 end
end)
LM.lifecycle.every(1000,function()
 if active and not IsNuiFocused() and not (supports(input,"overlay_busy") and input.overlay_busy())then SetNuiFocus(true,true)end
end)
local function hello()LM.network.send("leonidamp_character:hello",enabled)end
LM.lifecycle.listen("resource_started",function()LM.events.thread(function()LM.events.wait(1500)hello()end)end)
LM.lifecycle.listen("resource_stopping",function()dismiss(false)end)
LM.network.listen("leonidamp:client:placed",function(done)
 placed=done==true
 LM.events.thread(function()
  local n=120
  while n>0 and teleport.busy()do n-=1 LM.events.wait(250)end
  if LM.sdk.player then hello()end
 end)
end)
