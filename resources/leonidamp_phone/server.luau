local schema={
 "CREATE TABLE IF NOT EXISTS phone_numbers(owner TEXT PRIMARY KEY, digits TEXT NOT NULL UNIQUE)",
 "CREATE TABLE IF NOT EXISTS phone_tweets(post_id TEXT PRIMARY KEY, sender TEXT NOT NULL, body TEXT NOT NULL, sent_at BIGINT NOT NULL)",
 "CREATE INDEX IF NOT EXISTS phone_feed ON phone_tweets(sent_at,post_id)",
 "CREATE TABLE IF NOT EXISTS phone_groups(group_id TEXT PRIMARY KEY, owner TEXT NOT NULL, title TEXT NOT NULL)",
 "CREATE INDEX IF NOT EXISTS phone_group_owner ON phone_groups(owner)",
 "CREATE TABLE IF NOT EXISTS phone_members(group_id TEXT NOT NULL, member TEXT NOT NULL, accepted INTEGER NOT NULL, PRIMARY KEY(group_id,member))",
 "CREATE INDEX IF NOT EXISTS phone_memberships ON phone_members(member,group_id)",
 "CREATE TABLE IF NOT EXISTS phone_chat(group_id TEXT NOT NULL, post_id TEXT PRIMARY KEY, sender TEXT NOT NULL, body TEXT NOT NULL, sent_at BIGINT NOT NULL)",
 "CREATE INDEX IF NOT EXISTS phone_thread ON phone_chat(group_id,sent_at,post_id)",
 "CREATE INDEX IF NOT EXISTS phone_chat_expiry ON phone_chat(sent_at)",
		[[CREATE TABLE IF NOT EXISTS phone_contacts (
			owner_id TEXT NOT NULL, peer TEXT NOT NULL, alias TEXT NOT NULL, PRIMARY KEY(owner_id, peer))]],
		[[CREATE TABLE IF NOT EXISTS phone_sms (
			sender TEXT NOT NULL, recipient TEXT NOT NULL, body TEXT NOT NULL, sent_at BIGINT NOT NULL)]],
		"CREATE INDEX IF NOT EXISTS phone_incoming ON phone_sms(recipient, sent_at)",
		"CREATE INDEX IF NOT EXISTS phone_outgoing ON phone_sms(sender, sent_at)",
		"CREATE INDEX IF NOT EXISTS phone_expiry ON phone_sms(sent_at)",
	}
local upsert=[[INSERT INTO phone_contacts(owner_id,peer,alias)
			SELECT ?,?,? WHERE (SELECT COUNT(*) FROM phone_contacts WHERE owner_id=?) < 100
			OR EXISTS(SELECT 1 FROM phone_contacts WHERE owner_id=? AND peer=?)
			ON CONFLICT(owner_id,peer) DO UPDATE SET alias = excluded.alias]]
local recent=[[SELECT sender, recipient, body, sent_at FROM (
		SELECT * FROM (SELECT sender, recipient, body, sent_at FROM phone_sms
			WHERE recipient=? ORDER BY sent_at DESC LIMIT 24) AS inbox
		UNION ALL
		SELECT * FROM (SELECT sender, recipient, body, sent_at FROM phone_sms
			WHERE sender=? AND recipient<>sender ORDER BY sent_at DESC LIMIT 24) AS sent
	) AS recent WHERE sent_at>=? ORDER BY sent_at DESC LIMIT 24]]
-- Character codes remain the durable addresses. Source IDs only identify active calls.
local online=false
local function sql(operation,statement,parameters)
 local rows,err=LM.events.await(function(done)operation(statement,parameters or {},done)end)
 if err then print("phone database: "..tostring(err)) return nil end
 return rows
end
local function expiry()return os.time()-2592000 end
LM.events.thread(function()
 for _,stmt in schema do if not sql(db.run,stmt)then return end end
 online=true
 repeat
  sql(db.run,"DELETE FROM phone_sms WHERE sent_at < ?",{expiry()})
  sql(db.run,"DELETE FROM phone_tweets WHERE sent_at < ?",{expiry()})
  sql(db.run,"DELETE FROM phone_chat WHERE sent_at < ?",{expiry()})
  LM.events.wait(3600000)
 until false
end)
-- Any of these is a phone. Same number, contacts and messages in each: those belong to the character.
-- Build 196 has no way to change the phone in the hand, so there they all look alike.
local models={
 leonida_phone_tide={label="Tide S",weight=165,description="Small, pale blue, light on battery."},
 leonida_phone_palmetto={label="Palmetto 2",weight=185,description="Green back with a leaf pressed into it."},
 leonida_phone_mangrove={label="Mangrove Tough",weight=260,description="Thick rubber edges. Has been in the swamp."},
 leonida_phone_neon={label="Neon Strip",weight=190,description="Its frame glows pink when it rings."},
 leonida_phone_marlin={label="Marlin Max",weight=225,description="The big one, in brushed steel."},
}
local function carries(p)
 if p:hasItem("phone")then return true end
 for id in models do if p:hasItem(id)then return true end end
 return false
