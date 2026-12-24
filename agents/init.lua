local notice = require("agents.notice")
local discovery = require("agents.discovery")
discovery.configure(require("agents.settings"))
local live = require("agents.live")
local state = require("agents.state")

rex.block_type({
	name = "com.junr03.agents",
	title = "Agents",
	create = live.start,
	close = live.stop,
	key = function(b, event)
		local cache = b.cache
		local key = event.key
		if key == "r" then
			live.refresh()
		elseif key == "escape" or key == "esc" or event.text == "\27" then
			notice.clear(cache)
		elseif cache.rows then
			local previous = cache.selected
			state.move(cache, key)
			if previous ~= cache.selected then
				notice.clear(cache)
			end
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
