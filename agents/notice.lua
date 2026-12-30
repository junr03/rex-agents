local same = require("agents.destination")
local notice = {}
local retry = { unreachable = true, focus = true, select = true }

function notice.clear(cache)
	cache.notice_target, cache.message, cache.reason = nil, nil, nil
	cache.warning = nil
end

function notice.warn(cache, row, title, message, action)
	-- Rex calls may yield while discovery replaces rows with a fresh snapshot.
	if
		row ~= cache.selected
		and (
			not same(row, cache.selected)
			or row.application ~= cache.selected.application
			or row.conversation_id ~= cache.selected.conversation_id
		)
	then
		return
	end
	notice.clear(cache)
	cache.warning = { title = title, message = message, action = action }
	cache.notice_target = row
end

function notice.allowed(cache)
	if cache.help then
		return false
	end
	if cache.warning then
		local row = cache.selected
		return cache.warning.action ~= nil
			and same(row, cache.notice_target)
			and (
				cache.warning.action == "retry"
				or (
					not row.unreachable
					and row.window_id == cache.notice_target.window_id
					and row.conversation_id == cache.notice_target.conversation_id
				)
			)
	end
	return not cache.notice_target
		or ((retry[cache.reason] or cache.reason == "tags") and same(cache.selected, cache.notice_target))
		or false
end

local function remove(rows, row)
	for i, candidate in ipairs(rows or {}) do
		if same(candidate, row) then
			table.remove(rows, i)
			break
		end
	end
end

function notice.set(cache, row, message, reason)
	if reason == "closed" then
		remove(cache.rows, row)
		if cache.all_rows ~= cache.rows then
			remove(cache.all_rows, row)
		end
	end
	if not same(cache.selected, row) and not (reason == "closed" and same(cache.selection_lost, row)) then
		return
	end
	notice.clear(cache)
	if message then
		cache.notice_target = row
		cache.reason = reason
		cache.message = message .. (retry[reason] and " Enter to retry." or " Esc to dismiss.")
		if reason == "closed" then
			cache.selected = nil
			cache.selection_lost = row
		end
	end
end

return notice
