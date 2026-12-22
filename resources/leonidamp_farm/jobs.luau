-- What a job is. One description of its fields serves for everything that comes in: what the database gives back, what
-- the forms of /farm send, the templates, and a text someone pasted. `Jobs.check` makes a clean copy or says what is wrong.

Jobs = { all = {} } -- id -> job
local FORMAT = "XELFARM1:"
local MOST_TEXT = 24000 -- bytes of a job as text

Colours = { "white", "grey", "black", "blue", "green", "pink", "purple", "red", "teal", "yellow" }

-- The mark on the ground at the points: "" is as usual (the server's marks of places for a job, the job's for a step).
-- LeonidaMP lists more than were seen in the game: `untried` says which.
MarkerKinds = { "", "cylinder", "chevron", "pink_cylinder", "none" }
MarkerColours = { "", "red", "blue", "green", "yellow", "white", "orange", "purple", "pink", "black", "grey" }
MarkerSizes = { "", "small", "normal", "large" }
MarkerUntried = { pink_cylinder = true, orange = true, purple = true, pink = true, black = true, grey = true }

-- type: text, number, check, select (one of `options`), item (a name of an item), job (a name of a job), hex, icon, or a
-- function that checks the value itself.

local J=Jobs
J.loaded=false
local function number(lo,hi,initial,float)
    return {type="number",default=initial,decimals=float,min=lo,max=hi}
end
local function text(limit,initial) return {type="text",default=initial or "",max=limit} end
local function select(values,initial) return {type="select",default=initial,options=values} end
local markerKeys={marker="kind",markerColour="colour",markerSize="size"}
local function marks(source)
    local specs={}
    for k,choices in {marker=MarkerKinds,markerColour=MarkerColours,markerSize=MarkerSizes} do
        specs[k]=select(choices,"")
        specs[k].usual=source
    end
    return specs
end
local function finite(v,bound) return type(v)=="number" and math.abs(v)<=bound end
local function sequence(limit,parse)
    return function(values)
        if type(values)~="table" or #values>limit then return nil end
        local rows={}
        for i,v in values do
            if type(i)~="number" then return nil end
            rows[i]=parse(v)
            if rows[i]==nil then return nil end
        end
        return rows
    end
end
local function location(row)
    if type(row)~="table" then return end
    local out={}
    for i=1,3 do
        if not finite(row[i],99999) then return end
        out[i]=math.round(10*row[i])/10
    end
    if finite(row[4],720) then out[4]=math.round(row[4]%360) end
    return out
end
local function spots(limit) return {type=sequence(limit,location),default={}} end
local validate
local function list(limit,spec)
    return {fields=spec,most=limit,default={},type=sequence(limit,function(row) return validate(row,spec) end)}
end
local ITEM,SOME={type="item",default=""},{type="item",needed=true}
local STACK={name=SOME,count=number(1,1000,1)}
local function hex(s)
    if type(s)=="string" and #s<=16 and s:match("^%x+$") then return s:lower() end
end
local function pieces(rows,paired)
    local result={}
    if type(rows)~="table" or #rows>32 then return result end
    for k,v in rows do
        if paired then
            if type(v)~="table" then return nil end
            result[k]=pieces(v,false)
            if not result[k] or #result[k]~=2 then return nil end
        else
            result[k]=hex(v)
            if not result[k] then return nil end
        end
    end
    return result
end
local function uniform(raw)
    local out={}
    for _,key in {"m","f"} do
        local look=type(raw)=="table" and raw[key]
        if type(look)~="table" then continue end
        local ids,variants=pieces(look.items,false),pieces(look.variants,true)
        if not ids or not variants then return nil end
        if #ids>0 then out[key]={items=ids,variants=variants} end
    end
    return out
