local notice = {}
local retry = { unreachable = true, focus = true, select = true }

local function same(a, b)
	return a and b and a.server == b.server and a.session_id == b.session_id and a.block_id == b.block_id
end

function notice.clear(cache)
	cache.notice_target, cache.message, cache.reason = nil, nil, nil
end

function notice.allowed(cache)
	return not cache.notice_target or (retry[cache.reason] and same(cache.selected, cache.notice_target)) or false
end

function notice.set(cache, row, message, reason)
	if reason == "closed" then
		for i, candidate in ipairs(cache.rows) do
			if same(candidate, row) then
				table.remove(cache.rows, i)
				break
			end
		end
	end
	if not same(cache.selected, row) then
		return
	end
	notice.clear(cache)
	if message then
		cache.notice_target = row
		cache.reason = reason
		cache.message = message .. (retry[reason] and " Enter to retry." or " Esc to dismiss.")
		if reason == "closed" then
			cache.selected = nil
			cache.selection_lost = true
		end
	end
end

return notice