end
-- For other resources: whether this player has any phone on them.
if type(provide)=="function" then
 provide("hasPhone",function(source)
  local p=type(source)=="number" and LM.players.getPlayer(source)
  return p and carries(p) or false
 end)
end
local function present(p)return p and p.source and LM.players.getPlayer(p.source)==p end
local function unlocked(p)
 return present(p) and carries(p) and not (p:getMeta("isDead") or p:getMeta("cuffed"))
end
local function reject(p,msg)
 if present(p) then p:notify(msg or "Phone storage unavailable.","error")end
end
local function row(label,value,icon,description,right)
 return {value=value,label=label,description=description,icon=icon,right=right}
end
local function view(p,title,subtitle,rows)
 if unlocked(p) then return p:menu({hold=true,back=title~="Home",title="Phone / "..title,items=rows,subtitle=subtitle})end
end
local function inputText(p,title,label,max)
 if not unlocked(p) then return end
 local field={min=1,max=max,name="entry",label=label,required=true}
 local res=p:input({title="Phone / "..title,fields={field},confirm=max==160 and "Send" or "Continue"})
 if not res or not unlocked(p) or type(res.entry)~="string" then return end
 local text=LM.lib.trim((res.entry:gsub("%c"," ")))
 if #text>0 and #text<=max*4 and (utf8.len(text) or math.huge)<=max then return text end
end
-- Persistent addresses survive reconnects and concurrent first opens.
local numbers={}
local function numberFor(id)
 if numbers[id] then return numbers[id] end
 for attempt=1,9 do
  local rows=sql(db.all,"SELECT digits FROM phone_numbers WHERE owner=?",{id})
  if not rows then break end
  if rows[1] then
   numbers[id]=rows[1].digits
   return numbers[id]
  end
  if attempt==9 or not sql(db.run,"INSERT INTO phone_numbers(owner,digits) VALUES(?,?) ON CONFLICT DO NOTHING",{id,tostring(math.random(100000,999999))}) then break end
 end
end
-- Resolve a whole list in one read after a restart. Only legacy peers
-- without a number need to go through the first-use assignment.
local function preload(rows,field)
 local ids,marks,seen={},{},{}
 for _,v in rows do
  local id=v[field]
  if id and not numbers[id] and not seen[id] then
   seen[id]=true
   table.insert(ids,id)
   table.insert(marks,"?")
  end
 end
 if #ids==0 then return end
 local matches=sql(db.all,"SELECT owner,digits FROM phone_numbers WHERE owner IN ("..table.concat(marks,",")..")",ids)
 for _,v in matches or {} do numbers[v.owner]=v.digits end
end
local function display(id)return numberFor(id) or "Unavailable" end
local function code(p,title)
 local s=inputText(p,title or "New contact","Phone number (6 digits)",8)
 if not s then return end
 if not LM.events.cooldown(p.source,"lookup",1)then return reject(p,"Please wait.")end
 if s:match("^%d%d%d%d%d%d$") then
  local rows=sql(db.all,"SELECT owner FROM phone_numbers WHERE digits=?",{s})
  if not rows or not rows[1] then return reject(p,"Unknown number.")end
  s=rows[1].owner
 end
 s=s:upper()
 if s==p.citizenid or #s~=8 or s:match("[^A-Z0-9]") then return reject(p,"Enter another phone number.")end
 if LM.players.getCharacter(s) and numberFor(s) then return s end
 reject(p,"Character unavailable.")
