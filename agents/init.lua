local notice = require("agents.notice")
local discovery = require("agents.discovery")
local input = require("agents.input")
local state = require("agents.state")

local function refresh(b)
	local cache = b.cache
	local generation = {}
	cache.generation = generation
	local rows, err = discovery.snapshot()
	local servers = discovery.servers()
	local snapshots = cache.snapshots or {}
	cache.snapshots = snapshots
	if not cache.notice_target then
		cache.message = err
	end
	local function publish(block)
		state.update(cache, discovery.combine(rows, servers, snapshots))
		block:redraw()
	end
	publish(b)
	for _, host in ipairs(servers) do
		discovery.remote(b, host, function(block, result)
			if cache.generation == generation then
				snapshots[host.label] = result
				publish(block)
			end
		end)
	end
end

rex.block_type({
	name = "com.junr03.agents",
	title = "Agents",
	create = function(b)
		b:after(0.01, refresh)
	end,
	key = function(b, event)
		if input.key(b, event) then
			b:after(0.01, refresh)
		end
	end,
	draw = require("agents.render").draw,
	methods = {
		list_agents = function(b)
			return { rows = rex.json.array(b.cache.rows or {}) }
		end,
		get_selection = function(b)
			return { row = b.cache.selected, can_jump = notice.allowed(b.cache) }
		end,
		notice = {
			args = {
				type = "object",
				properties = {
					target = { type = "object" },
					message = { type = "string" },
					reason = { type = "string" },
				},
				required = { "target" },
			},
			run = function(b, args)
				notice.set(b.cache, args.target, args.message, args.reason)
				b:redraw()
				return {}
			end,
		},
	},
})
