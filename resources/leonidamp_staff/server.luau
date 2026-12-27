-- LeonidaMP Staff | AGPL compatibility. See the resource licence and attribution.
local N,L,X=LM.network,LM.lifecycle,LM.players
local prefix="leonidamp:staff:"
local function send(id,event,...) N.send(id,prefix..event,...) end
local function page(id,action,data) send(id,"nui",{action=action,data=data}) end
local function inputTable(x) return type(x)=="table" and x or {} end
local function read(k) return inputTable(store.get(k)) end
local function save(k,data)
    local ok,e=pcall(store.set,k,data)
    if not ok then print("[lmstaff] could not save "..k..": "..tostring(e)) end
end
local function push(list,row,limit)
    table.insert(list,1,row)
    while #list>limit do table.remove(list) end
end
local function find(rows,id)
    local n=tonumber(id)
    for _,r in ipairs(rows) do if r.id==n then return r end end
end
local function text(v,limit,collapse)
    if type(v)~="string" then return nil end
    local line=v:gsub("%c"," ")
    if collapse then line=line:gsub("%s+"," ") end
    line=line:match("^%s*(.-)%s*$")
    return line~="" and line:sub(1,limit or 300) or nil
end
local function session(n)
    if not n then return nil end
    local ok,v=pcall(player,n)
    if ok then return v end
end
local function online()
    local ok,list=pcall(players)
    return ok and inputTable(list) or {}
end
local function keys(p)
    local out={}
    if p and p.key then out[1]="license:"..p.key end
    if p and type(p.fluxer)=="table" and p.fluxer.id then table.insert(out,"fluxer:"..tostring(p.fluxer.id)) end
    return out
end
local function key(n)
    local p=session(n)
    return p and p.key and "license:"..p.key or nil
end
local function locate(k)
    if not k then return end
    for _,p in ipairs(online()) do if key(p.id)==k then return p.id end end
end
local function name(n)
    local x=X.getPlayer(n)
    return x and x.fullname or (session(n) or {}).name or "#"..tostring(n)
end
local function label(n) return name(n).." ["..n.."]" end
local function pos(n)
    local v=(session(n) or {}).pos
    if v then return {x=v.x,y=v.y,z=v.z} end
end
local function core(id,op,args)
    local ok,a,b=pcall(LM.core.lmstaff,id,op,args or {})
    if ok then return a,b end
    return nil,tostring(a)
end
local epochs, active = {}, {}
local function revoke(id)
    epochs[id]=nil
    active[id]=nil
    pcall(anticheat.exempt,id,false)
    if spectating and spectating(id) then spectate(id,nil) end
end
provide("revoke",function(id)
    if invoking()~="leonidamp_core" then return false end
    revoke(id)
    return true
end)
local function epoch(id)
    if not epochs[id] then epochs[id]={} end
    return epochs[id]
end
local function reset(id)
    revoke(id)
    send(id,"revoked")
end
L.listen("leonidamp:playerUnloaded",reset)
L.listen("other_resource_stopping",function(name)
    if name=="leonidamp_core" then
        for id in epochs do reset(id) end
    end
end)
local sdkMethods={
    ["money.add"]="addMoney",["money.set"]="setMoney",["money.remove"]="removeMoney",
    ["item.add"]="addItem",["item.remove"]="removeItem",
}
local function mutate(id,x,method,...)
    -- Platform admins may use the standard economy SDK without a group.
    if is_admin(id) and sdkMethods[method] then return x[sdkMethods[method]](x,...) end
    local auth=core(id,"authority")
    if not is_admin(id) and (not auth or auth.group~=(X.getPlayer(id) or {}).group) then return false end
    return call("leonidamp_core","lmstaff",id,"mutate",{group=auth and auth.group,target=x.source,citizenid=x.citizenid,
        method=method,values={...}})
end
local function rank(group) return (LM.sdk.shared.groups[group] or {}).level or 0 end
local function level(id) return is_admin(id) and 1000 or rank((X.getPlayer(id) or {}).group) end
local function title(id)
    local group=(X.getPlayer(id) or {}).group
    local info=LM.sdk.shared.groups[group]
    if info and group~="user" then return info.label or group end
    return is_admin(id) and "Server admin" or nil
end
local permissions={"panel"}
for category,items in {
    players="view teleport spectate freeze slap revive warn kick notes message identifiers",
    bans="view temp perm offline edit remove",server="announce cleanup resources world bringall",
    rp="view money items job",tools="noclip godmode teleport vehicles",logs="view",audit="view",
    access="manage",reports="handle"
} do
    for field in items:gmatch("%S+") do table.insert(permissions,category.."."..field) end
end
local function grants(id)
    local result={}
    local x=X.getPlayer(id)
    local admin=is_admin(id)
    local auth=not admin and core(id,"authority")
    -- The SDK mirror may still hold yesterday's group or another character.
    if not admin and (not auth or not x or x.group~=auth.group or x.citizenid~=auth.citizenid) then return result end
    if admin or x and x.group=="owner" then
        for _,perm in permissions do result[perm]=true end
    elseif x then
        for _,role in ipairs(Config.order) do
            if not x:isAtLeast(role) then continue end
            for _,v in ipairs(Config.ranks[role] or {}) do result[v]=true end
        end
        for _,perm in permissions do
            if not result[perm] and x:can("lmstaff."..perm) then result[perm]=true end
        end
    end
    if not admin and (result["access.manage"] or result["server.resources"]) and auth.temporary then
        result["access.manage"]=nil
        result["server.resources"]=nil
    end
    result["players.spectate"]=admin==true
    return result
end
local function can(id,k) return grants(id)[k]==true end
local function higher(id,n)
    if id==n then return true end
    if X.getPlayer(n) then return core(id,"outranks",{target=n})==true end
    return is_admin(id) or not is_admin(n)
end
local boot=os.time()
local history,warnings,notes,seen,samples=read("logs"),read("warns"),read("notes"),read("seen"),read("samples")
local function log(id,action,target,detail)
    local actor=id==0 and "Console" or label(id)
    push(history,{t=os.time(),actor=actor,target=target,detail=detail,action=action},Config.keep.logs)
    save("logs",history)
    print("[lmstaff] "..actor.." "..action.." "..(target or "").." "..(detail or ""))
