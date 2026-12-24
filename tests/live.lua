-- Drive the public Rex event and block callbacks in a deterministic order.
local handlers, timers, block = {}, {}, nil
local status = "working"
rex = {
	tui = { style = function() end },
	text = {},
	on = function(name, handler)
		handlers[name] = handler
	end,
	after = function(_, fn)
		table.insert(timers, fn)
	end,
	block_type = function(spec)
		block = spec
	end,
	json = {
		array = function(rows)
			return rows
		end,
	},
	call = function(method)
		if method == "session.list" then
			return { sessions = { { session_id = "work" } } }
		elseif method == "session.list_blocks" then
			return { blocks = { { block_id = "agent", creator_name = "com.superlogical.terminal" } } }
		elseif method == "com.superlogical.terminal.program_status" then
			local before = status
			if status == "working" then
				status = "done"
				handlers["terminal.program_status_changed"]({}, { type = "block_event" })
			end
			return { records = { { app = "codex", state = before } } }
		end
		return {}
	end,
}
require("agents.init")
local b = { id = "agents", cache = {} }
function b:redraw()
	local rows = block.methods.list_agents(self).rows
	assert(#rows == 1 and rows[1].state == "done", "published an obsolete snapshot")
end
local function drain()
	while #timers > 0 do
		table.remove(timers, 1)()
	end
	assert(block.methods.get_selection(b).row.state == "done")
end
block.create(b)
drain()
-- A late close after a same-ID restore must not erase the restored row.
handlers.block_closed({}, { type = "block_closed", session_id = "work", block_id = "agent" })
handlers["terminal.program_status_changed"]({}, { type = "block_event", record = { state = "idle" } })
drain()
