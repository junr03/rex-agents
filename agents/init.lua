local discovery = require("agents.discovery")
discovery.configure(require("agents.settings"))
local incompatible = require("agents.compatibility")
local live = require("agents.live")
local methods = require("agents.methods")
for name, method in pairs(require("agents.input")) do
	methods[name] = method
end

rex.block_type({
	name = "com.junr03.agents",
	title = "Agents",
	create = function(b)
		local info = rex.call("server.version")
		b.cache.incompatible = incompatible(info and info.rex_version)
		live.start(b)
	end,
	close = live.stop,
	draw = require("agents.render").draw,
	methods = methods,
})
