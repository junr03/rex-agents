local notice = require("agents.notice")
local state = require("agents.state")

local function move(title, keys, direction)
	return {
		title = title,
		keys = keys,
		run = function(b)
			local cache = b.cache
			if not cache.help then
				local previous = cache.selected
				state.move(cache, direction)
				if previous ~= cache.selected then
					notice.clear(cache)
					b:redraw()
				end
			end
			return {}
		end,
	}
end

return {
	park_selected = {
		title = "Park selected agent",
		keys = "p",
		run = function(b)
			local cache = b.cache
			local row = cache.selected
			if cache.help then
				return { ok = false, message = "Close help first." }
			end
			local info = row
				and row.block_id
				and row.session_id
				and row.window_id
				and not row.unreachable
				and not row.server
				and rex.call("session.describe_block", {
					session_id = row.session_id,
					block_id = row.block_id,
				})
			local action = info and info.block and row.window_id and info.block.window_id == row.window_id and "jump"
				or nil
			local message
			if not row or row.unreachable then
				message = "Cannot verify the pane. Refresh the list."
			elseif cache.conversation_changed then
				message = "Conversation changed. Reselect the pane."
				action = nil
			elseif row.state == "blocked" then
				message = "Awaiting input. Review the prompt."
			elseif row.state == "working" then
				message = "Still working. Wait until it finishes."
			elseif not action then
				message = "Cannot verify the pane. Refresh the list."
			elseif row.state == "done" then
				message = "Done does not prove readiness. Check the prompt."
			else
				message = (row.conversation_error or "Cannot verify prompt ownership") .. ". Check the prompt."
			end
			notice.warn(cache, row, "Cannot park", message, action)
			b:redraw()
			return { ok = false, message = message }
		end,
	},
	select_next = move("Next agent", { "j", "down" }, "next"),
	select_previous = move("Previous agent", { "k", "up" }, "previous"),
	select_first = move("First agent", "g", "first"),
	select_last = move("Last agent", "G", "last"),
	filter = {
		title = "Filter agents",
		keys = "/",
		run = function(b)
			local cache = b.cache
			if not cache.help then
				local query = b:input({ title = "Filter" })
				if query then
					state.filter(cache, query)
					b:redraw()
				end
			end
			return {}
		end,
	},
	dismiss = {
		title = "Close help or clear filter",
		keys = "esc",
		run = function(b)
			local cache = b.cache
			if cache.help then
				cache.help = false
			elseif cache.warning then
				notice.clear(cache)
			else
				state.filter(cache, "")
				notice.clear(cache)
			end
			b:redraw()
			return {}
		end,
	},
	toggle_help = {
		title = "Toggle Agents help",
		keys = "?",
		run = function(b)
			b.cache.help = not b.cache.help
			b:redraw()
			return {}
		end,
	},
}
