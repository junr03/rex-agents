local identity = require("agents.identity")
local index = require("agents.index")
local discovery = require("agents.discovery")
local listener = {}

function listener.observe(ctx, event)
	if not ctx.block_id or not event.session_id or not discovery.enabled() then
		return
	end
	local target = { session_id = event.session_id, block_id = ctx.block_id, args = {} }
	local reports = rex.call("com.superlogical.terminal.program_resume_records", target)
	if not reports or not reports.records or not reports.records[1] then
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
	if not server or not block or not server.host_id or block.host_id ~= server.host_id then
		return
	end
	index.observe({
		application = root.effective_app or root.app,
		conversation_id = id,
		session_id = event.session_id,
		block_id = ctx.block_id,
		host_id = server.host_id,
		server_id = server.instance_id,
		cwd = reports.records[1].cwd,
		records = status.records,
	})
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
