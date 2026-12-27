local tr=Jobs.say
local function permitted(p,t,rule,remote,free)
 if p==t then p:notify(tr("notYourself"),"error")return false end
 if remote then return Jobs.can(p,"law",rule.grade)end
 return Jobs.can(p,"law",rule.grade,t,free)
end
local function cuffs(p,t,enable)
 local cfg=Config.cuffs
 local info={name=t.fullname}
 local function check()
  if not permitted(p,t,cfg,nil,not enable)then return false end
  local state=t.metadata.cuffed
  if enable and state==true or not enable and not state then
   p:notify(tr(enable and "alreadyCuffed" or "notCuffed",info),"warning")
  elseif enable and not p:hasItem(cfg.item)then
   p:notify(tr("needItem",{items=Jobs.item(cfg.item)}),"error")
  else return true end
  return false
 end
 if not check()then return end
 Jobs.lock(p,t,"cuffs",function()
  if not Jobs.progress(p,t,enable and "cuffing" or "uncuffing",cfg.ms) or not check()then return end
  local notice=enable and "youCuffed" or t.metadata.cuffed=="rope" and "youUntied" or "youUncuffed"
  local saved,err=t:setMeta("cuffed",enable)
  if not saved then return p:notify(Jobs.why(err),"error")end
  p:notify(tr(enable and "cuffed" or "uncuffed",info),"success")
  t:notify(tr(notice,{name=p.fullname}),enable and "warning" or "info")
 end)
end
Jobs.command("cuff","helpCuff",function(p,t)cuffs(p,t,true)end)
-- Staff take handcuffs or a rope off anyone, from anywhere: for someone stuck in them.
local function release(p,t)
 local info={name=t.fullname}
 if not t.metadata.cuffed then return p:notify(tr("notCuffed",info),"warning")end
 local saved,err=t:setMeta("cuffed",false)
 if not saved then return p:notify(Jobs.why(err),"error")end
 print("staff: "..p.fullname.." "..p.citizenid.." freed "..t.fullname.." "..t.citizenid)
 p:notify(tr("uncuffed",info),"success")
 if t~=p then t:notify(tr("youUncuffed",{name=p.fullname}),"info")end
end
Jobs.command("uncuff","helpUncuff",function(p,t)
 if not (p.job.type=="law" and p.job.onDuty) and p:can("command.uncuff")then return release(p,t)end
 cuffs(p,t,false)
end)
-- Left in handcuffs with no police around: nobody stays in them for ever. A rope can be cut, so it isn't meant.
local alone={} -- citizen id -> since when
LM.lifecycle.every(5000,function()
 local rule=Config.cuffs.alone
 if rule==nil then rule={minutes=10,metres=60}end
 local wait=type(rule)=="table" and (tonumber(rule.minutes) or 0)*60 or 0
 local still={}
 if wait>0 then
  for _,t in LM.players.getPlayers()do
   if t.metadata.cuffed~=true then continue end
   local guarded=false
   for _,other in LM.players.nearbyPlayers(t.source,tonumber(rule.metres) or 60)do
    if other.job.type=="law" and other.job.onDuty then guarded=true break end
   end
   if guarded then continue end
   local since=alone[t.citizenid] or now()
   if now()-since<wait then still[t.citizenid]=since
   else
    LM.events.thread(function()
     if t:setMeta("cuffed",false)then t:notify(tr("cuffsLoose"),"info")end
    end)
   end
  end
 end
 alone=still
end)
-- Their game may let a cuffed player strike all the same: the server doesn't pass it on.
LM.lifecycle.listen("impact",function(from,hit)
 if type(hit)~="table" then return false end
 if hit.kind=="push" and hit.damage==0 then return end
 local p=LM.players.getPlayer(from)
 if not p or not p.metadata.cuffed then return end
 -- Build 196 labels damage to a shared car as other, even in a collision.
 if hit.weapon==0 and (hit.kind=="vehicle" or hit.kind=="other") then
  local who=player(from)
  if who and type(who.car)=="table" and who.car.driver==true then
   if hit.kind=="vehicle" then return end
   local id=type(hit.target)=="table" and hit.target.object
   local target=type(id)=="number" and object(id)
   if target and target.kind=="vehicle" then return end
  end
 end
 return false
end)
-- leonidamp_backpacks: once the pockets are closed, the bag on their back. The same search, so no new question to them.
local searches={} -- officer's number -> {officer, person}
local function bag(p,t)
 local ok,kind=pcall(call,"leonidamp_backpacks","wearing",t.source)
 return ok and type(kind)=="string"
