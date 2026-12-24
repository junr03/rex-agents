-- Existing installations load this module from init.lua.
require("agents.remote")

return {
	setup = function(options)
		assert(not options.routes, "Move Agents jump routes to agents/routes.lua before upgrading.")
	end,
}
