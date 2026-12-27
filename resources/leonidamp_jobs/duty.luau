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
 local why=not p.job.onDuty and Jobs.missing(p)
 if why then return no("noRight",why,"error")end
 if not LM.events.cooldown(p.source,"duty",settings.pause)then return no("slow",tr("slowDown"),"warning")end
 local nextState=not p.job.onDuty
 local ok,err=p:setDuty(nextState)
 if not ok then return no(tostring(err),Jobs.why(err),"error")end
 if not quiet then p:notify(tr(nextState and "onDutyNow" or "offDutyNow"),"success")end
 return true
end
local function change(p)set(p)end
-- Hired by staff or a boss, somebody may be on duty at once. Without the right they have the job, off duty.
LM.events.on("jobChanged",function(p,new)
 if not new.onDuty or none(p)then return end
 local why=Jobs.missing(p)
 if why and p:setDuty(false)then p:notify(why,"warning")end
end)
-- call("leonidamp_jobs","barred",source): true when their job needs a right from Discord here and they lack it. Resources
-- with work for the police or medics ask it beside `onDuty`: the right may have gone in the middle of a shift.
provide("barred",function(source)
 local p=type(source)=="number" and LM.players.getPlayer(source)
 return p and Jobs.missing(p)~=nil or false
end)
-- For whoever opens pockets, a bag or a boot to the police: `openStash` of the core with this as `guard` asks `serves` at
-- every single transfer. nil: their job needs no right, or they have it by something else than their job.
provide("guard",function(source)
 local p=type(source)=="number" and LM.players.getPlayer(source)
 local right=p and (Config.requires or {})[p.job.name]
 return right~=nil and Jobs.missing(p)==nil and {resource="leonidamp_jobs",export="serves"} or nil
end)
provide("serves",function(source)
 local p=type(source)=="number" and LM.players.getPlayer(source)
 return p~=nil and p~=false and Jobs.missing(p)==nil
end)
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
