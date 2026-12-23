local settings=Config.duty
local tr=Jobs.say
local function none(p)
 local entry=(LM.sdk.shared.jobs or {})[p.job.name]
 return settings.never[p.job.name] or entry and entry.duty==false
end
-- True, or nil, why and the words. quiet: the phone says them itself.
local function set(p,quiet)
 local function no(key,words,kind)
  if not quiet then p:notify(words,kind)end
  return nil,key,words
 end
 if none(p)then return no("noDuty",tr("noDuty"),"error")end
 if not LM.events.cooldown(p.source,"duty",settings.pause)then return no("slow",tr("slowDown"),"warning")end
 local nextState=not p.job.onDuty
 local ok,err=p:setDuty(nextState)
 if not ok then return no(tostring(err),Jobs.why(err),"error")end
 if not quiet then p:notify(tr(nextState and "onDutyNow" or "offDutyNow"),"success")end
 return true
end
local function change(p)set(p)end
-- For phone.luau. command: from anywhere, as /duty; else only at a place.
Jobs.asks={}
function Jobs.asks.duty(p,args)
 if not settings.command then return nil,"place"end
 if (p.job.onDuty==true)==(args.on==true)then return true end
 return set(p,true)
end
function Jobs.asks.status(p)return {duty=not none(p),anywhere=settings.command==true}end
if settings.command then
 LM.events.registerCommand("duty",{playersOnly=true,help=function()return tr("helpDuty")end},function(ctx)change(ctx.player)end)
end
local skip={}
for key in settings.never do table.insert(skip,key)end
LM.registry.registerPlaceType("duty",{radius=2,except=skip,jobs=true,duty=true,fields={job="only for people with this job"},
 label=function()return tr("duty")end,prompt=function()return tr("dutyPrompt")end},change)
