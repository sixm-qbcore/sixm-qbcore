local cfg=Config
local tr=LM.messages(function()return cfg.text[LM.locale(cfg.locale)]end,cfg.text.en)
local catalog,deadline={},{}
for _,spec in cfg.jobs do catalog[spec.name]=spec end
local function fetch()
 local records=store.get("jobcenter")
 if records==nil then return {companies={},applications={}} end
 assert(type(records)=="table" and type(records.companies)=="table" and type(records.applications)=="table","Invalid jobcenter records. Restore the store before starting.")
 return records
end
local book=fetch()
local function commit()
 local success,message=pcall(store.set,"jobcenter",book)
 if not success then
  book=fetch()
  print("jobcenter store: "..tostring(message))
 end
 return success
end
do
 local companies=book.companies
 local old=companies.dealer~=nil
 if old then
  assert(companies.cardealer==nil,"Conflicting dealer company records in jobcenter")
  companies.cardealer=companies.dealer
  companies.dealer=nil
 end
 local owners={}
 for _,row in book.applications do
  if row.job=="dealer" then old=true row.job="cardealer" end
  if row.job=="cardealer" then owners[row.citizenid]=(owners[row.citizenid] or 0)+1 end
 end
 if old then
  for _,count in owners do assert(count==1,"Conflicting dealer applications in jobcenter")end
  assert(commit(),"Job center migration could not be saved")
 end
end
local function lookup(job)return LM.sdk.shared.jobs[job]end
local function cutoff()return os.time()-86400*cfg.days end
local function sweep()
 for key,expiry in deadline do if now()>=expiry then deadline[key]=nil end end
 local rows=book.applications
 local total=#rows
 local limit=cutoff()
 for i=total,1,-1 do
  if rows[i].at<limit or not lookup(rows[i].job) then table.remove(rows,i)end
 end
 if total~=#rows then commit()end
end
LM.events.on("ready",sweep)
LM.lifecycle.every(3600000,function()if LM.sdk.isReady then sweep()end end)
local function find(p,j)
 for _,a in book.applications do
  if a.citizenid==p.citizenid and a.job==j then return a end
 end
end
local function erase(a)
 local pos=table.find(book.applications,a)
 if not pos then return false end
 table.remove(book.applications,pos)
 return commit()
end
local function fail(p)return p:notify(tr("failed"),"error")end
local function current(p)return p.source and LM.players.getPlayer(p.source)==p end
local function manager(p,j)return current(p) and p.job.name==j and p.job.grade.isBoss==true end
local function present(p,site)
 if not current(p) then return false end
 local u=player(p.source)
 if u and u.pos and u.zone==0 and not p.metadata.isDead and not p.metadata.cuffed then
  if not site or p:isNear(site,math.max(cfg.reach,3+(tonumber(site.data.radius) or 0))) then return LM.discord.at(p,site) end
 end
 p:notify(tr("walkedAway"),"warning")
 return false
end
local function info(j)
 local custom=book.companies[j]
 if custom and custom.line and custom.line~="" then return custom.line end
 local value=catalog[j] and catalog[j].about
 if type(value)=="table" then return value[LM.locale(cfg.locale)] or value.en end
 return value
end
local function entry(j)
 local level=catalog[j] and catalog[j].grade or 0
 local def=lookup(j)
 local grade=def and def.grades[1+level]
 if grade and not grade.isBoss then return grade,level end
end
local function mode(j,owners)
 if not owners then return nil end
 if not owners[j] then return catalog[j].open and "public" or "noBoss" end
 local settings=book.companies[j]
 return settings and settings.hiring==false and "closed" or "hiring"
end
local function status(j)return mode(j,LM.sdk.call("jobcenter.bosses"))end
local function wage(j)
 local grade=entry(j)
 return grade and LM.currency(grade.salary or 0) or nil
end
local function prompt(p,j,application)
 local field={name="text",type="text",max=cfg.length,label=tr(application and "apply" or "line")}
 local dialog={fields={field},title=field.label}
 if application then
  field.min,field.required=1,true
  dialog.title,dialog.text=lookup(j).label,tr("applyText")
 else field.default=info(j)end
 return p:input(dialog)
end
local function sanitize(p,value)
 local n=#value<=4*cfg.length and utf8.len(value)
 if n and n<=cfg.length then return LM.lib.trim((value:gsub("%c"," ")))end
 p:notify(tr("tooLong",{max=cfg.length}),"error")
