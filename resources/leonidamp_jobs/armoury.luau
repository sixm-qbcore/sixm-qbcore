local tr=Jobs.say
local jobs={}
for _,bin in Config.armouries do
 if type(bin.job)=="string" and not table.find(jobs,bin.job)then table.insert(jobs,bin.job)end
end
local function authorized(p,site,bin)
 if not Jobs.here(p)then return false end
 local errorKey
 if p.job.name~=bin.job then errorKey="notYourJob"
 elseif not p.job.onDuty then errorKey="offDuty"
 elseif p.metadata.cuffed then errorKey="unable"
 elseif not p:isNear(site,math.max(5,3+(tonumber(site.data.radius) or 0)))then errorKey="walkedAway"end
 if errorKey then p:notify(tr(errorKey),"error")end
 return not errorKey
end
local function distribute(p,item)
 local qty=item.count or 1
 if p.job.grade.level<item.grade then return p:notify(tr("lowGrade"),"error")end
 if p:itemCount(item.name)+qty>item.max then return p:notify(tr("carryEnough"),"warning")end
 if not LM.events.cooldown(p.source,"armoury",1)then return p:notify(tr("slowDown"),"warning")end
 local ok,err=p:addItem(item.name,qty)
 if not ok then return p:notify(Jobs.why(err),"error")end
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
   for _,item in bin.items do
    if not LM.sdk.shared.items[item.name]then continue end
    local qty=p:itemCount(item.name)
    local low=p.job.grade.level<item.grade
    local rank=role and role.grades[1+item.grade]
    table.insert(rows,{value=item,label=Jobs.item(item.name),right=qty.." / "..item.max,
     description=low and tr("fromGrade",{grade=rank and rank.label or item.grade}) or nil,disabled=low or qty+(item.count or 1)>item.max})
   end
   local choice=p:menu({items=rows,title=site.label,subtitle=tr("armouryHelp")})
   if not choice or not authorized(p,site,bin)then return end
   distribute(p,choice)
  end
 end)