end
local routes,extras,positions={},{},{}
local function route(path,permission,fn)
    routes[path]={check=permission,handle=fn}
end
local gone="They left."
local noCharacter="They have no character yet."
local function target(path,permission,fn)
    route(path,permission,function(id,a)
        local n=tonumber(a.target)
        if not session(n) then return false,gone end
        if not higher(id,n) then return false,"They are your rank or above." end
        return fn(id,n,a)
    end)
end
local function character(path,permission,fn)
    route(path,permission,function(id,a)
        local n=tonumber(a.target)
        local x=n and X.getPlayer(n)
        if not x then return false,noCharacter end
        return fn(id,n,x,a)
    end)
end
local function data(v) return true,nil,v end
local function failed(why) return false,"Couldn't ("..tostring(why)..")." end
local function authorize(id,path)
    local r=routes[path]
    if not r then return nil,"Unknown request." end
    local allowed=grants(id)
    if not allowed.panel or r.check and not allowed[r.check] then return nil,"You don't have access to that." end
    return r.handle
end
local function invoke(fn,id,a,path)
    local ticket=epoch(id)
    local success,ok,msg,payload=pcall(fn,id,inputTable(a))
    if epochs[id]~=ticket or (routes[path] and not authorize(id,path)) then return {ok=false,message="Access changed."} end
    if success then return {ok=ok==true,message=msg,data=payload} end
    print("[lmstaff] "..path.." failed: "..tostring(ok))
    return {ok=false,message="Something went wrong. It's in the server log."}
end
local function listen(k,f,rate,window)
    if rate then N.limit(prefix..k,rate,window or 5000) end
    N.listen(prefix..k,f)
end
listen("call",function(id,seq,path,a)
    if type(seq)~="number" or type(path)~="string" then return end
    LM.events.thread(function()
        local fn,err=authorize(id,path)
        send(id,"reply",seq,fn and invoke(fn,id,a,path) or {ok=false,message=err})
    end)
end,40)
provide("can",function(id,p) return can(tonumber(id) or -1,tostring(p)) end)
provide("run",function(src,path,a)
    local id=tonumber(src)
    if not id then return false,"Unknown request." end
    local fn,err=authorize(id,tostring(path))
    if not fn then return false,err end
    local ticket=epoch(id)
    L.after(0,function()
        if epochs[id]~=ticket then return end
        LM.events.thread(function()
            local current,why=authorize(id,path)
            send(id,"ran",current and invoke(current,id,a,path) or {ok=false,message=why})
        end)
    end)
    return true
end)

local bans=read("bans")
local serial=store.get("nextBan") or 1
local function valid(b) return b.active and (b.expires==0 or os.time()<b.expires) end
local function matchBan(ids)
    for _,b in ipairs(bans) do
        if not valid(b) then continue end
        for _,k in ipairs(b.ids or {}) do if table.find(ids,k) then return b end end
    end
end
provide("isBanned",function(k) return matchBan({tostring(k)})~=nil end)
local function explain(b)
    local untilText=b.expires==0 and "permanently" or "until "..os.date("!%b %d %Y %I:%M %p UTC",b.expires)
    return "You are banned from "..Config.serverName.." "..untilText..". Reason: "..(b.reason or "none").." (ban #"..b.id..")"
end
L.listen("player_connecting",function(p)
    if type(p)~="table" then return end
    local b=matchBan(keys(p))
    if b then connecting.done(p,explain(b)) end
end)
L.listen("player_joined",function(p)
    if type(p)~="table" or not p.id then return end
    local ids=keys(session(p.id))
    local b=matchBan(ids)
    if b then return kick(p.id,explain(b)) end
    if not ids[1] then return end
    local entry=seen[ids[1]] or {key=ids[1]}
    entry.name,entry.fluxer,entry.seen=p.name,ids[2],os.time()
    seen[ids[1]]=entry
end)
local function recent()
    local sorted={}
    for _,row in seen do table.insert(sorted,row) end
    table.sort(sorted,function(a,b) return (a.seen or 0)>(b.seen or 0) end)
    return sorted