end
local function compose(p,id,gps)
 local text
 if gps then
  if not p:confirm("Phone / Send location","Share your coordinates with "..display(id).."?") or not unlocked(p)then return end
  local pos=p:position()
  if not pos then return reject(p,"Position unavailable.")end
  text=("Location: X %.1f, Y %.1f, Z %.1f"):format(pos.x,pos.y,pos.z)
 else text=inputText(p,"Message to "..display(id),"Text",160)end
 if not text or not unlocked(p) then return end
 if not LM.events.cooldown(p.source,"send",2)then return reject(p,"Wait two seconds between messages.")end
 if not LM.players.getCharacter(id)then return reject(p,"Character unavailable.")end
 if not unlocked(p)then return end
 local args={p.citizenid,id,text,os.time()}
 if sql(db.run,"INSERT INTO phone_sms(sender,recipient,body,sent_at) VALUES(?,?,?,?)",args)~=1 then return reject(p)end
 local recipient=LM.players.getPlayerByCitizenId(id)
 if unlocked(recipient) then recipient:notify("New message from "..display(p.citizenid).."  /phone")end
 if unlocked(p)then p:notify("Sent to "..display(id),"success")end
end

local lines,views={},{}
local serial=math.random(1,90000000)
local home
local function canTalk()
 for _,entry in commands() do if entry.resource=="voice" then return true end end
 return false
end
local function connected(line)
 for i,p in line.parties do
  if not unlocked(p) or p.source~=line.ids[i] then return false end
 end
 local first,second=player(line.ids[1]),player(line.ids[2])
 return first and second and first.zone==second.zone
end
local function signal(line,mode)
 for i,id in line.ids do
  LM.network.send(id,"leonidamp:phone:status",mode or (i==1 and "dialing" or "incoming"),display(line.parties[3-i].citizenid))
 end
 for _,p in line.parties do if views[p] and unlocked(p)then LM.events.thread(home,p)end end
end
local function endCall(line,message)
 if not line or lines[line.ids[1]]~=line then return end
 for _,id in line.ids do lines[id]=nil end
 signal(line,"idle")
 if line.channel then for _,id in line.ids do emit("voice:leave",id,line.channel)end end
 for _,p in line.parties do if present(p)then p:notify(message or "Call ended.")end end
end
local function startCall(p,id)
 if not unlocked(p)then return end
 local target=LM.players.getPlayerByCitizenId(id)
 if target==p or not unlocked(target) then return reject(p,"Contact unavailable.")end
 if lines[p.source] or lines[target.source] then return reject(p,"Line busy.")end
 local line={parties={p,target},ids={p.source,target.source},untilTime=now()+25}
 if not canTalk() or not connected(line) then return reject(p,"Voice unavailable or in a different zone.")end
 if not LM.events.cooldown(p.source,"ring",10) then return reject(p,"Wait before calling again.")end
 for _,src in line.ids do lines[src]=line end
 signal(line)
 p:notify("Calling "..display(id).."  /hangup to cancel","info",8000)
 target:notify("Call from "..display(p.citizenid).."  /answer or /hangup","info",10000)
end
local function answer(p,line)
 if not line or line.parties[2]~=p or lines[p.source]~=line or line.channel then return reject(p,"No incoming call.")end
 if line.untilTime<=now() or not canTalk() or not connected(line) then return endCall(line,"Call unavailable.")end
 serial=(serial+1)%100000000
 line.channel=1000000000+serial
 signal(line,"active")
 for _,user in line.parties do
  emit("voice:join",user.source,line.channel,"phone")
  user:notify("Call accepted. Use your talk key. Nearby players can hear you. /hangup","info",9000)
 end
end
local function inspect(stop)
 for src,line in table.clone(lines) do
  if src~=line.ids[1] then continue end
  if stop then endCall(line)
  elseif not line.channel and now()>=line.untilTime then endCall(line,"No answer.")
  elseif not connected(line)then endCall(line,"Call interrupted.")end
 end
end
LM.events.on("playerUnloaded",function(p,_,id)views[p]=nil endCall(lines[id])end)
LM.lifecycle.listen("player_left",function(actor)endCall(lines[actor.id])end)
LM.lifecycle.listen("resource_stopping",function()inspect(true)end)
LM.lifecycle.listen("other_resource_stopping",function(id)if id=="voice" or id=="leonidamp_core" then inspect(true)end end)
LM.lifecycle.every(1000,function()inspect(false)end)
local function register(name,help,fn)
 LM.events.registerCommand(name,{playersOnly=true,help=help},function(ctx)fn(ctx.player,lines[ctx.source])end)
