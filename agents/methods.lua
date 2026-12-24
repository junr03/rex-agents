local same = require("agents.destination")
local notice = require("agents.notice")
local live = require("agents.live")
local navigate = require("agents.navigate")

local last_jump = {}

local destination = {
	type = "object",
	properties = {
		server = { type = "string" },
		server_id = { type = "string" },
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
		if same(row, args, true) then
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
	cache.selected, cache.selection_lost = row, false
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
	if row.unreachable then
		return failure("unreachable", "Server unavailable.")
	end
	local target = { block_method = true, session_id = row.session_id, block_id = row.block_id, server = row.server }
	if row.server then
		local route = require("agents.routes")[row.server]
		if not route or not route.client_pairs then
			return failure("identity", "Remote pairing unavailable.")
		end
		target.client_pairs = route.client_pairs
		target.endpoint = live.endpoint(row.server)
		if not target.endpoint then
			return failure("unreachable", "Server unavailable.")
		end
	end
	local ok, message, reason = navigate({ client_id = id }, nil, target)
	notice.set(cache, row, message, reason)
	b:redraw()
	if not ok then
		return failure(reason, message)
	end
	last_jump[id] = { block_id = b.id, at = rex.time.now() }
	return { ok = true, row = row }
end

return {
	-- The config and block run in separate Lua environments. Only a
	-- successful jump above can write this plugin-wide preference.
	last_jump = {
		args = { type = "object", properties = { client_id = { type = "string" } } },
		run = function(_, args)
			return { last = last_jump[args.client_id] }
		end,
	},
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
	notice = function(b)
		-- Enter holds the configuration lock until this method returns.
		rex.after(0.01, function()
			local response = rex.call("client.action", {
				action = "agents_navigation_result",
				args = { block_id = b.id },
			})
			local result = response and response.result
			if result and result.target then
				notice.set(b.cache, result.target, result.message, result.reason)
				b:redraw()
			end
		end)
		return {}
	end,
}
