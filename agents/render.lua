local render = {}
local state = require("agents.state")
local width, truncate = rex.text.width, rex.text.truncate
local heading = rex.tui.style({ bold = true })
local muted = rex.tui.style({ dim = true })
local accent = rex.tui.style({ bold = true, fg = "green" })
local selection = rex.tui.style({ reverse = true })
local selected_detail = rex.tui.style({ reverse = true, dim = true })
local warning = rex.tui.style({ bold = true, fg = "red" })

local groups = {
	["Awaiting input"] = { "◆", rex.tui.style({ bold = true, fg = "yellow" }) },
	Error = { "!", warning },
	Done = { "✓", accent },
	Working = { "●", rex.tui.style({ bold = true, fg = "blue" }) },
	Idle = { "○", muted },
}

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

local function title(row, cells)
	local count = row.children or 0
	if count > 0 then
		local suffix = "+" .. count
		if cells >= 48 then
			suffix = suffix .. (count == 1 and " child" or " children")
		end
		local room = cells - width(suffix)
		if room >= 9 then
			return pad(pane_path(row, room - 1), room) .. suffix
		end
	end
	return pane_path(row, cells)
end

local function detail(row, cells, now)
	local who = identity(row, cells)
	local age = state.age(row.updated_at, now)
	if width(join(who, " · ", age)) > cells then
		age = ""
	end
	local dir = clean(row.cwd):match("([^/]+)/?$") or ""
	if width(join(join(who, " · ", dir), " · ", age)) > cells then
		dir = ""
	end
	return join(join(who, " · ", dir), " · ", age)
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
	local lines, group, first, gaps = {}, nil, 1, 0
	if not cache.rows then
		return { { text = "Loading agents…" } }, 1, 0
	end
	local seen = {}
	local now = os.time()
	for _, row in ipairs(cache.rows) do
		local name = row.group
		if name == "Unreachable" then
			local server = row.server or "local"
			seen[server] = true
			name = "Unreachable: " .. server
		end
		if not group or group.name ~= name then
			if group then
				gaps = gaps + 1
			end
			local status = groups[name]
			group = {
				name = name,
				gap = group ~= nil,
				count = 0,
				text = status and status[1] .. " " .. name or name,
				style = status and status[2] or warning,
			}
			table.insert(lines, group)
		end
		group.count = group.count + 1
		local selected = row == cache.selected
		if selected then
			first = #lines + 1
		end
		local dot = not selected and cells >= 6
		table.insert(lines, {
			text = title(row, dot and cells - 2 or cells),
			style = selected and selection,
			selected = selected,
			group = group,
			dot = dot,
		})
		local indent = dot and "  " or ""
		table.insert(lines, {
			text = indent .. detail(row, cells - #indent, now),
			style = selected and selected_detail or muted,
			selected = selected,
			detail = true,
		})
	end
	local unavailable = {}
	for server, offline in pairs(cache.unreachable or {}) do
		if offline and not seen[server] and not (cache.grace and cache.grace[server]) then
			table.insert(unavailable, server)
		end
	end
	if #unavailable > 0 then
		table.sort(unavailable)
		table.insert(lines, 1, { text = "Unreachable: " .. table.concat(unavailable, ", "), style = warning })
		if cache.selected then
			first = first + 1
		end
	end
	if #cache.rows == 0 and (cache.filter or "") ~= "" then
		table.insert(lines, { text = "No matches" })
	elseif #lines == 0 then
		table.insert(lines, { text = "No reporting agents" })
	end
	return lines, first, gaps
end

local function footer(print_line, height, cells)
	local x = 1
	local function hint(key, label)
		print_line(height, key, accent, x)
		print_line(height, " " .. label, muted, x + #key)
		x = x + #key + #label + 4
	end
	if cells >= 31 then
		hint("j/k", "Move")
	end
	if cells >= 20 then
		hint("/", "Filter")
	end
	if cells >= 52 then
		hint("r", "Refresh")
		hint("?", "Help")
	end
	x = cells - 9
	hint("Enter", "Jump")
end

function render.draw(b, frame)
	local cache, cells, height = b.cache, frame.width, frame.height
	local function print_line(y, text, style, x)
		x = x or 1
		if x <= cells then
			local value = truncate(clean(text), cells - x + 1)
			frame:print(x, y, style and style(value) or value)
		end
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
	if height < 1 or cells < 1 then
		return
	end
	local lines, first, gaps = layout(cache, cells)
	local start = 1
	if cache.rows and #cache.rows > 0 then
		if height >= 5 and cells >= 12 and not cache.filtering and not cache.message then
			footer(print_line, height, cells)
			height = height - 1
		end
		if height >= 5 and cells >= 20 then
			local count = #cache.rows
			local info = " · " .. count .. (count == 1 and " pane" or " panes")
			print_line(1, "Agents", accent)
			print_line(1, info, muted, 7)
			start = 2
			if height >= #lines + 3 then
				print_line(2, string.rep("─", cells), muted)
				start = 3
			end
		end
	end
	-- Leave space between groups only if every row still fits.
	local available = height - start + 1
	local spaced = #lines + gaps <= available
	local top = math.max(1, first + math.min(2, available) - available)
	-- Repeat the status when scrolling into the middle of a group.
	if top > 1 and available >= 3 and not lines[top].count then
		-- Skip a partial stack or free a line for the heading.
		top = top + (lines[top].detail and 1 or 2)
		if lines[top].group then
			top = top - 1
			lines[top] = lines[top + 1].group
		end
	end
	local y = start
	for i = top, #lines do
		local line = lines[i]
		if spaced and line.gap then
			y = y + 1
		end
		local text = line.selected and pad(line.text, cells) or line.text
		if line.dot then
			print_line(y, "· ", muted)
		end
		print_line(y, text, line.style, line.dot and 3 or 1)
		if line.count then
			print_line(y, "  " .. line.count, muted, width(text) + 1)
		end
		y = y + 1
		if y > height then
			break
		end
	end
end

return render
