-- Drive the public Rex event and block callbacks in a deterministic order.
local handlers, timers, block = {}, {}, nil
local status = "working"
local deadlines = {}
local tick, redraws = nil, 0
rex = {
	tui = { style = function() end },
	text = {},
	on = function(name, handler)
		handlers[name] = handler
	end,
	after = function(delay, fn)
		if delay == 2 then
			table.insert(deadlines, fn)
			return
		elseif delay == 30 then
			tick = fn
			return
		end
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
	redraws = redraws + 1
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
local before = redraws
tick()
assert(redraws == before + 1 and #timers == 0)
-- A late close after a same-ID restore must not erase the restored row.
handlers.block_closed({}, { type = "block_closed", session_id = "work", block_id = "agent" })
handlers["terminal.program_status_changed"]({}, { type = "block_event", record = { state = "idle" } })
drain()

-- An incomplete read is not confirmation of removal. Retry without an event.
for _, failed in ipairs({
	"session.list",
	"session.view",
	"session.list_blocks",
	"com.superlogical.terminal.program_status",
}) do
	local call = rex.call
	rex.call = function(method)
		if method == failed then
			return nil, "lost connection"
		end
		return call(method)
	end
	handlers["terminal.program_status_changed"]({}, { type = "block_event" })
	table.remove(timers, 1)()
	local snapshot = block.methods.list_agents(b)
	assert(snapshot.unreachable["local"] and block.methods.get_selection(b).row.unreachable, failed)
	assert(snapshot.rows[1].group == "Done" and not b.cache.message)
	assert(#deadlines == 1)
	local deadline = table.remove(deadlines)
	if failed == "session.list" then
		-- A retry cannot extend the grace period.
		table.remove(timers, 1)()
		table.remove(timers, 1)()
		assert(#deadlines == 0)
		deadline()
		assert(b.cache.rows[1].group == "Unreachable" and b.cache.message)
	end
	rex.call = call
	drain()
	deadline()
	assert(b.cache.rows[1].group == "Done" and not b.cache.message)
	assert(not block.methods.get_selection(b).row.unreachable)
end

local selected = block.methods.get_selection(b).row
block.methods.notice(b, { target = selected, reason = "closed", message = "Pane closed." })
drain()
assert(block.methods.get_selection(b).row == selected and block.methods.get_selection(b).can_jump)
