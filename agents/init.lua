local notice = require("agents.notice")
local discovery = require("agents.discovery")
discovery.configure(require("agents.settings"))
local live = require("agents.live")
local input = require("agents.input")

rex.block_type({
	name = "com.junr03.agents",
	title = "Agents",
	create = live.start,
	close = live.stop,
	key = function(b, event)
		if input.key(b, event) then
			live.refresh()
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
