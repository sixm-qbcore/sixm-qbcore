-- Farm editor. Always validate the latest job after returning from a menu.
local permission="command.farm"
local J,N,E=Jobs,LM.network,LM.events
local prefix="leonidamp_farm:"
local visible,points,outfits={},{},{}
local function clone(v)
    if type(v)~="table" then return v end
    local out={}
    for k,value in v do out[k]=clone(value) end
    return out
end
local function merge(dest,patch)
    for k,value in patch do dest[k]=value end
end
local function row(k,icon,value,right,description,disabled)
    return {label=Say(k),icon=icon,value=value,right=right,description=description,disabled=disabled}
end
local function choose(p,title,items,sub)
    return p:menu({title=title,items=items,subtitle=sub})
end
local function numbered(i,s) return i..". "..StepName(s) end
local function plot(src)
    if not src then return end
    local j=J.all[visible[src]]
    if not j then visible[src]=nil return N.send(src,prefix.."plan",false) end
    local list={}
    local function append(group,title,s)
        local style=J.markOf(j,s)
        for i,loc in group do
            local name=#group>1 and title.." "..i or title
            local marker=if J.marked(j,loc) then false else style
            table.insert(list,{loc[1],loc[2],loc[3],name,marker})
        end
    end
    append(j.start,Named("fields","start"))
    append(j.garage,Named("fields","car"))
    for i,s in j.steps do append(s.spots,numbered(i,s),s) end
    N.send(src,prefix.."plan",list)
end
local function display(p,id)
    if p.source then visible[p.source]=id plot(p.source) end
end
local function invalid(p,err)
    local k=(err or "?"):match("[^.]+$") or "?"
    p:notify(Say("wrong",{field=Named("fields",k)}),"error",8000)
end
local function change(p,id,update)
    if not p.source or not p:can(permission) then return false end
    local old=J.all[id]
    if not old then p:notify(Say("gone"),"error") return false end
    local draft=clone(old)
    update(draft)
    local j,err=J.check(draft)
    if not j then invalid(p,err) return false end
    j.id,j.live=id,old.live
    local issue,detail=J.missing(j)
    J.save(j)
    if old.live and issue then p:notify(Say("isOff",{job=j.label}).." "..Say(issue,{step=detail}),"warning",8000) end
    for src,k in visible do if k==id then plot(src) end end
    return true
end
local function create(j)
    j.id=J.newId(j.label)
    j.live=false
    J.save(j)
    return j.id
end
local function resolve(pool,src,v)
    local callback=pool[src]
    pool[src]=nil
    if callback then callback(v) end
end
local function wait(pool,src,ms,signal)
    return E.await(function(cb)
        pool[src]=cb
        if signal then N.send(src,prefix..signal) end
        LM.lifecycle.after(ms,function() if pool[src]==cb then resolve(pool,src,nil) end end)
    end)
end
N.listen(prefix.."spot",function(src,heading)
    if points[src] and E.cooldown(src,"spot",0.3) then
        resolve(points,src,heading=="next" and "next" or tonumber(heading) or 0)
    end
end)
N.listen(prefix.."worn",function(src,value) resolve(outfits,src,value) end)
local function release(src)
    if not src then return end
    visible[src]=nil
    resolve(points,src,nil)
    resolve(outfits,src,nil)
end
E.on("playerUnloaded",function(_,_,src) release(src) end)
LM.lifecycle.listen("player_left",function(p) release(p.id) end)
local function position(p,h)
    local at=p:position()
    if not at then return nil end
    return {at.x,at.y,at.z,h and math.abs(h)<=720 and h%360 or nil}
end
local function walk(p,title,one,keep)
    local total=0
    local cancel=tostring((LM.sdk.shared.config.keys or {}).cancel or "x"):upper()
    while p.source do
        N.send(p.source,prefix.."placing",Say("placing",{what=title,n=total+1,key=cancel}))
        local heading=wait(points,p.source,600000)
        if not p.source or not heading or heading=="next" then break end
        local spot=position(p,heading)
        if not spot or not keep(spot) then break end
        total+=1
        if one then break end
    end
    if not p.source then return nil end
    N.send(p.source,prefix.."placing",false)
    return total
