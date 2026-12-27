local function language() return Config.text[LM.locale(Config.locale)] or Config.text.en end
local word=LM.messages(language,Config.text.en)
local function alert(p,key,kind,args) LM.ui.notify(p,word(key,args),kind) end
-- Also for whoever is away: their phone (leonidamp_phone) keeps it.
local function message(id,title,line)
    pcall(call,"leonidamp_phone","notify",id,{app="jobs",title=title,text=line})
end
local function denied(p,reason)
    local key=tostring(reason)
    local localReasons=language().reasons or {}
    local fallback=Config.text.en.reasons
    local msg=localReasons[key] or fallback[key]
    if not msg then print("refused: "..key) end
    LM.ui.notify(p,msg or localReasons.other or fallback.other,"error")
end

-- Scope authority to the character and company that opened the session.
local function session(p,place)
    local key=(place and place.data.job) or p.job.name
    local function company() return LM.sdk.shared.jobs[key] end
    local function valid(quiet)
        if not p.source or LM.player(p.source)~=p then return false end
        local issue
        if p.job.name~=key or not p.job.grade.isBoss then
            issue="notBoss"
        elseif place then
            local radius=math.max(Config.reach,3+(tonumber(place.data.radius) or 0))
            if not LM.character.isNear(p,place,radius) then issue="walkedAway" end
        end
        if issue and not quiet then alert(p,issue,"warning") end
        return issue==nil and LM.discord.at(p,place,quiet)
    end
    local function pick(title,subtitle,items)
        local selected,row=LM.ui.menu(p,{items=items,title=title,subtitle=subtitle})
        if selected and valid() then return selected,row end
        return nil
    end
    local function rate(action,seconds)
        if LM.events.cooldown(p.source,action,seconds) then return true end
        alert(p,"slowDown","warning")
        return false
    end
    local function transfer(op)
        local options={}
        for _,account in Config.accounts do
            local amount=LM.currency(LM.economy.getMoney(p,account))
            table.insert(options,{label=word(account).." ("..amount..")",value=account})
        end
        local form=LM.ui.input(p,{title=word(op),fields={
            {name="amount",required=true,min=1,type="number",label=word("amount")},
            {name="account",required=true,default=options[1].value,type="select",label=word("account"),options=options}
        }})
        if not form or not valid() or not rate("operation",Config.pause) then return end
        local deposit=op=="deposit"
        local execute=if deposit then LM.society.deposit else LM.society.withdraw
        local ok,reason=execute(key,p,form.account,form.amount,word(op.."Reason"))
        if not ok then return denied(p,reason) end
        alert(p,if deposit then "deposited" else "withdrawn","success",{amount=LM.currency(form.amount)})
    end
    local function update(member,newGrade)
        local id=member.citizenid
        local employee,reason=LM.players.getCharacter(id)
        if not valid() then return end
        if not employee then return denied(p,reason) end
        if employee.job.name~=key then return alert(p,"gone","warning") end
        local ceiling=p.job.grade.level
        if id==p.citizenid or employee.job.grade.level>=ceiling or (newGrade and newGrade.value>=ceiling) then
            return alert(p,"outranks","error")
        end
        local role,level=Config.jobless.name,Config.jobless.grade
        if newGrade then role,level=key,newGrade.value end
        -- The SDK may return an offline character here.
        local ok,problem=employee:setJob(role,level)
        if not ok then return denied(p,problem) end
        local fields={name=member.fullname,company=company().label,grade=newGrade and newGrade.label}
        alert(p,if newGrade then "gradeChanged" else "dismissed","success",fields)
        message(id,company().label,word(if newGrade then "yourGrade" else "youDismissed",fields))
        local target=LM.players.getPlayerByCitizenId(id)
        if target then
            LM.ui.notify(target,word(if newGrade then "yourGrade" else "youDismissed",fields),"info",8000)
        end
    end
    local function manage(m)
        while valid(true) do
            local action=pick(m.fullname,m.gradeLabel,{
                {value="grade",label=word("changeGrade")},{value="dismiss",label=word("dismiss")}
            })
            if not action then return end
            if action=="dismiss" then
                if LM.ui.confirm(p,word("dismiss"),word("confirmDismiss",{name=m.fullname})) then return update(m) end
            else
                local options={}
                for _,grade in company().grades do
                    if grade.level>=p.job.grade.level then continue end
                    local same=grade.level==m.grade
                    table.insert(options,{value=grade.level,label=grade.label,disabled=same,right=if same then word("current") else nil})
                end
                local level,row=pick(word("changeGrade"),m.fullname,options)
                if level then return update(m,row) end
            end
        end
    end
    local function roster()
        while valid(true) do
            local members,problem=LM.society.members(key)
            if not members then return denied(p,problem) end
            if not valid() then return end
            local list={}
            for _,m in members do
                local protected=m.citizenid==p.citizenid or m.grade>=p.job.grade.level
                table.insert(list,{value=m,disabled=protected,label=m.fullname,description=m.gradeLabel,
                    right=word(if m.online then "online" else "offline")})
            end
            local selected=pick(word("staff"),tostring(#list),list)
            if not selected then return end
            manage(selected)
        end
    end
    local function recruit()
        local function candidates() return LM.players.nearbyPlayers(p.source,Config.hireDistance) end
        local list={}
        for _,peer in candidates() do
            local employed=peer.job.name==key
            table.insert(list,{label=peer.fullname,value=peer,disabled=employed,
                right=if employed then word("sameCompany") else "#"..peer.source})
        end
        if #list==0 then list[1]={label=word("nobodyNear"),disabled=true} end
        local target=pick(word("hire"),word("hireHelp"),list)
        if not target then return end
        local who={name=target.fullname}
        local function close()
            if table.find(candidates(),target) then return true end
            alert(p,"tooFar","error",who)
            return false
        end
        -- The boss reads whom it is about, the other one what to do.
        local function barred()
            local requires=(Config.requires or {})[key]
            local why=LM.discord.missing(target,requires)
            if not why then return false end
            LM.ui.notify(p,LM.discord.missing(target,requires,target.fullname) or why,"error")
            LM.ui.notify(target,why,"warning")
            return true
        end
        if not close() or not rate("offer",Config.offerPause) or barred() then return end
        local grade=company().grades[Config.hireGrade+1]
        local group={company=company().label}
        alert(p,"offerSent","info",who)
        local answer=LM.ui.confirm(target,word("offerTitle",group),word("offer",{name=p.fullname,grade=grade.label}))
        if not valid() then return end
        if not answer then return alert(p,"refused","warning",who) end
        if not close() or target.job.name==key or barred() then return end
        local hired,problem=LM.roles.setJob(target,key,grade.level)
        if not hired then return denied(p,problem) end
        alert(p,"hired","success",who)
        alert(target,"youHired","success",group)
        message(target.citizenid,company().label,word("youHired",group))
    end
    if not valid() then return end
    while valid(true) do
        local job=company()
        local subtitle=word("noAccount")
        local rows={}
        local function option(id)
            table.insert(rows,{value=id,label=word(id),description=word(id.."Help")})
        end
        if job.society then
            local balance,problem=LM.society.balance(key)
            if not balance then return denied(p,problem) end
            if not valid() then return end
            subtitle=word("balance",{amount=LM.currency(balance)})
            option("deposit")
            option("withdraw")
        end
        option("staff")
        option("hire")
        local choice=pick(job.label,subtitle,rows)
        if choice=="staff" then roster()
        elseif choice=="hire" then recruit()
        elseif choice=="deposit" or choice=="withdraw" then transfer(choice)
        else return end
    end
end
-- call("leonidamp_society","needs",job): the right from Discord that whoever comes into this job needs, or nil. For others who
-- give one away: the casino sells its company.
provide("needs",function(job) return (Config.requires or {})[job] end)
LM.registry.registerPlaceType("office",{
    jobs=true,radius=2,fields={job="whose office it is (else any boss's, for their own company)"},
    label=function()return word("office")end,prompt=function()return word("officePrompt")end
},session)
if Config.command then
    LM.events.registerCommand(Config.command,{playersOnly=true,help=function()return word("commandHelp")end},
        function(ctx) session(ctx.player) end)
end