end
register("answer","Answer an incoming phone call",answer)
register("hangup","End, cancel or decline a phone call",function(p,line)
 if line then endCall(line)else reject(p,"No current call.")end
end)

local function edit(p,id,alias,remove)
 local owner=p.citizenid
 if remove then
  if not alias or not p:confirm("Phone / Remove contact","Remove "..alias.."?") or not unlocked(p)then return end
  if not sql(db.run,"DELETE FROM phone_contacts WHERE owner_id=? AND peer=?",{owner,id})then return reject(p)end
  if unlocked(p)then p:notify("Contact removed.")end
  return
 end
 local label=inputText(p,"Save "..display(id),"Contact name",24)
 if not label then return end
 local count=sql(db.run,upsert,{owner,id,label,owner,owner,id})
 if not count then return reject(p)end
 if count==0 then return reject(p,"Remove a contact first (100 max).")end
 if unlocked(p)then p:notify("Contact saved.","success")end
end
local reserved={Home=true,Contacts=true,Messages=true,Wallet=true}
local function thread(p,id)
 local me=p.citizenid
 while unlocked(p) do
  local messages=sql(db.all,[[SELECT sender,body,sent_at FROM phone_sms WHERE sent_at>=? AND
    ((sender=? AND recipient=?) OR (sender=? AND recipient=?)) ORDER BY sent_at DESC LIMIT 30]],{expiry(),me,id,id,me})
  if not messages then return reject(p) end
  local rows={row("Write message","send","send"),row("Refresh","refresh","clock")}
  for _,m in messages do table.insert(rows,row(m.sender==me and "You" or display(id),"send",nil,m.body))end
  local action,_,back=view(p,"Conversation",display(id),rows)
  if not action then return back end
  if action=="send" then compose(p,id,false)end
 end
end
local function card(p,id,alias)
 local list={
  row("Write message","send","paper"),row("Share location","share","pin"),
  row(alias and "Rename contact" or "Save contact","save","person"),row("Voice call","call","phone")
 }
 if alias then table.insert(list,row("Remove contact","remove","cross"))end
 table.insert(list,row("Conversation","thread","paper"))
 local label=alias or display(id)
 if reserved[label] then label=label.." ("..display(id)..")"end
 local key,_,back=view(p,label,alias and display(id) or "Phone number",list)
 if not key or not unlocked(p)then return back end
 if key=="call" then startCall(p,id) return
 elseif key=="thread" then return thread(p,id)
 elseif key=="save" or key=="remove" then edit(p,id,alias,key=="remove")
 elseif key=="send" or key=="share" then compose(p,id,key=="share")end
 return unlocked(p)
end
local function newPeer(p,message)
 local id=code(p,message and "New message" or nil)
 if not id then return unlocked(p) end
 if message then compose(p,id,false) return unlocked(p)else return card(p,id)end
