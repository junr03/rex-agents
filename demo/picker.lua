-- Prototype loaded only inside the disposable demo. Leave t unchanged.
local input = require("agents.inline")
local live = require("agents.live")
local notice = require("agents.notice")
local same = require("agents.destination")
local conversation = require("agents.conversation")

local function edit(b, multiple)
	local cache = b.cache
	local row = cache.selected
	if not row or cache.help or not live.can_tag(row) or cache.picker_rows then
		return {}
	end
	local names = live.suggestions()
	local assigned = {}
	for _, name in ipairs(row.tags or {}) do
		assigned[name:lower()] = true
	end
	local items = {}
	for i, name in ipairs(names) do
		local active = assigned[name:lower()]
		local item = { id = tostring(i), title = name, icon = "tag" }
		if multiple then
			item.selected = active or false
		else
			item.detail = active and "Remove" or "Add"
		end
		items[i] = item
	end

	-- Snapshot 3939's terminal picker overlays up to ten choices, a heading
	-- and the query. Single-select also reserves a slot for custom text.
	local rows = 2 + math.min(10, #items + (multiple and 0 or 1))
	local native = b.pick and #items > 0 and (cache.panel_height or 0) >= rows + 3
	cache.picker_rows = native and rows or 1
	b:redraw()
	local ok, answer = pcall(function()
		if not native then
			local text = b:input({ title = "Add or remove tag" })
			return text and { text = text }
		end
		return b:pick({
			title = multiple and "Edit tags" or "Add or remove tag",
			items = items,
			multiple = multiple,
			allow_other = not multiple,
		})
	end)
	cache.picker_rows = nil
	b:redraw()
	if not ok then
		notice.set(cache, row, "Picker unavailable. Use t to edit a tag.", "tags")
		b:redraw()
		return {}
	end
	if not answer then
		return {}
	end

	local changes = {}
	if type(answer) == "string" then
		changes[1] = names[tonumber(answer)]
	elseif answer.text then
		changes[1] = answer.text:match("^%s*(.-)%s*$")
	elseif multiple then
		local chosen = {}
		for _, id in ipairs(answer) do
			chosen[id] = true
		end
		for i, item in ipairs(items) do
			if item.selected ~= (chosen[item.id] or false) then
				table.insert(changes, names[i])
			end
		end
	end
	-- Exercise the real per-tag write path. Multiple edits are not atomic.
	for _, name in ipairs(changes) do
		local current = cache.selected
		if name == "" or name:find("%c") then
			break
		end
		if not same(current, row) or not conversation(current, row) or not live.toggle_tag(current, name) then
			notice.set(cache, row, "Could not finish editing. Check the current tags.", "tags")
			break
		end
	end
	b:redraw()
	return {}
end

input.pick_tag = {
	title = "Pick or type a tag",
	keys = "v",
	run = function(b)
		return edit(b, false)
	end,
}
input.pick_tags = {
	title = "Edit existing tags",
	keys = "m",
	run = function(b)
		return edit(b, true)
	end,
}
return input
