-- Takes out of an error what nobody needs to read in a menu: keys, tokens, addresses, and who somebody is.
-- It would rather take too much. An error keeps its file, its line and its words.

local SECRET = { "password", "passwd", "pwd", "secret", "token", "apikey", "api_key", "api-key", "authorization", "cookie",
	"licence_key", "license", "identifier", "session_id", "citizenid", "private_key", "email", "phone_number" }
local WHO = { license = true, license2 = true, steam = true, discord = true, fivem = true, live = true, xbl = true, ip = true, fluxer = true }

local function secret(name: string): boolean
	name = name:lower()
	for _, word in SECRET do
		if name:find(word, 1, true) then
			return true
		end
	end
	return false
end

-- The last character before the quote that ends a value. A quote with more backslashes than the first one had is part
-- of the value: JSON, or JSON within JSON. Never ended: all the rest.
local function closing(s: string, at: number, quote: string, most: number): number
	local from = at
	while true do
		local found = s:find(quote, from, true)
		if not found then
			return #s
		end
		local slashes = 0
		while found - slashes > from and s:byte(found - slashes - 1) == 92 do
			slashes += 1
		end
		if slashes <= most then
			return found - slashes - 1
		end
		from = found + 1
	end
end

-- An address of the newer kind, with or without a name before it, as in from:2001:db8::1
local function hide_address(word: string): string?
	local start = word:match("^.*[^%x:%.]()") -- after the last letter that is in no address
	if start then
		start = word:find(":", start, true)
		if not start then
			return nil
		end
		start += 1
	end
	local rest = word:sub(start or 1)
	local ending = rest:match("%f[%.:][%.:]$") or ""
	local address = rest:sub(1, #rest - #ending)
	local _, colons = address:gsub(":", "")
	if address:find("%x") and (colons >= 5 or (colons >= 2 and address:find("::", 1, true))) then
		return word:sub(1, (start or 1) - 1) .. "<address>" .. ending
	end
	return nil
end

-- name="a value", name=value and name: value. By hand, because gsub would take `error: password=x` for one value.
local function hide_values(s: string): string
	local out, from, at = {}, 1, 1
	while true do
		local _, stop, name = s:find("%f[%w_%-]([%w_%-]+)[\\\"']*%s*[:=]%s*", at)
		if not stop then
			break
		end
		at = stop + 1
		if secret(name) then
			local slashes, quote = s:match("^(\\*)([\"'])", at)
			local last
			if quote then
				at += #slashes + 1
				last = closing(s, at, quote, #slashes)
			elseif name:lower():find("authorization", 1, true) and s:find("^%a+%s+[^%s\"',;}]", at) then
				-- The kind and its credentials. Digest has a list of them.
				local kind = s:match("^%a+", at)
				last = if kind:lower() == "digest" then #s else select(2, s:find("^%a+%s+[^%s\"',;}]+", at))
			else
				last = select(2, s:find("^[^%s\"',;}]+", at)) or at - 1
			end
			local given = s:sub(at, last)
			if given ~= "" and given ~= "Bearer" then -- that one is hidden already
				table.insert(out, s:sub(from, at - 1) .. "<hidden>")
				from = last + 1
			end
			at = last + 1
		end
	end
	return table.concat(out) .. s:sub(from)
end

-- Each pattern that begins with a repetition has a %f before it: without one it is tried again from every letter of a
-- long word, and the cost grows with the square of the length. The tests measure that.
function Redact(value: any, most: number?): string
	local s = tostring(value):sub(1, 2000):gsub("%c+", " ")
	s = s:gsub("[Bb][Ee][Aa][Rr][Ee][Rr]%s+[^%s\"',;]+", "Bearer <hidden>")
	s = hide_values(s)
	s = s:gsub("://[^/%s\"'@]*@", "://<hidden>@")
	s = s:gsub("%f[%a]%a+://[^%s\"']+", function(url)
		local query = url:find("?", 1, true)
		return query and url:sub(1, query) .. "<hidden>" or nil
	end)
	s = s:gsub("[%w:%.]+", hide_address)
	s = s:gsub("%f[%w](%a+%d?):(%w+)", function(kind)
		return WHO[kind:lower()] and kind .. ":<hidden>" or nil
	end)
	s = s:gsub("%f[%w%.%+_%-][%w%.%+_%-]+@[%w%-]+%.[%w%.%-]+", "<email>")
	s = s:gsub("%f[%d]%d+%.%d+%.%d+%.%d+:?%d*", "<address>")
	s = s:gsub("(%a:[\\/]+[Uu]sers[\\/]+)[^\\/%s]+", "%1<user>")
	s = s:gsub("(/home/)[^/%s]+", "%1<user>")
	-- Long runs that look like a key: hexadecimal, or letters and digits mixed.
	s = s:gsub("[%w_%-]+", function(run)
		if #run >= 16 and run:match("^%x+$") then
			return "<hidden>"
		elseif #run >= 20 and run:find("%d") and run:find("%a") then
			return "<hidden>"
		end
		return (run:gsub("%w+", function(part) -- bag_K7PQ2MNX too
			if #part == 8 and part:match("^[%u%d]+$") then
				return "<id>" -- a citizen id
			elseif #part >= 7 and part:match("^%d+$") then
				return "<number>"
			end
			return nil
		end))
	end)
	most = most or 400
	if #s > most then
		local stop = most
		while stop > 0 and bit32.band(s:byte(stop + 1), 192) == 128 do
			stop -= 1 -- not in the middle of a letter
		end
		s = s:sub(1, stop) .. "..."
	end
	return s
end
