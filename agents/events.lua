-- These events invalidate snapshots. Never replay a delayed status or close
-- payload over newer state, especially after Undo reuses a session ID.
return function(changed)
	for _, name in ipairs({
		"terminal.program_resume_changed",
		"terminal.program_status_changed",
		"terminal.program_status_removed",
		"terminal.pwd_changed",
		"session_view_changed",
		"session_created",
		"session_destroyed",
		"session_label_changed",
		"window_label_changed",
		"block_closed",
		"hosts_changed",
	}) do
		rex.on(name, function(ctx, event)
			changed(ctx, event, name)
		end)
	end
end