end
local function browse(p,inbox)
 local id=p.citizenid
 local heading=inbox and "Messages" or "Contacts"
 local data=sql(db.all,inbox and recent or "SELECT peer, alias FROM phone_contacts WHERE owner_id=? ORDER BY alias LIMIT 100",inbox and {id,id,expiry()} or {id})
 if not data then return reject(p)end
 if #data==0 then
  local empty=inbox and "No messages in the last 30 days" or "No saved contacts"
  local selected,_,back=view(p,heading,empty,{row(inbox and "New message" or "Add contact",nil,"plus","Enter a phone number")})
  if selected then
   if not inbox then return newPeer(p,false)end
   return newPeer(p,true)
  end
  return back
 end
 if inbox then
  for _,v in data do v.peer=v.sender==id and v.recipient or v.sender end
 end
 preload(data,"peer")
 local list={}
 for i,v in data do
  if inbox then
   local outward=v.sender==id
   local age=math.max(0,(os.time()-tonumber(v.sent_at))//60)
   list[i]=row((outward and "To " or "From ")..display(v.peer),nil,nil,v.body,age<60 and age.."m" or (age//60).."h")
  else list[i]=row(v.alias,nil,"person",nil,display(v.peer))end
 end
 table.insert(list,row(inbox and "New message" or "Add contact","new","plus"))
 while unlocked(p)do
  local index,_,back=view(p,heading,inbox and "Latest 24  /  Select to reply" or "Saved on this character",list)
  if not index then return back end
  if index=="new" then return newPeer(p,inbox)end
  local target=data[index]
  if not target or not card(p,target.peer,target.alias)then return end
 end
end
local owners = {
	taxi = "taxi", fares = "taxi", bill = "bills", id = "id",
	duty = "jobs", applications = "jobcenter", ads = "ads",
}
local serviceApps = {
	{ "Banking", "bank", "bank" }, { "Garage", "garage", "car" }, { "Taxi", "taxi", "pin" }, { "Jobs", "jobs", "work" },
	{ "Bills", "bills", "paper" }, { "Ads", "ads", "send" }, { "ID Card", "identity", "id" }, { "Dispatch", "dispatch", "alert" },
 { "Tweets","tweets","send" },{ "Groups","groups","people" },{ "Camera","camera","eye" },{ "Gallery","gallery","star" },
}


local function launch(p,key)
 if not owners[key] or not unlocked(p)then return end
 for _,cmd in commands() do
  if cmd.resource=="leonidamp_"..owners[key] and cmd.name==key then
   LM.network.send(p.source,"leonidamp:phone:launch",key)
   return
  end
 end
 reject(p,"This service is not running.")
end
local function nearby(p,title,kinds)
 local options={}
 for _,kind in kinds do
  local entries=LM.registry.getPlaces(kind)
  if not unlocked(p)then return end
  local origin=p:position()
  if not origin then continue end
  for _,spot in entries or {} do
   local rules=spot.data or {}
   if rules.gang and rules.gang~=p.gang.name or rules.job and rules.job~=p.job.name then continue end
   local meters=LM.lib.distance(origin,spot)
   local coords=("X %.0f   Y %.0f   /   %s"):format(spot.x,spot.y,kind)
   local pin=row(spot.label or spot.name,spot.id,"pin",coords,("%.0f m"):format(meters))
   pin.distance=meters
   table.insert(options,pin)
  end
 end
 if #options==0 then p:notify("No locations available.")return true end
 table.sort(options,function(x,y)return x.distance<y.distance end)
 local id,_,back=view(p,title,"Travel there first. Select a nearby location to use it.",{table.unpack(options,1,math.min(12,#options))})
 if id and unlocked(p)then LM.network.send(p.source,"leonidamp:phone:launch","place",id)end
 return back
end
local function centers(p)return nearby(p,"Job centers",{"jobcenter"})end
local function unavailable(p,name)reject(p,name.." unavailable.")return true end
local function route(p,key)
 if key=="counter" then return nearby(p,"Bank locations",{"bank","atm"})end
 if key=="center" then return centers(p) end
 if key=="directory" then
  local jobs=call("leonidamp_jobcenter","phoneDirectory")
  if not jobs or #jobs==0 then return unavailable(p,"Job directory")end
  local chosen,_,back=view(p,"Job directory","Select a role to find a job center",jobs)
  if chosen then return centers(p)end
  return back
 end
 if key=="transfer" or key=="history" then emit("leonidamp:phone:bank",p.source,p.citizenid,key)
 elseif key=="post" or key=="bills" then emit("leonidamp:phone:"..key,p.source,p.citizenid)
 else launch(p,key)end
end
local function menu(p,title,sub,options)
 local key,_,back=view(p,title,sub,options)
 if not key or not unlocked(p)then return back end
 return route(p,key)
end
local apps={}
local function uid()
 return ("%d-%09d-%09d"):format(os.time(),math.random(1,999999999),math.random(1,999999999))
end
local function throttle(p)
 if not unlocked(p) then return true end
 if not LM.events.cooldown(p.source,"social",2) then
  reject(p,"Please wait two seconds.")
  return true
 end
 return false
end
local function ago(m)
 local minutes=math.max(0,(os.time()-tonumber(m.sent_at))//60)
 return minutes<60 and minutes.."m" or (minutes//60).."h"
end
function apps.tweets(p)
 while unlocked(p) do
  local feed=sql(db.all,"SELECT post_id,sender,body,sent_at FROM phone_tweets WHERE sent_at>=? ORDER BY sent_at DESC,post_id DESC LIMIT 30",{expiry()})
  if not feed then return reject(p)end
  preload(feed,"sender")
  local rows={row("Post tweet","post","plus"),row("Refresh","refresh","clock")}
  for _,m in feed do table.insert(rows,row("@"..display(m.sender),m,nil,m.body,ago(m)))end
  local action,_,back=view(p,"Tweets","Public / Select your tweet to delete",rows)
  if not action then return back end
  if action=="post" then
   local body=inputText(p,"New tweet","Public post",160)
   if body and not throttle(p) and sql(db.run,"INSERT INTO phone_tweets(post_id,sender,body,sent_at) VALUES(?,?,?,?)",{uid(),p.citizenid,body,os.time()})~=1 then reject(p)end
  elseif type(action)=="table" then
   if action.sender==p.citizenid then
    if p:confirm("Phone / Delete tweet",action.body) and unlocked(p) then
     if not sql(db.run,"DELETE FROM phone_tweets WHERE post_id=? AND sender=?",{action.post_id,p.citizenid}) then reject(p)end
    end
   elseif not card(p,action.sender) then return end
  end
 end
end

local function notifyMember(id,message)
 local other=LM.players.getPlayerByCitizenId(id)
 if unlocked(other) then other:notify(message)end
end
local function room(p,g)
 local me,gid=p.citizenid,g.group_id
 while unlocked(p) do
  local members=sql(db.all,"SELECT member,accepted FROM phone_members WHERE group_id=? ORDER BY member LIMIT 24",{gid})
  if not members then return reject(p)end
  preload(members,"member")
  local allowed=g.owner==me
  local names={display(g.owner)}
  for _,m in members do
   if m.accepted==1 then
    allowed=allowed or m.member==me
    table.insert(names,display(m.member))
   end
  end
  if not allowed then return true end
  local messages=sql(db.all,"SELECT sender,body,sent_at FROM phone_chat WHERE group_id=? AND sent_at>=? ORDER BY sent_at DESC,post_id DESC LIMIT 30",{gid,expiry()})
  if not messages then return reject(p)end
  preload(messages,"sender")
  local rows={row("Write message","write","send"),row("Refresh","refresh","clock"),row("Members","members","people",nil,tostring(#names))}
  if me==g.owner then table.insert(rows,row("Invite by number","invite","plus"))
  else table.insert(rows,row("Leave group","leave","cross"))end
  for _,m in messages do table.insert(rows,row(m.sender==me and "You" or display(m.sender),"write",nil,m.body,ago(m)))end
  local action,_,back=view(p,"Group chat",g.title,rows)
  if not action then return back end
  if action=="members" then
   local list={}
   for i,name in names do table.insert(list,row(name,nil,"person",nil,i==1 and "Owner" or nil))end
   local pick,_,previous=view(p,"Members",g.title,list)
   if not pick and not previous then return end
  elseif action=="invite" and me==g.owner then
   local id=code(p,"Invite member")
   if id and not throttle(p) then
    local count=sql(db.run,[[INSERT INTO phone_members(group_id,member,accepted)
     SELECT ?,?,0 WHERE (SELECT COUNT(*) FROM phone_members WHERE group_id=?)<24
     AND (SELECT COUNT(*) FROM phone_members WHERE member=?)<30 ON CONFLICT DO NOTHING]],{gid,id,gid,id})
    if count==1 then
     notifyMember(id,"Group invitation / "..g.title)
     if unlocked(p)then p:notify("Invitation sent.")end
    else reject(p,"Already invited or group limit reached.")end
   end
  elseif action=="leave" and me~=g.owner then
   if p:confirm("Phone / Leave group",g.title) and unlocked(p)then
    if sql(db.run,"DELETE FROM phone_members WHERE group_id=? AND member=?",{gid,me}) then return true end
    reject(p)
   end
  elseif action=="write" then
   local body=inputText(p,"Group message",g.title,160)
   if body and not throttle(p) then
    local count=sql(db.run,[[INSERT INTO phone_chat(group_id,post_id,sender,body,sent_at)
     SELECT ?,?,?,?,? WHERE EXISTS(SELECT 1 FROM phone_groups WHERE group_id=? AND owner=?)
     OR EXISTS(SELECT 1 FROM phone_members WHERE group_id=? AND member=? AND accepted=1)]],{gid,uid(),me,body,os.time(),gid,me,gid,me})
    if count==1 then
     if me~=g.owner then notifyMember(g.owner,"Message / "..g.title)end
     for _,m in members do if m.member~=me and m.accepted==1 then notifyMember(m.member,"Message / "..g.title)end end
    else reject(p)end
   end
  end
 end
end
function apps.groups(p)
 local me=p.citizenid
 while unlocked(p) do
  local groups=sql(db.all,[[SELECT group_id,owner,title,1 AS accepted FROM phone_groups WHERE owner=?
   UNION ALL SELECT g.group_id,g.owner,g.title,m.accepted FROM phone_members m
   JOIN phone_groups g ON g.group_id=m.group_id WHERE m.member=? ORDER BY title LIMIT 40]],{me,me})
  if not groups then return reject(p)end
  local rows={row("Create group","create","plus"),row("Refresh","refresh","clock")}
  for _,g in groups do table.insert(rows,row(g.title,g,"people",nil,g.owner==me and "Owner" or g.accepted==1 and "Joined" or "Invite"))end
  local action,_,back=view(p,"Groups","Chats and invitations",rows)
  if not action then return back end
  if action=="create" then
   local name=inputText(p,"Create group","Group name",28)
   if name and not throttle(p) and sql(db.run,[[INSERT INTO phone_groups(group_id,owner,title)
    SELECT ?,?,? WHERE (SELECT COUNT(*) FROM phone_groups WHERE owner=?)<10]],{uid(),me,name,me})~=1 then reject(p,"Unable to create group (10 max).")end
  elseif type(action)=="table" then
   if action.owner~=me and action.accepted~=1 then
    local decision,_,previous=view(p,"Invitation",action.title.." / "..display(action.owner),{row("Join group","join","people","Includes recent history"),row("Decline","decline","cross")})
    if decision and unlocked(p) then
     local stmt=decision=="join" and "UPDATE phone_members SET accepted=1 WHERE group_id=? AND member=?" or "DELETE FROM phone_members WHERE group_id=? AND member=?"
     if not sql(db.run,stmt.." AND accepted=0",{action.group_id,me})then reject(p)end
    elseif not previous then return end
   elseif not room(p,action)then return end
  end
 end
end
local function photos(p,title)
 local _,_,back=view(p,title,display(p.citizenid),{{label="Local photos",disabled=true}})
 return back
end
function apps.camera(p)return photos(p,"Camera")end
function apps.gallery(p)return photos(p,"Gallery")end

function apps.bank(p)
 local summary="Bank "..LM.currency(p:getMoney("bank")).."   /   Cash "..LM.currency(p:getMoney("cash"))
 return menu(p,"Banking",summary,{
  row("Transfer money","transfer","send","Send to a character code"),
  row("Transaction history","history","paper"),
  row("Bank or ATM","counter","bank","Deposit or withdraw at a nearby counter")
 })
end
function apps.jobs(p)
 local job=p.job
 local list={row(job.onDuty and "Go off duty" or "Go on duty","duty","clock"),
  row("Job directory","directory","work","Browse roles and starting pay"),
  row("Visit job center","center","pin","Apply, change jobs or resign in person")}
 if job.grade.isBoss then list[4]=row("Review applications","applications","people")end
 return menu(p,"Jobs",job.label.." / "..(job.grade.label or job.grade.name or "Staff"),list)
end
function apps.taxi(p)
 local state=call("leonidamp_taxi","phoneStatus",p.source,p.citizenid)
 if not state then return unavailable(p,"Taxi service")end
 local list={row(state.action,"taxi","pin",state.detail)}
 if state.driver then list[2]=row("Driver fares","fares","car","Manage rides and find fares")end
 return menu(p,"Taxi",state.summary,list)
end
function apps.bills(p)
 local state=call("leonidamp_bills","phoneStatus",p.source,p.citizenid)
 if not state then return unavailable(p,"Billing service")end
 local list={row("Review and pay","bills","paper","Open invoices and payment options")}
 if state.issue then list[2]=row("Issue bill","bill","plus","Bill a nearby customer")end
 return menu(p,"Bills",state.summary,list)
end
function apps.ads(p)
 local price=call("leonidamp_ads","phonePrice")
 if type(price)~="number" then return unavailable(p,"Ads")end
 return menu(p,"Ads","City classifieds",{row("Browse ads","ads","paper"),row("Post an ad","post","send","Review before publishing",LM.currency(price))})
end
-- How many calls wait for somebody on duty (leonidamp_incidents).
local function openCalls(p)
 local job=p.job
 if not job.onDuty then return 0 end
 local ok,list=pcall(call,"leonidamp_incidents","active")
 if not ok or type(list)~="table"then return 0 end
 local n=0
 for _,one in list do
  if type(one)=="table" and type(one.jobs)=="table" and (table.find(one.jobs,job.type) or table.find(one.jobs,job.name))then n+=1 end
 end
 return n
end
function apps.dispatch(p)
 local waiting=openCalls(p)
 if waiting>0 then
  local choice,_,back=view(p,"Dispatch",waiting.." open",{
   row("Open calls","board","alert","Who is going, respond, or just the route",tostring(waiting)),
   row("Ask for help","ask","send","Share your location with police and medics")})
  if not choice or not unlocked(p)then return back end
  if choice=="board"then pcall(call,"leonidamp_incidents","open",p.source)return end
 end
 local body=inputText(p,"Dispatch","In-game police or medical assistance",150)
 if body and p:confirm("Phone / Dispatch","Share your location and send this request?") and unlocked(p)then
  emit("leonidamp:phone:dispatch",p.source,p.citizenid,body)
 end
end
function apps.identity(p)launch(p,"id")end
function apps.garage(p)
 local cars=p:getVehicles()
 if not unlocked(p)then return end
 if not cars then return unavailable(p,"Vehicle records")end
 local entries={row("Use garage","garage","car","Store or collect a vehicle at a garage"),row("Impound","impound","key","Release a vehicle at the impound")}
 for i,v in cars do
  local status="Out"
  if v.state=="impound" then status="Impounded" elseif v.state=="stored" then status="Stored / "..(v.garage or "Garage")end
  table.insert(entries,row(v.label or v.model or "Vehicle",i,"car",status,v.plate))
 end
 local key,_,back=view(p,"Garage",#cars.." owned vehicles",entries)
 if not key or not unlocked(p)then return back end
 if type(key)=="number" then key=cars[key].state=="impound" and "impound" or "garage"end
 return nearby(p,key=="garage" and "Garages" or "Impound lots",{key})
end
apps[1]=function(p)return newPeer(p,false)end
apps[2]=function(p)return browse(p,true)end
apps[3]=function(p)return browse(p,false)end
apps[4]=function(p)
 local _,_,back=view(p,"Wallet","Current balances",{
  row("Cash",nil,"cash",nil,LM.currency(p:getMoney("cash"))),row("Bank",nil,"bank",nil,LM.currency(p:getMoney("bank")))
 })
 return back
end
local function icons(p,line)
 local grid={row("New contact",nil,"plus","Call, message or save a number"),row("Messages",nil,"paper","Inbox and sent messages"),
  row("Contacts",nil,"person","Send a text or share your location"),row("Wallet",nil,"wallet","Cash and bank balances")}
 if line then
  local inbound=line.parties[2]==p
  local peer=display(line.parties[inbound and 1 or 2].citizenid)
  if inbound and not line.channel then table.insert(grid,row("Answer","answer","phone",nil,peer))end
  table.insert(grid,row(line.channel and "End call" or inbound and "Decline" or "Cancel call","hangup","cross",nil,peer))
 end
 for _,app in serviceApps do table.insert(grid,row(table.unpack(app)))end
 return grid
end
home=function(p)
 while unlocked(p)do
  local session,line={},lines[p.source]
  views[p]=session
  local choice=view(p,"Home",p.fullname.."  /  "..display(p.citizenid),icons(p,line))
  if views[p]~=session then return end
  views[p]=nil
  if choice=="answer" then return answer(p,line)end
  if choice=="hangup" then return endCall(line)end
  local fn=apps[choice]
  if not fn or not unlocked(p) or not fn(p)then return end
 end
end
local function open(p,shortcut)
 if not unlocked(p)then return reject(p,"You need a phone and must be free to use it.")end
 if not online then return reject(p)end
 if not LM.events.cooldown(p.source,"open",0.6)then return end
 if not numberFor(p.citizenid) then return reject(p)end
 local fn=apps[shortcut]
 if fn and not fn(p) then return end
 if unlocked(p)then home(p)end
end
LM.registry.registerUsableItem("phone",function(p) open(p) end)
for id,def in models do
 LM.registry.registerItem(id,{label=def.label,weight=def.weight,description=def.description,stack=false})
 LM.registry.registerUsableItem(id,function(p) open(p) end)
end
local shortcuts={tweets="tweets",groups="groups",camera="camera",gallery="gallery",bank="bank",garage="garage",jobs="jobs",dispatch="dispatch",ads="ads",contacts=3,messages=2}
LM.events.registerCommand("phone",{playersOnly=true,help="Open your phone",
 args={{name="app",type="string",optional=true}}},function(ctx,args)
 open(ctx.player,shortcuts[args.app])
end)