end
local OUTFIT={default={},type=uniform}
Fields = {
	label = text(40),
	about = text(200),
	icon = { type = "icon", default = "blip_ambient_toolbox" },
	colour = select(Colours, "white"),
	account = select({ "cash", "bank" }, "cash"),
	start = spots(1),
	crew = number(1, 8, 1),
	loops = number(0, 100, 0),
	cooldown = number(0, 1440, 0),
	minutes = number(0, 240, 0),
	bonus = number(0, 100000, 0),
	job = { type = "job", default = "" },
	grade = number(0, 30, 0),
	company = { type = "job", default = "" },
	percent = number(0, 100, 10),
	levelXp = number(0, 100000, 0),
	levelMax = number(1, 50, 10),
	levelPay = number(0, 100, 5),
	car = { type = "hex", default = "" },
	carLabel = text(40),
	deposit = number(0, 100000, 0),
	garage = spots(8),
	outfit = OUTFIT,
	shop = list(8, { name = SOME, price = number(0, 100000, 10) }),
}
for key, f in marks("usualServer") do
	Fields[key] = f
end

-- What a step can have, whatever its kind. Each kind says which ones it uses (steps.luau).
StepFields = {
	label = text(60),
	prompt = text(60),
	spots = spots(40),
	map = { type = "check", default = false },
	pick = select({ "free", "order", "random" }, "order"),
	count = number(0, 100, 0),
	by = select({ "foot", "vehicle", "both" }, "foot"), -- how one is there to do it. A kind may have its own default
	radius = number(1, 50, 6),
	seconds = number(1, 120, 4),
	gesture = { type = "gesture", default = "" },
	prop = { type = "hex", default = "" },
	tool = ITEM,
	wear = number(0, 100, 0, true),
	level = number(0, 50, 0),
	xp = number(0, 1000, 1),
	pay = number(0, 100000, 0),
	perKm = number(0, 10000, 0),
	tip = number(0, 100000, 0),
	limit = number(0, 7200, 0),
	late = number(0, 100, 50),
	damage = number(0, 100, 0),
	items = list(6, STACK),
	draw = list(12, { name = ITEM, count = number(1, 100, 1), weight = number(1, 1000, 10), level = number(0, 50, 0) }),
	stock = number(0, 100, 0),
	back = number(1, 1440, 5),
	recipes = list(8, { take = list(3, STACK), give = list(3, STACK) }),
	batch = number(1, 100, 1),
	cargo = text(30),
	per = number(1, 100, 1),
	into = select({ "hands", "car" }, "hands"),
	item = ITEM,
	prices = list(12, { name = SOME, min = number(0, 100000, 5), max = number(1, 100000, 10), drop = number(0, 50, 1, true), back = number(0, 1000, 2, true) }),
}
for key, f in marks("usualJob") do
	StepFields[key] = f
end

-- Whether a point is where the job's place on the map stands, which has its mark on the ground already.

function J.atStart(job,spot)
    local origin=job.live and job.start[1]
    if not origin then return false end
    for i=1,3 do if math.abs(origin[i]-spot[i])>=(i==3 and 2 or 1) then return false end end
    return true
end
-- Whether a job's place on the map marks this point already: this job's, or another's that everyone sees.
function J.marked(job,spot)
    if J.atStart(job,spot) then return true end
    for _,other in J.all do
        if other.job=="" and J.atStart(other,spot) then return true end
    end
    return false
end
function J.markOf(job,step)
    local mark={}
    for field,k in markerKeys do
        local v=step and step[field]
        if not v or v=="" then v=job[field] end
        if v~="" then mark[k]=v end
    end
    return mark
end
local function clean(s,n)
    if type(s)~="string" or #s>4*n or s:find("%c") then return nil end
    local v=LM.lib.trim(s)
    local length=utf8.len(v)
    return length and length<=n and v or nil
