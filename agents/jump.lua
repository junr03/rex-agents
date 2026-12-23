local target = require("agents.target")

-- One CLI connection runs the whole jump. Keep all configured values in
-- rex.args so none of them become executable Lua.
local remote_jump = [[
local dest = { session_id = rex.args.session_id, block_id = rex.args.block_id }
local peer = assert(rex.call("client.inspect", { client_id = rex.args.client_id }))
assert(peer.client.connection_state == "connected", "Destination client disconnected")
local info = assert(rex.call("session.describe_block", dest))
local window = assert(info.block.window_id, "Target pane is detached")
assert(rex.call("session.focus_block", dest))
assert(rex.call("client.perform", {
    client_id = rex.args.client_id,
    action = "session.select",
    args = { session_id = dest.session_id, window_id = window },
    timeout_ms = 2000,
}))
]]

local function jump(ctx, source_window_id)
	local destination = { session_id = target.session_id, block_id = target.block_id }
	if target.server then
		destination.client_id = assert(
			target.clients and target.clients[ctx.client_id],
			"No destination connection configured for this client"
		)
		local result = assert(rex.exec({
			"rex",
			"--autostart=false",
			"--timeout=5s",
			"-S",
			target.server,
			"do",
			"-s",
			target.session_id,
			"-e",
			remote_jump,
			"--args",
			rex.json.encode(destination),
		}, { timeout = 6 }))
		assert(result.ok, "Destination Rex server could not complete jump")
		return
	end

	local info = assert(rex.call("session.describe_block", destination))
	assert(info.block.window_id, "Target pane is detached")
	assert(rex.call("session.focus_block", destination))
	-- Server focus can change while the Mac keeps showing the source tab.
	if ctx.session_id ~= target.session_id or source_window_id ~= info.block.window_id then
		assert(rex.call("client.perform", {
			client_id = ctx.client_id,
			action = "session.select",
			args = { session_id = target.session_id, window_id = info.block.window_id },
			timeout_ms = 2000,
		}))
	end
end

-- The block's key callback has no client ID. A Rex binding identifies the
-- invoking client and can pass through Enter for every other block.
rex.bind("enter", function(ctx)
	if not ctx.block_id then
		return false
	end
	local list = rex.session.list_blocks({ session_id = ctx.session_id })
	if not list then
		return false
	end
	for _, block in ipairs(list.blocks) do
		if block.block_id == ctx.block_id and block.flavor == "com.junr03.agents" then
			jump(ctx, block.window_id)
			return true
		end
	end
	return false
end)
