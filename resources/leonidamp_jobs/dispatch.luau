local spec=Config.dispatch
local tr=Jobs.say
-- leonidamp_incidents owns calls while it runs: a mark on the map and a question to answer. Whether anybody got it;
-- nil when it doesn't run or refuses, and the call is ours.
local function hand(p,key,text)
 local entity=player(p.source)
 local at=entity and entity.zone==0 and entity.pos
 if not at then return nil end -- in a world of their own: a mark on the map would mislead
 local ok,id,why=pcall(call,"leonidamp_incidents","alert",{title=tr(key.."Title"),text=text,x=at.x,y=at.y,z=at.z,
  jobs=spec[key],kind=key,except=if key=="down" then p.source else nil,from=if key=="call" then {name=p.fullname,id=p.source} else nil})
 if not ok then return nil end
 if type(id)=="number"then return true end
 return if why=="nobody" then false else nil
end
-- Our own line, for a server without it, or when it refuses the call.
local function broadcast(p,key,text)
 local heard=false
 for _,unit in LM.players.getPlayers()do
  if not unit.job.onDuty or not table.find(spec[key],unit.job.type)then continue end
  if key=="down" and unit==p then continue end
  local data={where=Jobs.where(unit,p)}
  if key=="call" then data.name=p.fullname data.id=p.source data.text=text end
  local body=tr(key,data)
  unit:notify(body,"warning",spec.ms)
  LM.network.send(unit.source,"chat:add",{text=body,kind="system"})
  heard=true
 end
 return heard
end
local function request(p,raw)
 if not LM.events.cooldown(p.source,"call",spec.pause)then return p:notify(tr("slowDown"),"warning")end
 local body=LM.lib.trim((raw:gsub("%c"," ")))
 if (utf8.len(body) or math.huge)>spec.length then return p:notify(tr("tooLong",{max=spec.length}),"error")end
 local delivered=hand(p,"call",body)
 if delivered==nil then delivered=broadcast(p,"call",body)end
 p:notify(tr(delivered and "callSent" or "callNobody"),delivered and "success" or "warning")
end
LM.events.on("playerDown",function(p)
 if LM.events.cooldown(p.source,"down",spec.pause)and hand(p,"down")==nil then broadcast(p,"down")end
end)
Jobs.command(spec.command,"helpCall",function(p,_,args)request(p,args.text)end,{{type="text",name="text"}})
LM.lifecycle.listen("leonidamp:phone:dispatch",function(src,id,text)
 local p=LM.players.getPlayer(src)
 if type(text)~="string" or text=="" or not p or id~=p.citizenid then return end
 if not p.metadata.isDead and not p.metadata.cuffed and Jobs.hasPhone(p)then LM.events.thread(request,p,text)end
end)
