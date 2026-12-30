local help = {}
local title = rex.tui.style({ bold = true, fg = "blue" })
local key = rex.tui.style({ bold = true, fg = "yellow" })
local muted = rex.tui.style({ dim = true })

local sections = {
	{ "Navigation", { "j/k", "Move", "↓/↑" }, { "g/G", "First / last" }, { "Enter", "Jump or resume" } },
	{ "Conversations", { "t", "Edit tag" }, { "T", "Manage tags" }, { "o", "Toggle Parked" }, { "p", "Check Park" } },
	{ "List", { "/", "Filter agents" }, { "Esc", "Clear or dismiss" }, { "r", "Refresh" }, { "?", "Toggle help" } },
}

function help.move(cache, direction)
	local last = cache.help_last or 0
	local step = direction == "next" and 1 or -1
	if direction == "first" or direction == "last" then
		cache.help_top = direction == "first" and 0 or last
	else
		cache.help_top = math.max(0, math.min(last, (cache.help_top or 0) + step))
	end
end

-- Stack whole sections in bands so the next heading clears the tallest column.
local function layout(cells, query)
	local columns = math.min(#sections, math.max(1, math.floor(cells / 25)))
	local lines, count, top = {}, 0, 1
	for _, section in ipairs(sections) do
		local matches = { section[1] }
		for i = 2, #section do
			local entry = section[i]
			if table.concat(entry, " "):lower():find(query, 1, true) then
				table.insert(matches, entry)
			end
		end
		if #matches > 1 then
			local col = count % columns + 1
			if col == 1 and count > 0 then
				table.insert(lines, {})
				top = #lines + 1
			end
			for i, entry in ipairs(matches) do
				local y = top + i - 1
				lines[y] = lines[y] or {}
				lines[y][col] = entry
			end
			count = count + 1
		end
	end
	return lines, columns
end

local function header(cache, print_line, y, cells, query)
	local selected = cache.selected
	local status = ""
	if selected then
		status = selected.conversation_error and selected.conversation_error .. " · Jump only"
			or "Conversation identified"
	end
	local label = query ~= "" and "Help /" .. rex.text.truncate(query, math.max(1, cells - 12)) or "Help"
	local left = cells < 20 and 1 or 3
	if left == 3 then
		print_line(y, "─ ", muted)
	end
	print_line(y, label, title, left)
	local x = left + rex.text.width(label)
	local gap = cells - x - rex.text.width(status)
	local rule = gap > 1 and string.rep("─", gap - 1) .. " " or ""
	print_line(y, " " .. rule .. status, muted, x)
end

function help.draw(cache, print_line, height, cells)
	if height < 1 or cells < 1 then
		return 0
	end
	local query = cache.help_query or ""
	local lines, columns = layout(cells, query:lower())
	local stride = math.floor(cells / columns)
	-- Leave roughly a third of a short pane for the selected agent.
	local budget = height >= 3 and math.max(1, math.floor(height * 2 / 3) - 2) or 0
	local rows = math.min(math.max(1, #lines), budget)
	cache.help_last = math.max(0, #lines - rows)
	local top = math.min(cache.help_top or 0, cache.help_last)
	cache.help_top = top
	local start = height - rows - 1
	if start > 0 then
		header(cache, print_line, start, cells, query)
	end
	for i = 1, rows do
		local y = start + i
		if #lines == 0 then
			print_line(y, " No matching shortcuts", muted)
		end
		for col = 1, columns do
			local entry = lines[top + i] and lines[top + i][col]
			local x = (col - 1) * stride + 2
			if type(entry) == "string" then
				print_line(y, entry, title, x)
			elseif entry then
				print_line(y, entry[1], key, x)
				if entry[3] then
					print_line(y, entry[3], key, x + 4)
				end
				print_line(y, entry[2], muted, x + 8)
			end
		end
	end
	local scroll = cache.help_last > 0 and "  j/k Scroll" or ""
	local footer = "? Close help" .. scroll .. "  / Filter keys  Esc " .. (query == "" and "Close" or "Clear")
	if cells < 25 and scroll ~= "" then
		footer = "? Close j/k Scroll"
	end
	print_line(height, footer, muted)
	local hint = "rex keymap for overrides"
	if cells >= #footer + #hint + 2 then
		print_line(height, hint, muted, cells - #hint + 1)
	end
	return math.max(0, start - 1)
end

return help
