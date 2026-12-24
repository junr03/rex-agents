local navigate = require("agents.navigate")
local target = require("agents.target")

local remote = target.server and require("agents.connection")(target)
local learned = {}

local mapped_client = require("agents.pairing")

local failures = {
	target = "Could not find the target pane in a tab. Check the session and block IDs.",
	focus = "Could not focus the destination pane.",
	select = "Server focus changed, but the client did not confirm selection. Check the Mac before retrying.",
}

local function jump(ctx, source_window_id)
	if target.server then
		local id, source, pair = mapped_client(target, ctx.client_id, remote, learned)
		local result = remote({ client_id = id })
		assert(result.selected, failures[result.error] or "Remote jump failed")
		if pair then
			learned[source] = pair
		end
		return
	end

	assert(navigate(ctx, source_window_id, target))
end

-- The block's key callback has no client ID. A Rex binding identifies the
-- invoking client and can pass through Enter for every other block.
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
			jump(ctx, block.window_id)
			return true
		end
	end
	return false
end)
