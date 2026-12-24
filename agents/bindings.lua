local endpoint = require("agents.remote")
local routes = require("agents.routes")
local navigate = require("agents.navigate")
local back = require("agents.return")

local function call(ctx, method, args)
	return rex.call("block.method", {
		session_id = ctx.session_id,
		block_id = ctx.block_id,
		method = method,
		args = args,
	})
end

-- Only a binding identifies the client that pressed Enter.
rex.bind("enter", function(ctx)
	if not ctx.block_id then
		return false
	end
	local list = rex.session.list_blocks({ session_id = ctx.session_id })
	for _, block in ipairs(list and list.blocks or {}) do
		if block.block_id == ctx.block_id and block.flavor == "com.junr03.agents" then
			local selection = call(ctx, "get_selection")
			if selection and selection.row and selection.can_jump then
				back.remember(ctx)
				local row = selection.row
				local route = routes[row.server]
				row.client_pairs = route and route.client_pairs
				row.endpoint = row.server and endpoint(row.server)
				local message, reason
				if row.server and not row.endpoint then
					message, reason = "Check the server registration and refresh.", "unreachable"
				else
					local _
					_, message, reason = navigate(ctx, block.window_id, row)
				end
				call(ctx, "notice", {
					target = { block_id = row.block_id, session_id = row.session_id, server = row.server },
					message = message,
					reason = reason,
				})
			end
			return true
		end
	end
	return false
end)

return {
	setup = function(options)
		routes = options.routes or {}
	end,
}
