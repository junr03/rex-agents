local discovery = require("agents.discovery")
discovery.configure(require("agents.settings"))
local live = require("agents.live")
local methods = require("agents.methods")
for name, method in pairs(require("agents.input")) do
	methods[name] = method
end

rex.block_type({
	name = "com.junr03.agents",
	title = "Agents",
	create = live.start,
	close = live.stop,
	draw = require("agents.render").draw,
	methods = methods,
})
