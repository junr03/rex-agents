local index = {}
local dir = os.getenv("HOME") .. "/.rex-agents"
local path = dir .. "/conversations.json"

function index.read()
	local file, message = io.open(path, "r")
	if not file then
		if message and message:lower():find("no such file", 1, true) then
			return {}
		end
		return nil
	end
	local data = file:read("*a")
	file:close()
	local ok, rows = pcall(rex.json.decode, data)
	if ok and type(rows) == "table" then
		return rows
	end
end

local function write(change)
	local rows = assert(index.read())
	if not change(rows) then
		return
	end
	local data = rex.json.encode(rows)
	local file = assert(io.open(path .. ".tmp", "w"))
	local written = file:write(data)
	assert(file:close() and written)
	assert(os.rename(path .. ".tmp", path))
end

function index.update(change)
	local lock = dir .. "/lock"
	local result = rex.exec({ "mkdir", "-p", "-m", "700", dir })
	if not result or result.code ~= 0 then
		return false
	end
	-- Rex can interleave block actions and observations at rex.exec calls.
	-- Re-read under the lock so concurrent edits merge with the latest entry.
	for attempt = 1, 12 do
		result = rex.exec({ "mkdir", lock })
		if result and result.code == 0 then
			local ok = pcall(write, change)
			rex.exec({ "rmdir", lock })
			return ok
		end
		if attempt < 12 then
			rex.exec({ "sleep", "0.02" })
		end
	end
	return false
end

function index.observe(row)
	return index.update(function(rows)
		local key = row.application .. "/" .. row.conversation_id
		local entry = rows[key] or {}
		rows[key] = entry
		if entry.block_id ~= row.block_id or row.placed then
			entry.owner_host_id, entry.owner_server_id = nil, nil
			entry.owner_session_id, entry.owner_block_id = nil, nil
		end
		entry.detached = not row.placed or nil
		for _, name in ipairs({
			"application",
			"conversation_id",
			"session_id",
			"block_id",
			"host_id",
			"server_id",
			"cwd",
		}) do
			entry[name] = row[name]
		end
		entry.parked, entry.reservation = nil, nil
		entry.updated_at = row.records[1].updated_at
		return true
	end)
end

function index.exited(row)
	return index.update(function(rows)
		local changed = false
		for key in pairs(row.identities) do
			local entry = rows[key]
			if entry and entry.block_id == row.block_id and entry.server_id == row.server_id then
				entry.parked = true
				changed = true
			end
		end
		return changed
	end)
end

function index.edit_tags(row, name, batch)
	local stale = false
	local ok = index.update(function(rows)
		local entry = assert(rows[row.application .. "/" .. row.conversation_id])
		assert(entry.host_id == row.host_id)
		assert(entry.application == row.application and entry.conversation_id == row.conversation_id)
		assert(not row.parked or (entry.parked and not entry.archived))
		if batch then
			-- Compare under the same lock as the write. Never partially apply
			-- a checklist or overwrite edits made while it was open.
			local current = entry.tags or {}
			stale = #current ~= #batch.expected
			for i, tag in ipairs(current) do
				stale = stale or tag ~= batch.expected[i]
			end
			if stale then
				return false
			end
			entry.tags = #batch.tags > 0 and batch.tags or nil
			return true
		end
		entry.tags = entry.tags or {}
		for i, tag in ipairs(entry.tags) do
			if tag:lower() == name:lower() then
				table.remove(entry.tags, i)
				if #entry.tags == 0 then
					entry.tags = nil
				end
				return true
			end
		end
		table.insert(entry.tags, name)
		return true
	end)
	return ok and not stale, stale
end

-- The local plugin and remote owner actions use the same execution-host
-- lock. A verified observation consumes the reservation. A lost client
-- cannot hold a conversation forever if it disappears during launch.
function index.reserve(row)
	local token
	local ok = index.update(function(rows)
		local entry = assert(rows[row.application .. "/" .. row.conversation_id])
		assert(entry.parked and not entry.archived and entry.host_id == row.host_id)
		assert(entry.session_id == row.session_id and entry.updated_at == row.updated_at and entry.cwd == row.cwd)
		assert(entry.owner_host_id == row.owner_host_id and entry.owner_session_id == row.owner_session_id)
		if entry.reservation and entry.reservation.expires > os.time() then
			return false
		end
		token = tostring(rex.time.now())
		entry.reservation = { token = token, expires = os.time() + 30 }
		return true
	end)
	if ok then
		return token, "Already resuming. Check the new tab."
	end
	return nil, "Cannot reserve the conversation. Refresh and try again."
end

function index.release(row, token)
	return index.update(function(rows)
		local entry = rows[row.application .. "/" .. row.conversation_id]
		if entry and entry.host_id == row.host_id and entry.reservation and entry.reservation.token == token then
			entry.reservation = nil
			return true
		end
	end)
end

function index.visible(entries, host_id)
	local discovery = require("agents.discovery")
	if not host_id or not discovery.enabled() then
		return {}
	end
	local history = {}
	for key, entry in pairs(entries) do
		if entry.host_id == host_id and discovery.tracks(entry.application) then
			history[key] = {
				application = entry.application,
				conversation_id = entry.conversation_id,
				host_id = entry.host_id,
				server_id = entry.server_id,
				session_id = entry.session_id,
				block_id = entry.block_id,
				tags = entry.tags,
				parked = entry.parked,
				archived = entry.archived,
				updated_at = entry.updated_at,
				cwd = entry.cwd,
				detached = entry.detached,
				owner_host_id = entry.owner_host_id,
				owner_server_id = entry.owner_server_id,
				owner_session_id = entry.owner_session_id,
				owner_block_id = entry.owner_block_id,
			}
		end
	end
	return history
end

return index
