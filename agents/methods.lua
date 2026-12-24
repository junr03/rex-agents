local notice = require("agents.notice")
local live = require("agents.live")
local navigate = require("agents.navigate")

local destination = {
	type = "object",
	properties = {
		server = { type = "string" },
		session_id = { type = "string" },
		block_id = { type = "string" },
	},
}

local function failure(reason, message)
	return { ok = false, reason = reason, message = message }
end

local function find(cache, args)
	if not args.session_id or not args.block_id or args.session_id == "" or args.block_id == "" then
		return nil, failure("invalid", "Supply session_id and block_id from list_agents.")
	end
	for _, row in ipairs(cache.rows or {}) do
		if row.server == args.server and row.session_id == args.session_id and row.block_id == args.block_id then
			return row
		end
	end
	return nil, failure("stale", "Destination unavailable. List agents again.")
end

local function select_row(b, args)
	local cache = b.cache
	local row, err = find(cache, args)
	if not row then
		return err
	end
	cache.selected, cache.selection_lost, cache.scroll = row, false, nil
	notice.clear(cache)
	b:redraw()
	return { ok = true, row = row }
end

local function invoking_app(caller)
	local list = rex.call("client.list", { kinds = { "app" } })
	for _, client in ipairs(list and list.clients or {}) do
		if
			caller
			and caller.client_id
			and client.client_id == caller.client_id
			and client.connection_state == "connected"
			and client.info
			and client.info.kind == "app"
		then
			return client.client_id
		end
	end
end

local function jump(b, args, caller)
	local cache = b.cache
	local row, err = find(cache, args)
	if not row then
		return err
	end
	if row ~= cache.selected then
		return failure("stale", "Selection changed. Select the destination again.")
	end
	local id = invoking_app(caller)
	if not id then
		return failure("identity", "Call jump from the connected Rex app.")
	end
	local target = { block_method = true, session_id = row.session_id, block_id = row.block_id, server = row.server }
	if row.server then
		local route = require("agents.routes")[row.server]
		if not route or not route.client_pairs then
			return failure("identity", "Remote pairing unavailable.")
		end
		target.client_pairs = route.client_pairs
		for _, host in ipairs(require("agents.discovery").servers()) do
			if host.label == row.server then
				target.endpoint = host.endpoints[1]
			end
		end
		if row.unreachable or not target.endpoint then
			return failure("unreachable", "Server unavailable.")
		end
	end
	local ok, message, reason = navigate({ client_id = id }, nil, target)
	notice.set(cache, row, message, reason)
	b:redraw()
	if not ok then
		return failure(reason, message)
	end
	return { ok = true, row = row }
end

return {
	jump = { args = destination, run = jump },
	select = { args = destination, run = select_row },
	refresh = function()
		live.refresh()
		return { scheduled = true }
	end,
	list_agents = function(b)
		return { rows = rex.json.array(b.cache.rows or {}), unreachable = b.cache.unreachable or {} }
	end,
	get_selection = function(b)
		return { row = b.cache.selected, can_jump = b.cache.selected ~= nil and notice.allowed(b.cache) }
	end,
	notice = {
		args = {
			type = "object",
			properties = {
				target = { type = "object" },
				message = { type = "string" },
				reason = { type = "string" },
			},
			required = { "target" },
		},
		run = function(b, args)
			notice.set(b.cache, args.target, args.message, args.reason)
			b:redraw()
			return {}
		end,
	},
}
