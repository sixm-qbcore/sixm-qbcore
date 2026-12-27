-- Independent retention for rank changes and other activity. Keep a merged
-- newest-first view for the panel and existing stores, including same-second events.
local groups, activity, rows, limit = {}, {}, {}, 128
local function remember(row)
	local list = if row.action == "group" then groups else activity
	table.insert(list, 1, row)
	table.insert(rows, 1, row)
	if #list > limit then
		local oldest = table.remove(list)
		table.remove(rows, table.find(rows, oldest))
	end
end

if D.settings.enabled then
	local ok, saved = pcall(store.get, "history")
	if ok and D.array(saved, limit * 2) then
		for i = #saved, 1, -1 do
			if type(saved[i]) == "table" then remember(saved[i]) end
		end
	end
end

function D.audit(s, action)
	remember({ at = os.time(), discord = s.discord, name = s.name, action = action, group = s.group })
	local ok = pcall(store.set, "history", rows)
	if not ok then print("Could not save audit history") end
end

function D.history(count)
	return table.move(rows, 1, math.clamp(math.floor(tonumber(count) or 30), 0, #rows), 1, {})
end
