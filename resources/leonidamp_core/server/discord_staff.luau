-- Operator opt-in. Only the local worker can issue short-lived role leases.
if not Config.discordStaff or db.dialect == "postgres" then return end
local allowed = {helper=true, mod=true, admin=true}
local leases, serial = {}, 0
local function apply()
    local now = os.time()
    for id,s in Core.sessions do
        local c = s.character
        if not c or not s.user or not s.info then continue end
        local base = s.user.staff or "user"
        local row = leases[s.info.key]
        local groups = Core.shared.groups
        local rank = base
        if row and row.expires > now and row.expires <= now + 35 and groups[row.rank_name]
            and groups[base] and groups[row.rank_name].level > groups[base].level then
            rank = row.rank_name
        end
        local previous = s.discordRank
        s.discordRank = if rank ~= base then rank else nil
        if c.group ~= rank then
            c.group = rank
            Core.characters.update(c,"group")
            if Core.places then Core.places.sendTo(id) end
        end
        if previous and previous ~= s.discordRank then
            net.emit(id,"leonidamp:staff:revoked")
        end
    end
end
local function poll()
    set_timeout(2000,poll)
    serial += 1
    local current = serial
    apply()
    db.all("SELECT license,rank_name,expires FROM lm_discord_leases WHERE expires > ?",{os.time()},function(rows,err)
        if current ~= serial then return end
        leases = {}
        if rows and not err then
            for _,r in rows do
                if allowed[r.rank_name] and tonumber(r.expires) and type(r.license)=="string" then
                    leases[r.license]={rank_name=r.rank_name,expires=tonumber(r.expires)}
                end
            end
        end
        apply()
    end)
end
set_timeout(1000,poll)