end
function J.value(f,v)
    local k=f.type
    if type(k)=="function" then return k(v) end
    if k=="check" then return if type(v)=="boolean" then v else nil end
    if k=="select" then return table.find(f.options,v) and v or nil end
    if k=="number" then
        if finite(v,1e9) and v>=f.min and v<=f.max and (f.decimals or v%1==0) then return v end
        return nil
    end
    local s=clean(v,k=="text" and f.max or 160)
    if not s or k=="text" or s=="" and not f.needed then return s end
    if k=="hex" then return hex((s:lower():gsub("^0x",""))) end
    if k=="icon" then return #s<=64 and (s:match("^blip_[%l%d_]+$") or s:match("^0x%x+$")) or nil end
    if k=="gesture" then return s:match("^[%w_]+$") or s:match("^[%w_@%-{}]+:[%w_@%-]+$") end
    return #s<=40 and s:match("^[%w_-]+$") or nil
end
validate=function(raw,schema)
    if type(raw)~="table" then return nil,"?" end
    local out={}
    for k,f in schema do
        if raw[k]~=nil then
            out[k]=J.value(f,raw[k])
            if out[k]==nil then return nil,k end
        elseif f.needed then return nil,k
        else out[k]=type(f.default)=="table" and {} or f.default end
    end
    return out
end
function J.stepFields(k)
    local def=Kinds[k] or Kinds["do"]
    local specs={}
    for _,key in def.fields do
        local field=StepFields[key]
        if def.defaults and def.defaults[key]~=nil then
            field=table.clone(field)
            field.default=def.defaults[key]
        end
        specs[key]=field
    end
    return specs
end
local function extension(raw)
    local out,count={},0
    if type(raw)~="table" then return out end
    for k,v in raw do
        count+=1
        if count>12 or type(k)~="string" or #k>30 then return nil end
        if type(v)~="boolean" and not finite(v,1e9) and not clean(v,100) then return nil end
        out[k]=v
    end
    return out
