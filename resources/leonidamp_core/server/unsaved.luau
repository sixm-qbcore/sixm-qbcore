-- Changes the database doesn't take are kept in small files, leonidamp_core/data/unsaved, until it has them. So
-- a server that is killed or restarted meanwhile loses nothing: the next start saves them first (Db.recover).
-- While the database works there are no files at all, except for those of the last stop (Db.close).
--
-- Saving a change a second time does nothing: balances and things are written as they are, never as a sum, and each
-- line of the journal has an id of its own. But an OLD change saved after a newer one would bring back the past.
-- Hence the one rule here: as long as there are files, whatever is sent to the database about somebody who is in
-- them stands in them too. Then the files always end with the latest state, however far the database got.
-- What was made first need not be written first; each change has its number (`seq`), which goes on from run to run.
--
-- Files are written whole or not at all, and are on the disk when `data.write` returns.

local Unsaved = { any = false, works = true }
Core.unsaved = Unsaved

local DIR = "unsaved"
local DONE = "unsaved-done" -- on their way out
local PART = 1000000 -- bytes of values in one file, roughly
local MANY = 400 -- files, before they are written anew without what is saved by now

local names = {} -- the files there are, oldest first
local last = 0 -- the number of the last one
local about = {} -- whoever stands in them
local run = "" -- which start of the server they belong to; the database has the same word

local function failed(why)
	if Unsaved.works then
		print(`database: what isn't saved can't be kept in leonidamp_core/data/{DIR} either: {why}`)
	end
	Unsaved.works = false
end

local function encode(list, head): string
	local out = table.clone(head)
	out.v, out.run, out.list = 1, run, {}
	for i, e in list do
		local values, holes = table.clone(e.values or {}), {}
		for n, v in values do
			if v == db.NULL then
				values[n] = 0
				table.insert(holes, n)
			end
		end
		out.list[i] = { seq = e.seq, op = e.op, key = e.key, about = e.about, sql = e.sql, values = values, null = holes }
	end
	return json.encode(out)
end

local function write(list, head): boolean
	local fine, text = pcall(encode, list, head)
	if not fine then
		-- One of them holds what no file and no database takes, such as text that isn't text. The others stay whole.
		local good = {}
		for _, e in list do
			if pcall(encode, { e }, {}) then
				table.insert(good, e)
			else
				print(`database: a change can't be kept as it is: {e.sql}`)
			end
		end
		fine, text = pcall(encode, good, head)
	end
	local ok, why = fine, text
	if fine then
		ok, why = pcall(data.write, string.format("%s/%09d.json", DIR, last + 1), text)
	end
	if not ok then
		failed(why)
		return false
	end
	last += 1
	table.insert(names, string.format("%s/%09d.json", DIR, last))
	Unsaved.any = true
	if not Unsaved.works then
		Unsaved.works = true
		print("database: what isn't saved is kept in files again")
	end
	return true
end

