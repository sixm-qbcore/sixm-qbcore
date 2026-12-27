local tr=Jobs.say
local jobs={}
for _,bin in Config.armouries do
 if type(bin.job)=="string" and not table.find(jobs,bin.job)then table.insert(jobs,bin.job)end
end
-- What each character was handed, in our own database: leaving, a restart or another job don't start it again.
local handed={} -- citizen id -> item -> {since, count}
local loaded=false
local function failed(err)
 if err then print("armoury: database: "..tostring(err))return true end
 return false
end
local function sql(run,statement,values)
 local result,err=LM.events.await(function(done)run(statement,values,done)end)
 failed(err)
 return result
end
local function limitOf(bin)
 local rule=bin.limit
 if rule==nil then -- a config from before the limit
  local job=LM.sdk.shared.jobs[bin.job]
  rule=job and job.type=="law" and {hours=12,times=3}
 end
 if type(rule)~="table"then return nil end
 local seconds,times=(tonumber(rule.hours) or 12)*3600,tonumber(rule.times) or 3
 if seconds>0 and times>0 then return seconds,times end
 return nil
end
db.run("CREATE TABLE IF NOT EXISTS jobs_armoury(citizen TEXT NOT NULL, item TEXT NOT NULL, since_at BIGINT NOT NULL, amount BIGINT NOT NULL, PRIMARY KEY(citizen,item))",{},function(_,err)
 if failed(err)then return end
 local longest=0
 for _,bin in Config.armouries do longest=math.max(longest,(limitOf(bin)) or 0)end
 db.run("DELETE FROM jobs_armoury WHERE since_at < ?",{os.time()-math.ceil(longest)},function(_,err)failed(err)end)
 db.all("SELECT citizen, item, since_at, amount FROM jobs_armoury",{},function(rows,err)
  if failed(err)then return end
  for _,row in rows or {}do
   handed[row.citizen]=handed[row.citizen] or {}
   handed[row.citizen][row.item]={since=tonumber(row.since_at),count=tonumber(row.amount)}
  end
  loaded=true
 end)
end)
-- Whether that period still runs. One that begins in the future (the server's clock was put back) is over.
local function running(had,seconds)
 local age=os.time()-had.since
 return age<seconds and age>-60
end
-- Seconds until they may have more of it; 0: now.
local function remaining(p,bin,item)
 local seconds,times=limitOf(bin)
 local had=seconds and (handed[p.citizenid] or {})[item.name]
 if not had or not running(had,seconds)then return 0 end
 local left=math.ceil(had.since+seconds-os.time())
 return had.count+(item.count or 1)>(tonumber(item.limit) or item.max*times) and math.max(1,left) or 0
end
local function usedUp(seconds)
 local minutes=math.ceil(seconds/60)
 return tr("armouryUsed",{hours=minutes//60,minutes=minutes%60})
end
-- Waits. Counted before it is handed out: a crash in between costs them one, and never gives one more.
local function tally(p,bin,item,qty)
 local seconds=limitOf(bin)
 if not seconds then return end
 local mine=handed[p.citizenid] or {}
 handed[p.citizenid]=mine
 local had=mine[item.name]
 if not had or not running(had,seconds)then
  had={since=os.time(),count=0}
  mine[item.name]=had
 end
 had.count=math.max(0,had.count+qty)
 sql(db.run,"INSERT INTO jobs_armoury(citizen,item,since_at,amount) VALUES(?,?,?,?) ON CONFLICT(citizen,item) DO UPDATE SET since_at=excluded.since_at, amount=excluded.amount",
  {p.citizenid,item.name,had.since,had.count})
end
-- The list of an armoury with the rounds for its weapons: leonidamp_arsenal knows which go in which.
local function contents(bin)
 local list={}
 for _,item in bin.items do
  table.insert(list,item)
  local rule=item.rounds
  if rule==nil then rule={count=30,max=90}end -- a config from before the rounds
  if type(rule)~="table"then continue end
  local ok,ammo=pcall(call,"leonidamp_arsenal","ammoFor",item.name)
  if not ok or type(ammo)~="table"then continue end
  local able,usable=pcall(call,"leonidamp_arsenal","supported",ammo.item)
  if able and usable==true then
   table.insert(list,{name=ammo.item,grade=item.grade,requires=item.requires,count=tonumber(rule.count) or 30,max=tonumber(rule.max) or 90})
  end
 end
 return list
end
local function authorized(p,site,bin)
 if not Jobs.here(p)then return false end
 local errorKey
 if p.job.name~=bin.job then errorKey="notYourJob"
 elseif not p.job.onDuty then errorKey="offDuty"
 elseif p.metadata.cuffed or p.metadata.isDead then errorKey="unable"
 elseif not p:isNear(site,math.max(5,3+(tonumber(site.data.radius) or 0)))then errorKey="walkedAway"end
 if errorKey then p:notify(tr(errorKey),"error")return false end
 local why=Jobs.missing(p,bin,site.data)
 if why then p:notify(why,"error")end
 return not why
end
local function distribute(p,site,bin,item)
 local qty=item.count or 1
 if p.job.grade.level<item.grade then return p:notify(tr("lowGrade"),"error")end
 if p:itemCount(item.name)+qty>item.max then return p:notify(tr("carryEnough"),"warning")end
 local why=LM.discord.missing(p,item.requires)
 if why then return p:notify(why,"error")end
 local wait=remaining(p,bin,item)
 if wait>0 then return p:notify(usedUp(wait),"warning")end
 if not loaded or not LM.events.cooldown(p.source,"armoury",1)then return p:notify(tr("slowDown"),"warning")end
 tally(p,bin,item,qty)
 -- The database took its time: once more, and their share is as it was if they may not.
 if not authorized(p,site,bin)then return tally(p,bin,item,-qty)end
 why=LM.discord.missing(p,item.requires)
 if why then
  p:notify(why,"error")
  return tally(p,bin,item,-qty)
 end
 local ok,err=p:addItem(item.name,qty)
 if not ok then
  if err~="timeout"then tally(p,bin,item,-qty)end -- after a timeout they may have it
  return p:notify(Jobs.why(err),"error")
 end
 print("armoury: "..p.fullname.." "..p.citizenid.." ("..p.job.name..") took "..qty.." x "..item.name)
 p:notify(tr("took",{item=Jobs.item(item.name),count=qty}),"success")
end
LM.registry.registerPlaceType("armoury",{jobs=jobs,radius=2,label=function()return tr("armoury")end,
 prompt=function()return tr("armouryPrompt")end,fields={job="only people with this job see it",stock="which list of config.luau it hands out (else the one of the player's job)"}},
 function(p,site)
  local bin=Config.armouries[site.data.stock or p.job.name]
  if not bin then return p:notify(tr("armouryEmpty"),"warning")end
  local role=LM.sdk.shared.jobs[bin.job]
  while authorized(p,site,bin)do
   local rows={}
   for _,item in contents(bin)do
    if not LM.sdk.shared.items[item.name]then continue end
    local qty=p:itemCount(item.name)
    local low=p.job.grade.level<item.grade
    local rank=role and role.grades[1+item.grade]
    local why=not low and LM.discord.missing(p,item.requires) or nil
    local wait=(low or why) and 0 or remaining(p,bin,item)
    table.insert(rows,{value=item,label=Jobs.item(item.name),right=qty.." / "..item.max,
     description=low and tr("fromGrade",{grade=rank and rank.label or item.grade}) or why or wait>0 and usedUp(wait) or nil,disabled=low or why~=nil or wait>0 or qty+(item.count or 1)>item.max})
   end
   local choice=p:menu({items=rows,title=site.label,subtitle=tr("armouryHelp")})
   if not choice or not authorized(p,site,bin)then return end
   distribute(p,site,bin,choice)
  end
 end)
