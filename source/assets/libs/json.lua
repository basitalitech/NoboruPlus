---Lightweight pure-Lua JSON decoder/encoder for NoboruPlus (core + parsers)
JSON = {}

local byte = string.byte
local char = string.char
local sub = string.sub
local find = string.find
local match = string.match
local gsub = string.gsub
local format = string.format
local concat = table.concat
local floor = math.floor
local type = type
local tonumber = tonumber
local tostring = tostring
local pairs = pairs

local escape_char_map = {
	["\\"] = "\\\\",
	['"'] = '\\"',
	["\b"] = "\\b",
	["\f"] = "\\f",
	["\n"] = "\\n",
	["\r"] = "\\r",
	["\t"] = "\\t"
}

local function escape_char(c)
	return escape_char_map[c] or format("\\u%04x", byte(c))
end

local function encode_value(val, seen)
	local t = type(val)
	if val == nil then
		return "null"
	elseif t == "boolean" then
		return val and "true" or "false"
	elseif t == "number" then
		if val ~= val or val <= -math.huge or val >= math.huge then
			return "null"
		end
		return tostring(val)
	elseif t == "string" then
		return '"' .. gsub(val, '[%z\1-\31\\"]', escape_char) .. '"'
	elseif t == "table" then
		if seen[val] then
			error("circular reference in JSON.encode")
		end
		seen[val] = true
		local is_array = true
		local max_i = 0
		local count = 0
		for k, _ in pairs(val) do
			if type(k) == "number" and k > 0 and floor(k) == k then
				if k > max_i then
					max_i = k
				end
				count = count + 1
			else
				is_array = false
				break
			end
		end
		local res
		if is_array and max_i == count then
			local parts = {}
			for i = 1, max_i do
				parts[i] = encode_value(val[i], seen)
			end
			res = "[" .. concat(parts, ",") .. "]"
		else
			local parts = {}
			for k, v in pairs(val) do
				parts[#parts + 1] = encode_value(tostring(k), seen) .. ":" .. encode_value(v, seen)
			end
			res = "{" .. concat(parts, ",") .. "}"
		end
		seen[val] = nil
		return res
	end
	error("unsupported type in JSON.encode: " .. t)
end

---@param val any
---@return string
function JSON.encode(val)
	return encode_value(val, {})
end

local function codepoint_to_utf8(cp)
	if cp <= 0x7F then
		return char(cp)
	elseif cp <= 0x7FF then
		return char(0xC0 + floor(cp / 0x40), 0x80 + (cp % 0x40))
	elseif cp <= 0xFFFF then
		return char(
			0xE0 + floor(cp / 0x1000),
			0x80 + (floor(cp / 0x40) % 0x40),
			0x80 + (cp % 0x40)
		)
	elseif cp <= 0x10FFFF then
		return char(
			0xF0 + floor(cp / 0x40000),
			0x80 + (floor(cp / 0x1000) % 0x40),
			0x80 + (floor(cp / 0x40) % 0x40),
			0x80 + (cp % 0x40)
		)
	end
	return "?"
end

local unescape_map = {
	['"'] = '"',
	["\\"] = "\\",
	["/"] = "/",
	b = "\b",
	f = "\f",
	n = "\n",
	r = "\r",
	t = "\t"
}

local function skip_ws(str, idx)
	local _, e = find(str, "^[ \t\r\n]*", idx)
	return (e or idx - 1) + 1
end

local parse_value

local function parse_string(str, idx)
	idx = idx + 1 -- skip opening quote
	local out = {}
	local len = #str
	while idx <= len do
		local next_special = find(str, '[\\"]', idx)
		if not next_special then
			error("unterminated JSON string")
		end
		if next_special > idx then
			out[#out + 1] = sub(str, idx, next_special - 1)
		end
		local c = sub(str, next_special, next_special)
		if c == '"' then
			return concat(out), next_special + 1
		end
		-- Escape sequence
		local esc = sub(str, next_special + 1, next_special + 1)
		if esc == "u" then
			local hex = sub(str, next_special + 2, next_special + 5)
			local cp = tonumber(hex, 16)
			if not cp or #hex ~= 4 then
				error("invalid unicode escape in JSON string")
			end
			idx = next_special + 6
			-- Handle UTF-16 surrogate pairs
			if cp >= 0xD800 and cp <= 0xDBFF and sub(str, idx, idx + 1) == "\\u" then
				local hex2 = sub(str, idx + 2, idx + 5)
				local cp2 = tonumber(hex2, 16)
				if cp2 and #hex2 == 4 and cp2 >= 0xDC00 and cp2 <= 0xDFFF then
					cp = 0x10000 + (cp - 0xD800) * 0x400 + (cp2 - 0xDC00)
					idx = idx + 6
				end
			end
			out[#out + 1] = codepoint_to_utf8(cp)
		elseif unescape_map[esc] then
			out[#out + 1] = unescape_map[esc]
			idx = next_special + 2
		else
			error("invalid escape char in JSON string: \\" .. esc)
		end
	end
	error("unterminated JSON string")
end

local function parse_number(str, idx)
	local num_str = match(str, "^%-?%d+%.?%d*[eE]?[%+%-]?%d*", idx)
	local n = tonumber(num_str)
	if not n then
		error("invalid JSON number at " .. idx)
	end
	return n, idx + #num_str
end

local function parse_array(str, idx)
	idx = skip_ws(str, idx + 1)
	local arr = {}
	if sub(str, idx, idx) == "]" then
		return arr, idx + 1
	end
	local n = 1
	while true do
		local val
		val, idx = parse_value(str, idx)
		arr[n] = val
		n = n + 1
		idx = skip_ws(str, idx)
		local c = sub(str, idx, idx)
		if c == "]" then
			return arr, idx + 1
		elseif c == "," then
			idx = skip_ws(str, idx + 1)
		else
			error("expected ',' or ']' in JSON array at " .. idx)
		end
	end
end

local function parse_object(str, idx)
	idx = skip_ws(str, idx + 1)
	local obj = {}
	if sub(str, idx, idx) == "}" then
		return obj, idx + 1
	end
	while true do
		if sub(str, idx, idx) ~= '"' then
			error("expected string key in JSON object at " .. idx)
		end
		local key
		key, idx = parse_string(str, idx)
		idx = skip_ws(str, idx)
		if sub(str, idx, idx) ~= ":" then
			error("expected ':' in JSON object at " .. idx)
		end
		idx = skip_ws(str, idx + 1)
		local val
		val, idx = parse_value(str, idx)
		obj[key] = val
		idx = skip_ws(str, idx)
		local c = sub(str, idx, idx)
		if c == "}" then
			return obj, idx + 1
		elseif c == "," then
			idx = skip_ws(str, idx + 1)
		else
			error("expected ',' or '}' in JSON object at " .. idx)
		end
	end
end

parse_value = function(str, idx)
	idx = skip_ws(str, idx)
	local c = sub(str, idx, idx)
	if c == '"' then
		return parse_string(str, idx)
	elseif c == "{" then
		return parse_object(str, idx)
	elseif c == "[" then
		return parse_array(str, idx)
	elseif c == "t" and sub(str, idx, idx + 3) == "true" then
		return true, idx + 4
	elseif c == "f" and sub(str, idx, idx + 4) == "false" then
		return false, idx + 5
	elseif c == "n" and sub(str, idx, idx + 3) == "null" then
		return nil, idx + 4
	elseif c == "-" or (c >= "0" and c <= "9") then
		return parse_number(str, idx)
	end
	error("unexpected character in JSON at " .. idx .. ": " .. c)
end

---@param str string
---@return any, string|nil
function JSON.decode(str)
	if type(str) ~= "string" or str == "" then
		return nil, "empty JSON input"
	end
	local ok, res = pcall(parse_value, str, 1)
	if not ok then
		return nil, res
	end
	return res, nil
end
