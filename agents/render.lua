local render = {}
local state = require("agents.state")
local notice = require("agents.notice")
local format = require("agents.layout")(require("agents.settings").layout)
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
	Parked = { "▾", muted },
}

local function clean(value)
	return ((value or ""):gsub("%c", " "))
end

local function pad(text, cells)
	return text .. string.rep(" ", math.max(0, cells - width(text)))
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

-- Only offer complete tag names. Keep the numbers fixed while editing.
local function suggestions(names, cells)
	local text = ""
	for i, name in ipairs(names) do
		local item = "#" .. i .. " " .. clean(name)
		local next_text = text == "" and item or text .. "   " .. item
		if width(next_text) <= cells then
			text = next_text
		end
	end
	return text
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
		local dot = format.dots and not selected and cells >= 6
		local room = dot and cells - 2 or cells
		local tags = ""
		if row.tags then
			local budget = math.min(math.floor(room / 2), room - 12)
			if budget >= 4 then
				tags = "[" .. truncate(clean(table.concat(row.tags, "] [")), budget - 3) .. "] "
			end
		end
		table.insert(lines, {
			text = truncate(tags .. format.first(row, math.max(1, room - width(tags)), now), room),
			style = selected and selection,
			selected = selected,
			group = group,
			dot = dot,
		})
		if format.second then
			local indent = dot and "  " or ""
			table.insert(lines, {
				text = indent .. format.second(row, cells - #indent, now),
				style = selected and selected_detail or muted,
				selected = selected,
				detail = true,
			})
		end
	end
	if (cache.parked_count or 0) > 0 and not cache.show_parked and cache.filter == "" then
		table.insert(lines, { text = "▸ Parked  " .. cache.parked_count .. "  [o]", style = muted })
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

local function footer(print_line, height, cells, cache)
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
	if cache.selected and cells >= 41 then
		hint("t", "Tag")
	end
	if cells >= (cache.selected and 63 or 52) then
		hint("r", "Refresh")
		hint("?", "Help")
	end
	x = cells - 9
	if cache.selected and cache.selected.parked then
		x = cells - 11
		hint("Enter", "Resume")
	else
		hint("Enter", "Jump")
	end
end

local function banner(cache, print_line, height, cells)
	local warning_text = cache.warning
	local lines = { "! " .. warning_text.title }
	for word in clean(warning_text.message):gmatch("%S+") do
		local next_line = lines[#lines] .. " " .. word
		if width(next_line) > cells then
			table.insert(lines, word)
		else
			lines[#lines] = next_line
		end
	end
	if height > 1 then
		local action = notice.allowed(cache) and warning_text.action
		local hint = action and (action == "retry" and "Enter Retry" or "Enter Jump")
		if hint and cells >= #hint then
			print_line(height, hint, accent, cells - #hint + 1)
		end
		if not hint or cells < #hint or cells >= #hint + 12 then
			print_line(height, "Esc Dismiss", muted)
		end
		height = height - 1
	end
	local count = math.min(#lines, math.max(1, height - 1))
	for index = 1, count do
		print_line(height - count + index, lines[index], warning)
	end
	return height - count
end

local function checklist(editor, print_line, height)
	if height < 3 then
		if height > 0 then
			print_line(height, "Esc Cancel", accent)
		end
		return height - 1
	end
	local count = math.min(5, math.max(1, height - 3), math.max(1, #editor.rows))
	local first = math.max(1, (state.index(editor) or 1) - count + 1)
	for i = 1, count do
		local item = editor.rows[first + i - 1]
		local line = item and ((item.selected and "[x] " or "[ ] ") .. item.title) or "No matches"
		print_line(height - count + i - 1, line, item and item == editor.selected and selection or nil)
	end
	print_line(height, "Tab Toggle   Enter Save   Esc Cancel   / Filter   j/k Move", accent)
	return height - count - 1
end

function render.draw(b, frame)
	local cache, cells, height = b.cache, frame.width, frame.height
	cache.panel_height = height
	local editing = cache.picker_rows or cache.checklist or cache.suggestions
	local offset = 0
	local function print_line(y, text, style, x)
		x = x or 1
		if x <= cells then
			local value = truncate(clean(text), cells - x + 1)
			frame:print(x, y + offset, style and style(value) or value)
		end
	end
	if cache.incompatible and height > 0 then
		local upgrade = "Upgrade Rex Server to 1.1.0-preview.4 or later"
		if height == 1 then
			print_line(1, upgrade, warning)
			return
		end
		if cells < width(upgrade) then
			upgrade = "Use 1.1.0-preview.4+"
		end
		print_line(1, "Shortcuts unavailable · Rex Server " .. cache.incompatible, warning)
		print_line(2, upgrade, heading)
		offset, height = 2, height - 2
	end
	if cache.help then
		local shortcuts = {
			"? Close help",
			"j/k or ↓/↑ Move",
			"g/G First/last",
			"Enter Jump or resume",
			"/ Filter",
			"t Tag",
			"T Manage tags",
			"Esc Clear",
			"o Toggle Parked",
			"r Refresh",
			"p Check Park",
			"See rex keymap for overrides",
		}
		if cache.selected then
			local reason = cache.selected.conversation_error
			table.insert(shortcuts, 2, reason and (reason .. " · Jump only") or "Conversation identified")
		end
		for y = 1, math.min(height, #shortcuts) do
			print_line(y, shortcuts[y])
		end
		return
	end
	if cache.picker_rows then
		height = height - cache.picker_rows
	elseif cache.checklist then
		height = checklist(cache.checklist, print_line, height)
	elseif cache.suggestions then
		-- Rex draws the input on the last line. Keep the selected row in view.
		height = height - 1
		if height >= 3 then
			local text = suggestions(cache.suggestions, cells)
			if text ~= "" then
				print_line(height, text, muted)
				height = height - 1
			end
		end
	elseif cache.warning and height > 0 and cells > 0 then
		height = banner(cache, print_line, height, cells)
	elseif cache.message and height > 0 then
		print_line(height, cache.message, warning)
		height = height - 1
	end
	if (cache.filter or "") ~= "" and height > 0 and not editing then
		print_line(height, filter_line(cache.filter or "", cells), heading)
		height = height - 1
	end
	if height < 1 or cells < 1 then
		return
	end
	local lines, first, gaps = layout(cache, cells)
	local start = 1
	if cache.rows and #cache.rows > 0 then
		if
			height >= 5
			and cells >= 12
			and not cache.message
			and not cache.warning
			and not cache.incompatible
			and not editing
		then
			footer(print_line, height, cells, cache)
			height = height - 1
		end
		if height >= 5 and cells >= 20 then
			local count = #cache.rows
			local unit = cache.rows[count].parked and " row" or " pane"
			local info = " · " .. count .. unit .. (count == 1 and "" or "s")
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
	local stride = format.second and 2 or 1
	local top = math.max(1, first + math.min(stride, available) - available)
	-- Repeat the status when scrolling into the middle of a group.
	if top > 1 and available > stride and not lines[top].count then
		-- Skip a partial stack or free a line for the heading.
		top = top + (lines[top].detail and 1 or stride)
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
