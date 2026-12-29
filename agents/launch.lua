local native = require("agents.native")
return function(row, original, registration, executable)
	if not native.valid(row.application, row.conversation_id) then
		return nil, "Unverified conversation ID."
	end
	if not executable and not registration then
		executable = native.executable(row.application)
	end
	if not executable then
		return nil, "Agent unavailable on the execution host. Check PATH."
	end
	-- Claude's Rex hooks need an interactive shell. Keep the same shell PID
	-- on success so the listener can confirm exit. Rex can fall back to HOME
	-- if cwd disappears, so check again in the child before starting the agent.
	local command = {
		"bash",
		"--noprofile",
		"--norc",
		"-ic",
		'cd "$1" && shift && "$@" && exec bash --noprofile --norc -i',
		"resume",
		row.cwd,
		executable,
		native.verbs[row.application][2],
		row.conversation_id,
	}
	local layout = {
		block = {
			host = registration,
			flavor = "com.superlogical.terminal.shell",
			options = {
				exit = { on_completion = false },
				login = false,
				shell = "none",
				cwd = row.cwd,
				command = command,
			},
		},
	}
	local snapshot = rex.call("session.list", {})
	if not snapshot or not snapshot.sessions then
		return nil, "Cannot verify the original Rex session."
	end
	local session_id, created
	for _, session in ipairs(snapshot.sessions) do
		if session.session_id == original then
			session_id = original
			break
		end
	end
	if session_id then
		created = rex.call("session.new_window", { session_id = session_id, focus = false, layout = layout })
	else
		local new = rex.call("session.create", { initial_windows = { { layout = layout } } })
		if new then
			session_id, created = new.session_id, new.initial_windows[1]
		end
	end
	if not created then
		return nil, "Could not open a terminal."
	end
	return { session_id = session_id, block_id = created.block_ids[1] }
end
