local now, timer, result, callback, closes = 100,nil,{},nil,0
local os={time=function() return now end}
local Config={discordStaff=true}
local function set_timeout(ms,fn) timer=fn end
local db={all=function(sql,args,fn) callback=fn end}
local net={emit=function(id,key) assert(id==1 and key=="leonidamp:staff:revoked") closes+=1 end}
local s={character={group="user"},user={staff="user"},info={key="test"}}
local Core={sessions={s},characters={update=function(c,k) assert(k=="group") end},shared={groups={}}}
for i,k in {"user","helper","mod","admin","owner"} do Core.shared.groups[k]={level=i} end
-- INSERT_PLUGIN
local function step(rank,expected)
    timer()
    callback({{license="test",rank_name=rank,expires=135}})
    assert(s.character.group==expected)
end
step("owner","user")
step("admin","admin")
assert(s.user.staff=="user")
step("mod","mod")
assert(closes==1)
timer()
local old=callback
timer()
callback({})
old({{license="test",rank_name="admin",expires=135}})
assert(s.character.group=="user" and closes==2)
s.user.staff="mod"
step("helper","mod")
step("admin","admin")
now=135
timer()
assert(s.character.group=="mod" and closes==3)
s.character={group="mod"}
now=105
step("admin","admin")
timer()
callback(nil,"error")
assert(s.character.group=="mod")
print("Luau grant, downgrade, revoke, expiry, reconnect and DB failure passed")