-- Never cut inside an operation: a file that is missing its other half would save half a payment.
local function parts(list)
	local out, part, size = {}, {}, 0
	for _, e in list do
		if size > PART and part[#part].op ~= e.op then
			table.insert(out, part)
			part, size = {}, 0
		end
		table.insert(part, e)
		size += e.size
	end
	if #part > 0 then
		table.insert(out, part)
	end
	return out
end

local function note(e)
	e.kept = true
	for g in e.groups do
		about[g] = true
	end
end

-- Keeps what isn't kept yet. False: they are not in a file, or not all.
function Unsaved.add(list): boolean
	local new = {}
	for _, e in list do
		if not e.kept then
			table.insert(new, e)
		end
	end
	for _, part in parts(new) do
		if not write(part, {}) then
			return false
		end
		for _, e in part do
			note(e)
		end
	end
	return true
end

-- Whether a change may go to the database only once it is kept as well.
function Unsaved.concerns(groups): boolean
	if not Unsaved.any then
		return false
	end
	if about["*"] or groups["*"] then
		return true
	end
	for g in groups do
		if about[g] then
			return true
		end
	end
	return false
end

-- Everything in them is saved. All at once: some of them without the others could end with an older state.
function Unsaved.clear(): boolean
	local ok, done = pcall(function()
		for _, f in data.list(DONE) do
			data.remove(`{DONE}/{f.name}`)
		end
		data.remove(DONE)
		return data.rename(DIR, DONE)
	end)
	if not ok or not done then
		return false -- tried again; until then they go on being complete
	end
	for _, name in names do
		pcall(data.remove, DONE .. name:sub(#DIR + 1))
	end
	pcall(data.remove, DONE)
	names, about, Unsaved.any = {}, {}, false
	return true
end

-- `list`: all that is kept and not saved, in order. Written anew when most of the files are about saved things.
function Unsaved.tidy(list)
	if #names < MANY then
		return
	end
	local new = parts(list)
	if #new == 0 or #new > MANY / 2 then
		return
	end
	local first = last + 1
	for _, part in new do
		if not write(part, { base = first, of = first + #new - 1 }) then
			return -- without the last of them the start takes the old ones
		end
	end
	while #names > #new do
		pcall(data.remove, names[1]) -- the start doesn't look at them any more
		table.remove(names, 1)
	end
	about = {}
	for _, e in list do
		note(e)
	end
end

-- The last word before the resource stops: `total` transactions carry the mark `closing`.
function Unsaved.finish(list, closing: string?, total: number): boolean
	local new = {}
	for _, e in list do
		if not e.kept then
			table.insert(new, e)
		end
	end
	local all = parts(new)
	for i = 1, math.max(1, #all) do
		if not write(all[i] or {}, if i >= #all then { closing = closing, total = total } else {}) then
			return false
		end
	end
	return true
end

-- These come from the files.
function Unsaved.adopt(list)
	for _, e in list do
		note(e)
	end
end

function Unsaved.begin(word: string)
	run = word
end

-- At start: {run, at (when the last was written), closing, total, list}, nil when there are none, or nil and why they can't be read.
function Unsaved.read()
	names, last, about, Unsaved.any = {}, 0, {}, false
	local files, modified = {}, 0
	local ok, why = pcall(function()
		for _, f in data.list(DIR) do
			local n = tonumber(f.name:match("^(%d+)%.json$"))
			if n and not f.dir then
				table.insert(files, { n = n, name = `{DIR}/{f.name}` })
				modified = math.max(modified, (f.modified or 0) / 1000)
			end
		end
		table.sort(files, function(a, b)
			return a.n < b.n
		end)
		for _, f in files do
			f.text = json.decode(data.read(f.name))
			if type(f.text) ~= "table" or f.text.v ~= 1 or type(f.text.run) ~= "string" or type(f.text.list) ~= "table" then
				error(`{f.name} is not one of ours`, 0)
			end
		end
	end)
	if not ok then
		return nil, tostring(why)
	end
	if #files == 0 then
		return nil
	end
	-- Written anew, and all of it there? Then what came before is no longer needed.
	local from = 1
	for i, f in files do
		local base = f.text.base
		local final = base == f.n and files[i + f.text.of - base]
		if final and final.n == f.text.of and final.text.base == base then
			from = i
		end
	end
	local seen = {}
	local out = { at = modified, run = files[#files].text.run, closing = files[#files].text.closing, total = files[#files].text.total, list = {} }
	for i, f in files do
		table.insert(names, f.name)
		last = f.n
		if i >= from then
			for _, e in f.text.list do
				local values = e.values or {}
				for _, n in e.null or {} do
					values[n] = db.NULL
				end
				-- Kept twice: the later file has the newer values.
				if not seen[e.seq] then
					table.insert(out.list, e)
				end
				seen[e.seq] = { seq = e.seq, op = e.op, key = e.key, about = e.about, sql = e.sql, values = values }
			end
		end
	end
	for i, e in out.list do
		out.list[i] = seen[e.seq]
	end
	table.sort(out.list, function(a, b)
		return a.seq < b.seq
	end)
	Unsaved.any = true
	return out
end

-- They belong to another database, or can't be read: put where the owner finds them, never saved.
function Unsaved.aside(): string?
	local to = `{DIR}-{os.date("!%Y%m%d-%H%M%S")}`
	local ok, done = pcall(data.rename, DIR, to)
	if not ok or not done then
		return nil
	end
	names, about, Unsaved.any = {}, {}, false
	return to
end
