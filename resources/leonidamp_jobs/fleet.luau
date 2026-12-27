local cfg=Config.fleet or {}
local tr=Jobs.say
local rosters=cfg.jobs or {}
local allowed,issued={},{}
local models
for id in rosters do table.insert(allowed,id)end
local function resolve(name)
 if not models and type(call)=="function"then
  local result=LM.core.vehicleModels()
  if type(result)=="table" and next(result)then models=result end
 end
 return models and models[name]
end
local function grant(object,id,job)
 if type(call)=="function" then call("leonidamp_keys","fleet",object,id,job)end
end
local function recall(id,v,reason)
 local list=issued[id]
 local pos=list and table.find(list,v)
 if not pos then return false end
 table.remove(list,pos)
 if #list==0 then issued[id]=nil end
 pcall(remove_object,v.object)
 grant(v.object,nil,nil)
 print("[fleet] "..id.." "..v.name.." (object "..v.object..") back: "..reason)
 return true
end
local function revokeAll(id,why)
 for _,v in table.clone(issued[id] or {})do recall(id,v,why)end
end
local function spawn(p,site,item)
 local model=resolve(item.name)
 if not model then return end
 local id,job=p.citizenid,p.job.name
 local function full()
  if #(issued[id] or {})<(cfg.most or 1)then return false end
  p:notify(tr("fleetMost"),"error")
  return true
 end
 if full()then return end
 local opts={handoff=true}
 if type(item.version)=="string" then opts.version=item.version end
 for _,point in LM.registry.getPlaces("vehiclespawn") or {}do
  if point.name~=site.name then continue end
  opts.at={point.x,point.y,point.z}
  opts.heading=tonumber(point.data.heading) or tonumber(point.heading) or 0
  break
 end
 if not Jobs.here(p) or p.job.name~=job or not p.job.onDuty or p.metadata.isDead or p.metadata.cuffed then return end
 if p.job.grade.level<(tonumber(item.grade) or 0) or not p:isNear(site,6) or full() then return end
 local why=Jobs.missing(p,item,site.data)
 if why then return p:notify(why,"error")end
 local ok,object=pcall(spawn_car,p.source,model.model,opts)
 if not ok or not object then return p:notify(tr("fleetNoRoom"),"error")end
 local lease={name=item.name,label=model.label or item.name,object=object,job=job,source=p.source,updated=now()}
 issued[id]=issued[id] or {}
 table.insert(issued[id],lease)
 grant(object,id,job)
 print("[fleet] "..id.." "..p.fullname.." took "..item.name.." (object "..object..") for "..job)
 p:notify(tr("fleetOut",{label=lease.label}),"success",7000)
end
local function counter(p,site)
 while p.source do
  local job=p.job
  local list=rosters[job.name]
  if not list or #list==0 or site.data.job and site.data.job~=job.name then return p:notify(tr("fleetNone"),"error")end
  if not job.onDuty then return p:notify(tr("fleetDuty"),"error")end
  local returns=table.clone(issued[p.citizenid] or {})
  local rows={}
  for i,vehicle in returns do rows[i]={value=-i,label=tr("fleetBack")..": "..vehicle.label,icon="car"}end
  for i,item in list do
   local model=resolve(item.name)
   if not model then continue end
   local rank=tonumber(item.grade) or 0
   local low=rank>job.grade.level
   local why=not low and Jobs.missing(p,item) or nil
   table.insert(rows,{label=model.label or item.name,value=i,description=why,disabled=low or why~=nil,right=low and tr("fromGrade",{grade=rank}) or nil})
  end
  if #rows==0 then return p:notify(tr("fleetNone"),"error")end
  local selection=p:menu({title=site.label,items=rows,subtitle=tr("fleetHelp")})
  if type(selection)~="number" or not Jobs.here(p) or not p:isNear(site,6)then return end
  if p.metadata.isDead or p.metadata.cuffed then return p:notify(tr("unable"),"error")end
  if not p.job.onDuty or rosters[p.job.name]~=list then return p:notify(tr("fleetDuty"),"error")end
  if selection>=0 then
   local entry=list[selection]
   if entry and p.job.grade.level>=(tonumber(entry.grade) or 0)then spawn(p,site,entry)end
   return
  end
  local lease=returns[-selection]
  if lease and recall(p.citizenid,lease,"brought back")then p:notify(tr("fleetGone"),"success")end
 end
end
LM.registry.registerPlaceType("fleet",{label=function()return tr("fleet")end,prompt=function()return tr("fleetPrompt")end,
 jobs=allowed,next="vehiclespawn",radius=3,icon="blip_garage",colour="blue",fields={job="only for people with this job"}},counter)
LM.lifecycle.every(2000,function()
 if not next(issued)then return end
 local occupied={}
 for _,p in LM.players.getPlayers()do
  local actor=p.source and player(p.source)
  if actor and type(actor.car)=="table" and actor.car.object then occupied[actor.car.object]=true end
 end
 for id,list in issued do
  for _,v in table.clone(list)do
   local p=LM.players.getPlayer(v.source)
   if type(car_model)=="function" and not car_model(v.object)then recall(id,v,"vehicle gone")
   elseif not p or p.citizenid~=id then recall(id,v,"they left")
   elseif p.job.name~=v.job or not p.job.onDuty then recall(id,v,"off duty")p:notify(tr("fleetGone"),"info")
   elseif occupied[v.object]then v.updated=now()
   elseif now()-v.updated>=(tonumber(cfg.alone) or 600)then recall(id,v,"left alone")p:notify(tr("fleetGone"),"info")end
  end
 end
end)
LM.events.on("playerUnloaded",function(p)revokeAll(p.citizenid,"they left")end)
LM.lifecycle.listen("other_resource_started",function(id)
 if id=="leonidamp_core"then models=nil end
 if id=="leonidamp_keys"then
  for owner,list in issued do for _,v in list do grant(v.object,owner,v.job)end end
 end
end)
LM.lifecycle.listen("resource_stopping",function()
 for id in table.clone(issued)do revokeAll(id,"resource stopped")end
end)
