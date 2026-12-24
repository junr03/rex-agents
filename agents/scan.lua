-- Runs in a short-lived rex do process on the hosting machine. The CLI
-- stream must attach before it can read layouts or terminal methods.
local discovery = require("discovery")
discovery.configure(require("settings"))
assert(rex.call("session.attach_all", { event_scope = "all" }))
local rows = assert(discovery.snapshot(rex.args.label))
return { rows = rex.json.array(rows) }