end
local function emptyPoints(j)
    local todo={}
    if #j.start==0 then table.insert(todo,{title=Named("fields","start"),start=true}) end
    if j.car~="" and #j.garage==0 then table.insert(todo,{title=Say("carSpots")}) end
    for i,s in j.steps do
        if #s.spots==0 and not s.map then table.insert(todo,{title=numbered(i,s),index=i}) end
    end
    return todo
end
local function locations(j,index)
    if not index then return j.garage end
    return j.steps[index] and j.steps[index].spots
end
local function placeAll(p,id)
    display(p,id)
    for _,todo in emptyPoints(J.all[id]) do
        local count=walk(p,todo.title,todo.start,function(spot)
            return change(p,id,function(j)
                if todo.start then j.start={spot} return end
                local list=locations(j,todo.index)
                if list then table.insert(list,spot) end
            end)
        end)
        if not count then break end
    end
end
local function pointMenu(p,id,index)
    while J.all[id] do
        local j=J.all[id]
        local list=locations(j,index)
        if not list then return end
        local title=index and StepName(j.steps[index]) or Say("carSpots")
        local rows={}
        if index then table.insert(rows,row("pointHere","plus","here")) end
        table.insert(rows,row("pointsMany","move","many",nil,Say("pointsManyHelp")))
        if #list>0 then
            table.insert(rows,row("pointNearest","trash","nearest"))
            table.insert(rows,row("pointsNone","cross","none"))
        end
        for i in list do table.insert(rows,{value=i,icon="pin",label=Say("pointGo",{n=i})}) end
        local action=choose(p,title..": "..Say("placed",{count=#list}),rows,index and Say("pointsHelp") or nil)
        if not action then return end
        local function mutate(fn)
            return change(p,id,function(job)
                local current=locations(job,index)
                if current then fn(current) end
            end)
        end
        local function insert(spot)
            return spot and mutate(function(items) table.insert(items,spot) end)
        end
        if action=="many" then walk(p,title,false,insert)
        elseif action=="here" then insert(position(p))
        elseif action=="none" then mutate(table.clear)
        elseif action=="nearest" then
            local at=p:position()
            mutate(function(items)
                local best,distance=nil,math.huge
                for i,s in items do
                    local d=LM.sdk.distance(at,{x=s[1],y=s[2],z=s[3]})
                    if d<distance then best,distance=i,d end
                end
                if best then table.remove(items,best) end
            end)
        elseif list[action] then
            local v=list[action]
            p:teleport({x=v[1],y=v[2],z=v[3]})
        end
    end
end

local function sortByName(list) table.sort(list,function(a,b) return a.label<b.label end) end
local function options(spec,k,current)
    local out={}
    if spec.type=="select" then
        for i,v in spec.options do
            local name=v=="" and spec.usual and Say(spec.usual) or Named("options",v)
            if MarkerUntried[v] then name=Say("untried",{label=name}) end
            out[i]={label=name,value=v}
        end
        return out
    end
    if spec.type=="gesture" then
        out[1]={value="",label=Say("none")}
        for _,name in GestureOrder do table.insert(out,{label=Named("gestures",name),value=name}) end
        if current~="" and not Gestures[current] then table.insert(out,{label=current:sub(-40),value=current}) end
        return out
    end
    local items=spec.type=="item"
    local collection=items and LM.sdk.shared.items or LM.sdk.shared.jobs
    for id,v in collection do
        if items or k=="job" or v.society then table.insert(out,{value=id,label=v.label}) end
    end
    sortByName(out)
    table.insert(out,1,{value="",label=Say(items and "nothing" or k=="job" and "anyone" or "none")})
    return out
end
local function form(p,title,specs,keys,values,labels)
    local fields={}
    for _,k in keys do
        local f=specs[k]
        if not f then continue end
        local field={name=k,label=labels and labels[k] or Named("fields",k),default=if values[k]==nil then f.default else values[k]}
        if f.type=="number" then
            field.type,field.min,field.max,field.decimals,field.required="number",f.min,f.max,f.decimals,true
        elseif f.type=="check" then field.type="check"
        elseif table.find({"item","job","select","gesture"},f.type) then
            field.type="select"
            field.options=options(f,k,field.default)
        else field.max=f.max or 80 end
        table.insert(fields,field)
        if f.type=="gesture" then table.insert(fields,{name="ownGesture",label=Named("fields","ownGesture"),max=160}) end
    end
    local result=p:input({title=title,fields=fields})
    if not result then return nil end
    for _,k in keys do if specs[k] and result[k]==nil then result[k]="" end end
    if result.ownGesture then result.gesture=result.ownGesture result.ownGesture=nil end
    return result
end
local lists={
    items={"bag","name count"},draw={"star","name count weight level"},prices={"cash","name min max drop back"},
    shop={"shop","name price"},recipes={"move",""}
}
local function describe(k,v,group,i)
    if k=="recipes" then return {label=Listed(v.take),description="> "..Listed(v.give),icon="move",value=i} end
    local item={label=ItemLabel(v.name),value=i,icon="bag"}
    if k=="draw" then
        local total=0
        for _,o in group do total+=o.weight end
        item.label=v.name=="" and Say("nothing") or v.count.." x "..item.label
        item.right=string.format("%.0f %%",v.weight/total*100)
    elseif k=="prices" then item.right=LM.currency(v.min).." - "..LM.currency(v.max)
    elseif k=="shop" then item.right=LM.currency(v.price)
    else item.right="x "..v.count end
    return item
end
local function entry(p,k,title,old)
    local specs,keys,labels,values={},{},{},old or {}
    if k=="recipes" then
        values={}
        for _,side in {"take","give"} do
            for i=1,3 do
                local field=side..i
                local qty=field.."n"
                local v=old and old[side][i]
                specs[field]={type="item",default=""}
                specs[qty]={type="number",min=1,max=1000,default=1}
                labels[qty]=Named("fields","many")
                table.insert(keys,field)
                table.insert(keys,qty)
                if v then values[field],values[qty]=v.name,v.count end
            end
        end
    else
        specs=table.clone((k=="shop" and Fields or StepFields)[k].fields)
        keys=string.split(lists[k][2]," ")
    end
    if old then
        specs.remove={type="check",default=false}
        table.insert(keys,"remove")
    end
    local out=form(p,title,specs,keys,values,labels)
    if not out or out.remove then return out end
    out.remove=nil
    if k~="recipes" then return out end
    local recipe={take={},give={}}
    for side,items in recipe do
        for i=1,3 do
            local name=out[side..i]
            if name~="" then table.insert(items,{name=name,count=out[side..i.."n"]}) end
        end
    end
    if #recipe.take==0 then recipe.remove=true end
    return recipe
end
local function listMenu(p,id,index,k)
    local function group(j)
        if not index then return j.shop end
        return j.steps[index] and j.steps[index][k]
    end
    local title=Say(k=="shop" and "goods" or k)
    while J.all[id] do
        local j=J.all[id]
        local items=group(j)
        if not items then return end
        local rows={}
        for i,v in items do rows[i]=describe(k,v,items,i) end
        table.insert(rows,row("add","plus",0))
        local i=choose(p,title,rows,k=="recipes" and StepName(j.steps[index]) or j.label)
        if not i then return end
        local result=entry(p,k,title,items[i])
        if not result then continue end
        change(p,id,function(job)
            local dst=group(job)
            if not dst then return end
            if result.remove then
                if dst[i] then table.remove(dst,i) end
            elseif dst[i] then merge(dst[i],result)
            else table.insert(dst,result) end
        end)
    end
end

local markers={"marker","markerColour","markerSize"}
local stepGroups={
    stepLook={"label","prompt","seconds","gesture","prop","tool","wear"},
    stepWhere={"pick","count","map","radius","stock","back","by"},
    stepMark=markers,stepOwn={"cargo","item","per","into","batch"},
    stepPay={"pay","perKm","tip","limit","late","damage","level","xp"},
}
local function stepRows(s,i,count,spec,custom)
    local rows={row("points","pin","points",tostring(#s.spots),Say("pointsHelp"))}
    local function add(k,icon) table.insert(rows,row(k,icon,k)) end
    add("stepLook","paper")
    add("stepWhere","split")
    add("stepMark","pin")
    for _,k in {"items","draw","prices","recipes"} do
        if spec[k] then table.insert(rows,row(k,lists[k][1],k,tostring(#s[k]))) end
    end
    for _,field in stepGroups.stepOwn do
        if spec[field] then add("stepOwn","gear") break end
    end
    if custom and #custom>0 then table.insert(rows,row("stepOwn","gear","custom")) end
    add("stepPay","cash")
    table.insert(rows,row("up","left","up",nil,nil,i==1))
    table.insert(rows,row("down","right","down",nil,nil,i==count))
    add("double","plus")
    add("remove","trash")
    return rows
end
local function customEdit(p,kind,s)
    local fields={}
    for i,f in kind.ownFields do
        local v=s.own[f.name]
        fields[i]={name=f.name,label=f.label,type=f.type,min=f.min,max=f.max,
            default=if v==nil then f.default else v}
    end
    local result=p:input({title=kind.label,fields=fields})
    if result then return {own=result} end
end
local function stepMenu(p,id,i)
    while J.all[id] do
        local steps=J.all[id].steps
        local s=steps[i]
        if not s then return end
        local title,spec,kind=numbered(i,s),J.stepFields(s.kind),Kinds[s.kind]
        local key=choose(p,title,stepRows(s,i,#steps,spec,kind and kind.ownFields),KindName(s.kind))
        if not key then return end
        if key=="points" then pointMenu(p,id,i)
        elseif lists[key] then listMenu(p,id,i,key)
        elseif stepGroups[key] or key=="custom" then
            local patch=if key=="custom" then customEdit(p,kind,s) else form(p,title,spec,stepGroups[key],s)
            if patch then change(p,id,function(j)
                local current=j.steps[i]
                if current and current.kind==s.kind then merge(current,patch) end
            end) end
        elseif key=="up" or key=="down" then
            local dest=i+(key=="up" and -1 or 1)
            if steps[dest] and change(p,id,function(j)
                local a=j.steps
                if a[dest] and a[i] then a[dest],a[i]=a[i],a[dest] end
            end) then i=dest end
        else
            change(p,id,function(j)
                if not j.steps[i] then return end
                if key=="remove" then table.remove(j.steps,i)
                elseif key=="double" then table.insert(j.steps,i+1,clone(j.steps[i])) end
            end)
            return
        end
    end
end
local function stepsMenu(p,id)
    while J.all[id] do
        local job=J.all[id]
        local rows={}
        for i,s in job.steps do
            rows[i]={label=numbered(i,s),value=i,icon="pin",description=KindName(s.kind),
                right=Say("placed",{count=#s.spots})}
        end
        table.insert(rows,row("addStep","plus",0,nil,nil,#rows>=20))
        local i=choose(p,Say("steps"),rows,job.label)
        if not i then return end
        if i==0 then
            local options={}
            for n,k in KindOrder do
                options[n]={label=KindName(k),value=k,description=Say("help_"..k,nil,k)}
            end
            local name=choose(p,Say("addStep"),options)
            if not name or not change(p,id,function(j) table.insert(j.steps,{kind=name}) end) then continue end
            i=#J.all[id].steps
        end
        stepMenu(p,id,i)
    end
end
local function selectCar(p,mode)
    if mode=="none" then return {car="",carLabel=""} end
    if mode=="here" then
        local driver=player(p.source)
        local vehicle=driver and driver.car
        local model=type(vehicle)=="table" and type(car_model)=="function" and car_model(vehicle.object)
        if not model then p:notify(Say("carNotIn"),"warning") return end
        local label=""
        for _,v in LM.core.vehicleModels() or {} do
            if v.model==model then label=v.label end
        end
        return {car=model,carLabel=label}
    end
    local title=Say("carSearch")
    local query=p:input({title=title,fields={{name="name",required=true,max=30,label=Say("carName")}}})
    if not query then return end
    local term,rows=query.name:lower(),{}
    for name,v in LM.core.vehicleModels() or {} do
        if name:find(term,1,true) or v.label:lower():find(term,1,true) then
            table.insert(rows,{label=v.label,icon="car",value=v})
        end
    end
    if #rows==0 then p:notify(Say("carNone"),"warning") return end
    sortByName(rows)
    local picked=choose(p,title,rows)
    if picked then return {car=picked.model,carLabel=picked.label} end
end
local function carMenu(p,id)
    while J.all[id] do
        local job=J.all[id]
        local rows={row("carHere","car","here"),row("carSearch","binoculars","search")}
        local sub=Say("none")
        if job.car~="" then
            sub=job.carLabel~="" and job.carLabel or job.car
            rows[3]=row("carSettings","cash","form",LM.currency(job.deposit))
            rows[4]=row("carSpots","pin","spots",tostring(#job.garage))
            rows[5]=row("carNo","cross","none")
        end
        local mode=choose(p,Say("car"),rows,sub)
        if not mode then return end
        if mode=="spots" then pointMenu(p,id,nil) continue end
        local patch=if mode=="form" then form(p,Say("car"),Fields,{"carLabel","deposit"},job) else selectCar(p,mode)
        if patch then change(p,id,function(j) merge(j,patch) end) end
    end
end
local function outfitMenu(p,id)
    local labels={m="men",f="women"}
    while J.all[id] and p.source do
        local names={}
        for _,k in {"m","f"} do
            if J.all[id].outfit[k] then table.insert(names,Say(labels[k])) end
        end
        local sex=p.sex=="f" and "f" or "m"
        local desc=Say("outfitHelp",{who=Say(labels[sex])})
        local mode=choose(p,Say("outfit"),{
            row("outfitMine","shirt","mine",nil,desc),
            row("outfitNone","cross","none",nil,nil,#names==0)
        },#names==0 and Say("outfitNone") or table.concat(names,", "))
        if not mode or not p.source then return end
        if mode=="none" then change(p,id,function(j) j.outfit={} end) continue end
        local look=wait(outfits,p.source,3000,"wearing")
        if type(look)=="table" and type(look.items)=="table" and #look.items>0 then
            change(p,id,function(j) j.outfit[sex]={items=look.items,variants=look.variants} end)
        else p:notify(Say("outfitBad"),"warning") end
    end
end

local sections={
    what={"label","about","icon","colour","account","bonus"},
    rules={"crew","loops","minutes","cooldown","levelXp","levelMax","levelPay"},
    who={"job","grade","company","percent"},marks=markers
}
local function status(j) return Say(j.live and "on" or "off") end
local function toggle(j,on)
    local word,step=J.missing(j)
    if on and word then return Say(word,{step=step}),false end
    local draft=table.clone(j)
    draft.live=on
    J.save(draft)
    return Say(on and "isOn" or "isOff",{job=j.label}),true
end
local function exchange(p,job)
    local field={name="code",max=24000,label=Say("importText")}
    if job then
        local code=J.export(job)
        print(job.label..": "..code)
        if #code>field.max then return end
        field.default=code
        p:input({title=Say("export"),text=job.label,fields={field}})
        return
    end
    field.required=true
    local input=p:input({title=Say("importJob"),text=Say("importHelp"),fields={field}})
    if not input or not p:can(permission) then return end
    local data,err=J.import(input.code)
    if not data then p:notify(Say("importBad",{wrong=err}),"error",8000) return end
    p:notify(Say("imported",{job=data.label}),"success",10000)
    return create(data)
end
local function trial(p,j)
    local word,step=J.missing(j)
    if word and word~="noStart" then p:notify(Say(word,{step=step}),"warning",8000) return end
    if Rounds.of[p.citizenid] then p:notify(Say("busyElsewhere"),"warning") return end
    display(p,nil)
    local r=Rounds.gather(p,j,true)
    if r then Rounds.begin(r) end
    return true
end
local function jobRows(j,shown)
    local count=#emptyPoints(j)
    return {
        row(j.live and "turnOff" or "turnOn",j.live and "cross" or "check","switch",status(j)),
        row("placeAll","pin","place",tostring(count),Say("placeAllHelp"),count==0),
        row("startPoint","home","start",#j.start>0 and "1" or "0"),
        row(shown and "hidePoints" or "showPoints","binoculars","show",nil,Say("showHelp")),
        row("try","right","try",nil,Say("tryHelp"),#j.steps==0),
        row("steps","split","steps",tostring(#j.steps)),
        row("what","paper","what"),row("rules","people","rules"),row("who","lock","who"),
        row("marks","pin","marks",nil,Say("marksHelp")),
        row("car","car","car",j.car=="" and Say("none") or j.carLabel),
        row("outfit","shirt","outfit"),row("goods","shop","goods",tostring(#j.shop)),
        row("export","send","export",nil,Say("exportHelp")),row("delete","trash","delete")
    }
end
local actions={steps=stepsMenu,car=carMenu,outfit=outfitMenu,place=placeAll,
    goods=function(p,id) listMenu(p,id,nil,"shop") end}
local function jobMenu(p,id)
    while p.source and J.all[id] do
        local shown=visible[p.source]==id
        local job=J.all[id]
        local k=choose(p,job.label,jobRows(job,shown),"/farm > "..id)
        job=J.all[id]
        if not k or not job or not p.source or not p:can(permission) then return end
        if actions[k] then actions[k](p,id)
        elseif k=="show" then display(p,if shown then nil else id)
        elseif k=="export" then exchange(p,job)
        elseif k=="try" then
            if trial(p,job) then return true end
        elseif k=="switch" then
            local msg,ok=toggle(job,not job.live)
            if ok then p:notify(msg,"success") else p:notify(msg,"warning",8000) end
        elseif k=="delete" then
            if p:confirm(Say("deleteSure",{job=job.label})) and p:can(permission) then
                J.remove(id)
                plot(p.source)
                p:notify(Say("deleted",{job=job.label}),"success")
                return
            end
        else
            local patch
            if k=="start" then
                local point=position(p)
                if point then patch={start={point}} end
            elseif sections[k] then patch=form(p,Say(k),Fields,sections[k],job) end
            if patch and change(p,id,function(j) merge(j,patch) end) then p:notify(Say("saved"),"success",2500) end
        end
    end
end
local function newJob(p)
    local rows={row("blank","plus","blank"),row("importJob","paper","import",nil,Say("importHelp"))}
    for _,v in Templates do
        table.insert(rows,{label=Translated(v.label),description=Translated(v.about),icon="star",right=Say("template"),value=v})
    end
    for _,j in J.sorted() do
        table.insert(rows,{label=Say("copyOf",{job=j.label}),value=j.id,icon="move"})
    end
    local k=choose(p,Say("new"),rows)
    if not k then return end
    if k=="import" then return exchange(p) end
    local draft
    if k=="blank" then draft=form(p,Say("new"),Fields,{"label","about"},{})
    elseif type(k)=="table" then draft=Translated(k)
    else
        draft=clone(J.all[k])
        if draft and utf8.len(draft.label)<36 then draft.label..=" 2" end
    end
    if not draft or not p:can(permission) then return end
    local j,err=J.check(draft)
    if j then return create(j) end
    invalid(p,err)
end
local function browse(p)
    while p.source and p:can(permission) do
        local rows={row("new","plus",0,nil,Say("newHelp"))}
        for _,j in J.sorted() do
            local desc=#j.start==0 and Say("missingPoints",{count=#emptyPoints(j)}) or nil
            table.insert(rows,{label=j.label,value=j.id,right=status(j),description=desc,icon="work"})
        end
        local id=choose(p,Say("farmTitle"),rows,#rows==1 and Say("farmEmpty") or nil)
        if not id then break end
        if id==0 then id=newJob(p) end
        if id and jobMenu(p,id) then break end
    end
    display(p,nil)
end
local usage="farm list | export <id> | import <text> | on <id> | off <id>"
local function command(ctx,args)
    local action,key=args.action,args.what
    if not action then
        if ctx.player then return browse(ctx.player) end
        return ctx.reply(usage)
    end
    if action=="list" then
        for _,j in J.sorted() do ctx.reply(j.id..": "..j.label.." ("..status(j)..")") end
        return
    end
    if action=="import" then
        local j,err=J.import(key)
        if not j then return ctx.reply(Say("importBad",{wrong=err})) end
        return ctx.reply(create(j)..": "..Say("imported",{job=j.label}))
    end
    local j=J.all[key or ""]
    if not j then return ctx.reply(Say("gone")) end
    if action=="export" then return print(j.label..": "..J.export(j)) end
    if action=="on" or action=="off" then
        local msg=toggle(j,action=="on")
        return ctx.reply(msg)
    end
    ctx.reply(usage)
end
E.registerCommand("farm",{permission=permission,help=function() return Say("farmHelp") end,args={
    {name="action",type="string",optional=true,help="list, export, import, on or off. Nothing: the menus"},
    {name="what",type="text",optional=true,max=24000,help="the id of a job, or the text to import"}
}},command)
E.on("ready",J.settle)
J.load()
