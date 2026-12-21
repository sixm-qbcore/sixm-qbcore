local settings=Config.duty
local tr=Jobs.say
local function change(p)
 local key=p.job.name
 local entry=(LM.sdk.shared.jobs or {})[key]
 if settings.never[key] or entry and entry.duty==false then return p:notify(tr("noDuty"),"error")end
 if not LM.events.cooldown(p.source,"duty",settings.pause)then return p:notify(tr("slowDown"),"warning")end
 local nextState=not p.job.onDuty
 local ok,err=p:setDuty(nextState)
 if ok then p:notify(tr(nextState and "onDutyNow" or "offDutyNow"),"success")
 else p:notify(Jobs.why(err),"error")end
end
if settings.command then
 LM.events.registerCommand("duty",{playersOnly=true,help=function()return tr("helpDuty")end},function(ctx)change(ctx.player)end)
end
local skip={}
for key in settings.never do table.insert(skip,key)end
LM.registry.registerPlaceType("duty",{radius=2,except=skip,jobs=true,duty=true,fields={job="only for people with this job"},
 label=function()return tr("duty")end,prompt=function()return tr("dutyPrompt")end},change)