end
-- The words for a right from Discord they lack, or nil.
local function barred(p,j)return LM.discord.missing(p,catalog[j] and catalog[j].requires)end
local function submit(p,site,j)
 local form=prompt(p,j,true)
 if not form or not present(p,site) then return end
 local state=status(j)
 if not present(p,site) or p.job.name==j then return end
 if state~="hiring" then return p:notify(tr(state=="closed" and "closed" or "failed"),"warning") end
 local why=barred(p,j)
 if why then return p:notify(why,"error")end
 local text=sanitize(p,form.text or "")
 if not text or text=="" or find(p,j) then return end
 local own,total=0,0
 for _,row in book.applications do
  if row.job==j then total+=1 end
  if row.citizenid==p.citizenid then own+=1 end
 end
 if own>=cfg.applications then return p:notify(tr("tooMany",{count=own}),"warning")end
 if total>=cfg.perCompany then return p:notify(tr("full"),"warning")end
 table.insert(book.applications,{at=os.time(),text=text,citizenid=p.citizenid,name=p.fullname,job=j})
 if not commit() then return fail(p)end
 p:notify(tr("applied",{job=lookup(j).label}),"success",8000)
 for _,boss in LM.players.getPlayersByJob(j) do
  if boss.job.grade.isBoss then boss:notify(tr("newOne",{name=p.fullname}),"info",8000)end
 end
end
local function cooldown(p)
 local untilTime=deadline[p.citizenid]
 if not untilTime or now()>=untilTime then return false end
 p:notify(tr("slowDown",{minutes=math.ceil((untilTime-now())/60)}),"warning")
 return true
end
local function update(p,site,j,level)
 return LM.sdk.call("jobcenter.change",p.source,p.citizenid,p.job.name,site.id,j,level,cfg.reach)
end
local function hire(p,site,j,offer)
 local previous=p.job.name
 local grade,level=entry(j)
 if not grade then return fail(p)end
 if cooldown(p) then return end
 if previous~=cfg.jobless.name and not p:confirm(tr("take"),tr("takeConfirm",{job=p.job.label})) then return end
 if offer then
  if not offer.accepted or offer.at<cutoff() or find(p,j)~=offer then return end
 elseif status(j)~="public" then return end
 if not present(p,site) or previous~=p.job.name or cooldown(p) then return end
 local why=barred(p,j)
 if why then return p:notify(why,"error")end
 local id=p.citizenid
 local prior=deadline[id]
 deadline[id]=now()+cfg.pause
 if not update(p,site,j,level) then deadline[id]=prior return fail(p)end
 local row=find(p,j)
 if row then erase(row)end
 p:notify(tr("taken",{job=lookup(j).label}),"success",8000)
end
local function button(action,icon,label)
 return {value=action,icon=icon,label=label or tr(action)}
end
local function details(p,site,j)
 local state=status(j)
 if not state then return fail(p)end
 local item,summary,pay=find(p,j),info(j),wage(j)
 local rows={}
 if summary then table.insert(rows,{label=summary,disabled=true})end
 local mine=p.job.name==j
 local option
 if mine then option={label=tr("mine"),icon="check",disabled=true}
 elseif state=="public" then option=button("take","check")
 elseif item and item.accepted then option=button("accepted","check")
 elseif item then option={label=tr("waiting"),disabled=true,icon="clock"}
 elseif state=="hiring" then option=button("apply","send")
 else option={label=tr(state),disabled=true}end
 if option.value then
  option.description=barred(p,j)
  option.disabled=option.description~=nil or nil
 end
 table.insert(rows,option)
 if item and not mine then table.insert(rows,button("withdraw","cross"))end
 local name=lookup(j).label
 local selected=p:menu({items=rows,title=name,subtitle=pay and tr("pay",{amount=pay}) or nil})
 if not selected or not present(p,site) or p.job.name==j then return end
 if selected=="take" then hire(p,site,j,nil)
 elseif selected=="accepted" and item then hire(p,site,j,item)
 elseif selected=="apply" then submit(p,site,j)
 elseif selected=="withdraw" and item and erase(item) then p:notify(tr("withdrawn",{job=name}))end
