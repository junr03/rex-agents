local same_conversation = require("agents.conversation")
local same = require("agents.destination")
local notice = require("agents.notice")
local state = {}
local rank = { blocked = 1, error = 2, done = 3, working = 4, idle = 5, parked = 6 }
local groups = { "Awaiting input", "Error", "Done", "Working", "Idle" }

-- Rex reports RFC 3339 timestamps in the owning server's time zone.
-- Compare whole UTC seconds separately to preserve subsecond precision.
local function instant(value)
	local y, m, d, h, min, sec, fraction, zone = (value or ""):match(
		"^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)%.?(%d*)(.*)$"
	)
	if not y then
		return ""
	end
	local sign, hours, minutes = zone:match("^([+-])(%d%d):(%d%d)$")
	local offset = sign and (hours * 60 + minutes) * (sign == "-" and -1 or 1) or 0
	-- Start each year in March so leap days fall at the end.
	if tonumber(m) <= 2 then
		y, m = y - 1, m + 12
	end
	local days = 365 * y
		+ math.floor(y / 4)
		- math.floor(y / 100)
		+ math.floor(y / 400)
		+ math.floor((153 * (m - 3) + 2) / 5)
		+ d
	return string.format("%012d", ((days * 24 + h) * 60 + min - offset) * 60 + sec) .. fraction:gsub("0+$", "")
end

local epoch = tonumber(instant("1970-01-01T00:00:00Z"))

function state.age(timestamp, now)
	local seconds = tonumber(instant(timestamp):sub(1, 12))
	if not seconds then
		return ""
	end
	local elapsed = now - (seconds - epoch)
	if elapsed < 60 then
		return "now"
	elseif elapsed < 3600 then
		return math.floor(elapsed / 60) .. "m ago"
	elseif elapsed < 86400 then
		return math.floor(elapsed / 3600) .. "h ago"
	end
	return math.floor(elapsed / 86400) .. "d ago"
end

local function summarize(row, grace)
	local latest = ""
	row.updated_at = nil
	local root, child
	row.children, row.child_states = 0, {}
	for _, record in ipairs(row.records) do
		local status = record.state
		if rank[status] then
			local time = instant(record.updated_at)
			if time > latest then
				row.updated_at, latest = record.updated_at, time
			end
			if not record.id or record.id == "" then
				root = status
			else
				row.children = row.children + 1
				row.child_states[status] = (row.child_states[status] or 0) + 1
				if not child or rank[status] < rank[child] then
					child = status
				end
			end
		end
	end
	row.state = child == "blocked" and child or root or child
	local offline = row.unreachable and not (grace and grace[row.server or "local"])
	row.group = offline and "Unreachable" or groups[rank[row.state]]
	return latest
end

function state.update(cache, rows)
	local times = {}
	cache.all_rows = {}
	cache.parked_count = 0
	for _, row in ipairs(rows) do
		if row.parked then
			cache.parked_count = cache.parked_count + 1
			row.state, row.group = "parked", "Parked"
			times[row] = instant(row.updated_at)
		else
			times[row] = summarize(row, cache.grace)
		end
		if row.group then
			table.insert(cache.all_rows, row)
		end
	end
	table.sort(cache.all_rows, function(a, b)
		local a_offline, b_offline = a.group == "Unreachable", b.group == "Unreachable"
		if (a.group == "Parked") ~= (b.group == "Parked") then
			return not a.parked
		elseif a_offline ~= b_offline then
			return b_offline
		elseif a_offline and a.server ~= b.server then
			return (a.server or "") < (b.server or "")
		elseif a.state ~= b.state then
			return rank[a.state] < rank[b.state]
		elseif times[a] ~= times[b] then
			return times[a] > times[b]
		elseif a.parked then
			return a.application .. a.conversation_id < b.application .. b.conversation_id
		elseif a.server ~= b.server then
			return (a.server or "") < (b.server or "")
		elseif a.session_id ~= b.session_id then
			return a.session_id < b.session_id
		end
		return a.block_id < b.block_id
	end)
	state.filter(cache, cache.filter or "")
end

local fields = { "host", "agent", "application", "title", "session", "tab", "agent_session_name", "label", "cwd" }

local function matches(row, query, exact)
	for _, tag in ipairs(row.tags or {}) do
		if exact and tag:lower() == exact or not exact and tag:lower():find(query, 1, true) then
			return true
		end
	end
	if exact then
		return false
	end
	for _, field in ipairs(fields) do
		if row[field] and row[field]:lower():find(query, 1, true) then
			return true
		end
	end
end

function state.filter(cache, value)
	cache.filter = value
	if not cache.all_rows then
		return
	end
	cache.rows = cache.all_rows
	if value ~= "" or (not cache.show_parked and cache.parked_count > 0) then
		local query = value:lower()
		local exact = query:match('^tag:"(.*)"$')
		cache.rows = {}
		for _, row in ipairs(cache.all_rows) do
			if (value == "" and not row.parked) or (value ~= "" and matches(row, query, exact)) then
				table.insert(cache.rows, row)
			end
		end
	end
	local previous = cache.selected
	if previous then
		cache.selected = nil
		for _, row in ipairs(cache.rows) do
			if same(row, previous) or (previous.parked and same_conversation(previous, row)) then
				cache.selected = row
				if
					previous.conversation_id
					and (previous.conversation_id ~= row.conversation_id or previous.application ~= row.application)
				then
					cache.conversation_changed = true
				end
				break
			end
		end
		cache.selection_lost = not cache.selected
			and {
				server_id = previous.server_id,
				server = previous.server,
				session_id = previous.session_id,
				block_id = previous.block_id,
				host_id = previous.host_id,
				application = previous.application,
				conversation_id = previous.conversation_id,
			}
	elseif not cache.selection_lost then
		cache.selected = cache.rows[1]
	end
	if
		cache.warning
		and (cache.selected or cache.notice_target)
		and (
			not same(cache.selected, cache.notice_target)
			or cache.selected.conversation_id ~= cache.notice_target.conversation_id
		)
	then
		notice.clear(cache)
	end
end

function state.index(cache)
	for i, row in ipairs(cache.rows or {}) do
		if row == cache.selected then
			return i
		end
	end
end

function state.move(cache, direction)
	local rows = cache.rows or {}
	local index
	if direction == "next" then
		index = math.min(#rows, (state.index(cache) or 0) + 1)
	elseif direction == "previous" then
		index = math.max(1, (state.index(cache) or 2) - 1)
	elseif direction == "first" then
		index = 1
	elseif direction == "last" then
		index = #rows
	end
	if rows[index] then
		cache.selected = rows[index]
		cache.selection_lost = false
		cache.conversation_changed = nil
	end
end

return state
