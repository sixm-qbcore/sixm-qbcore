-- LGPL-3.0-or-later. Adapted from the upstream RP framework v1.1.0 at 84750049091bd86f99dfefd19fcbc5c56f82f8b6. Changed for LeonidaMP. See NOTICE.md.
-- Police lead somebody in handcuffs (or tied up) on foot. Who leads whom is kept here, looked at twice a second, and
-- over as soon as it may not go on. The game of the person led does the walking (client_lead.luau), and one that
-- doesn't is simply left behind: that ends it too.
-- A runtime with `attach_player` hangs the one on the other in every game that can. Build 196 has none, and a game of
-- build 196 on a newer server passes it over: the person's game is told either way, and walks by itself if it has to.
local rule=Config.lead
if type(rule)~="table"then return end
local tr=Jobs.say
local attached=type(attach_player)=="function" and type(detach_player)=="function"
local pairsOf={} -- citizen id, of either of the two -> {officer, person, since}

local function riding(p)
 local who=p.source and player(p.source)
 return not who or type(who.car)=="table"
end
local function apart(a,b)
 local x,y=a.source and player(a.source),b.source and player(b.source)
 if not (x and y and x.pos and y.pos) or x.zone~=y.zone then return math.huge end
 return LM.sdk.distance(x.pos,y.pos)
end
-- The officer's own way over the last two seconds: nobody runs, climbs or falls that fast with somebody at their side.
-- Their game says where they are, and a modified one could draw the other through the air.
local function wild(l)
 local at=player(l.officer.source)
 at=at and at.pos
 if not at then return false end
 table.insert(l.trail,{t=now(),x=at.x,y=at.y,z=at.z})
 while now()-l.trail[1].t>2.2 do table.remove(l.trail,1)end
 local first=l.trail[1]
 local dx,dy=at.x-first.x,at.y-first.y
 return math.sqrt(dx*dx+dy*dy)>4+9*(now()-first.t) or math.abs(at.z-first.z)>2+2*(now()-first.t)
end
local function level(a,b)
 local x,y=player(a.source),player(b.source)
 return x~=nil and y~=nil and x.pos~=nil and y.pos~=nil and math.abs(x.pos.z-y.pos.z)<=3.5
end
-- What ends it now, a key of Config.text.leadOver, or nil.
local function over(l)
 local p,t=l.officer,l.person
 if not Jobs.here(p) or not Jobs.here(t)then return "gone"
 elseif p.job.type~="law" or not p.job.onDuty or p.job.grade.level<(rule.grade or 0)then return "duty"
 elseif p.metadata.isDead or p.metadata.cuffed then return "unable"
 elseif not t.metadata.cuffed then return "free"
 elseif t.metadata.isDead then return "down"
 elseif riding(p) or riding(t)then return "vehicle"
 elseif apart(p,t)>(rule.lost or 8) or not level(p,t) or wild(l)then return "far"end
 return nil
end
local function finish(l,why)
 if pairsOf[l.person.citizenid]~=l then return end
 pairsOf[l.person.citizenid],pairsOf[l.officer.citizenid]=nil,nil
 if l.person.source then
  if attached then pcall(detach_player,l.person.source)end
  LM.network.send(l.person.source,"leonidamp_jobs:follow",false)
 end
 if not why then return end
 local info={name=l.person.fullname,officer=l.officer.fullname,why=Jobs.name("leadOver",why)}
 if Jobs.here(l.officer)then l.officer:notify(tr(why=="asked" and "leadEnded" or "leadLost",info),why=="asked" and "info" or "warning")end
 if Jobs.here(l.person)then l.person:notify(tr("youWalkAlone",info),"info")end
end
LM.lifecycle.every(500,function()
 for id,l in table.clone(pairsOf)do
  if id~=l.person.citizenid then continue end
  local why=over(l)
  if why then finish(l,why)end
 end
end)
if attached then
 local why={died="down",vehicle="vehicle",left="gone"}
 LM.lifecycle.listen("player_detached",function(id,_,reason)
  for _,l in table.clone(pairsOf)do
   if l.person.source==id then finish(l,why[reason] or "far")end
  end
 end)
end
-- Their game can't move them a step at a time.
LM.network.listen("leonidamp_jobs:cantFollow",function(source)
 local t=LM.players.getPlayer(source)
 local l=t and pairsOf[t.citizenid]
 if l and l.person==t then finish(l,"old")end
end)
-- Something else takes them over (a vehicle): let go without a word.
function Jobs.letGo(t)
 local l=pairsOf[t.citizenid]
 if l and l.person==t then finish(l)end
end
-- The nearest one who can be led.
local function pick(p)
 local best,least=nil,math.huge
 for _,t in LM.players.nearbyPlayers(p.source,Config.reach)do
  local d=apart(p,t)
  if d<least and t.metadata.cuffed and not t.metadata.isDead and not riding(t) and not pairsOf[t.citizenid]then best,least=t,d end
 end
 return best
end
LM.events.registerCommand(rule.command or "lead",{playersOnly=true,help=function()return tr("helpLead")end,
 args={{name="player",type="player",optional=true}}},function(ctx,args)
 local p=ctx.player
 local mine=pairsOf[p.citizenid]
 if mine and mine.officer==p then return finish(mine,"asked")end
 if not Jobs.can(p,"law",rule.grade)then return end
 local t=args.player or pick(p)
 if not t then return p:notify(tr("leadNobody"),"warning")end
 if t==p then return p:notify(tr("notYourself"),"error")end
 if not Jobs.can(p,"law",rule.grade,t)then return end
 local info={name=t.fullname,officer=p.fullname}
 if not t.metadata.cuffed or t.metadata.isDead then return p:notify(tr("leadCuffsFirst",info),"warning")end
 if riding(p) or riding(t)then return p:notify(tr("leadOnFoot"),"warning")end
 if pairsOf[t.citizenid]then return p:notify(tr("somebodyElse"),"warning")end
 if attached then
  local ok,why=attach_player(t.source,p.source,{mode="escort"})
  if not ok then
   print("lead: "..tostring(why))
   return p:notify(tr("leadLost",{name=t.fullname,why=Jobs.name("leadOver","old")}),"error")
  end
 end
 local l={officer=p,person=t,trail={}}
 pairsOf[t.citizenid],pairsOf[p.citizenid]=l,l
 LM.network.send(t.source,"leonidamp_jobs:follow",p.source,attached)
 p:notify(tr("leading",info),"success")
 t:notify(tr("youAreLed",info),"warning")
end)
LM.lifecycle.listen("resource_stopping",function()
 for _,l in table.clone(pairsOf)do finish(l)end
end)
