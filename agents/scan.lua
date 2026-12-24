-- Subscribe before the first read. rex do serializes event handlers, so
-- changes queued during a read trigger a fresh snapshot after it finishes.
local discovery = require("discovery")
discovery.configure(require("settings"))
local pending
local function emit()
	pending = false
	local rows = assert(discovery.snapshot(rex.args.label))
	print(rex.json.encode({ rows = rex.json.array(rows) }))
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
