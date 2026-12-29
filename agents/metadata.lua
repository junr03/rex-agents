local discovery = require("agents.discovery")
local index = require("agents.index")

local function enabled(id)
	local status = rex.call("server.status", {})
	return id and status and status.host_id == id and discovery.enabled()
end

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
		local history = {}
		for key, entry in pairs(entries) do
			if entry.host_id == args.host_id and discovery.tracks(entry.application) then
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
				}
			end
		end
		return { history = history }
	end,
})

rex.action({
	name = "agents_toggle_tag",
	title = "Edit a verified live conversation on this execution host",
	args = { host_id = "string", application = "string", conversation_id = "string", tag = "string" },
	run = function(_, args)
		if not enabled(args.host_id) or not args.tag or not args.tag:match("%S") or args.tag:find("%c") then
			return {}
		end
		for _, row in ipairs(discovery.snapshot() or {}) do
			if
				row.host_id == args.host_id
				and row.application == args.application
				and row.conversation_id
				and row.conversation_id == args.conversation_id
			then
				return { ok = index.toggle_tag(row, args.tag) }
			end
		end
		return {}
	end,
})
