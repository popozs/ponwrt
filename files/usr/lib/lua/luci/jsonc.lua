-- 兼容垫片：luci.jsonc（纯 Lua 5.1 实现 parse / stringify）
-- 供 hqos 等遗留 Lua 模块在裁剪掉 luci.jsonc 的新固件上加载。
local M = {}

local function escape_str(s)
	s = tostring(s)
	s = s:gsub("\\", "\\\\")
	s = s:gsub('"', '\\"')
	s = s:gsub("\n", "\\n")
	s = s:gsub("\r", "\\r")
	s = s:gsub("\t", "\\t")
	return '"' .. s .. '"'
end

function M.stringify(value)
	local t = type(value)
	if t == "string" then return escape_str(value)
	elseif t == "number" then return tostring(value)
	elseif t == "boolean" then return value and "true" or "false"
	elseif value == nil then return "null"
	elseif t == "table" then
		local parts = {}
		local is_array = #value > 0
		if is_array then
			for i = 1, #value do
				parts[#parts + 1] = M.stringify(value[i])
			end
			return "[" .. table.concat(parts, ",") .. "]"
		else
			for k, v in pairs(value) do
				parts[#parts + 1] = escape_str(k) .. ":" .. M.stringify(v)
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end
	end
	return "null"
end

function M.parse(text)
	if type(text) ~= "string" then return nil end
	local pos = 1
	local len = #text

	local function skip_ws()
		while pos <= len and text:sub(pos, pos):match("[ \t\n\r]") do
			pos = pos + 1
		end
	end

	local parse_value

	local function parse_string()
		pos = pos + 1 -- 跳过开引号
		local out = {}
		while pos <= len do
			local ch = text:sub(pos, pos)
			if ch == '"' then
				pos = pos + 1
				return table.concat(out)
			elseif ch == "\\" then
				local e = text:sub(pos + 1, pos + 1)
				if e == "n" then out[#out + 1] = "\n"
				elseif e == "t" then out[#out + 1] = "\t"
				elseif e == "r" then out[#out + 1] = "\r"
				elseif e == '"' then out[#out + 1] = '"'
				elseif e == "\\" then out[#out + 1] = "\\"
				elseif e == "/" then out[#out + 1] = "/"
				elseif e == "u" then
					local hex = text:sub(pos + 2, pos + 5)
					local cp = tonumber(hex, 16)
					if cp then out[#out + 1] = string.char(cp % 256) end
					pos = pos + 4
				else
					out[#out + 1] = e
				end
				pos = pos + 2
			else
				out[#out + 1] = ch
				pos = pos + 1
			end
		end
		return table.concat(out)
	end

	local function parse_number()
		local m = text:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
		if m then pos = pos + #m end
		return tonumber(m)
	end

	parse_value = function()
		skip_ws()
		local ch = text:sub(pos, pos)
		if ch == "{" then
			local obj = {}
			pos = pos + 1
			skip_ws()
			if text:sub(pos, pos) == "}" then pos = pos + 1; return obj end
			while true do
				skip_ws()
				local k = parse_string()
				skip_ws()
				if text:sub(pos, pos) == ":" then pos = pos + 1 end
				obj[k] = parse_value()
				skip_ws()
				local c = text:sub(pos, pos)
				if c == "," then pos = pos + 1
				elseif c == "}" then pos = pos + 1; break end
			end
			return obj
		elseif ch == "[" then
			local arr = {}
			pos = pos + 1
			skip_ws()
			if text:sub(pos, pos) == "]" then pos = pos + 1; return arr end
			while true do
				arr[#arr + 1] = parse_value()
				skip_ws()
				local c = text:sub(pos, pos)
				if c == "," then pos = pos + 1
				elseif c == "]" then pos = pos + 1; break end
			end
			return arr
		elseif ch == '"' then
			return parse_string()
		elseif text:sub(pos, pos + 3) == "true" then
			pos = pos + 4; return true
		elseif text:sub(pos, pos + 4) == "false" then
			pos = pos + 5; return false
		elseif text:sub(pos, pos + 3) == "null" then
			pos = pos + 4; return nil
		else
			return parse_number()
		end
	end

	local ok, result = pcall(parse_value)
	if ok then return result end
	return nil
end

-- 兼容部分旧调用名
M.parseJson = M.parse
M.stringifyJson = M.stringify

return M