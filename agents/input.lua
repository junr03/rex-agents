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
