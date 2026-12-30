local same_conversation = require("agents.conversation")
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
	cache.conversation_changed = nil
	notice.clear(cache)
	b:redraw()
	return { ok = true, row = row }
end

local function invoking_app(caller)
	if not caller or not caller.client_id then
		return
	end
	local result = rex.call("client.inspect", { client_id = caller.client_id })
	local app = result and result.client
	if app and app.connection_state == "connected" and app.info and app.info.kind == "app" then
		return caller.client_id
	end
end

-- A native key supplies the caller but not the source tab. Skip session.select
-- only when the destination session also contains this block in the same tab.
local function source_window(b, session_id)
	local list = rex.call("session.list_blocks", { session_id = session_id })
	for _, block in ipairs(list and list.blocks or {}) do
		if block.block_id == b.id then
			return block.window_id
		end
	end
end

local function remote_jump(row, id, new_tab)
	local response = rex.call("client.action", {
		action = "agents_remote_jump",
		args = {
			client_id = id,
			new_tab = new_tab,
			server = row.server,
			server_id = row.server_id,
			session_id = row.session_id,
			block_id = row.block_id,
		},
	})
	local result = response and response.result
	if not result then
		return nil, "Connection lost. Check the destination before retrying.", "unreachable"
	end
	return result.ok, result.message, result.reason
end

-- The backing block can appear and disappear before the placed tab
-- reaches this client. Recover only the same conversation, in this filter.
local function follow_resume(cache, row, target)
	local previous = cache.selected or cache.selection_lost
	if not previous or not same_conversation(previous, row) or previous.window_id then
		return
	end
	for _, candidate in ipairs(cache.rows or {}) do
		if
			not candidate.parked
			and same_conversation(candidate, row)
			and candidate.session_id == target.session_id
			and candidate.block_id == target.block_id
		then
			cache.selected, cache.selection_lost = candidate, nil
			return
		end
	end
end

local function jump(b, row, caller, interactive)
	local cache = b.cache
	local id = invoking_app(caller)
	if not id then
		return failure("identity", "Call jump from the connected Rex app.")
	end
	local ctx = { client_id = id }
	local window
	if interactive and not row.server then
		window = source_window(b, row.session_id)
		ctx.session_id = window and row.session_id
	end
	if not same(cache.selected, row, true) or (interactive and not notice.allowed(cache)) then
		return failure("stale", "Selection changed. Select the destination again.")
	end
	if row.parked then
		return require("agents.resume")(b, row, function(target, new_tab)
			last_jump[id] = { block_id = b.id, at = rex.time.now() }
			local ok, message, reason
			if target.server then
				ok, message, reason = remote_jump(target, id, new_tab)
			else
				ok, message, reason = navigate(ctx, window, target, new_tab)
			end
			follow_resume(cache, row, target)
			notice.set(cache, target, message, reason)
			b:redraw()
			return { ok = ok, message = message }
		end)
	end
	local ok, message, reason
	if cache.selected.unreachable then
		message, reason = "Server offline. Wait for reconnection or press r to refresh.", "unreachable"
	elseif row.server then
		ok, message, reason = remote_jump(row, id)
	else
		ok, message, reason = navigate(ctx, window, row)
	end
	if interactive or ok then
		last_jump[id] = { block_id = b.id, at = rex.time.now() }
	end
	notice.set(cache, row, message, reason)
	b:redraw()
	if not ok then
		return failure(reason, message)
	end
	return { ok = true, row = row }
end

return {
	-- Return runs in a separate configuration environment.
	last_jump = {
		args = { type = "object", properties = { client_id = { type = "string" } } },
		run = function(_, args)
			return { last = last_jump[args.client_id] }
		end,
	},
	jump = {
		args = destination,
		run = function(b, args, caller)
			local row, err = find(b.cache, args)
			if not row then
				return err
			end
			if row ~= b.cache.selected then
				return failure("stale", "Selection changed. Select the destination again.")
			end
			return jump(b, row, caller, false)
		end,
	},
	jump_selected = {
		title = "Jump to selected agent",
		keys = "enter",
		run = function(b, _, caller)
			if b.cache.checklist then
				return require("agents.tags").finish(b)
			end
			if not b.cache.selected or not notice.allowed(b.cache) then
				return failure("stale", "Select an available agent first.")
			end
			return jump(b, b.cache.selected, caller, true)
		end,
	},
	select = { args = destination, run = select_row },
	refresh = {
		title = "Refresh agents",
		keys = "r",
		run = function()
			live.refresh()
			return { scheduled = true }
		end,
	},
	list_conversations = function()
		local rows = {}
		local index = require("agents.index")
		local status = rex.call("server.status", {})
		for _, row in pairs(index.visible(index.read() or {}, status and status.host_id)) do
			table.insert(rows, row)
		end
		return { rows = rex.json.array(rows) }
	end,
	list_agents = function(b)
		return { rows = rex.json.array(b.cache.rows or {}), unreachable = b.cache.unreachable or {} }
	end,
	get_selection = function(b)
		return {
			row = b.cache.selected,
			can_resume = b.cache.selected ~= nil and b.cache.selected.parked == true and notice.allowed(b.cache),
			can_jump = b.cache.selected ~= nil and not b.cache.selected.parked and notice.allowed(b.cache),
		}
	end,
}
