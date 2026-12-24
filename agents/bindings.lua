local navigate = require("agents.navigate")
local has_return, back = pcall(require, "agents.return")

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
			if selection and selection.row then
				if has_return then
					back.remember(ctx, block.window_id)
				end
				local ok, message, reason = navigate(ctx, block.window_id, selection.row)
				if not ok then
					call(ctx, "notice", { message = message, reason = reason })
				end
			end
			return true
		end
	end
	return false
end)
