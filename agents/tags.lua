local same = require("agents.destination")
local conversation = require("agents.conversation")
local live = require("agents.live")
local notice = require("agents.notice")
local tags = {}

local function save(b, row, name, batch)
	local cache = b.cache
	local current = cache.selected
	if same(current, row) and conversation(current, row) then
		local ok, stale = live.edit_tags(current, name, batch)
		if ok then
			notice.clear(cache)
		else
			local message = stale and "Tags changed. Reopen the checklist."
				or "Could not save tags. Check storage and retry."
			notice.set(cache, current, message, "tags")
		end
	elseif current then
		notice.set(cache, current, "Selection changed. No tags saved.", "tags")
	end
	b:redraw()
	return {}
end

local function save_choices(b, editor)
	local selected, result = {}, {}
	for _, item in ipairs(editor.items) do
		if item.selected then
			selected[item.title:lower()] = true
		end
	end
	-- Preserve existing spelling and insertion order, even when suggestions
	-- from another host use different case.
	local expected = editor.expected
	for _, tag in ipairs(expected) do
		if selected[tag:lower()] then
			table.insert(result, tag)
			selected[tag:lower()] = nil
		end
	end
	local changed = #expected ~= #result
	for _, item in ipairs(editor.items) do
		if selected[item.title:lower()] then
			table.insert(result, item.title)
			changed = true
		end
	end
	if changed then
		return save(b, editor.row, nil, { expected = rex.json.array(expected), tags = rex.json.array(result) })
	end
	b:redraw()
	return {}
end

function tags.finish(b)
	local editor = b.cache.checklist
	b.cache.checklist = nil
	return save_choices(b, editor)
end

function tags.filter(editor, query)
	editor.rows = {}
	for _, item in ipairs(editor.items) do
		if item.title:lower():find(query:lower(), 1, true) then
			table.insert(editor.rows, item)
		end
	end
	editor.selected = editor.rows[1]
end

local function prompt(b, editor, names, multiple)
	local cache = b.cache
	-- Rex's terminal picker uses a header, up to ten choices and a query.
	-- Free text adds a "Use ..." choice. Leave room for the selected agent.
	local rows = 2 + math.min(10, #names + (multiple and 0 or 1))
	if b.pick and #names > 0 and (cache.panel_height or 0) >= rows + 3 then
		cache.picker_rows = rows
		b:redraw()
		return b:pick({
			title = multiple and "Manage tags" or "Add or remove tag",
			items = editor.items,
			multiple = multiple,
			allow_other = not multiple,
		})
	end
	if multiple then
		tags.filter(editor, "")
		cache.checklist = editor
		return
	end
	cache.suggestions = names
	b:redraw()
	local name = b:input({ title = "Add or remove tag" })
	name = name and name:match("^%s*(.-)%s*$")
	if name and name:match("^#%d+$") then
		return name:sub(2)
	end
	return name and { text = name:gsub("^#(#+%d+)$", "%1") }
end

function tags.open(b, multiple)
	local cache = b.cache
	local row = cache.selected
	if not row or cache.help or cache.checklist then
		return {}
	end
	if not live.can_tag(row) then
		notice.set(cache, row, row.conversation_error or "Tagging unavailable on this host.", "tags")
		b:redraw()
		return {}
	end
	notice.clear(cache)
	local names = live.suggestions(row.tags)
	if multiple and (cache.panel_height or 0) < 3 then
		notice.set(cache, row, "Expand the pane to manage tags.", "tags")
		b:redraw()
		return {}
	end
	if multiple and #names == 0 then
		notice.set(cache, row, "No tags yet. Press t to create one.", "tags")
		b:redraw()
		return {}
	end
	local assigned, editor = {}, { row = row, items = {}, expected = {} }
	for _, tag in ipairs(row.tags or {}) do
		assigned[tag:lower()] = true
		table.insert(editor.expected, tag)
	end
	for i, name in ipairs(names) do
		local active = assigned[name:lower()]
		local item = { id = tostring(i), title = name, icon = "tag" }
		if multiple then
			item.selected = active or false
		else
			item.detail = active and "Remove" or "Add"
		end
		editor.items[i] = item
	end
	local ok, answer = pcall(prompt, b, editor, names, multiple)
	cache.suggestions, cache.picker_rows = nil, nil
	b:redraw()
	if not ok then
		notice.set(cache, row, "Tag editor unavailable. Try again.", "tags")
		b:redraw()
	elseif answer and multiple then
		local chosen = {}
		for _, id in ipairs(answer) do
			chosen[id] = true
		end
		for _, item in ipairs(editor.items) do
			item.selected = chosen[item.id]
		end
		return save_choices(b, editor)
	elseif answer then
		local name = type(answer) == "string" and names[tonumber(answer)] or answer.text
		name = name and name:match("^%s*(.-)%s*$")
		if name and name ~= "" and not name:find("%c") then
			return save(b, row, name)
		end
	end
	return {}
end

return tags
