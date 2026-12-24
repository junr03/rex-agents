local state = require("agents.state")
local width, truncate = rex.text.width, rex.text.truncate

local function clean(value)
	return ((value or ""):gsub("%c", " "))
end

local function join(left, separator, right)
	if left == "" or right == "" then
		return left .. right
	end
	return left .. separator .. right
end

local function identity(row, cells)
	local agent, host = clean(row.agent or row.application), clean(row.host)
	local separator = cells < 10 and "@" or " @ "
	local room = cells - #separator
	if room >= 2 and agent ~= "" and host ~= "" then
		local budget = math.max(math.floor(room / 2), room - width(host))
		agent = truncate(agent, budget)
		host = truncate(host, room - width(agent))
	end
	return join(agent, separator, host)
end

local function pad(text, cells)
	return text .. string.rep(" ", math.max(0, cells - width(text)))
end

local function pane_path(row, cells)
	local path = join(clean(row.session), " / ", clean(row.tab))
	path = join(path, " / ", clean(row.label))
	if width(path) > cells and cells > 1 then
		return "…" .. rex.text.truncate_left(path, cells - 1)
	end
	return path
end

local function children(row, cells)
	local count = row.children or 0
	if count > 0 then
		local suffix = "+" .. count
		if cells >= 48 then
			suffix = suffix .. (count == 1 and " child" or " children")
		end
		return suffix
	end
	return ""
end

local function directory(row)
	return clean(row.cwd):match("([^/]+)/?$") or ""
end

local function detail(row, cells, now)
	local who = identity(row, cells)
	local age = state.age(row.updated_at, now)
	if width(join(who, " · ", age)) > cells then
		age = ""
	end
	local dir = directory(row)
	if width(join(join(who, " · ", dir), " · ", age)) > cells then
		dir = ""
	end
	return join(join(who, " · ", dir), " · ", age)
end

local fields = {
	session = "session",
	tab = "tab",
	pane = "label",
	host = "host",
	cwd = "cwd",
	task = "title",
	status = "group",
	updated_at = "updated_at",
	application = "application",
	path = pane_path,
	identity = identity,
	dir = directory,
	children = children,
	agent = function(row)
		return row.agent or row.application
	end,
	server = function(row)
		return row.server or "local"
	end,
	age = function(row, _, now)
		return state.age(row.updated_at, now)
	end,
}

-- Resolve names and validate options once when Rex loads the block.
local function components(spec, key, allow_right)
	assert(type(spec) == "table", key .. " must be a list of components")
	local count = 0
	for k, v in pairs(spec) do
		if type(k) == "number" and k >= 1 and k % 1 == 0 then
			count = count + 1
		elseif k == "separator" then
			assert(type(v) == "string", key .. ".separator must be a string")
		else
			assert(allow_right and k == "right", "Unknown " .. key .. " option: " .. tostring(k))
		end
	end
	assert(count > 0, key .. " needs at least one component")
	local parts = {}
	for i = 1, count do
		local item = spec[i]
		if type(item) == "string" then
			item = { field = item }
		end
		local location = key .. "[" .. i .. "]"
		assert(type(item) == "table", "Expected a component at " .. location)
		for k, v in pairs(item) do
			assert(
				(k == "field" or k == "prefix" or k == "suffix" or k == "separator") and type(v) == "string",
				"Invalid " .. location .. " option: " .. tostring(k)
			)
		end
		local field = fields[item.field]
		assert(field, "Unknown component at " .. location .. ": " .. tostring(item.field))
		parts[i] = {
			field = field,
			prefix = item.prefix or "",
			suffix = item.suffix or "",
			separator = item.separator or spec.separator or " · ",
		}
	end
	return function(row, cells, now)
		local text = ""
		for _, part in ipairs(parts) do
			local field = part.field
			local value
			if type(field) == "string" then
				value = row[field]
			else
				value = field(row, cells, now)
			end
			if value and value ~= "" then
				text = join(text, part.separator, part.prefix .. clean(value) .. part.suffix)
			end
		end
		return text
	end
end

local function line(spec, key)
	local left = components(spec, key, true)
	local right
	if spec.right ~= nil then
		right = components(spec.right, key .. ".right", false)
	end
	return function(row, cells, now)
		local tail = right and right(row, cells, now) or ""
		local room = cells - width(tail)
		-- Keep the primary text readable before reserving a right column.
		if tail ~= "" and room >= 9 then
			return pad(truncate(left(row, room - 1, now), room - 1), room) .. tail
		end
		local text = left(row, cells, now)
		return truncate(text ~= "" and text or tail, cells)
	end
end

return function(config)
	config = config or {}
	for key in pairs(config) do
		assert(key == "first" or key == "second" or key == "dots", "Unknown layout option: " .. tostring(key))
	end
	assert(config.dots == nil or type(config.dots) == "boolean", "layout.dots must be boolean")
	local first = config.first
	if first == nil then
		first = { "path", right = { "children" } }
	end
	local second = detail
	if config.second == false then
		second = nil
	elseif config.second ~= nil then
		second = line(config.second, "layout.second")
	end
	return { first = line(first, "layout.first"), second = second, dots = config.dots ~= false }
end
