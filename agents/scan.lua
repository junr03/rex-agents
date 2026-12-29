-- Subscribe before the first read. rex do serializes event handlers, so
-- changes queued during a read trigger a fresh snapshot after it finishes.
local discovery = require("discovery")
discovery.configure(require("settings"))
local pending
local function emit()
	pending = false
	local rows, _, host_id = discovery.snapshot(rex.args.label)
	assert(rows)
	local result = host_id and rex.call("client.action", { action = "agents_history", args = { host_id = host_id } })
	local history = result and result.result and result.result.history
	print(rex.json.encode({ rows = rows, host_id = host_id, history = history }))
	io.stdout:flush()
end

require("events")(function()
	if not pending then
		pending = true
		rex.after(0.02, emit)
	end
end)
assert(rex.call("session.attach_all", { event_scope = "all" }))
emit()
