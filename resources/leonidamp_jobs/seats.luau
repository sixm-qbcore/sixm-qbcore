local cfg=Config.seat
local tr=Jobs.say
local known,escorts,inflight={},{},{}
local serial=0
local function missing(id)return type(car_model)=="function" and car_model(id)==nil end
local function vehicle(p)
 local who=p.source and player(p.source)
 return who and type(who.car)=="table" and who.car.object or nil
end
LM.lifecycle.every(1000,function()
 local seen={}
 for _,actor in players()do
  local id=type(actor.car)=="table" and actor.car.object
  if not id or seen[id] or not actor.pos or missing(id)then continue end
  local prev=known[id]
  known[id]={zone=actor.zone,pos=actor.pos,moving=prev and LM.sdk.distance(actor.pos,prev.pos)>2}
  seen[id]=true
 end
 for id,v in known do
  if not seen[id]then
   if missing(id)then known[id]=nil else v.moving=false end
  end
 end
 for id,entry in table.clone(escorts)do
  local p=LM.players.getPlayerByCitizenId(id)
  if not p or not p.metadata.cuffed then escorts[id]=nil
  elseif vehicle(p)~=entry.vehicle then
   escorts[id]=nil
   entry.actor:notify(tr("gotAway",{name=p.fullname}),"warning",8000)
  end
 end
end)
local function nearest(p)
 local actor=player(p.source)
 local choice=vehicle(p)
 if choice or not actor or not actor.pos then return choice end
 -- Those nobody has sat in since this resource started. One with somebody in it is seen every second above.
 if type(objects)=="function" then
  for _,o in objects()do
   if o.kind=="vehicle" and o.pos and not o.driving and (tonumber(o.riders) or 0)==0 and not known[o.id]then
    known[o.id]={zone=o.zone,pos=o.pos,moving=false}
   end
  end
 end
 local radius=cfg.reach
 for id,v in known do
  if v.zone~=actor.zone or missing(id)then continue end
  local distance=LM.sdk.distance(actor.pos,v.pos)
  if distance<=radius then choice,radius=id,distance end
 end
 return choice
end
LM.network.listen("leonidamp_jobs:seat",function(src,id,err)
 local work=type(id)=="number" and inflight[id]
 if work and work.src==src and type(err)=="string"then work.failure=err:sub(1,80)end
end)
local function move(p,t,object)
 serial+=1
 local id=serial
 local request={src=t.source}
 inflight[id]=request
 local previous=escorts[t.citizenid]
 if object then
  LM.network.send(t.source,"leonidamp_jobs:putIn",id,cfg.seconds,object,Config.seatOrder)
 else
  escorts[t.citizenid]=nil
  LM.network.send(t.source,"leonidamp_jobs:takeOut",id,cfg.seconds)
 end
 local untilTime=now()+cfg.seconds+1
 local function arrived()return t.source~=nil and vehicle(t)==object end
 while not request.failure and now()<untilTime and Jobs.here(t)do
  LM.events.wait(250)
  if arrived()then break end
 end
 inflight[id]=nil
 local success=arrived()
 if object and success and t.metadata.cuffed then escorts[t.citizenid]={vehicle=object,actor=p}
 elseif not object and not success and previous and vehicle(t)==previous.vehicle then escorts[t.citizenid]=previous end
 return success,request.failure
end
local function assist(p,t,enter)
 local role=p.job.type=="medical" and "medical" or "law"
 local object
 local info={name=t.fullname}
 local function warn(key)
  p:notify(tr(key,info),"warning")
  return false
 end
 local function check()
  if p==t then p:notify(tr("notYourself"),"error")return false end
  if not Jobs.can(p,role,cfg.grade,nil,not enter) or not Jobs.here(t)then return false end
  local current=vehicle(t)
  if enter then
   if current then return warn("inVehicle")end
   object=object or nearest(p)
   local car=known[object]
   local pos,actor=p:position(),player(p.source)
   if not car or not actor or not pos or actor.zone~=car.zone or missing(object) or (vehicle(p)~=object and LM.sdk.distance(pos,car.pos)>cfg.reach)then return warn("noVehicle")end
   if car.moving then return warn("vehicleMoves")end
  end
  if not table.find(LM.players.nearbyPlayers(p.source,cfg.reach),t)then p:notify(tr("tooFar"),"error")return false end
  if not enter then
   if not current then return warn("notInVehicle")end
   if known[current] and known[current].moving then return warn("vehicleMoves")end
  elseif LM.sdk.distance(t:position(),known[object].pos)>cfg.reach then return warn("vehicleFar")end
  return t.metadata.cuffed or t.metadata.isDead or role=="medical" or warn("cuffsFirst")
 end
 if not check()then return end
 Jobs.lock(p,t,"seat",function()
  local consent=false
  if not t.metadata.cuffed and not t.metadata.isDead then
   if not LM.events.cooldown(p.source,"seat",5)then return p:notify(tr("slowDown"),"warning")end
   p:notify(tr("seatAsked",info))
   consent=t:confirm(tr(enter and "putInAsk" or "takeOutAsk"),tr("seatAskText",{name=p.fullname}))
   if not consent then return warn("seatRefused")end
   if not check()then return end
  end
  if not Jobs.progress(p,t,enter and "puttingIn" or "takingOut",cfg.ms) or not check()then return end
  if Jobs.letGo then Jobs.letGo(t)end
  if not (consent or t.metadata.isDead or t.metadata.cuffed)then return warn("seatRefused")end
  local ok,err=move(p,t,object)
  if ok then
   p:notify(tr(enter and "putIn" or "takenOut",info),"success")
   t:notify(tr(enter and "youPutIn" or "youTakenOut",{name=p.fullname}))
   if not enter and not vehicle(p) and not t.metadata.isDead then LM.network.send(t.source,"leonidamp_jobs:beside",p.source)end
  elseif Jobs.here(t)then
   local reasons={full="seatFull",missing="seatMissing"}
   p:notify(tr(reasons[err] or "seatFailed",info),"error")
  else p:notify(Jobs.why("offline"),"error")end
 end)
end
Jobs.command("putin","helpPutIn",function(p,t)assist(p,t,true)end)
Jobs.command("takeout","helpTakeOut",function(p,t)assist(p,t,false)end)
