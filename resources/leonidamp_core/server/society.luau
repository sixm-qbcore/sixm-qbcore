-- Shared accounts: a company's, a gang's, the city's. Made on first use; all of
-- them are in memory from the start, so their calls never wait.

local Society = {}
Core.society = Society

local balances = {} -- name -> whole amount

function Society.load(): boolean
	local rows = Core.db.all("SELECT name, balance FROM leonidamp_societies")
	if not rows then
		return false
	end
	for _, row in rows do
		balances[row.name] = tonumber(row.balance)
	end
	return true
end

-- What bosses see of it on their HUD, and only they.
function Society.show(source: number, s)
	local job = s and s.character and s.character.job
	if not job then
		return
	end
	local def = Core.shared.jobs[job.name]
	local mine = def ~= nil and def.society == true and job.grade.isBoss == true
	net.emit(source, "leonidamp:client:society", mine and (balances[job.name] or 0) or nil)
end

local function show_bosses(name: string)
	for source, s in Core.sessions do
		if s.character and s.character.job.name == name and s.character.job.grade.isBoss then
			Society.show(source, s)
		end
	end
end

on("leonidamp:jobChanged", function(source)
	Society.show(source, Core.sessions[source])
end)

local function name_ok(name: any): boolean
	return type(name) == "string" and #name <= 40 and name:match("^[%w_-]+$") ~= nil
end

local function put(name: string, delta: number, reason: any, source: string, deferUpdate: boolean?)
	local balance = (balances[name] or 0) + delta
	balances[name] = balance
	Core.db.atomic(function()
		Core.db.touch("society:" .. name, function()
			return "INSERT INTO leonidamp_societies(name, balance) VALUES(?, ?) ON CONFLICT(name) DO UPDATE SET balance = excluded.balance",
				{ name, balance }
		end)
		Core.money.journal("society:" .. name, "society", delta, balance, Core.cleanText(reason, 1, 100) or "unspecified", source)
	end)
	if not deferUpdate then show_bosses(name) end
end
Society.put = put
Society.refresh = show_bosses

local function check(name: any, delta: number)
	if not name_ok(name) then
		return nil, "unknown_society"
	end
	local balance = (balances[name] or 0) + delta
	if balance < 0 then
		return nil, "not_enough_money"
	end
	if balance > Config.money.max then
		return nil, "account_full"
	end
	return true
end

Society.check = check

function Society.balance(name: any)
	if not name_ok(name) then
		return nil, "unknown_society"
	end
	return balances[name] or 0
end

function Society.change(name: any, amount: any, sign: number, reason: any, source: string)
	local n = Core.amount(amount)
	if not n then
		return nil, "invalid_amount"
	end
	local ok, why = check(name, n * sign)
	if not ok then
		return nil, why
	end
	put(name, n * sign, reason, source)
	return true
end

-- Between a character and the account. into_society true: they pay in.
function Society.exchange(name: any, c, account: any, amount: any, into_society: boolean, reason: any, source: string)
	local n = Core.amount(amount)
	if not n then
		return nil, "invalid_amount"
	end
	local sign = into_society and 1 or -1
	local ok, why = check(name, n * sign)
	if ok then
		ok, why = Core.money.check(c, account, -n * sign)
	end
	if not ok then
		return nil, why
	end
	Core.db.atomic(function()
		put(name, n * sign, `{Core.cleanText(reason, 1, 60) or "transfer"} ({c.fullname})`, source)
		Core.money.put(c, account, -n * sign, Core.cleanText(reason, 1, 100) or "company account", source)
	end)
	return true
end
