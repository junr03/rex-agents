-- Run only against the disposable server in parked.py. Never log command arguments.
local function emit(value)
	print(value)
	io.stdout:flush()
end

rex.on("terminal.program_resume_changed", function(ctx, event)
	if event.reason == "report" then
		local reply = assert(rex.call("com.superlogical.terminal.program_resume_records", {
			session_id = event.session_id,
			block_id = ctx.block_id,
			args = {},
		}))
		local command = reply.records[1].command
		if command[3] == "fixture" and (command[4] == "one" or command[4] == "two") then
			emit("report " .. command[4])
		end
	elseif event.reason == "clear" or event.reason == "owner_exited" then
		emit(event.reason)
		if event.reason == "owner_exited" then
			rex.stop()
		end
	end
end)
assert(rex.call("session.attach_all", { event_scope = "all" }))
emit("ready")