end
-- The boss's answer. True, or nil, why and how to say it.
local function decide(p,j,a,accepted)
 if not manager(p,j) then return nil,"notBoss","error" end
 if not table.find(book.applications,a) or a.job~=j then return nil,"gone","warning" end
 if accepted then
  if a.accepted or not entry(j) then return nil,"gone","warning" end
  a.at,a.accepted=os.time(),true
  if not commit() then return nil,"failed","error" end
 elseif not erase(a) then return nil,"failed","error" end
 local title=lookup(j).label
 local candidate=LM.players.getPlayerByCitizenId(a.citizenid)
 if candidate then candidate:notify(tr(accepted and "acceptedNews" or "refusedNews",{job=title}),"info",10000)end
 pcall(call,"leonidamp_phone","notify",a.citizenid,{app="jobs",title=title,text=tr(accepted and "acceptedNews" or "refusedNews",{job=title}),params={tab="find"}})
 return true
end
local function review(p,j,a)
 local rank=entry(j)
 local rows={{label=a.text,disabled=true}}
 if a.accepted then table.insert(rows,{label=tr("offered"),disabled=true,icon="clock"})
 elseif rank then table.insert(rows,button("accept","check",tr("accept",{grade=rank.label})))end
 table.insert(rows,button("refuse","cross"))
 local title=lookup(j).label
 local choice=p:menu({title=a.name,subtitle=title,items=rows})
 if not choice then return end
 local accepted=choice=="accept"
 local ok,key,kind=decide(p,j,a,accepted)
 if not ok then return p:notify(tr(key),kind)end
 if accepted then p:notify(tr("hired",{name=a.name}),"success",8000)
 else p:notify(tr("refused",{name=a.name}))end
end
-- newLine: what people read, or nil: hiring on or off.
local function settle(j,newLine)
 local settings=book.companies[j] or {}
 if newLine then settings.line=newLine else settings.hiring=settings.hiring==false end
 book.companies[j]=settings
 return commit()
end
local function manage(p)
 local j=p.job.name
 while manager(p,j) do
  local closed=(book.companies[j] or {}).hiring==false
  local rows={button("hiring",closed and "cross" or "check",tr(closed and "notHiring" or "hiring")),button("line","send")}
  rows[2].description=info(j)
  for _,row in book.applications do
   if row.job==j then table.insert(rows,{value=row,label=row.name,description=row.text,icon="person",right=row.accepted and tr("offered") or nil})end
  end
  local sub=#rows==2 and tr("none") or tr("applicants")..": "..(#rows-2)
  local action=p:menu({items=rows,title=tr("company",{job=lookup(j).label}),subtitle=sub})
  if not action or not manager(p,j) then return end
  if type(action)=="table" then review(p,j,action) continue end
  local newLine
  if action=="line" then
   local form=prompt(p,j,false)
   if not form or not manager(p,j) then continue end
   newLine=sanitize(p,form.text or "")
   if not newLine then continue end
  end
  if not settle(j,newLine) then return fail(p)end
  if newLine then p:notify(tr("lineSaved"),"success")end
 end
end
local function directory(p,owners)
 local rows,groups={},{public={},private={}}
 for _,line in cfg.jobs do
  local j=line.name
  if not lookup(j) then continue end
  local row={label=lookup(j).label,description=info(j),right=wage(j)}
  if not p then row.icon="work" table.insert(rows,row) continue end
  row.value=j
  local a=find(p,j)
  if a then
   row.right=tr(a.accepted and "accepted" or "waiting")
   if a.accepted then row.icon="check" end
  end
  if p.job.name==j then row.right=tr("mine")end
  table.insert(mode(j,owners)=="public" and groups.public or groups.private,row)
 end
 if not p then return rows end
 for _,key in {"public","private"} do
  if #groups[key]>0 then
   table.insert(rows,{label=tr(key),disabled=true})
   for _,row in groups[key] do table.insert(rows,row)end
  end
 end
 if p.job.grade.isBoss then table.insert(rows,button("company","person",tr("company",{job=p.job.label})))end
 if p.job.name~=cfg.jobless.name then table.insert(rows,button("resign","cross"))end
 return rows
end
if type(provide)=="function" then provide("phoneDirectory",function()return directory(nil,nil)end)end
LM.registry.registerPlaceType("jobcenter",{
 group="jobcenter",radius=2,need=true,label=function()return tr("center")end,prompt=function()return tr("centerPrompt")end
},function(p,site)
 while present(p,site) do
  local owners=LM.sdk.call("jobcenter.bosses")
  if not owners then return fail(p)end
  if not present(p,site) then return end
  local key=p:menu({items=directory(p,owners),title=tr("center"),subtitle=tr("now",{job=p.job.label})})
  if not key or not present(p,site) then return end
  if key=="company" then manage(p)
  elseif key=="resign" then
   local old=p.job.name
   if p:confirm(tr("resign"),tr("resignConfirm",{job=p.job.label})) and present(p,site) and p.job.name==old then
    if update(p,site,cfg.jobless.name,cfg.jobless.grade) then p:notify(tr("resigned"),"success") else fail(p)end
   end
  elseif catalog[key] then details(p,site,key)end
 end
end)
if cfg.command then
 LM.events.registerCommand(cfg.command,{playersOnly=true,help=function()return tr("commandHelp")end},function(ctx)
  if ctx.player.job.grade.isBoss then manage(ctx.player)else ctx.player:notify(tr("notBoss"),"error")end
 end)
