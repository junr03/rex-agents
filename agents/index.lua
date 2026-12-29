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
		entry.parked = nil
		entry.updated_at = row.records[1].updated_at
		return true
	end)
end

function index.exited(row)
	return index.update(function(rows)
		local entry = rows[row.application .. "/" .. row.conversation_id]
		if entry and entry.block_id == row.block_id and entry.server_id == row.server_id then
			entry.parked = true
			return true
		end
	end)
end

function index.toggle_tag(row, name)
	return index.update(function(rows)
		local entry = assert(rows[row.application .. "/" .. row.conversation_id])
		assert(entry.host_id == row.host_id)
		assert(entry.application == row.application and entry.conversation_id == row.conversation_id)
		assert(not row.parked or (entry.parked and not entry.archived))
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
end

return index
