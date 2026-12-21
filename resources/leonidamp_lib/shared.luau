-- Pure shared helpers. Keep function values and player objects inside their own VM.
provide("format", function(pattern: string, fields)
    local result = string.gsub(pattern, "{(%w+)}", fields or {})
    return result
end)

provide("boundedPair", function(raw: string, separator: string, leftMax: number, rightMax: number)
    if #separator ~= 1 or #raw > 500 then return false end
    local at = string.find(raw, separator, 1, true)
    if not at then return false end
    local a, b = string.sub(raw, 1, at - 1), string.sub(raw, at + 1)
    if not string.match(a, "^%d*$") or not string.match(b, "^%d+$") then return false end
    local count = if a == "" then 1 else tonumber(a)
    local limit = tonumber(b)
    if not count or not limit or count < 1 or count > leftMax or limit < 2 or limit > rightMax then
        return false
    end
    return { count = count, limit = limit }
end)

local function integer(value, low, high)
    local n = tonumber(value)
    if not n or n % 1 ~= 0 or math.abs(n) > 9007199254740991 then return nil end
    if (low and n < low) or (high and n > high) then return nil end
    return n
end
provide("int", integer)

provide("trim", function(text)
    local first = string.find(text, "%S")
    if not first then return "" end
    local last = string.find(string.reverse(text), "%S")
    return string.sub(text, first, #text - last + 1)
end)

local function numberText(n, currency)
    local digits = string.format("%d", math.abs(n))
    local first = (#digits - 1) % 3 + 1
    local groups = {string.sub(digits, 1, first)}
    for i = first + 1, #digits, 3 do
        table.insert(groups, string.sub(digits, i, i + 2))
    end
    return (if n < 0 then "-" else "") .. currency .. table.concat(groups, ",")
end
provide("comma", function(n) return numberText(n, "") end)
provide("money", function(n, sign) return numberText(n, sign or "$") end)

provide("distance", function(a, b)
    if not a or not b then return nil, "missing position" end
    local x, y, z = a.x-b.x, a.y-b.y, a.z-b.z
    return math.sqrt(x*x + y*y + z*z)
end)

provide("translate", function(messages, locale, id, values)
    local localText = messages[locale] or {}
    local fallback = messages.en or {}
    local template = localText[id] or fallback[id]
    if type(template) ~= "string" then return nil, "unknown message" end
    return (template:gsub("{(%w+)}", values or {}))
end)