end
LM.events.on("playerLoaded",function(p)
 local n=0
 for _,a in book.applications do
  if a.accepted and a.citizenid==p.citizenid and lookup(a.job) then
   p:notify(tr("acceptedNews",{job=lookup(a.job).label}),"info",10000)
  elseif not a.accepted and a.job==p.job.name then n+=1 end
 end
 if p.job.grade.isBoss and n>0 then p:notify(tr("pending",{command=cfg.command or "",count=n}),"info",10000)end
end)

-- What leonidamp_phone asks for somebody with a phone in hand: call("leonidamp_jobcenter","phoneAsk",source,citizenid,what,args,ticket).
-- True: it is being done, and the event leonidamp:phone:answer(ticket,{value} or {why,words}) follows: an export may not wait. The same functions as the menus use.
local asks={}
-- Taking a job, applying and resigning stay in person, at a job center.
function asks.jobs(p)
 local owners=LM.sdk.call("jobcenter.bosses")
 if not owners then return nil,"other",tr("failed")end
 local list={}
 for _,line in cfg.jobs do
  local def=lookup(line.name)
  if not def then continue end
  local grade=entry(line.name)
  local a=find(p,line.name)
  table.insert(list,{id=line.name,label=def.label,about=info(line.name),pay=grade and (grade.salary or 0) or nil,state=mode(line.name,owners),
   mine=p.job.name==line.name,asked=a and (a.accepted and "accepted" or "waiting") or nil})
 end
 return {list=list,most=cfg.applications}
end
-- Only for a boss, and only where the command is open to them as well.
local function boss(p)return cfg.command~=nil and manager(p,p.job.name) end
function asks.company(p)
 if not boss(p) then return nil,"notBoss",tr("notBoss")end
 local j=p.job.name
 local grade=entry(j)
 local list={}
 for _,a in book.applications do
  if a.job==j then table.insert(list,{id=a.citizenid,name=a.name,text=a.text,at=a.at,accepted=a.accepted==true})end
 end
 return {label=lookup(j).label,hiring=(book.companies[j] or {}).hiring~=false,line=info(j),length=cfg.length,grade=grade and grade.label or nil,list=list}
end
-- args {id = whose, yes}
function asks.answer(p,args)
 if not boss(p) then return nil,"notBoss",tr("notBoss")end
 for _,a in book.applications do
  if a.citizenid==args.id and a.job==p.job.name then
   local ok,key=decide(p,p.job.name,a,args.yes==true)
   if not ok then return nil,key,tr(key)end
   return true
  end
 end
 return nil,"gone",tr("gone")
end
-- args {hiring} or {line}
function asks.set(p,args)
 if not boss(p) then return nil,"notBoss",tr("notBoss")end
 local j,line=p.job.name,nil
 if type(args.line)=="string" then
  line=args.line
  if #line>4*cfg.length or (utf8.len(line) or math.huge)>cfg.length then return nil,"tooLong",tr("tooLong",{max=cfg.length})end
  line=LM.lib.trim((line:gsub("%c"," ")))
 elseif type(args.hiring)~="boolean" then return nil,"invalid"
 elseif args.hiring==((book.companies[j] or {}).hiring~=false) then return true end
 if not settle(j,line) then return nil,"failed",tr("failed")end
 return true
end
provide("phoneAsk",function(source,citizenid,what,args,ticket)
 local p=LM.players.getPlayer(source)
 local fn=type(what)=="string" and asks[what]
 if not p or p.citizenid~=citizenid or not fn or type(args)~="table" or type(ticket)~="string" then return nil end
 LM.events.thread(function()
  local ok,value,why,words=pcall(fn,p,args)
  if not ok then print("error: phoneAsk "..what..": "..tostring(value)) value,why,words=nil,"other",nil end
  emit("leonidamp:phone:answer",ticket,{value=value,why=why,words=words})
 end)
 return true
end)
