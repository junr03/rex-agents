local target = require("agents.target")

-- A key binding has no list of other servers. Let Rex resolve the explicit
-- destination using the hosting account's normal connection settings.
local function call(method, args)
	if not target.server then
		local result, err = rex.call(method, args)
		if err then
			error(err)
		end
		return result
	end
	local result = assert(rex.exec({
		"rex",
		"--autostart=false",
		"--timeout=3s",
		"-S",
		target.server,
		"api",
		"call",
		method,
		"-",
	}, { stdin = rex.json.encode(args), timeout = 3 }))
	if not result.ok then
		error("Destination Rex server could not complete " .. method)
	end
	return rex.json.decode(result.stdout)
end

local function jump(ctx, source_window_id)
	local client = ctx.client_id
	if target.server then
		client =
			assert(target.clients and target.clients[client], "No destination connection configured for this client")
		-- Don't change shared focus for a stale connection mapping.
		local peer = call("client.inspect", { client_id = client }).client
		assert(peer.connection_state == "connected", "Destination client disconnected")
	end
	local destination = { session_id = target.session_id, block_id = target.block_id }
	local info = call("session.describe_block", destination)
	assert(info.block.window_id, "Target pane is detached")
	call("session.focus_block", destination)
	-- Server focus can change while the Mac keeps showing the source tab.
	if target.server or ctx.session_id ~= target.session_id or source_window_id ~= info.block.window_id then
		call("client.perform", {
			client_id = client,
			action = "session.select",
			args = { session_id = target.session_id, window_id = info.block.window_id },
			timeout_ms = 2000,
		})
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
