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
	methods = require("agents.methods"),
})
