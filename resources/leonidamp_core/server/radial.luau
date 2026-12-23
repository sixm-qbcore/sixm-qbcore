-- These menus select an existing place, item or player. Each final action is
-- still handled by the owning command or by the original place handler.
local destinations = {
	shop={"shop"}, clothing={"clothing"}, bank={"bank","atm"}, garage={"garage"},
	impound={"impound"}, workshop={"repair_shop"}, fuel={"fuel"}, dealership={"dealership"},
	school={"driving_school"}, jobcenter={"jobcenter"}, farm={"farm"}, delivery={"delivery"},
	fishing={"fishing"}, market={"fish_market"}, fleet={"fleet"}, armoury={"armoury"},
	office={"office"}, casino={"casino_cage","casino_roulette","casino_blackjack","casino_slots","casino_wheel"},
}
local function ready(p)
	return p.source and LeonidaMP.getPlayer(p.source)==p and not p.metadata.cuffed and not p.metadata.isDead
end
local function locations(p, kinds)
	local at = p:position()
	if not at then return end
	local rows = {}
	for _, kind in kinds do
		for _, place in Core.places.list(kind) do
			local data = place.data or {}
			if data.job and data.job ~= p.job.name or data.gang and data.gang ~= p.gang.name then continue end
			local dist = LeonidaMP.distance(at,place)
			table.insert(rows,{label=place.label or place.name, icon="pin", value=place.id,
				right=string.format("%.0f m",dist), distance=dist,
				description=string.format("X %.0f   Y %.0f",place.x,place.y)})
		end
	end
	if #rows == 0 then return p:notify("No locations available for this service.","info") end
	table.sort(rows,function(a,b) return a.distance < b.distance end)
	local id = p:menu({title="Locations",subtitle="Select a location when you are there.",hold=true,items=rows})
	if type(id)=="number" and ready(p) then net.emit(p.source,"leonidamp:radial:place",id) end
end

local roles={cuff="law",uncuff="law",putin="law",takeout="law",search="law",fine="law",licence="law",
	rescue="medical",treat="medical",givecash="any"}
local function authorized(p,kind)
	return ready(p) and (kind=="any" or (p.job.onDuty and p.job.type==kind))
end
local function amount(p,title,least,most)
	local form=p:input({title=title,fields={{name="amount",label=title,type="number",required=true,min=least,max=most}}})
	return form and LeonidaMP.int(form.amount,least,most)
end
local function nearby(p,key)
	local kind=roles[key]
	if not authorized(p,kind) then return end
	local rows={}
	local radius = if key=="givecash" then Config.money.giveDistance else 3
	for _,other in LeonidaMP.nearbyPlayers(p.source,radius) do
		table.insert(rows,{label=other.fullname,icon="person",right=other.citizenid,value=other.citizenid})
	end
	if #rows==0 then return p:notify("Nobody within "..radius.." metres.","info") end
	local id=p:menu({title="Nearby players",subtitle=key,hold=true,items=rows})
	if not id or not authorized(p,kind) then return end
	local other=LeonidaMP.getPlayerByCitizenId(id)
	if not other then return end
	local extra,mode
	if key=="givecash" or key=="fine" then
		local limit=if key=="fine" then 10000 else p:getMoney("cash")
		if limit<1 then return p:notify("No cash available.","info") end
		extra=amount(p,if key=="fine" then "Fine amount" else "Cash amount",1,limit)
		if not extra or not authorized(p,kind) or not p:confirm(key=="fine" and "Issue fine" or "Give cash",
			other.fullname.." / "..LeonidaMP.money(extra)) then return end
	elseif key=="licence" then
		mode=p:menu({title="Licence",items={{label="Give",value="give"},{label="Remove",value="remove"}}})
		if not mode or not authorized(p,kind) then return end
		extra=p:menu({title="Licence type",items={{label="Driver",value="driver"},{label="Bike",value="bike"},
			{label="Truck",value="truck"},{label="Weapon",value="weapon"}}})
		if not extra then return end
	end
	if not authorized(p,kind) then return end
	for _,candidate in LeonidaMP.nearbyPlayers(p.source,radius) do
		if candidate==other then
			net.emit(p.source,"leonidamp:radial:target",key,id,extra,mode)
			return
		end
	end
	p:notify("That person has moved away.","info")
end

local function desk(p,key)
	local rows={}
	local function add(label,value,icon) table.insert(rows,{label=label,value=value,icon=icon}) end
	local police = key=="law"
	if police then
		if not authorized(p,"law") then return end
		add("Fleet","fleet","car")
		add("Armoury","armoury","bag")
		if p.job.grade.level>=1 then
			add("Licences","licence","id")
			add("Jail","jail","lock")
		end
	else
		add("Visit office","office","work")
		if p.job.grade.isBoss then
			add("Company","company","people")
			add("Applications","applications","paper")
		end
	end
	local status=call("leonidamp_bills","phoneStatus",p.source,p.citizenid)
	if status and status.issue then add("Issue bill","bill","paper") end
	add("Review bills","bills","wallet")
	local chosen=p:menu({title=police and "Police desk" or "Business",hold=true,items=rows})
	if not chosen or not ready(p) then return end
	if destinations[chosen] then return locations(p,destinations[chosen]) end
	if chosen=="licence" then return nearby(p,chosen) end
	net.emit(p.source,"leonidamp:client:run",chosen)
end
-- Whether "My home" stands in the ring: they own or rent one, or have a key, and leonidamp_residence runs.
if type(net.limit)=="function" then net.limit("leonidamp:radial:home",3,1000) end
net.on("leonidamp:radial:home",function(source)
	local p=LeonidaMP.getPlayer(source)
	if not p then return end
	local ok,list=pcall(call,"leonidamp_residence","homesOf",source)
	net.emit(source,"leonidamp:radial:home",ok and type(list)=="table" and next(list)~=nil)
end)
LeonidaMP.registerCommand("quick",{playersOnly=true,help="Radial menu actions",args={{name="key",type="string"}}},function(ctx,args)
	local p,key=ctx.player,args.key
	if not ready(p) or not LeonidaMP.cooldown(p.source,"quick",0.35) then return end
	if key=="staff" then
		local rows={{label="Command help",value="help",icon="info"}}
		local function add(name,label) table.insert(rows,{value=name,label=label,icon="work"}) end
		if p:can("command.admin") then add("admin","Administration") end
		if p:can("command.reports") or p:isAtLeast("helper") then add("reports","Reports") end
		if p:can("command.bugs") or p:isAtLeast("admin") then add("bugs","Bug reports") end
		if p:can("command.farm") then add("farm","Manage farms") end
		if is_admin(p.source) or p.group=="owner" then add("staff","Staff panel") end
		local selected=p:menu({title="Staff and help",items=rows,hold=true})
		if selected and ready(p) then net.emit(p.source,"leonidamp:client:run",selected) end
		return
	end
	if destinations[key] then return locations(p,destinations[key]) end
	if roles[key] then return nearby(p,key) end
	if key=="business" or key=="law" then return desk(p,key) end
	if key=="hudzone" then
		local n=amount(p,"HUD safe zone (%)",0,100)
		if n and ready(p) then net.emit(p.source,"leonidamp:radial:margin",n) end
	elseif key=="logout" or key=="stoptest" then
		if p:confirm("Confirm",key=="logout" and "Return to character selection?" or "End your driving test?") and ready(p) then
			net.emit(p.source,"leonidamp:client:run",key)
		end
	end
end)