end
LM.network.listen("leonidamp:inv:close",function(source)
 local s=searches[source]
 searches[source]=nil
 if not s or not Jobs.here(s.officer)then return end
 local till=now()+(tonumber(Config.search.bagSeconds) or 120) -- from here on, however long they looked through the pockets
 LM.events.thread(function()
  local p,t=s.officer,s.person
  local info={name=t.fullname}
  if not Jobs.here(t) or not bag(p,t) or not p:confirm(tr("searchTitle"),tr("searchBag",info))then return end
  if now()>till or not Jobs.here(t) or not permitted(p,t,Config.search)then return end
  local ok,opened=pcall(call,"leonidamp_backpacks","openWorn",p.source,t.source)
  if not ok or opened~=true then p:notify(tr("bagRefused",info),"warning")end
 end)
end)
LM.lifecycle.listen("player_left",function(p)searches[p.id]=nil end)
-- Someone with free hands and on their feet is asked first.
Jobs.command("search","helpSearch",function(p,t)
 local cfg=Config.search
 if not permitted(p,t,cfg)then return end
 local info={name=t.fullname}
 local function free()return cfg.consent~=false and not t.metadata.cuffed and not t.metadata.isDead end
 if free() and not LM.events.cooldown(p.source,"search",cfg.pause or 10)then return p:notify(tr("slowDown"),"warning")end
 -- Asked before anything is held up: somebody who doesn't answer is in nobody's way, and may be cuffed meanwhile.
 local agreed=false
 if free()then
  p:notify(tr("searchAsked",info),"info")
  agreed=t:confirm(tr("searchTitle"),tr("searchText",{name=p.fullname}))
  if not agreed and free()then return p:notify(tr("searchRefused",info),"warning")end
  if not permitted(p,t,cfg)then return end
 end
 Jobs.lock(p,t,"search",function()
  t:notify(tr("youSearched",{name=p.fullname}),"warning")
  if not Jobs.progress(p,t,"searching",cfg.ms) or not permitted(p,t,cfg)then return end
  if not agreed and free()then return p:notify(tr("stopped"),"warning")end
  local right=(Config.requires or {})[p.job.name]
  local ok,err=p:openStash("player:"..t.citizenid,{label=t.fullname,guard=right and {resource="leonidamp_jobs",export="serves"} or nil})
  if not ok then return p:notify(Jobs.why(err),"error")end
  if p.source then searches[p.source]={officer=p,person=t}end
 end)
end)
local function fine(p,t,args)
 local cfg=Config.fine
 local reason=LM.lib.trim(((args.reason or ""):gsub("%c"," ")))
 if (utf8.len(reason) or math.huge)>40 then return p:notify(tr("tooLong",{max=40}),"error")end
 if not permitted(p,t,cfg)then return end
 if not LM.events.cooldown(p.source,"fine",cfg.pause)then return p:notify(tr("slowDown"),"warning")end
 Jobs.lock(p,t,"fine",function()
  local amount=LM.currency(args.amount)
  local info={name=t.fullname,amount=amount}
  local suffix=reason=="" and "" or "Why"
  p:notify(tr("fineAsked",info),"info")
  local prompt=tr("fineText"..suffix,{name=p.fullname,reason=reason,amount=amount})
  if not t:confirm(tr("fineTitle",info),prompt)then return p:notify(tr("fineRefused",info),"warning")end
  if not permitted(p,t,cfg)then return end
  local memo=tr("fineReason"..suffix,{reason=reason})
  local ok,err
  for _,wallet in cfg.accounts do
   ok,err=LM.society.deposit(p.job.name,t,wallet,args.amount,memo)
   if ok or err~="not_enough_money"then break end
  end
  if not ok then return p:notify(Jobs.why(err),"error")end
  p:notify(tr("finePaid",info),"success")
  t:notify(tr("youPaid",{amount=amount}),"info")
 end)
end
Jobs.command("fine","helpFine",fine,{{name="player",type="player"},{type="int",name="amount",min=1,max=Config.fine.max},{type="text",name="reason",optional=true}})
local types={}
for key in Config.licences do table.insert(types,key)end
table.sort(types)
local names=table.concat(types,", ")
Jobs.command("licence","helpLicence",function(p,t,args)
 local key,action=args.type:lower(),args.action:lower()
 if action~="give" and action~="remove"then return p:notify(tr("licenceHow"),"error")end
 local rule=Config.licences[key]
 if not rule then return p:notify(tr("licenceUnknown",{list=names}),"error")end
 if not permitted(p,t,rule,true)then return end
 local data=t:getMeta("licences")
 local updated=type(data)=="table" and table.clone(data) or {}
 local grant=action=="give"
 if (updated[key]==true)==grant then return p:notify(tr("licenceSame"),"warning")end
 updated[key]=grant or nil
 local ok,err=t:setMeta("licences",updated)
 if not ok then return p:notify(Jobs.why(err),"error")end
 local info={name=t.fullname,licence=Jobs.name("licences",key)}
 p:notify(tr(grant and "licenceGiven" or "licenceTaken",info),"success")
 t:notify(tr(grant and "youGotLicence" or "youLostLicence",info),grant and "success" or "warning")
end,{{type="string",name="action",help="give or remove"},{type="player",name="player"},{type="string",name="type",help=names}})
