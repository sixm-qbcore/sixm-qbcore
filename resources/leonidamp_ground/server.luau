-- Reconcile complete drop snapshots using the persistent server drop ID.
local objects, pending, alarm, warned = {}, nil, nil, false
local function modelKey(raw)
    if type(raw)~="string" or #raw~=16 or raw:find("[^%x]") or not raw:find("[^0]") then return nil end
    return "0x"..raw:lower()
end

-- Bucket only the models selected in this pass. Adjacent cells cover the 2.5 m merge radius.
local function bucket(x,y) return x*100000+y end
local function pick(p,grid)
    local bx,by=math.floor(p.x/2.5),math.floor(p.y/2.5)
    local used={}
    for x=bx-1,bx+1 do
        for y=by-1,by+1 do
            local peers=grid[bucket(x,y)]
            if peers then
                for _,q in peers do
                    if (q.x-p.x)^2+(q.y-p.y)^2+(q.z-p.z)^2<6.25 then used[q.model]=true end
                end
            end
        end
    end
    local preferred=modelKey(Config.models[p.item])
    if preferred and not used[preferred] then return preferred end
    local pool=Config.boxes
    for i=1,#pool do
        local candidate=modelKey(pool[1+(p.id+i-1)%#pool])
        if candidate and not used[candidate] then return candidate end
    end
    return preferred or modelKey(pool[1])
end

local function flush()
    local snapshot=pending
    alarm,pending=nil,nil
    local order,grid={},{}
    for id in snapshot do table.insert(order,id) end
    table.sort(order)
    for id,old in objects do
        if not snapshot[id] then prop.remove(old.handle) objects[id]=nil end
    end
    for _,id in order do
        local p,old=snapshot[id],objects[id]
        p.model=pick(p,grid)
        if old and old.model==p.model and old.x==p.x and old.y==p.y and old.z==p.z then
            p.handle=old.handle
        else
            if old then prop.remove(old.handle) objects[id]=nil end
            if p.model then
                local ok,handle=pcall(prop.place,{
                    x=p.x,y=p.y,z=p.z-Config.down,model=p.model,zone=0,
                    solid=Config.solid,frozen=Config.frozen,distance=Config.distance,heading=67*id%360,
                })
                if ok then p.handle=handle end
            end
        end
        if p.handle then
            objects[id]=p
            local cell=bucket(math.floor(p.x/2.5),math.floor(p.y/2.5))
            grid[cell]=grid[cell] or {}
            table.insert(grid[cell],p)
        elseif not warned then
            warned=true
            print("Ground prop unavailable. Check model and prop limits. Pickup remains available.")
        end
    end
end

local function inside(n)
    return type(n)=="number" and math.abs(n)<100000
end
provide("show",function(rows)
    if type(rows)~="table" or type(prop)~="table" or type(prop.place)~="function" then return false end
    local snapshot,count={},0
    for _,row in rows do
        if type(row)~="table" or (row.zone~=nil and row.zone~=0) then continue end
        local id=row.id
        if type(id)~="number" or id<=0 or id%1~=0 or snapshot[id] then continue end
        if not (inside(row.x) and inside(row.y) and inside(row.z)) then continue end
        snapshot[id]={id=id,x=row.x,y=row.y,z=row.z,item=if type(row.item)=="string" then row.item else nil}
        count+=1
        if count>=300 then break end
    end
    if not pending then alarm=set_timeout(300,flush) end
    pending=snapshot
    return true
end)
on("resource_started",function()
    set_timeout(0,function() pcall(LM.core.dropsAgain) end)
end)
on("other_resource_stopping",function(name)
    if name~="leonidamp_core" then return end
    if alarm then clear_timer(alarm) end
    pending,alarm=nil,nil
    if next(objects) then prop.clear() end
    objects={}
end)