end
L.listen("player_left",function(p)
    if type(p)~="table" or not p.id then return end
    positions[p.id]=nil
    revoke(p.id)
    for _,row in seen do if row.lastId==p.id then row.seen=os.time() end end
    for i,row in recent() do if i>Config.keep.seen then seen[row.key]=nil end end
    save("seen",seen)
end)
L.every(60000,function()
    for _,p in ipairs(online()) do
        local row=seen[key(p.id)]
        if row then
            row.lastId=p.id
            row.char=(X.getPlayer(p.id) or {}).fullname or row.char
        end
    end
end)
L.every(600000,function()
    table.insert(samples,{t=os.time(),n=#online()})
    while #samples>144 do table.remove(samples,1) end
    save("samples",samples)
end)
local function expiration(id,value)
    local h=math.floor(tonumber(value) or -1)
    if h==0 then return can(id,"bans.perm") and 0 or nil end
    if table.find(Config.durations,h) and (can(id,"bans.temp") or can(id,"bans.perm")) then return os.time()+h*3600 end
end
local badDuration="You can't give a ban that long."
local function ban(id,a,n)
    local entry=not n and seen[a.key]
    if not n and not entry then return false,"Pick someone from the list." end
    local expires=expiration(id,a.hours)
    if not expires then return false,badDuration end
    local ids=n and keys(session(n)) or {entry.key,entry.fluxer}
    if #ids==0 then return false,"Their identifiers aren't known." end
    if not n and matchBan(ids) then return false,"They are banned already." end
    local b={id=serial,name=n and name(n) or entry.char or entry.name or "?",ids=ids,reason=text(a.reason) or "No reason given",
        by=name(id),created=os.time(),expires=expires,active=true,source=n and "panel" or "offline"}
    serial+=1
    table.insert(bans,1,b)
    save("bans",bans)
    save("nextBan",serial)
    local detail=b.reason
    if n then
        kick(n,explain(b))
        detail..=" · "..(expires==0 and "permanent" or math.floor(tonumber(a.hours)).."h")
    end
    log(id,n and "banned" or "banned (offline)",n and b.name.." ["..n.."]" or b.name,detail.." · #"..b.id)
    return true,"Banned (#"..b.id..")."
end
target("bans.player","bans.view",function(id,n,a) return ban(id,a,n) end)
route("bans.offline","bans.offline",function(id,a) return ban(id,a,nil) end)
for _,field in {"edit","remove"} do
    local path="bans."..field
    route(path,path,function(id,a)
        local b=find(bans,a.id)
        if not b then return false,"No such ban." end
        local edit=field=="edit"
        if edit then
            if a.hours~=nil then
                local t=expiration(id,a.hours)
                if not t then return false,badDuration end
                b.expires=t
            end
            b.reason=text(a.reason) or b.reason
        else b.active=false end
        save("bans",bans)
        log(id,edit and "edited ban" or "unbanned","#"..b.id.." "..tostring(b.name),edit and b.reason or nil)
        return true,edit and "Saved." or "Unbanned."
    end)
end
local function matches(q,...)
    if type(q)~="string" or q=="" then return true end
    return table.concat({...}," "):lower():find(q:lower(),1,true)~=nil
end
route("bans.list","bans.view",function(_,a)
    local rows={}
    for _,b in ipairs(bans) do
        if not a.all and not valid(b) then continue end
        if matches(a.q,tostring(b.name),tostring(b.reason),tostring(b.by),b.id,table.concat(b.ids or {}," ")) then
            table.insert(rows,{id=b.id,name=b.name,reason=b.reason,by=b.by,created=b.created,expires=b.expires,
                active=valid(b),source=b.source,idCount=#(b.ids or {}),tokenCount=0})
            if #rows==200 then break end
        end
    end
    return data(rows)
end)
route("logs.list","logs.view",function(_,a)
    local list={}
    for _,r in ipairs(history) do
        if matches(a.q,r.actor,r.action,r.target or "",r.detail or "") then table.insert(list,r) end
        if #list==200 then break end
    end
    return data(list)
end)

local settings=Config.reports or {}
local extension="leonidamp_staff_reports"
local tickets,submitted=read("reports"),{}
local number=store.get("nextReport") or (#tickets+1)
local function running(res)
    local _,err=call(res,"__lmstaff_probe")
    return type(err)=="string" and string.find(err,"provides no",1,true)~=nil
end
local function external() return settings.useExternalReports~=false and running(extension) end
local function counts()
    if external() then
        local c=call(extension,"counts")
        if type(c)=="table" then return {open=c.new or c.open or 0,claimed=c.progress or c.claimed or 0,ext=true} end
        return nil
    end
    local c={open=0,claimed=0}
    for _,r in tickets do
        if r.state=="new" then c.open+=1 elseif r.state=="progress" then c.claimed+=1 end
    end
    return c
end
local function persist()
    while #tickets>(settings.keep or 300) do
        local index=1
        for i,r in ipairs(tickets) do if r.state=="solved" then index=i break end end
        table.remove(tickets,index)
    end
    save("reports",tickets)
    save("nextReport",number)
end
local function card(r,detail)
    local v={id=r.id,title=r.title,at=r.at,state=r.state,msgs=#r.msgs,staff=r.staff and r.staff.name or nil,
        by={name=r.by.name,online=locate(r.by.key)}}
    if detail then v.chat=r.msgs v.solvedBy=r.solvedBy end
    return v
end
local function mine(id)
    local k,list=key(id),{}
    for i=#tickets,1,-1 do
        if tickets[i].by.key==k then table.insert(list,card(tickets[i],true)) end
        if #list==10 then break end
    end
    send(id,"pmine",list)
end
local function authors(r) return type(r.staff)=="table" and table.concat(r.staff,", ") or nil end
local missing="No such report."
local empty="Write something first."
local function body(a) return text(a.text,settings.maxText or 600,true) or "" end
local function owner(id) return {name=name(id),key=key(id)} end
local function append(r,role,author,line)
    table.insert(r.msgs,{from=role,name=author,text=line,at=os.time()})
end
route("reports.list","reports.handle",function(_,a)
    local list={}
    local filter=(a.filter=="all" or a.filter=="solved") and a.filter or "active"
    if external() then
        for _,r in inputTable(call(extension,"list",filter)) do
            table.insert(list,{id=r.id,at=r.at,title=r.title,state=r.state,msgs=r.msgs,by=r.by,staff=authors(r)})
        end
        table.sort(list,function(x,y) return x.id>y.id end)
        return data({list=list,ext=true})
    end
    for i=#tickets,1,-1 do
        local r=tickets[i]
        if filter=="all" or (r.state=="solved")== (filter=="solved") then table.insert(list,card(r,false)) end
    end
    return data({list=list})
end)
route("reports.detail","reports.handle",function(_,a)
    if external() then
        local r=call(extension,"detail",tonumber(a.id))
        if type(r)~="table" then return false,missing end
        r.staff,r.ext=authors(r),true
        return data(r)
    end
    local r=find(tickets,a.id)
    if not r then return false,missing end
    return data(card(r,true))
end)
route("reports.open","reports.handle",function(id)
    if not external() then return false,extension.." isn't running on this server." end
    pcall(call,extension,"open",id,"staff")
    return data({close=true})
end)
local function changeReport(id,a,reply)
    local line,state=body(a),a.state
    if reply then
        if line=="" then return false,empty end
    elseif not table.find({"new","progress","solved"},state) then return false,"Unknown state." end
    if external() then
        local req={id=tonumber(a.id)}
        if reply then req.text=line else req.state=state end
        return call(extension,"staffDo",id,reply and "msg" or "state",req)
    end
    local r=find(tickets,a.id)
    if reply and (not r or r.state=="solved") then return false,"That report is solved." end
    if not r then return false,missing end
    local solved=not reply and state=="solved"
    if reply then
        append(r,"staff",name(id),line)
        if r.state=="new" then r.staff=owner(id) r.state="progress" end
    else
        r.state=state
        if state~="new" then r.staff=r.staff or owner(id) end
        if solved then
            r.solvedBy,r.solvedAt=name(id),os.time()
            append(r,"system","System","Solved by "..r.solvedBy..".")
        end
    end
    persist()
    if not reply then log(id,solved and "solved report" or "set report","#"..r.id,not solved and state or nil) end
    local playerId=locate(r.by.key)
    if playerId then
        if solved then notice(playerId,"Your report #"..r.id.." was solved.")
        elseif reply then notice(playerId,"Staff answered your report #"..r.id..": /"..(settings.command or "report").." to read it.") end
        mine(playerId)
    end
    return true
end
for _,op in {"reply","state"} do
    route("reports."..op,"reports.handle",function(id,a) return changeReport(id,a,op=="reply") end)
end
local reports={}
local minimum=settings.minText or 5
function reports.create(id,a)
    local ts=os.time()
    local remaining=(submitted[id] or 0)+(settings.cooldown or 60)-ts
    if submitted[id] and remaining>0 then return false,"Wait "..remaining.." s before sending another report." end
    local author=owner(id)
    local n=0
    for _,r in tickets do if r.by.key==author.key and r.state~="solved" then n+=1 end end
    if n>=(settings.maxOpen or 3) then return false,"You have "..n.." open reports already: wait for staff to answer them." end
    local line=body(a)
    if #line<minimum then return false,"Tell staff a little more: at least "..minimum.." characters." end
    local cat=table.find(settings.categories or {},a.cat) and a.cat or "Report"
    local row={id=number,title=cat,state="new",at=ts,pos=pos(id),by=author,msgs={}}
    append(row,"player",author.name,line)
    submitted[id]=ts
    number+=1
    table.insert(tickets,row)
    persist()
    for _,p in ipairs(online()) do
        if can(p.id,"reports.handle") then
            notice(p.id,"New report #"..row.id.." from "..author.name..": "..line:sub(1,80))
            page(p.id,"badge",{reports=counts()})
        end
    end
    return true,"Report #"..row.id.." sent. Staff will look at it soon."
end
function reports.reply(id,a)
    local r=find(tickets,a.id)
    if not r or r.by.key~=key(id) then return false,missing end
    if r.state=="solved" then return false,"That report is solved: make a new one." end
    local line=body(a)
    if line=="" then return false,empty end
    append(r,"player",name(id),line)
    persist()
    local admin=r.staff and locate(r.staff.key)
    if admin then notice(admin,r.by.name.." answered in report #"..r.id..".") end
    return true
end
listen("p",function(id,seq,op,a)
    if type(seq)~="number" or not reports[op] then return end
    send(id,"reply",seq,invoke(reports[op],id,a,op))
    mine(id)
end,10)
if settings.command~=false then
    local cmd=settings.command or "report"
    register_command(cmd,function(id,args)
        if id==0 then return end
        if external() then return pcall(call,extension,"open",id,"player") end
        local line=table.concat(args or {}," ")
        if #line>=minimum then
            local _,message=reports.create(id,{cat="Other",text=line})
            return notice(id,message)
        end
        send(id,"pmenu",{cats=settings.categories or {"Player","Bug","Help","Other"}})
        mine(id)
    end,{help="Report a player, a bug, or ask staff for help",usage="/"..cmd.." [text]"})
end
local function warningCount(k,days)
    local count,cutoff=0,os.time()-86400*days
    for _,r in warnings[k] or {} do if r.t>=cutoff then count+=1 end end
    return count
end
route("dash","panel",function()
    local users=online()
    local out={players=#users,maxPlayers=Config.maxPlayers,staff={},logs={},samples=samples,uptime=os.time()-boot,bans=0,warnings=0}
    for _,p in ipairs(users) do
        if can(p.id,"panel") then table.insert(out.staff,{id=p.id,name=name(p.id),rank=title(p.id)}) end
    end
    for _,b in bans do if valid(b) then out.bans+=1 end end
    for k in warnings do out.warnings+=warningCount(k,1) end
    for i=1,math.min(8,#history) do out.logs[i]=history[i] end
    return data(out)
end)
local function open(id)
    local rights=grants(id)
    if not rights.panel then return false end
    local row=seen[key(id)]
    if row then row.char=(X.getPlayer(id) or {}).fullname or row.char end
    epoch(id)
    active[id]=is_admin(id) and "admin" or true
    send(id,"open",{me={name=name(id),id=id,rank=title(id) or "Staff"},perms=rights,theme=Config.theme,
        serverName=Config.serverName,framework="Roleplay",durations=Config.durations,warnLimit=Config.warnings.limit,
        radii={25,50,100,250,500},reports=counts()})
    return true
end
for _,cmd in ipairs(Config.commands or {"ssm","staff"}) do
    register_command(cmd,function(id)
        if id~=0 and not open(id) then notice(id,"You are not staff.") end
    end,{help="Open LeonidaMP Staff, the staff panel"})
end
listen("key",function(id) open(id) end,4,4000)
listen("noclipped",function(id,on,why)
    if not can(id,"tools.noclip") then return end
    if on~=true and why=="stuck" then log(id,"had noclip turned off: it was stuck")
    else log(id,on==true and "turned noclip on (/noclip)" or "turned noclip off (/noclip)") end
end,10)

-- Platform admin revocation has no group event.
L.every(1000,function()
    for id,held in active do
        -- Who keeps a rank after losing server admin still loses what only an admin has.
        if not can(id,"panel") or held=="admin" and not is_admin(id) then reset(id)
        elseif is_admin(id) then active[id]="admin" end
    end
end)
local accounts={cash="Cash",bank="Bank",dirty="Marked bills"}
local function profile(x)
    local job=x.job or {}
    local grade=job.grade or {}
    local result={job=job.label or "?",jobName=job.name,grade=grade.level or 0,gradeLabel=grade.label or grade.name,
        citizenid=x.citizenid,group=x.group,items={},accounts={}}
    for i,k in {"cash","bank","dirty"} do
        result.accounts[i]={name=k,label=accounts[k],money=(x.money or {})[k] or 0}
    end
    local inv=inputTable(x:getInventory())
    for _,it in inv.items or inv do
        if type(it)=="table" and it.name then table.insert(result.items,{label=it.label or it.name,count=it.count or 1}) end
    end
    table.sort(result.items,function(a,b) return tostring(a.label)<tostring(b.label) end)
    return result
end
local function summary(id,p)
    return {name=name(p.id),id=p.id,ping=p.ping or 0,rank=title(p.id),frozen=core(id,"frozen",{target=p.id})==true}
end
route("players.list","players.view",function(id)
    local rows={}
    for _,p in ipairs(online()) do
        local row=summary(id,p)
        local x=X.getPlayer(p.id)
        row.job=x and x.job and x.job.label or nil
        row.warnings=warningCount(key(p.id),Config.warnings.days)
        table.insert(rows,row)
    end
    table.sort(rows,function(a,b) return a.id<b.id end)
    return data(rows)
end)
route("players.detail","players.view",function(id,a)
    local n=tonumber(a.target)
    local p=session(n)
    if not p then return false,gone end
    local row=summary(id,p)
    local k,x=key(n),X.getPlayer(n)
    row.account=p.name
    row.joined=p.online and os.time()-p.online or nil
    row.canTarget=higher(id,n)
    row.notes,row.warnings=notes[k] or {},warnings[k] or {}
    row.flags,row.extra={},{}
    local perms=grants(id)
    if perms["players.identifiers"] then row.ids=keys(p) end
    if perms["rp.view"] and x and not x.standalone then row.rp=profile(x) end
    for code,button in extras do
        if perms[button.perm] and (not button.needs or running(button.needs)) then table.insert(row.extra,{key=code,label=button.label,icon=button.icon}) end
    end
    table.sort(row.extra,function(a,b) return a.label<b.label end)
    return data(row)
end)
route("players.offline","bans.offline",function()
    local list={}
    for i,r in recent() do
        if i>200 then break end
        list[i]={key=r.key,seen=r.seen,name=r.char and r.char.." ("..tostring(r.name)..")" or r.name}
    end
    return data(list)
end)
provide("addPlayerAction",function(res,v)
    if type(res)~="string" or type(v)~="table" or type(v.id)~="string" or type(v.label)~="string" then
        return false,"addPlayerAction(resource, {id, label, icon?, perm?})"
    end
    extras[res..":"..v.id]={res=res,id=v.id,label=v.label:sub(1,24),
        icon=type(v.icon)=="string" and v.icon:match("^fa%-[%w%-]+$") or "fa-puzzle-piece",
        perm=type(v.perm)=="string" and v.perm or "panel"}
    return true
end)
provide("removePlayerAction",function(res,id)
    extras[tostring(res)..":"..tostring(id)]=nil
    return true
end)
route("players.extra","panel",function(id,a)
    local button=extras[tostring(a.key)]
    if not button or not can(id,button.perm) then return false,"That button is gone." end
    local n=tonumber(a.target)
    if not session(n) then return false,gone end
    if button.run then
        if not running(button.needs) then return false,"That button is gone." end
        if not higher(id,n) then return false,"They are your rank or above." end
        return button.run(id,n)
    end
    local ok,result,msg=pcall(call,button.res,"lmstaffAction",id,button.id,n)
    if not ok or result==nil then return false,button.res.." didn't answer ("..tostring(msg or result)..")." end
    log(id,button.label:lower(),label(n))
    return result==true,msg
end)
-- Our own buttons for what other LeonidaMP resources do. They show and work only while that resource runs (`needs`).
-- Those resources take our word for it that the one who asks may, so the permission is checked above, on each press.
local function action(id,def)
    def.res,def.id="leonidamp_staff",id
    extras["leonidamp_staff:"..id]=def
end
local why={nothing="They wear no bag.",away="They left.",unable="Not now: you are down or tied up.",soon="One moment.",
    notAllowed="You don't have access to that.",no_heist="They are in no heist."}
local function refused(ok,reason) return false,ok and why[reason] or "Couldn't ("..tostring(reason)..")." end
action("bag",{label="Look into their bag",icon="fa-box",perm="rp.items",needs="leonidamp_backpacks",run=function(id,n)
    local ok,done,reason=pcall(call,"leonidamp_backpacks","openWorn",id,n)
    if not ok or done~=true then return refused(ok,if ok then reason else done) end
    log(id,"looked into the bag of",label(n))
    return data({close=true})
end})
action("heist",{label="End their heist",icon="fa-ban",perm="players.freeze",needs="leonidamp_heists",run=function(id,n)
    local ok,done,reason=pcall(call,"leonidamp_heists","stop",n)
    if not ok or done~=true then return refused(ok,if ok then reason else done) end
    log(id,"ended the heist of",label(n))
    return true,"Their heist is over."
end})
action("cuffs",{label="Take off handcuffs",icon="fa-unlock",perm="players.freeze",needs="leonidamp_jobs",run=function(id,n)
    local x=X.getPlayer(n)
    if not x then return false,noCharacter end
    if not x.metadata.cuffed then return false,"They wear none." end
    -- As /uncuff has it: an arrested moderator doesn't let themselves go.
    if id==n and not x:can("command.uncuff") then return false,"You can't free yourself. Ask an admin." end
    local ok,reason=mutate(id,x,"meta.set","cuffed",false)
    if not ok then return failed(reason) end
    log(id,"took the handcuffs off",label(n))
    notice(n,"Staff took your handcuffs off.")
    return true,"Off."
end})
action("wounds",{label="Look at their wounds",icon="fa-heart",perm="players.revive",needs="leonidamp_bodycare",run=function(id,n)
    local body=call("leonidamp_bodycare","wounds",n)
    if type(body)~="table" then return false,noCharacter end
    local list={}
    for _,part in {"head","chest","left_arm","right_arm","left_leg","right_leg"} do
        local w=body[part]
        if w then table.insert(list,(part:gsub("_"," "))..": "..tostring(w.level)..(w.bleeding and ", bleeding" or "")) end
    end
    if #list==0 then return true,"No wounds." end
    return true,table.concat(list,". ")..". Heal ends all of them."
end})
-- The page of a home is leonidamp_residence's own: from there staff edit it, go there, read what happened and empty it.
action("homes",{label="Their homes",icon="fa-home",perm="rp.view",needs="leonidamp_residence",run=function(id,n)
    local me,x=X.getPlayer(id),X.getPlayer(n)
    if not me then return false,"Choose a character first." end
    if not x then return false,noCharacter end
    if not me:can("admin.homes") then return false,"LeonidaMP doesn't let your group look after homes." end
    local homes=inputTable(call("leonidamp_residence","homesOf",x.citizenid))
    if #homes==0 then return false,"They have no home, and no key to one." end
    log(id,"looked at the homes of",label(n))
    local ticket=epoch(id)
    LM.events.thread(function()
        local rows={}
        for _,home in homes do
            table.insert(rows,{label=home.name,value=home.id,icon=home.mine=="own" and "home" or "key",right="#"..home.id,
                description=home.mine~="own" and "Has a key" or home.state=="rented" and "Rents it" or "Owns it"})
        end
        local pick=me:menu({title="Homes of "..x.fullname,items=rows,near=false})
        if pick and epochs[id]==ticket and me.source==id and can(id,"rp.view") and me:can("admin.homes") and higher(id,n) then emit("leonidamp:phone:homes",me.source,me.citizenid,"staff",pick) end
    end)
    return data({close=true})
end})
route("players.note","players.notes",function(id,a)
    local n=tonumber(a.target)
    local k,line=key(n),text(a.text,400)
    if not k or not line then return false,"Write the note first." end
    notes[k]=notes[k] or {}
    push(notes[k],{text=line,t=os.time(),by=name(id)},Config.keep.notes)
    save("notes",notes)
    log(id,"added a note to",label(n),line)
    return true,"Note saved."
end)
target("players.warn","players.warn",function(id,n,a)
    local k,reason=key(n),text(a.reason)
    if not k or not reason then return false,"Give a reason." end
    local cfg=Config.warnings
    warnings[k]=warnings[k] or {}
    push(warnings[k],{reason=reason,t=os.time(),by=name(id)},Config.keep.warnings)
    save("warns",warnings)
    local count=warningCount(k,cfg.days)
    page(n,"warned",{reason=reason,by=name(id),count=count,limit=cfg.limit})
    log(id,"warned",label(n),reason)
    if cfg.limit<=0 or count<cfg.limit then return true,"Warned ("..count.." of "..cfg.limit.." this week)." end
    local ticket=epoch(id)
    L.after(4000,function()
        if epochs[id]~=ticket or key(n)~=k or not authorize(id,"players.warn") or not higher(id,n) then return end
        if warningCount(k,cfg.days)<cfg.limit then return end
        log(0,"kicked",label(n),count.." warnings in "..cfg.days.." days")
        kick(n,"Too many warnings: "..reason)
    end)
    return true,"Warned. That was warning "..count..", so they are kicked."
end)
route("players.clearWarnings","bans.edit",function(id,a)
    local n=tonumber(a.target)
    local k=key(n)
    if not k then return false,gone end
    warnings[k]=nil
    save("warns",warnings)
    log(id,"cleared the warnings of",label(n))
    return true,"Warnings cleared."
end)
route("players.message","players.message",function(id,a)
    local n,line=tonumber(a.target),text(a.text)
    if not session(n) then return false,gone end
    if not line then return false,"Write the message first." end
    page(n,"staffMessage",{text=line,by=name(id)})
    log(id,"messaged",label(n),line)
    return true,"Sent."
end)
target("players.kick","players.kick",function(id,n,a)
    local reason,who=text(a.reason) or "Kicked by staff",label(n)
    kick(n,"Kicked: "..reason)
    log(id,"kicked",who,reason)
    return true,"Kicked."
end)
local function command(id,cmd,params,msg)
    local ok,why=core(id,"staff",{name=cmd,args=params})
    if ok then return true,msg end
    if why=="not_allowed" then return false,"LeonidaMP doesn't let your group use /"..cmd.."." end
    return false,"Couldn't do it ("..tostring(why)..")."
end
target("players.freeze","players.freeze",function(id,n)
    local locked=core(id,"frozen",{target=n})==true
    local ok,msg=command(id,"freeze",{player=n},locked and "Let go." or "Frozen.")
    if ok then log(id,locked and "unfroze" or "froze",label(n)) end
    return ok,msg
end)
target("players.slap","players.slap",function(id,n)
    send(n,"slap")
    log(id,"slapped",label(n))
    return true,"Slapped."
end)
local function remember(n) positions[n]=pos(n) or positions[n] end
local function move(id,n,bring)
    local mover=bring and n or id
    local point=pos(bring and id or n)
    if not point then return false,bring and noCharacter or gone end
    local x=X.getPlayer(mover)
    if not x then return false,bring and noCharacter or "Choose a character first." end
    remember(mover)
    local ok,why=mutate(id,x,"body.teleport",point)
    if ok==false or ok==nil and why then return false,"Couldn't "..(bring and "bring them" or "go").." ("..tostring(why)..")." end
    log(id,bring and "brought" or "went to",label(n))
    return true,bring and "Brought." or "On your way."
end
route("players.goto","players.teleport",function(id,a) return move(id,tonumber(a.target),false) end)
target("players.bring","players.teleport",function(id,n) return move(id,n,true) end)
local function back(id,n)
    local point,x=positions[n],X.getPlayer(n)
    if not point or not x then return false end
    positions[n]=nil
    mutate(id,x,"body.teleport",point)
    return true
end
target("players.return","players.teleport",function(id,n)
    if not back(id,n) then return false,"Nowhere to send them back to." end
    log(id,"sent back",label(n))
    return true,"Sent back."
end)
character("players.revive","players.revive",function(id,n,x)
    local ok,why=mutate(id,x,"body.revive")
    if ok==false or ok==nil and why then return false,"Couldn't revive ("..tostring(why)..")." end
    log(id,"revived",label(n))
    return true,"Revived."
end)
character("players.heal","players.revive",function(id,n,x)
    local ok,why=mutate(id,x,"body.heal")
    if not ok then return failed(why) end
    for _,k in {"hunger","thirst"} do mutate(id,x,"meta.set",k,100) end
    log(id,"healed",label(n))
    return true,"Healed, fed and watered."
end)
character("rp.money","rp.money",function(id,n,x,a)
    local amount=math.floor(tonumber(a.amount) or -1)
    if not accounts[a.account] then return false,"Pick an account." end
    if not (amount>=0 and amount<math.huge) or amount==0 and a.mode~="set" then return false,"Give an amount." end
    local reason="Staff: "..name(id)
    local ok,why,action
    if a.mode=="add" then action="gave money to" ok,why=mutate(id,x,"money.add",a.account,amount,reason)
    elseif a.mode=="remove" then action="took money from" ok,why=mutate(id,x,"money.remove",a.account,amount,reason)
    elseif a.mode=="set" then action="set the money of" ok,why=mutate(id,x,"money.set",a.account,amount,reason)
    else return false,"Pick add, remove or set." end
    if not ok then return false,"Couldn't change it ("..tostring(why or "not enough")..")." end
    log(id,action,label(n),a.account.." $"..amount)
    return true,"Done."
end)
character("rp.item","rp.items",function(id,n,x,a)
    local item,amount=text(a.item,60),math.floor(tonumber(a.count) or 0)
    if not item or not (amount>=1 and amount<math.huge) then return false,"Give an item and an amount." end
    local subtract=a.mode=="remove"
    item=item:lower()
    local ok,err
    if subtract then ok,err=mutate(id,x,"item.remove",item,amount) else ok,err=mutate(id,x,"item.add",item,amount) end
    if not ok then return failed(err) end
    log(id,subtract and "took items from" or "gave items to",label(n),amount.." x "..item)
    return true,"Done."
end)
local function catalog(id,k) return inputTable(core(id,"lists"))[k] or {} end
for k,permission in {items="rp.items",jobs="rp.job"} do
    route("rp."..k,permission,function(id) return data(catalog(id,k)) end)
end
character("rp.job","rp.job",function(id,n,x,a)
    local ok,err=mutate(id,x,"job.set",tostring(a.job or ""),math.floor(tonumber(a.grade) or 0))
    if not ok then return false,"Couldn't set the job ("..tostring(err)..")." end
    log(id,"set the job of",label(n),tostring(a.job).." "..tostring(a.grade))
    return true,"Job set."
end)
route("audit.search","audit.view",function(_,a)
    local n=tonumber(a.player)
    local x=n and X.getPlayer(n)
    if not x then return false,"Give the server ID of someone online with a character." end
    local rows=x:getTransactions(accounts[a.category] and a.category or nil,60)
    if not rows then return false,"The database has not saved everything of them yet. Try again in a moment." end
    local lines={}
    for i,row in ipairs(rows) do
        local amount=row.delta or 0
        lines[i]=string.format("%s  %-5s %s$%d  →  $%d  %s",os.date("!%m/%d %I:%M %p",row.at or 0),
            tostring(row.account),amount<0 and "-" or "+",math.abs(amount),row.balance or 0,tostring(row.reason or ""))
    end
    return true,"Last "..#lines.." money movements of "..label(n).." (UTC)",{text=#lines==0 and "Nothing yet." or table.concat(lines,"\n")}
end)

local unknownPos="Your position isn't known yet."
route("server.announce","server.announce",function(id,a)
    local line=text(a.text)
    if not line then return false,"Write the announcement first." end
    for _,p in ipairs(online()) do page(p.id,"announce",{text=line,by=name(id)}) end
    log(id,"announced",nil,line)
    return true,"Sent to everyone."
end)
route("server.bringall","server.bringall",function(id)
    local point=pos(id)
    if not point then return false,unknownPos end
    local count=0
    for _,p in ipairs(online()) do
        if p.id==id or not higher(id,p.id) then continue end
        local x=X.getPlayer(p.id)
        if x then remember(p.id) mutate(id,x,"body.teleport",table.clone(point)) count+=1 end
    end
    log(id,"brought everyone",nil,count.." players")
    return true,"Brought "..count..(count==1 and " player." or " players.")
end)
local stopped={}
local function locked(k) return table.find(Config.protected,k)~=nil end
route("server.resources","server.resources",function()
    local names,list={},{}
    local function add(k)
        if type(k)=="string" and k~="" then names[k]=true end
    end
    add(resource)
    local ok,entries=pcall(commands)
    if ok then for _,r in ipairs(inputTable(entries)) do add(r.resource) end end
    for _,k in ipairs(Config.watchResources or {}) do if running(k) then add(k) end end
    for k in stopped do add(k) end
    for k in names do
        table.insert(list,{name=k,protected=locked(k),state=stopped[k] and "stopped" or "started"})
    end
    table.sort(list,function(a,b) return a.name:lower()<b.name:lower() end)
    return data(list)
end)
route("server.resource","server.resources",function(id,a)
    local k,op=a.name,a.op
    local verbs={stop="Stopping ",start="Starting ",restart="Restarting "}
    if type(k)~="string" or not k:match("^[%w_%-%.%[%]]+$") then return false,"That isn't a resource name." end
    if not verbs[op] then return false,"Pick start, stop or restart." end
    if op=="stop" and locked(k) then return false,k.." can't be stopped from the panel." end
    stopped[k]=op=="stop" or nil
    execute(op.." "..k)
    log(id,op.."ed",k)
    return true,verbs[op]..k.."."
end)
route("server.world","server.world",function(id,a)
    if a.set==nil then
        local ok,w=pcall(world.get)
        return data(ok and w or {})
    end
    local op=a.set
    local fn=({time=world.set_time,weather=world.set_weather,people=world.set_people,traffic=world.set_traffic})[op]
    if not fn then return false,"Nothing to change." end
    local value=if op=="time" or op=="weather" then tostring(a.value or "") else math.clamp(tonumber(a.value) or 1,0,1)
    local ok,why=fn(value)
    if not ok then return failed(why) end
    log(id,"set the "..op.." to",tostring(a.value))
    return true,"Done."
end)
route("access.staff","access.manage",function(id)
    local info={players={},everyone={},ranks={},myLevel=level(id),perms=Config.ranks,order=Config.order,serverAdmin=is_admin(id)}
    for i,r in ipairs(catalog(id,"groups")) do info.ranks[i]={label=r.label,level=rank(r.group),group=r.group} end
    for _,p in ipairs(online()) do
        local row={id=p.id,admin=is_admin(p.id),name=name(p.id)}
        table.insert(info.everyone,table.clone(row))
        local x=X.getPlayer(p.id)
        if x then row.group=x.group row.rank=title(p.id) table.insert(info.players,row) end
    end
    return data(info)
end)
character("access.setRank","access.manage",function(id,n,x,a)
    local group=type(a.group)=="string" and a.group or ""
    local mine,wanted=level(id),rank(group)
    if wanted==0 then return false,"No such group." end
    if mine<1000 and (wanted>mine or not higher(id,n)) then return false,"You can give groups up to your own, to people below you." end
    local ok,why=mutate(id,x,"group.set",group)
    if not ok then return failed(why) end
    if table.find(Config.serverAdminGroups or {},group) and not is_admin(n) then
        execute("admin add #"..n)
        log(id,"made server admin (with the group)",label(n))
    end
    log(id,"set the staff group of",label(n),group)
    return true,"Group set."
end)
route("access.serverAdmin","access.manage",function(id,a)
    if not is_admin(id) then return false,"Only a server admin (admins.txt) can give or take server admin." end
    local n,on=tonumber(a.target),a.on==true
    if not session(n) then return false,gone end
    if n==id and not on then return false,"You can't take your own server admin here; use the server window." end
    if is_admin(n)==on then return true,on and "They're already a server admin." or "They aren't a server admin." end
    execute("admin "..(on and "add" or "remove").." #"..n)
    log(id,on and "made server admin" or "took server admin from",label(n))
    notice(n,on and "You're now a server admin on "..Config.serverName.."." or "Your server admin was removed.")
    return true,on and "Server admin given. It's saved in admins.txt." or "Server admin removed."
end)
route("rp.menu","panel",function(id)
    local ok,why=core(id,"rpmenu")
    if ok then return data({close=true}) end
    return false,why=="not_allowed" and "Your LeonidaMP group can't open its menus." or "LeonidaMP isn't ready."
end)
local function tool(kind,params)
    local job=params or {}
    job.kind=kind
    return data({run=job})
end
route("tools.toggle",nil,function(id,a)
    local k,on=a.tool,a.on==true
    if (k~="noclip" and k~="godmode") or not can(id,"tools."..k) then return false,"You can't use that." end
    active[id]=is_admin(id) and "admin" or true
    if k=="godmode" then pcall(anticheat.exempt,id,on) end
    log(id,"turned "..(k=="godmode" and "god mode" or k)..(on and " on" or " off"))
    return tool(k,{on=on})
end)
route("tools.waypoint","tools.teleport",function(id) remember(id) return tool("waypoint") end)
route("tools.coords","tools.teleport",function(id,a)
    local x,y,z=tonumber(a.x),tonumber(a.y),tonumber(a.z)
    if not x or not y or not (math.abs(x)<=99999 and math.abs(y)<=99999) then return false,"Give X and Y." end
    remember(id)
    log(id,"went to coordinates",nil,string.format("%.1f, %.1f, %s",x,y,z and string.format("%.1f",z) or "ground"))
    return tool("coords",{x=x,y=y,z=z})
end)
route("tools.back","tools.teleport",function(id)
    if back(id,id) then return true,"Back where you were." end
    return false,"Nowhere to go back to."
end)
route("tools.myCoords","panel",function(id)
    local point=pos(id)
    if not point then return false,unknownPos end
    point.h=(session(id) or {}).heading or 0
    return data(point)
end)
route("tools.spawnVehicle","tools.vehicles",function(id,a)
    local model=text(a.model,40)
    if not model then return false,"Type a model." end
    local ok,msg=command(id,"car",{model=model:lower()},"Spawning "..model..".")
    if ok then log(id,"spawned a vehicle",nil,model) end
    return ok,msg
end)
route("tools.fixVehicle","tools.vehicles",function(id) return command(id,"repair",{},"Repairing.") end)
route("tools.deleteVehicle","tools.vehicles",function(id) return command(id,"dv",{},"Taking it away.") end)
route("tools.cleanup","server.cleanup",function(id,a)
    local radius=math.floor(tonumber(a.radius) or 50)
    if radius<1 or radius>500 then radius=500 end
    local ok,msg=command(id,"dv",{radius=radius},"Clearing vehicles within "..radius.." m.")
    if ok then log(id,"cleared vehicles",nil,radius.." m") end
    return ok,msg
end)
route("tools.spectate","players.spectate",function(id,a)
    local n=tonumber(a.target)
    if n==id then return false,"Not yourself." end
    if n and not session(n) then return false,gone end
    if n then log(id,"spectated",label(n)) end
    return tool("spectate",{target=n})
end)
for _,spec in {
    {"goto","goto","go to a player",true},{"bring","bring","bring a player to you",true},
    {"sendback","return","send a player back where they were before /goto or /bring (no id: yourself)"},
    {"return","return","same as /sendback"}
} do
    local cmd,action,help,required=table.unpack(spec)
    local usage="/"..cmd..(required and " <id>" or " [id]")
    register_command(cmd,function(id,args)
        if id==0 then return end
        LM.events.thread(function()
            if not can(id,"players.teleport") then return notice(id,"You can't move players.") end
            local n=tonumber((tostring((args or {})[1] or ""):gsub("^#","")))
            if not n and required then return notice(id,"Usage: "..usage) end
            local ok,done,msg=pcall(routes["players."..action].handle,id,{target=n and math.floor(n) or id})
            if not ok then print("[lmstaff] "..tostring(done)) return notice(id,"/"..cmd.." failed. It's in the server log.") end
            notice(id,msg or (done and "Done." or "Couldn't."))
        end)
    end,{help="Staff: "..help,usage=usage,details={"id: the player's number (12 or #12), from the player list"}})
end