local cfg=Config
local function language()return cfg.text[LM.locale(cfg.locale)] or cfg.text.en end
local msg=LM.messages(language,cfg.text.en)
local function problem(p,key)
 local errors=language().reasons or cfg.text.en.reasons
 p:notify(errors[key] or errors.other,"error")
end
local routes,quota,locks,noPins={},{},{},{}
local slot="leonidamp_delivery"
local function point(q)return {x=q.x,y=q.y,z=q.z}end
local function pending(r)
 local result={}
 if r then
  for _,s in r.stops do if not s.done then table.insert(result,s)end end
 end
 return result
end
local function sync(p)
 if not p.source then return end
 local state=routes[p.citizenid]
 local route=state and state.route
 local pins={}
 for i,s in pending(route) do
  local pin=point(s)
  pin.label=s.label
  if s==route.first then pin.first=true end
  pins[i]=pin
 end
 LM.network.send(p.source,"leonidamp_delivery:stops",pins)
 -- The round beside the camera of their phone (leonidamp_phone).
 local all=route and #route.stops or 0
 pcall(call,"leonidamp_phone","island",p.source,"delivery",if all>0 and #pins>0 then {icon="box",title=msg("depot"),text=(route.first or pins[1]).label,right=(all-#pins).."/"..all,progress=(all-#pins)/all} else nil)
end
local function attach(p,r)
 routes[p.citizenid]={route=r,arrival={},paused={}}
 sync(p)
end
local function eligible(p)
 local actor=p.source and player(p.source)
 return actor and actor.zone==0 and type(actor.car)~="table" and LM.players.getPlayer(p.source)==p
  and not (p.metadata.cuffed or p.metadata.isDead)
end
local function depotCheck(p,d)
 if not eligible(p) then p:notify(msg("unable"),"error")
 elseif p:isNear(d,math.max(5,3+(tonumber(d.data.radius) or 0))) then return LM.discord.at(p,d)
 else p:notify(msg("walkedAway"),"warning") end
 return false
end
local function reclaim(p,r,limit)
 local bag=p:getInventory()
 local need=limit
 for _,stack in bag and bag.items or {} do
  if need==0 then break end
  if stack.name~="parcel" or not stack.metadata or stack.metadata.round~=r.id then continue end
  local units=math.min(need,stack.count)
  if p:removeItem("parcel",units,stack.slot) then need-=units end
 end
 return limit-need
end
local function close(p,r,returnDeposit)
 routes[p.citizenid]=nil
 r.over=true
 sync(p)
 p:setMeta(slot,false)
 local amount=r.deposit*reclaim(p,r,#r.stops)
 if returnDeposit and amount>0 then
  local paid,err=p:addMoney(r.account,amount,msg("depositReason"))
  if paid then return amount end
  print(p.citizenid.." delivery refund failed "..amount.." "..tostring(err))
  problem(p,err)
 end
 return 0
end
local function commission(p,wage)
 local c=cfg.company
 if not c or wage<=0 then return end
 local job=LM.sdk.shared.jobs[c.job]
 if not job or not job.society or p.job.name~=c.job or not p.job.onDuty then return end
 local cut=math.floor(wage*(c.percent or 0)/100)
 if cut>0 then
  local ok,err=LM.society.add(c.job,cut,msg("companyReason"))
  if not ok then print(c.job.." delivery credit failed "..tostring(err))end
 end
end
local function deliver(p,state,index)
 local r=state.route
 local s=r.stops[index]
 local accepted=p:progress({ms=1000*cfg.seconds,label=msg("handing")})
 if routes[p.citizenid]~=state or s.done or not eligible(p) or not p:isNear(s,cfg.reach+1) then return end
 state.paused[index]=true
 if not accepted then return p:notify(msg("stopped"),"warning") end
 s.done=true
 if reclaim(p,r,1)==0 then
  s.done=nil
  return p:notify(msg("noParcel"),"error")
 end
 local distance=LM.sdk.distance(r.from,s)
 local rushed=(state.arrival[index] or os.time())+1-r.at<(distance-60)/cfg.maxSpeed
 local wage=rushed and 0 or math.min(cfg.maxPay,math.floor(cfg.base+distance/1000*cfg.perKm))
 local credit=wage+r.deposit
 local ok,err=true,nil
 if credit>0 then ok,err=p:addMoney(r.account,credit,msg("payReason",{label=s.label})) end
 -- On timeout a transfer may already have settled. Never issue a duplicate parcel.
 if not ok and err~="timeout" then
  s.done=nil
  p:addItem("parcel",1,{round=r.id})
  return problem(p,err)
 end
 r.from,r.at=point(s),os.time()
 table.clear(state.arrival)
 if ok then
  p:notify(msg(rushed and "tooFast" or "delivered",{price=LM.currency(wage),label=s.label}),rushed and "warning" or "success")
  commission(p,wage)
 else problem(p,err) end
 if r.over then return end
 if #pending(r)>0 then
  p:setMeta(slot,r)
  sync(p)
 else
  close(p,r,false)
  p:notify(msg("finished"),"success")
 end
end
local function poll(p,state)
 local r=state.route
 if routes[p.citizenid]~=state then return end
 if r.till<=os.time() then
  close(p,r,false)
  return p:notify(msg("late"),"warning",10000)
 end
 local actor=player(p.source)
 if not actor or actor.zone~=0 or not actor.pos then return end
 for idx,s in r.stops do
  if s.done then continue end
  local dist=LM.sdk.distance(actor.pos,s)
  if dist<=60 and not state.arrival[idx] then state.arrival[idx]=os.time()end
  if dist>cfg.reach+2 then state.paused[idx]=nil end
  if dist<=cfg.reach and not state.paused[idx] and not state.busy and eligible(p) then
   state.busy=true
   local ok,err=pcall(deliver,p,state,idx)
   state.busy=nil
   if not ok then error(err,0)end
   break
  end
 end
end
LM.lifecycle.every(1000,function()
 for id,state in table.clone(routes) do
  local p=LM.players.getPlayerByCitizenId(id)
  if p then LM.events.thread(poll,p,state)end
 end
end)
LM.lifecycle.every(600000,function()
 for id,q in quota do if q.untilTime<=now() then quota[id]=nil end end
end)
local function itinerary(d)
 local pool,chosen={},{}
 for _,site in LM.registry.getPlaces() or {} do
  if site.data.gang or site.data.job or not table.find(cfg.types,site.type) then continue end
  if LM.sdk.distance(site,d)>=cfg.away then table.insert(pool,site)end
 end
 local tail=#pool
 while tail>1 do
  local index=math.random(1,tail)
  pool[index],pool[tail]=pool[tail],pool[index]
  tail-=1
 end
 for _,candidate in pool do
  local valid=true
  for _,other in chosen do
   if LM.sdk.distance(candidate,other)<cfg.apart then valid=false break end
  end
  if valid then
   local stop=point(candidate)
   stop.label=candidate.label
   table.insert(chosen,stop)
   if #chosen>=cfg.most then break end
  end
 end
 return chosen
end
local function purchase(p,d,r,size)
 local bundle={{name="parcel",metadata={round=r.id},price=r.deposit,count=size}}
 local success,reason
 for _,wallet in cfg.accounts do
  r.account=wallet
  success,reason=p:setMeta(slot,r)
  if success and not LM.discord.at(p,d) then p:setMeta(slot,false) return false end
  if success then success,reason=p:buy(bundle,wallet,msg("depositReason"))end
  if success or reason~="not_enough_money" then break end
 end
 if success or reason=="timeout" then return true end
 p:setMeta(slot,false)
 problem(p,reason)
 return false
end
local function dispatch(p,d)
 local id=p.citizenid
 local used=quota[id]
 if cfg.perHour>0 and used and used.untilTime>now() and used.n>=cfg.perHour then
  return p:notify(msg("enough",{minutes=math.ceil((used.untilTime-now())/60)}),"warning")
 end
 local stops=itinerary(d)
 if #stops<cfg.fewest then
  print("Delivery depot "..d.name.." has insufficient destinations")
  return p:notify(msg("nowhere"),"warning")
 end
 local rows={}
 for size=cfg.fewest,#stops do
  local cost=LM.currency(cfg.deposit*size)
  table.insert(rows,{icon="parcel",value=size,label=msg("parcels",{count=size}),right=msg("deposit",{price=cost})})
 end
 local size=p:menu({items=rows,title=msg("offer"),subtitle=msg("offerHelp",{minutes=cfg.minutes})})
 if not size or not depotCheck(p,d) then return end
 if type(size)~="number" or size%1~=0 or size<cfg.fewest or size>#stops then return end
 while #stops>size do table.remove(stops) end
 local ts=os.time()
 local r={from=point(d),stops=stops,at=ts,till=ts+60*cfg.minutes,deposit=cfg.deposit,id=string.format("%x%06x",ts,math.random(0,16777215))}
 if not purchase(p,d,r,size) then return end
 if not used or used.untilTime<=now() then used={untilTime=now()+3600,n=0} quota[id]=used end
 used.n+=1
 if not p.source then return end
 attach(p,r)
 p:notify(msg("started",{count=size}),"success",10000)
 if noPins[p.source] then p:notify(msg("noMarks"),"warning",10000)end
end
local function choose(p,r,rows)
 local info={count=#pending(r),minutes=math.max(0,math.ceil((r.till-os.time())/60))}
 return p:menu({items=rows,title=msg("round"),subtitle=msg("left",info)})
end
LM.registry.registerItem("parcel",{weight=cfg.weight,label=function()return msg("item")end,description=function()return msg("itemHelp")end})
LM.registry.registerPlaceType("delivery",{
 group="delivery",radius=2,need=true,label=function()return msg("depot")end,prompt=function()return msg("depotPrompt")end,
},function(p,d)
 if not depotCheck(p,d) then return end
 local id=p.citizenid
 local state=routes[id]
 if state then
  local give=choose(p,state.route,{{icon="parcel",label=msg("giveBack"),value=true,description=msg("giveBackHelp")}})
  if give and depotCheck(p,d) and routes[id]==state then
   local refund=close(p,state.route,true)
   p:notify(msg("broughtBack",{price=LM.currency(refund)}))
  end
  return
 end
 if locks[id] then return p:notify(msg("slowDown"),"warning")end
 locks[id]=true
 local ok,err=pcall(dispatch,p,d)
 locks[id]=nil
 if not ok then error(err,0)end
end)
local function bearing(origin,target)
 if not origin then return "" end
 local angle=math.atan2(target.x-origin.x,target.y-origin.y)
 local compass=language().directions or cfg.text.en.directions
 return msg("where",{direction=compass[1+math.floor(math.deg(angle)/45+.5)%8],distance=math.floor(LM.sdk.distance(origin,target))})
end
LM.events.registerCommand("delivery",{playersOnly=true,help=function()return msg("helpCommand")end},function(ctx)
 local p=ctx.player
 local state=routes[p.citizenid]
 if not state then return p:notify(msg("noRound"))end
 local r=state.route
 local rows={}
 for i,s in pending(r) do
  rows[i]={value=s,icon="pin",label=s.label,description=bearing(p:position(),s),right=r.first==s and msg("onMap") or nil}
 end
 local help=msg("giveUpHelp",{price=LM.currency(#rows*r.deposit)})
 table.insert(rows,{value="stop",label=msg("giveUp"),description=help,icon="cross"})
 local selected=choose(p,r,rows)
 if selected=="stop" then
  if p:confirm(msg("giveUpSure"),help) and routes[p.citizenid]==state then
   close(p,r,false)
   p:notify(msg("gaveUp"))
  end
 elseif type(selected)=="table" and routes[p.citizenid]==state and not selected.done then
  r.first=selected
  sync(p)
  p:notify(msg("goingTo",{place=selected.label}))
 end
end)
LM.events.on("playerLoaded",function(p)
 local saved=p:getMeta(slot)
 if not routes[p.citizenid] and type(saved)=="table" and type(saved.stops)=="table" then attach(p,saved)end
end)
LM.events.on("playerUnloaded",function(p)routes[p.citizenid]=nil end)
LM.network.listen("leonidamp_delivery:hello",function(src,hasMap)
 noPins[src]=hasMap==false or nil
 local p=LM.players.getPlayer(src)
 if p and LM.events.cooldown(src,"hello",1) then sync(p)end
end)
LM.lifecycle.listen("player_left",function(actor)noPins[actor.id]=nil end)
