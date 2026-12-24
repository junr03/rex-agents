local render = {}
local width, truncate = rex.text.width, rex.text.truncate
local heading = rex.tui.style({ bold = true })
local selection = rex.tui.style({ reverse = true })
local warning = rex.tui.style({ bold = true, fg = "red" })

local function clean(value)
	return ((value or ""):gsub("%c", " "))
end

-- Split scarce space between the two identities, reusing any spare cells.
local function pill(row, cells)
	local root = row.records and row.records[1]
	local icon = row.icon or (root and root.icon)
	local agent = clean(type(icon) == "string" and icon ~= "" and icon or row.agent or row.application)
	local host = clean(row.host)
	if cells < 5 then
		return truncate(agent .. "/" .. host, cells)
	end
	local room = cells - 3
	if width(agent) + width(host) > room then
		local budget = math.max(math.floor(room / 2), room - width(host))
		agent = truncate(agent, budget)
		host = truncate(host, room - width(agent))
	end
	return "[" .. agent .. "/" .. host .. "]"
end

local function path(row)
	local parts = {}
	for _, key in ipairs({ "session", "tab", "agent_session_name" }) do
		local value = clean(row[key])
		if value ~= "" then
			table.insert(parts, value)
		end
	end
	local text = table.concat(parts, " > ")
	if (row.children or 0) > 0 then
		text = text .. string.format(" (%d %s)", row.children, row.children == 1 and "child" or "children")
	end
	return text
end

-- Keep the editing end visible without changing the query used for matching.
local function filter_line(query, cells)
	if width(query) + 1 <= cells then
		return "/" .. query
	end
	for _, prefix in ipairs({ "/…", "/", "" }) do
		local room = cells - width(prefix)
		if room > 0 then
			local tail = rex.text.truncate_left(query, room)
			if tail ~= "" then
				return prefix .. tail
			end
		end
	end
	return "/"
end

local function layout(cache, cells)
	local lines, group, first, last = {}, nil, 1, 1
	if not cache.rows then
		return { { text = "Loading agents…" } }, 1, 1
	end
	local seen = {}
	for _, row in ipairs(cache.rows) do
		local name = row.group
		if row.unreachable then
			local server = row.server or "local"
			seen[server] = true
			name = "Unreachable: " .. server
		end
		if name ~= group then
			group = name
			table.insert(lines, { text = group, style = row.unreachable and warning or heading })
		end
		local selected = row == cache.selected
		local function add(text)
			table.insert(lines, { text = text, style = selected and selection })
		end
		if selected then
			first = #lines + 1
		end
		local marker = (selected and ">" or " ") .. (row.unreachable and "!" or " ")
		if cells < 9 then
			marker = ""
		end
		local label = marker .. pill(row, cells - #marker)
		local detail = path(row)
		if width(label) + 1 + width(detail) > cells and detail ~= "" then
			add(label)
			add(detail)
		else
			add(label .. " " .. detail)
		end
		if selected then
			last = #lines
		end
	end
	local unavailable = {}
	for server, offline in pairs(cache.unreachable or {}) do
		if offline and not seen[server] then
			table.insert(unavailable, server)
		end
	end
	if #unavailable > 0 then
		table.sort(unavailable)
		table.insert(lines, 1, { text = "Unreachable: " .. table.concat(unavailable, ", "), style = warning })
		if cache.selected then
			first, last = first + 1, last + 1
		end
	end
	if #cache.rows == 0 and (cache.filter or "") ~= "" then
		table.insert(lines, { text = "No matches" })
	elseif #lines == 0 then
		table.insert(lines, { text = "No reporting agents" })
	end
	return lines, first, last
end

function render.draw(b, frame)
	local cache, cells, height = b.cache, frame.width, frame.height
	local function print_line(y, text, style)
		local value = truncate(clean(text), cells)
		frame:print(1, y, style and style(value) or value)
	end
	if cache.help then
		local shortcuts = {
			"? Close help",
			"j/k or ↓/↑ Move",
			"g/G First/last",
			"Enter Jump",
			"/ Filter",
			"Esc Clear",
			"r Refresh",
		}
		for y = 1, math.min(height, #shortcuts) do
			print_line(y, shortcuts[y])
		end
		return
	end
	if cache.message and height > 0 then
		print_line(height, cache.message, warning)
		height = height - 1
	end
	if (cache.filtering or (cache.filter or "") ~= "") and height > 0 then
		print_line(height, filter_line(cache.filter or "", cells), heading)
		height = height - 1
	end
	local lines, first, last = layout(cache, cells)
	if height > #lines and cache.rows and #cache.rows > 0 then
		print_line(height, "? Help   / Filter   Enter Jump")
		height = height - 1
	end
	local top = math.max(1, math.min(first, last - height + 1))
	for y = 1, height do
		local line = lines[top + y - 1]
		if line then
			print_line(y, line.text, line.style)
		end
	end
end

return render
