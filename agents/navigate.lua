-- Re-read the owner's list after a failed lookup or focus. A transient
-- failure is not evidence that a pane closed.
local function unavailable(destination)
	local snapshot = rex.call("session.list_blocks", { session_id = destination.session_id })
	if snapshot then
		for _, block in ipairs(snapshot.blocks or {}) do
			if block.block_id == destination.block_id then
				if not block.window_id then
					return nil, "Detached. First place this pane in a tab.", "detached"
				end
				return nil, "Could not focus the pane. Refresh the agent list.", "focus"
			end
		end
		return nil, "Pane closed. Select another agent.", "closed"
	end
	return nil, "Session unavailable. Check the server connection.", "unreachable"
end

-- The invoking client comes from the binding, never from a selected row.
return function(ctx, source_window_id, target)
	if not ctx.client_id then
		return nil, "Open Agents in the Rex app and try again.", "identity"
	end
	if target.server then
		return nil, "Check the connection to the destination server.", "unreachable"
	end
	local destination = { session_id = target.session_id, block_id = target.block_id }
	local info = rex.call("session.describe_block", destination)
	if not info then
		return unavailable(destination)
	end
	if not info.block.window_id then
		return nil, "Detached. First place this pane in a tab.", "detached"
	end
	-- Rex restores minimized layers as part of focusing this exact block.
	if not rex.call("session.focus_block", destination) then
		return unavailable(destination)
	end
	-- Server focus can change while the Mac keeps showing the source tab.
	if ctx.session_id ~= target.session_id or source_window_id ~= info.block.window_id then
		local selected = rex.call("client.perform", {
			client_id = ctx.client_id,
			action = "session.select",
			args = { session_id = target.session_id, window_id = info.block.window_id },
			timeout_ms = 2000,
		})
		if not selected then
			return nil, "Selection unconfirmed. Check the Mac and its Remote Control setting.", "select"
		end
	end
	return true
end
