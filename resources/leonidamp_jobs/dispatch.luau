local spec=Config.dispatch
local tr=Jobs.say
-- leonidamp_incidents owns calls while it runs: a mark on the map and a question to answer. Whether anybody got it;
-- nil when it doesn't run or refuses, and the call is ours.
local function hand(p,key,text,to)
 local entity=player(p.source)
 local at=entity and entity.zone==0 and entity.pos
 if not at then return nil end -- in a world of their own: a mark on the map would mislead
 local ok,id,why=pcall(call,"leonidamp_incidents","alert",{title=tr(key.."Title"),text=text,x=at.x,y=at.y,z=at.z,
  jobs=to or spec[key],kind=key,except=if key=="down" then p.source else nil,from=if key=="call" then {name=p.fullname,id=p.source} else nil})
 if not ok then return nil end
 if type(id)=="number"then return true end
 return if why=="nobody" then false else nil
end
-- Our own line, for a server without it, or when it refuses the call.
local function broadcast(p,key,text,to)
 local heard=false
 for _,unit in LM.players.getPlayers()do
  if not unit.job.onDuty or not table.find(to or spec[key],unit.job.type)then continue end
  if key=="down" and unit==p then continue end
  local data={where=Jobs.where(unit,p)}
  if key=="call" then data.name=p.fullname data.id=p.source data.text=text end
  local body=tr(key,data)
  unit:notify(body,"warning",spec.ms)
  LM.network.send(unit.source,"chat:add",{text=body,kind="system"})
  -- From a phone to those leonidamp_incidents has no board for: the place comes along in theirs.
  if to and p~=unit then
   local at=p:position()
   pcall(call,"leonidamp_phone","notify",unit.citizenid,{app="sos",title=tr("callTitle"),text=p.fullname..": "..text,params=at and {x=at.x,y=at.y,z=at.z,name=p.fullname} or nil})
  end
  heard=true
 end
 return heard
end
-- True, or nil, why and the words. to: only these job types. quiet: the phone says them itself.
local function request(p,raw,to,quiet)
 local function no(key,words,kind)
  if not quiet then p:notify(words,kind)end
  return nil,key,words
 end
 if not LM.events.cooldown(p.source,"call",spec.pause)then return no("slow",tr("slowDown"),"warning")end
 local body=LM.lib.trim((raw:gsub("%c"," ")))
 if (utf8.len(body) or math.huge)>spec.length then return no("tooLong",tr("tooLong",{max=spec.length}),"error")end
 local delivered=false
 -- leonidamp_incidents takes a call whole or not at all: those it may have no board for hear of it by themselves.
 local groups={{list=to}}
 if to then
  groups={{list={}},{list={}}}
  for _,one in to do table.insert(groups[table.find(spec.call,one) and 1 or 2].list,one)end
 end
 for _,group in groups do
  if group.list and #group.list==0 then continue end
  local got=hand(p,"call",body,group.list)
  if got==nil then got=broadcast(p,"call",body,group.list)end
  delivered=delivered or got
 end
 if not delivered then return no("callNobody",tr("callNobody"),"warning")end
 if not quiet then p:notify(tr("callSent"),"success")end
 return true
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
-- From a phone they say whom they need. phone = {...} in Config.dispatch names the job types; else those of `call`, and mechanics.
local reach=spec.phone or table.clone(spec.call)
if not spec.phone and not table.find(reach,"mechanic")then table.insert(reach,"mechanic")end
function Jobs.asks.help()return {to=reach,length=spec.length,pause=spec.pause}end
-- args {to = {job types}, text}: their place goes along, as with the command.
function Jobs.asks.call(p,args)
 local to={}
 for _,one in type(args.to)=="table" and args.to or {}do
  if table.find(reach,one) and not table.find(to,one)then table.insert(to,one)end
 end
 if #to==0 or type(args.text)~="string" or #args.text>4*spec.length or LM.lib.trim(args.text)==""then return nil,"invalid"end
 if p.metadata.isDead or p.metadata.cuffed then return nil,"other",tr("unable")end
 return request(p,args.text,to,true)
end

-- What leonidamp_phone asks for somebody with a phone in hand: call("leonidamp_jobs","phoneAsk",source,citizenid,what,args,ticket).
-- True: it is being done, and the event leonidamp:phone:answer(ticket,{value} or {why,words}) follows: an export may not wait. The same functions as the menus use.
local asks=Jobs.asks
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
