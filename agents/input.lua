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
			elseif row.conversation_id then
				message = "Cannot verify prompt ownership. Quit manually after checking the prompt."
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
	edit_tag = {
		title = "Edit conversation tag",
		keys = "t",
		run = function(b)
			local cache = b.cache
			local row = cache.selected
			if not row or cache.help then
				return {}
			end
			local live = require("agents.live")
			if not live.can_tag(row) then
				notice.set(cache, row, row.conversation_error or "Tagging unavailable on this host.", "tags")
				b:redraw()
				return {}
			end
			-- Freeze the numbers while the editor is open, even if another host reconnects.
			local names = live.suggestions()
			cache.suggestions = names
			b:redraw()
			local name = b:input({ title = "Add or remove tag" })
			cache.suggestions = nil
			b:redraw()
			name = name and name:match("^%s*(.-)%s*$")
			if name and name:match("^#%d+$") then
				name = names[tonumber(name:sub(2))]
			elseif name then
				name = name:gsub("^#(#+%d+)$", "%1")
			end
			if name and name ~= "" and not name:find("%c") then
				local current = cache.selected
				if
					require("agents.destination")(current, row)
					and current.application == row.application
					and current.conversation_id == row.conversation_id
					and current.host_id == row.host_id
					and live.toggle_tag(current, name)
				then
					notice.clear(cache)
				else
					notice.set(cache, row, "Could not save tag. Check storage and retry.", "tags")
					b:redraw()
				end
			end
			return {}
		end,
	},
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
	toggle_parked = {
		title = "Toggle Parked",
		keys = "o",
		run = function(b)
			local cache = b.cache
			if not cache.help and (cache.filter or "") == "" then
				cache.show_parked = not cache.show_parked
				state.filter(cache, "")
				notice.clear(cache)
				b:redraw()
			end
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
