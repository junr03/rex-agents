local identity = require("agents.identity")
local index = require("agents.index")
local discovery = require("agents.discovery")
local listener = {}
local active, located, retry = {}, {}, {}

-- A client may clear both records just before exit. A clear alone (including
-- a switch in the same process) never establishes a return to the shell.
local function returned(target, row, refresh, attempts)
	rex.after(0.2, function()
		if active[target.block_id] ~= row then
			return
		end
		local process = rex.call("com.superlogical.terminal.process", target)
		local status = rex.call("com.superlogical.terminal.program_status", target)
		local reports = rex.call("com.superlogical.terminal.program_resume_records", target)
		if not process or not status or not reports or active[target.block_id] ~= row then
			return
		end
		if
			process.child
			and process.foreground
			and process.child.pid == row.shell
			and process.foreground.pid == row.shell
			and not (status.records or {})[1]
			and not (reports.records or {})[1]
		then
			active[target.block_id] = nil
			index.exited(row)
			refresh()
		elseif attempts > 1 then
			returned(target, row, refresh, attempts - 1)
		end
	end)
end

-- A registration can fail before the backing observation has committed
-- or while the route is down. Retry only this block, reading fresh records.
local function retry_owner(target, delay)
	local id = target.block_id
	if retry[id] then
		return
	end
	retry[id] = target
	rex.after(delay, function()
		if retry[id] == target then
			retry[id] = nil
			listener.observe(target, target, nil, nil, math.min(30, delay * 2))
		end
	end)
end

function listener.observe(ctx, event, name, refresh, delay)
	if not ctx.block_id or not event.session_id or not discovery.enabled() then
		return
	end
	local target = { session_id = event.session_id, block_id = ctx.block_id, args = {} }
	local reports = rex.call("com.superlogical.terminal.program_resume_records", target)
	if not reports then
		if delay then
			retry_owner(target, delay)
		end
		return
	end
	if not reports.records or not reports.records[1] then
		located[ctx.block_id], retry[ctx.block_id] = nil, nil
		local row = active[ctx.block_id]
		if name == "terminal.program_resume_changed" and event.reason == "owner_exited" and row then
			active[ctx.block_id] = nil
			index.exited(row)
		elseif row and row.shell and event.reason == "clear" and refresh then
			returned(target, row, refresh, 5)
		end
		return
	end

	local status = rex.call("com.superlogical.terminal.program_status", target)
	local root = status and status.records and status.records[1]
	if not root or root.state == "clear" or not discovery.tracks(root.effective_app or root.app) then
		return
	end
	local id = identity(root, reports)
	if not id then
		return
	end
	local server = rex.call("server.status", {})
	local result = rex.call("session.describe_block", target)
	local block = result and result.block
	if not server or not block or not server.host_id or not block.host_id then
		return
	end
	if block.host_id ~= server.host_id then
		local key = block.host_id .. "/" .. (root.effective_app or root.app) .. "/" .. id
		if block.host and block.window_id and located[ctx.block_id] ~= key then
			local reply = rex.call("client.action", {
				action = "agents_route_owner",
				args = {
					registration = block.host,
					host_id = block.host_id,
					application = root.effective_app or root.app,
					conversation_id = id,
					owner_host_id = server.host_id,
					owner_server_id = server.instance_id,
					owner_session_id = event.session_id,
					owner_block_id = ctx.block_id,
					updated_at = root.updated_at,
				},
			})
			if reply and reply.result and reply.result.ok then
				located[ctx.block_id], retry[ctx.block_id] = key, nil
			else
				retry_owner(target, delay or 0.5)
			end
		end
		return
	end
	local process = rex.call("com.superlogical.terminal.process", target)
	local row = {
		application = root.effective_app or root.app,
		conversation_id = id,
		session_id = event.session_id,
		block_id = ctx.block_id,
		host_id = server.host_id,
		server_id = server.instance_id,
		cwd = reports.records[1].cwd,
		records = status.records,
		placed = block.window_id ~= nil,
	}
	if
		process
		and process.child
		and process.foreground
		and process.foreground.pid == root.owner.pid
		and process.child.pid ~= root.owner.pid
	then
		row.shell = process.child.pid
	end
	local previous = active[ctx.block_id]
	row.pid = root.owner.pid
	row.identities = previous and previous.pid == row.pid and previous.identities or {}
	row.identities[row.application .. "/" .. id] = true
	index.observe(row)
	row.records = nil
	active[ctx.block_id] = row
end

function listener.reconcile()
	if not discovery.enabled() then
		return
	end
	local sessions = rex.call("session.list", {})
	for _, session in ipairs(sessions and sessions.sessions or {}) do
		local list = rex.call("session.list_blocks", { session_id = session.session_id })
		for _, block in ipairs(list and list.blocks or {}) do
			if block.creator_name == "com.superlogical.terminal" then
				listener.observe(block, session)
			end
		end
	end
end

return listener
