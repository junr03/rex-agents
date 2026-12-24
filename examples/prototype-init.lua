-- Proof of concept only. Configure the target before loading this snippet.
rex.plugin({ name = "com.junr03.agents", module = "agents" })

local navigate = require("agents.navigate")
local target = require("agents.target")

-- Keep the original configuration binding only in this routing experiment.
-- The installed block gets the invoking client from its native method.
rex.bind("enter", function(ctx)
	if not ctx.block_id then
		return false
	end
	local list = rex.session.list_blocks({ session_id = ctx.session_id })
	if not list then
		return false
	end
	for _, block in ipairs(list.blocks) do
		if block.block_id == ctx.block_id and block.flavor == "com.junr03.agents" then
			assert(navigate(ctx, block.window_id, target))
			return true
		end
	end
	return false
end)
