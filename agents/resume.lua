local same_conversation = require("agents.conversation")
local notice = require("agents.notice")
local identity = require("agents.identity")
local pending = {}
local index = require("agents.index")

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
			finish(target, nil, true)
		elseif attempts > 1 and status and reports then
			verify(target, row, finish, attempts - 1)
		else
			finish(nil, "Could not confirm native resume. Check the new tab.")
		end
	end)
end

return function(b, row, focus)
	local key = row.application .. "/" .. row.conversation_id
	if pending[row.host_id .. key] then
		return { ok = false, message = "Already resuming." }
	end
	pending[row.host_id .. key] = true
	local reservation
	local function finish(target, message, new_tab)
		if reservation and not target then
			index.release(row, reservation)
		end
		pending[row.host_id .. key] = nil
		if target then
			return focus(target, new_tab)
		else
			notice.warn(b.cache, row, "Cannot resume", message, "retry")
			b:redraw()
			return { ok = false, message = message }
		end
	end
	if row.server or row.detached then
		return require("agents.remote_resume").resume(b, row, finish)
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
		if same_conversation(live, row) then
			return finish(live)
		end
	end
	local result = row.cwd and row.cwd:sub(1, 1) == "/" and rex.exec({ "test", "-d", row.cwd })
	if not result or result.code ~= 0 then
		return finish(nil, "Directory unavailable on " .. row.host .. ": " .. (row.cwd or "unknown"))
	end
	local entries = index.read()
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
	local failure
	reservation, failure = index.reserve(saved)
	if not reservation then
		return finish(nil, failure)
	end
	local target, message = require("agents.launch")(row, row.session_id)
	if not target then
		return finish(nil, message)
	end
	target.args = {}
	verify(target, row, finish, 80)
	return { ok = true, pending = true }
end
