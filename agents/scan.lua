-- Subscribe before the first read. rex do serializes event handlers, so
-- changes queued during a read trigger a fresh snapshot after it finishes.
local discovery = require("discovery")
discovery.configure(require("settings"))
local pending, revision
local function emit()
	pending = false
	local rows, _, host_id = discovery.snapshot(rex.args.label)
	assert(rows)
	local result = host_id and rex.call("client.action", { action = "agents_history", args = { host_id = host_id } })
	revision = result and result.result and result.result.revision
	local history = result and result.result and result.result.history
	print(rex.json.encode({ rows = rows, host_id = host_id, history = history }))
	io.stdout:flush()
end

local settled
require("events")(function(_, event, name)
	-- The listener may confirm a shell return after the last terminal
	-- event. Reread once after its bounded checks, even on a quiet host.
	if name == "terminal.program_resume_changed" and (event.reason == "clear" or event.reason == "owner_exited") then
		local token = {}
		settled = token
		rex.after(1.25, function()
			if settled == token then
				emit()
			end
		end)
	end
	if not pending then
		pending = true
		rex.after(0.02, emit)
	end
end)
assert(rex.call("session.attach_all", { event_scope = "all" }))
emit()

-- Rex does not emit terminal events for a tag edit. Only an active scan
-- checks the execution host revision, and only a change needs a snapshot.
local function watch_tags()
	rex.after(1, function()
		if revision then
			local reply = rex.call("client.action", { action = "agents_metadata_revision", args = {} })
			if reply and reply.result and reply.result.revision ~= revision then
				emit()
			end
		end
		watch_tags()
	end)
end
watch_tags()
