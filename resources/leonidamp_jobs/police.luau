local tr=Jobs.say
local function permitted(p,t,rule,remote)
 if p==t then p:notify(tr("notYourself"),"error")return false end
 if remote then return Jobs.can(p,"law",rule.grade)end
 return Jobs.can(p,"law",rule.grade,t)
end
local function cuffs(p,t,enable)
 local cfg=Config.cuffs
 local info={name=t.fullname}
 local function check()
  if not permitted(p,t,cfg)then return false end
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
Jobs.command("uncuff","helpUncuff",function(p,t)cuffs(p,t,false)end)
Jobs.command("search","helpSearch",function(p,t)
 local cfg=Config.search
 if not permitted(p,t,cfg)then return end
 t:notify(tr("youSearched",{name=p.fullname}),"warning")
 if Jobs.progress(p,t,"searching",cfg.ms) and permitted(p,t,cfg)then
  local ok,err=p:openStash("player:"..t.citizenid,{label=t.fullname})
  if not ok then p:notify(Jobs.why(err),"error")end
 end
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
