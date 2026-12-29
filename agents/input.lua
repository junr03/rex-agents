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
			local server = rex.call("server.status", {})
			if
				row.server
				or row.unreachable
				or not server
				or not server.host_id
				or row.host_id ~= server.host_id
				or not row.conversation_id
			then
				notice.set(cache, row, row.conversation_error or "Tagging unavailable on this host.", "tags")
				b:redraw()
				return {}
			end
			local name = b:input({ title = "Add or remove tag" })
			name = name and name:match("^%s*(.-)%s*$")
			if name and name ~= "" and not name:find("%c") then
				if require("agents.index").toggle_tag(row, name) then
					notice.clear(cache)
					require("agents.live").invalidate()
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
