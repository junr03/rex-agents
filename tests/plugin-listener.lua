-- Loaded by the disposable Agents plugin, outside the block's create callback.
rex.on("terminal.program_resume_changed", function(ctx, event)
	if event.reason ~= "report" then
		return
	end
	local result = rex.call("com.superlogical.terminal.program_resume_records", {
		session_id = event.session_id,
		block_id = ctx.block_id,
		args = {},
	})
	for _, record in ipairs(result and result.records or {}) do
		local argv = record.command or {}
		if argv[3] == "fixture" and argv[4] == "one" then
			-- Only send the fixture identifier, never command arguments.
			rex.call("client.action", { action = "probe_seen", args = { id = argv[4] } })
		end
	end
end)
