local connect = require("agents.connection")
local mapped_client = require("agents.pairing")
local connections = {}

local function route(target, client_id)
	local server = target.endpoint or target.server
	local connection = target.connection or connections[server]
	if not connection or connection.session_id ~= target.session_id then
		connection = { remote = connect(target), session_id = target.session_id, learned = {} }
		connections[server] = connection
	end
	local remote = connection.remote
	local apps = rex.call("client.list", { kinds = { "app" } })
	if not apps then
		return nil, "Cannot list connected apps.", "identity"
	end
	local peers = remote({ list = true })
	if peers.error then
		return nil, "Server unavailable.", "unreachable"
	end
	local ok, id, source, pair = pcall(mapped_client, target, client_id, apps, peers, connection.learned)
	if not ok then
		local reason = tostring(id):match(":%d+: (.*)") or "Cannot identify the invoking Mac."
		local hint = (target.client_pairs or target.clients) and " Check your Rex app pairing."
			or " Check app connections."
		return nil, reason .. "." .. hint, "identity"
	end
	local function call(method, args)
		local result = remote({ method = method, args = args })
		return result.reply, result.error
	end
	return call, id, function()
		if pair then
			connection.learned[source] = pair
		end
	end
end

-- Re-read the owner's list after a failed lookup or focus and after waiting
-- for client selection. A transient failure is not evidence of a close.
local function verify(call, destination, expected_window)
	local snapshot = call("session.list_blocks", { session_id = destination.session_id })
	if not snapshot or not snapshot.blocks then
		return nil, "Session unavailable. Check the server connection.", "unreachable"
	end
	for _, block in ipairs(snapshot.blocks) do
		if block.block_id == destination.block_id then
			if not block.window_id then
				return nil, "Detached. First place this pane in a tab.", "detached"
			end
			if block.window_id ~= expected_window then
				return nil, "Could not focus the pane. Refresh the agent list.", "focus"
			end
			return true
		end
	end
	return nil, "Pane closed. Select another agent.", "closed"
end

local function jump(ctx, source_window_id, target)
	if target.unreachable then
		return nil, "Server offline. Wait for reconnection or press r to refresh.", "unreachable"
	end
	local call, id, remember = rex.call, ctx.client_id
	if not id or id == "" then
		return nil, "Open Agents in the Rex app and try again.", "identity"
	end
	if target.server then
		call, id, remember = route(target, id)
		if not call then
			return nil, id, remember
		end
	end
	local destination = { session_id = target.session_id, block_id = target.block_id }
	local info = call("session.describe_block", destination)
	if not info or not info.block.window_id then
		return verify(call, destination)
	end
	-- Rex restores minimized layers as part of focusing this exact block.
	if not call("session.focus_block", destination) then
		return verify(call, destination)
	end
	local window = info.block.window_id
	if target.server or ctx.session_id ~= target.session_id or source_window_id ~= window then
		local selected, err = call("client.perform", {
			client_id = id,
			action = "session.select",
			args = { session_id = target.session_id, window_id = window },
			timeout_ms = 2000,
		})
		local ok, message, reason = verify(call, destination, window)
		if not ok then
			return nil, message, reason
		end
		if not selected then
			if tostring(err):lower():find("remote control", 1, true) then
				return nil, "Mac refused selection. Check Remote Control in Rex.", "permission"
			end
			return nil, "Selection unconfirmed. Check the Mac and its Remote Control setting.", "select"
		end
	end
	if remember then
		remember()
	end
	return true
end

return function(ctx, source_window_id, target)
	-- A block method can yield in rex.call only outside pcall.
	if target.block_method then
		if not target.server then
			return jump(ctx, source_window_id, target)
		end
		-- Plugin jobs belong to the block. Release this one after a single jump.
		local remote, close = connect(target)
		target.connection = { remote = remote, session_id = target.session_id, learned = {} }
		local result, message, reason = jump(ctx, source_window_id, target)
		close()
		return result, message, reason
	end
	local ok, result, message, reason = pcall(jump, ctx, source_window_id, target)
	if not ok then
		return nil, "Connection lost. Check the destination before retrying.", "unreachable"
	end
	return result, message, reason
end
