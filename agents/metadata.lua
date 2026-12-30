local same_conversation = require("agents.conversation")
local discovery = require("agents.discovery")
local index = require("agents.index")

local function enabled(id)
	local status = rex.call("server.status", {})
	return id and status and status.host_id == id and discovery.enabled()
end

local revision = 0
rex.action({
	name = "agents_metadata_revision",
	title = "Check for tag edits",
	run = function()
		return { revision = revision }
	end,
})

rex.action({
	name = "agents_history",
	title = "Read conversation metadata on this execution host",
	args = { host_id = "string" },
	run = function(_, args)
		if not enabled(args.host_id) then
			return {}
		end
		local entries = index.read()
		if not entries then
			return {}
		end
		return { history = index.visible(entries, args.host_id), revision = revision }
	end,
})

local function valid_tag(name)
	return type(name) == "string" and name:match("%S") and not name:find("%c")
end

local function valid_list(list)
	if type(list) ~= "table" then
		return false
	end
	local seen = {}
	for i, tag in pairs(list) do
		if type(i) ~= "number" or not valid_tag(tag) or seen[tag:lower()] then
			return false
		end
		seen[tag:lower()] = true
	end
	return true
end

local function edit(row, tag, batch)
	local ok, stale = index.edit_tags(row, tag, batch)
	if ok then
		revision = revision + 1
	end
	return { ok = ok, stale = stale }
end

rex.action({
	name = "agents_toggle_tag",
	title = "Edit a verified conversation on this execution host",
	args = {
		host_id = "string",
		application = "string",
		conversation_id = "string",
		tag = "string",
		batch = "string",
		parked = "boolean",
	},
	run = function(_, args)
		if not enabled(args.host_id) then
			return {}
		end
		local batch
		if args.batch then
			local ok, decoded = pcall(rex.json.decode, args.batch)
			if
				not ok
				or args.tag
				or type(decoded) ~= "table"
				or not valid_list(decoded.expected)
				or not valid_list(decoded.tags)
			then
				return {}
			end
			batch = decoded
		elseif not valid_tag(args.tag) then
			return {}
		end
		if args.parked and args.application and args.conversation_id and discovery.tracks(args.application) then
			return edit(args, args.tag, batch)
		end
		for _, row in ipairs(discovery.snapshot() or {}) do
			if row.conversation_id and same_conversation(row, args) then
				return edit(row, args.tag, batch)
			end
		end
		return {}
	end,
})

local fields = {
	host_id = "string",
	application = "string",
	conversation_id = "string",
	owner_host_id = "string",
	owner_server_id = "string",
	owner_session_id = "string",
	owner_block_id = "string",
	updated_at = "string",
}
rex.action({
	name = "agents_record_owner",
	title = "Remember the placed tab of a remote conversation",
	args = fields,
	run = function(_, args)
		for name in pairs(fields) do
			if not args[name] then
				return {}
			end
		end
		if not enabled(args.host_id) or not discovery.tracks(args.application) then
			return {}
		end
		-- Require the same observed report on the backing block. A stale
		-- notification must never redirect a later session with the same ID.
		local ok = index.update(function(rows)
			local entry = assert(rows[args.application .. "/" .. args.conversation_id])
			assert(entry.host_id == args.host_id and entry.detached and entry.updated_at == args.updated_at)
			entry.owner_host_id, entry.owner_server_id = args.owner_host_id, args.owner_server_id
			entry.owner_session_id, entry.owner_block_id = args.owner_session_id, args.owner_block_id
			return true
		end)
		if ok then
			revision = revision + 1
		end
		return { ok = ok }
	end,
})
return fields