end
function J.checkStep(raw)
    local k=type(raw)=="table" and raw.kind
    if type(k)~="string" or not Kinds[k] and (#k>60 or not k:match("^[%w_-]+:[%w_-]+$")) then return nil,"kind" end
    local step,err=validate(raw,J.stepFields(k))
    if not step then return nil,err end
    step.kind=k
    if not Kinds[k] or Kinds[k].resource then
        step.own=extension(raw.own)
        if not step.own then return nil,"own" end
    end
    return step
end
function J.check(raw)
    local job,err=validate(raw,Fields)
    if not job then return nil,err end
    if job.label=="" then return nil,"label" end
    for _,k in {"job","company"} do if job[k]=="dealer" then job[k]="cardealer" end end
    if raw.steps~=nil and type(raw.steps)~="table" or #(raw.steps or {})>20 then return nil,"steps" end
    job.steps={}
    for i,row in raw.steps or {} do
        local step,why=J.checkStep(row)
        if not step or type(i)~="number" then return nil,"steps."..tostring(i).."."..tostring(why) end
        for _,offer in step.prices or {} do offer.max=math.max(offer.max,offer.min) end
        job.steps[i]=step
    end
    return job
end
function J.missing(job)
    if not job.start[1] then return "noStart" end
    if #job.steps==0 then return "noSteps" end
    for _,s in job.steps do
        local def=Kinds[s.kind]
        if not def then return "noKind",s.kind end
        if def.missing then
            local err,detail=def.missing(s)
            if err then return err,detail or s.label end
        end
        local groups={s.items or {},s.draw or {},s.prices or {},{{name=s.tool or ""},{name=s.item or ""}}}
        for _,r in s.recipes or {} do table.insert(groups,r.take) table.insert(groups,r.give) end
        for _,group in groups do
            for _,v in group do
                if v.name~="" and not LM.sdk.shared.items[v.name] then return "noItem",v.name end
            end
        end
    end
    return nil
end
local function encode(job)
    local row=table.clone(job)
    row.id,row.live=nil,nil
    return json.encode(row)
end
function J.export(job) return FORMAT..encode(job) end
function J.import(s)
    if type(s)~="string" or #s>MOST_TEXT then return nil,"?" end
    s=LM.lib.trim(s)
    if s:sub(1,#FORMAT)~=FORMAT then return nil,"?" end
    local ok,v=pcall(json.decode,s:sub(#FORMAT+1))
    if ok then return J.check(v) end
    return nil,"?"
end
function J.newId(label)
    local slug=label:lower():gsub("[^%w]+","_"):gsub("^_+",""):gsub("_+$",""):sub(1,24)
    if #slug==0 then slug="job" end
    local candidate=slug
    local n=2
    while J.all[candidate] do candidate=slug.."_"..n n+=1 end
    return candidate
end
function J.sorted()
    local rows={}
    for _,v in J.all do table.insert(rows,v) end
    table.sort(rows,function(a,b)
        if a.label==b.label then return a.id<b.id end
        return a.label<b.label
    end)
    return rows
end
local registry=LM.registry
local function reconcile(id)
    local j=J.all[id]
    local point=j and j.live and j.start[1]
    local desired
    if point then
        desired={type="farm",name=id,label=j.label,x=point[1],y=point[2],z=point[3],heading=point[4] or 0,
            data={icon=j.icon~="" and j.icon or nil,colour=j.colour,job=j.job~="" and j.job or nil}}
    end
    for _,p in registry.getPlaces("farm") or {} do
        if p.name~=id then continue end
        if desired and p.id>0 and j.label==p.label and LM.sdk.distance(p,desired)<0.05 and
            p.data.icon==desired.data.icon and p.data.job==desired.data.job and p.data.colour==j.colour then
            desired=nil
        else registry.removePlace(p.id) end
    end
    if desired then
        local ok,why=registry.addPlace(desired)
        if not ok then print("[farm] map sync failed",id,why) end
    end
end
local queue,pending,running={},{},false
function J.place(id)
    if pending[id] then return end
    table.insert(queue,id)
    pending[id]=true
    if running then return end
    running=true
    LM.events.thread(function()
        while #queue>0 do
            local key=table.remove(queue,1)
            pending[key]=nil
            local ok,why=pcall(reconcile,key)
            if not ok then print("[farm] place error",key,why) end
        end
        running=false
    end)
end
local function commit(id,statement,values)
    db.run(statement,values,function(_,err) if err then print("[farm] save failed",id,err) end end)
    Rounds.changed(id)
    J.place(id)
end
function J.remove(id)
    J.all[id]=nil
    commit(id,"DELETE FROM farm_jobs WHERE id = ?",{id})
end
function J.save(job)
    if job.live and J.missing(job) then job.live=false end
    J.all[job.id]=job
    commit(job.id,"INSERT INTO farm_jobs(id, live, data) VALUES(?, ?, ?) ON CONFLICT(id) DO UPDATE SET live = excluded.live, data = excluded.data",
        {job.id,job.live and 1 or 0,encode(job)})
end
function J.settle()
    if not J.loaded or not LM.sdk.isReady then return end
    LM.events.thread(function()
        for _,p in registry.getPlaces("farm") or {} do if not J.all[p.name] then J.place(p.name) end end
        for id in J.all do J.place(id) end
    end)
end
local function restore(rows,problem)
    if not rows then return print("[farm] read failed",problem) end
    for _,row in rows do
        local ok,value=pcall(json.decode,row.data)
        local job,why=J.check(ok and value)
        if not job then print("[farm] skipping job",row.id,why) continue end
        job.id,job.live=row.id,tonumber(row.live)==1
        J.all[row.id]=job
    end
    J.loaded=true
    J.settle()
end
function J.load()
    db.run("CREATE TABLE IF NOT EXISTS farm_jobs(id TEXT PRIMARY KEY, live INTEGER NOT NULL, data TEXT NOT NULL)",{},function(_,problem)
        if problem then return print("[farm] database unavailable",problem) end
        db.all("SELECT id, live, data FROM farm_jobs ORDER BY id LIMIT 500",{},restore)
    end)
end
