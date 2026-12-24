local render = {}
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

-- Keep both identities visible before spending any cells on the path.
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

local function stack(row, cells, selected)
	local path = join(clean(row.session), " / ", clean(row.tab))
	local title = clean(row.agent_session_name)
	if title == "" and clean(row.title) ~= "" then
		title = "Task · " .. clean(row.title)
	end
	if title == "" then
		title, path = path, ""
	end
	if title == "" then
		title = clean(row.label or row.agent)
	end
	local marker = selected and "› " or "  "
	if row.unreachable then
		marker = selected and "›!" or " !"
	end
	if cells < 6 then
		marker = ""
	end
	local room = cells - width(marker)
	local suffix
	local count = row.children or 0
	if count > 0 then
		suffix = "+" .. count
		if room >= 48 then
			suffix = suffix .. (count == 1 and " child" or " children")
		end
		if room >= width(suffix) + 8 then
			local limit = room - width(suffix)
			title = pad(truncate(title, limit - 1), limit)
		else
			suffix = nil
		end
	end
	local detail = identity(row, room)
	if path ~= "" and width(detail) + 3 < room then
		detail = join(detail, " · ", path)
	end
	return marker .. title, string.rep(" ", width(marker)) .. detail, suffix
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
	local lines, group, first = {}, nil, 1
	if not cache.rows then
		return { { text = "Loading agents…" } }, 1
	end
	local seen = {}
	for _, row in ipairs(cache.rows) do
		local name = row.group
		if row.unreachable then
			local server = row.server or "local"
			seen[server] = true
			name = "Unreachable: " .. server
		end
		if not group or group.name ~= name then
			local status = groups[name]
			group = {
				name = name,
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
		local title, detail, suffix = stack(row, cells, selected)
		table.insert(
			lines,
			{ text = title, style = selected and selection, selected = selected, group = group, suffix = suffix }
		)
		table.insert(
			lines,
			{ text = detail, style = selected and selected_detail or muted, selected = selected, detail = true }
		)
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
			first = first + 1
		end
	end
	if #cache.rows == 0 and (cache.filter or "") ~= "" then
		table.insert(lines, { text = "No matches" })
	elseif #lines == 0 then
		table.insert(lines, { text = "No reporting agents" })
	end
	return lines, first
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
	local lines, first = layout(cache, cells)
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
			print_line(1, pad(info, cells - 9) .. "Rex", muted, 7)
			start = 2
			if height >= #lines + 3 then
				print_line(2, string.rep("─", cells), muted)
				start = 3
			end
		end
	end
	-- Keep the selected title even when a notice leaves just one line.
	local available = height - start + 1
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
	for y = start, height do
		local line = lines[top + y - start]
		if line then
			local text = line.text
			local suffix = line.suffix
			if line.count then
				suffix = "  " .. line.count
			elseif line.selected and not suffix then
				text = pad(truncate(text, cells), cells)
			end
			print_line(y, text, line.style)
			if suffix then
				print_line(y, suffix, line.selected and selected_detail or muted, width(text) + 1)
			end
		end
	end
end

return render
