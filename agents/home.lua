-- A CLI with a different default server must never move that server's focus.
local app = assert(rex.call("client.inspect", { client_id = rex.args.client_id })).client
assert(app and app.info.kind == "app" and app.connection_state == "connected")
assert(rex.call("session.attach_all", { event_scope = "all" }))
local target = rex.args.target
if not target then
	return (require("inventory")(rex.args.client_id, nil, rex.args.last))
end

local pane = { session_id = target.session_id, block_id = target.block_id }
local block = assert(rex.call("session.describe_block", pane)).block
assert(block.flavor == "com.junr03.agents" and block.window_id == target.window_id)
assert(rex.call("session.focus_block", pane))
return { session_id = pane.session_id, window_id = block.window_id }
