local same = require("agents.destination")
local notice = {}
local retry = { unreachable = true, focus = true, select = true }

function notice.clear(cache)
	cache.notice_target, cache.message, cache.reason = nil, nil, nil
end

function notice.allowed(cache)
	if cache.help then
		return false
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
