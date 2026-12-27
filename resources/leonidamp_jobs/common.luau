Jobs={}
local cfg=Config
local function locale()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
Jobs.say=LM.messages(locale,cfg.text.en)
function Jobs.name(group,key)return (locale()[group] or {})[key] or cfg.text.en[group][key] or tostring(key)end
function Jobs.item(id)return (LM.sdk.shared.items[id] or {}).label or id end
function Jobs.why(err)
 local key=tostring(err)
 local list=locale().reasons or {}
 local text=list[key] or cfg.text.en.reasons[key]
 if text then return text end
 print("refused: "..key)
 return list.other or cfg.text.en.reasons.other
end
function Jobs.here(p)return p.source~=nil and LM.players.getPlayer(p.source)==p end
function Jobs.close(p,t)return table.find(LM.players.nearbyPlayers(p.source,cfg.reach),t)~=nil end
-- The words for a right from Discord they lack, or nil: that of their job, and that of each entry given.
function Jobs.missing(p,...)
 local why=LM.discord.missing(p,(cfg.requires or {})[p.job.name])
 for _,entry in {...}do why=why or LM.discord.missing(p,entry.requires)end
 return why
end
-- free: it only lets somebody go, which nobody is kept from.
function Jobs.can(p,role,level,target,free)
 if not Jobs.here(p)then return false end
 local j=p.job
 local denial
 if j.type~=role then denial="notYourJob"
 elseif not j.onDuty then denial="offDuty"
 elseif j.grade.level<(level or 0)then denial="lowGrade"
 elseif p.metadata.cuffed or p.metadata.isDead then denial="unable"
 elseif target and p~=target and not Jobs.close(p,target)then denial="tooFar"end
 if denial then p:notify(Jobs.say(denial),"error")return false end
 local why=not free and Jobs.missing(p)
 if why then p:notify(why,"error")return false end
 return true
end
local reservations={}
function Jobs.once(key,fn)
 if reservations[key]then return false end
 reservations[key]=true
 local ok,err=pcall(fn)
 reservations[key]=nil
 if not ok then error(err,0)end
 return true
end
function Jobs.lock(p,target,kind,fn)
 if not Jobs.once(kind..":"..target.citizenid,fn)then p:notify(Jobs.say("somebodyElse"),"warning")end
end
function Jobs.where(a,b)
 local src=a.source and player(a.source)
 local dst=b.source and player(b.source)
 if not (src and dst and src.pos and dst.pos and src.zone==dst.zone)then return Jobs.say("whereUnknown")end
 local d=LM.sdk.distance(src.pos,dst.pos)
 local angle=math.atan2(dst.pos.x-src.pos.x,dst.pos.y-src.pos.y)
 local direction=Jobs.name("directions",1+math.floor(math.deg(angle)/45+.5)%8)
 return Jobs.say("whereKnown",{direction=direction,distance=d<100 and math.floor(d) or math.floor(d/10)*10})
end
-- Any phone: leonidamp_phone knows them all. Without it, the plain one counts.
function Jobs.hasPhone(p)
 if p:hasItem("phone")then return true end
 local ok,any=pcall(call,"leonidamp_phone","hasPhone",p.source)
 return ok and any==true
end
function Jobs.command(key,help,fn,args)
 LM.events.registerCommand(key,{playersOnly=true,help=function()return Jobs.say(help)end,args=args or {{name="player",type="player"}}},function(ctx,params)
  return fn(ctx.player,params.player,params)
 end)
end
function Jobs.progress(p,t,key,ms)
 if p:progress({ms=ms,label=Jobs.say(key,{name=t.fullname})})then return true end
 p:notify(Jobs.say("stopped"),"warning")
 return false
end
