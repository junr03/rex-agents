local notice = require("agents.notice")
local identity = require("agents.identity")
local pending = {}

local function verify(target, row, finish, attempts)
	rex.after(0.15, function()
		local process = rex.call("com.superlogical.terminal.process", target)
		if process and process.last_exit then
			return finish(nil, row.agent .. " exited before confirming resume. Check the new tab.")
		end
		local status = rex.call("com.superlogical.terminal.program_status", target)
		local reports = rex.call("com.superlogical.terminal.program_resume_records", target)
		local root = status and status.records and status.records[1]
		if
			root
			and (root.effective_app or root.app) == row.application
			and identity(root, reports) == row.conversation_id
		then
			finish(target)
		elseif attempts > 1 and status and reports then
			verify(target, row, finish, attempts - 1)
		else
			finish(nil, "Could not confirm native resume. Check the new tab.")
		end
	end)
end

return function(b, row, focus)
	local key = row.application .. "/" .. row.conversation_id
	if pending[key] then
		return { ok = false, message = "Already resuming." }
	end
	pending[key] = true
	local function finish(target, message)
		pending[key] = nil
		if target then
			return focus(target)
		else
			notice.warn(b.cache, row, "Cannot resume", message, "retry")
			b:redraw()
			return { ok = false, message = message }
		end
	end
	local server = rex.call("server.status", {})
	if not server or not server.host_id or server.host_id ~= row.host_id or row.server or row.unreachable then
		return finish(nil, "Cannot verify execution host.")
	end
	local current = require("agents.discovery").snapshot()
	if not current then
		return finish(nil, "Could not verify live conversations.")
	end
	for _, live in ipairs(current) do
		if
			live.host_id == row.host_id
			and live.application == row.application
			and live.conversation_id == row.conversation_id
		then
			return finish(live)
		end
	end
	local result = row.cwd and row.cwd:sub(1, 1) == "/" and rex.exec({ "test", "-d", row.cwd })
	if not result or result.code ~= 0 then
		return finish(nil, "Directory unavailable on " .. row.host .. ": " .. (row.cwd or "unknown"))
	end
	local codex = row.application == "codex"
	if
		(not codex and row.application ~= "claude-code")
		or not row.conversation_id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")
	then
		return finish(nil, "Unverified conversation ID.")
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
		codex and "codex" or "claude",
		codex and "resume" or "--resume",
		row.conversation_id,
	}
	local layout = {
		block = {
			flavor = "com.superlogical.terminal.shell",
			options = { exit = { on_completion = false }, shell = "none", cwd = row.cwd, command = command },
		},
	}
	local snapshot = rex.call("session.list", {})
	if not snapshot or not snapshot.sessions then
		return finish(nil, "Cannot verify the original Rex session.")
	end
	local session_id, created
	for _, session in ipairs(snapshot.sessions) do
		if session.session_id == row.session_id then
			session_id = row.session_id
			break
		end
	end
	local entries = require("agents.index").read()
	local saved = entries and entries[key]
	if
		not saved
		or not saved.parked
		or saved.archived
		or saved.host_id ~= row.host_id
		or saved.session_id ~= row.session_id
		or saved.cwd ~= row.cwd
		or not require("agents.destination")(b.cache.selected, row)
	then
		return finish(nil, "Conversation changed. Refresh and try again.")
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
		return finish(nil, "Could not open a terminal.")
	end
	verify({ session_id = session_id, block_id = created.block_ids[1], args = {} }, row, finish, 80)
	return { ok = true, pending = true }
end
