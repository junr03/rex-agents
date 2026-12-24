local notice = require("agents.notice")
local state = require("agents.state")
local input = {}

function input.key(b, event)
	local cache = b.cache
	local key = event.key
	local text = event.text or ""
	if key == "escape" or key == "esc" or text == "\27" then
		cache.help, cache.filtering, cache.scroll = false, false, nil
		state.filter(cache, "")
		notice.clear(cache)
	elseif cache.filtering and key ~= "up" and key ~= "down" then
		if key == "backspace" then
			-- Rex embeds Lua without the utf8 library. Remove one complete code point.
			state.filter(cache, cache.filter:gsub("[^\128-\191][\128-\191]*$", ""))
		elseif text ~= "" and not text:find("%c") then
			state.filter(cache, cache.filter .. text)
		end
	elseif text == "?" or key == "?" then
		cache.help = not cache.help
	elseif not cache.help then
		if key == "/" or text == "/" then
			cache.filtering, cache.scroll = true, nil
			state.filter(cache, cache.filter or "")
		elseif key == "r" then
			return true
		else
			local previous = cache.selected
			state.move(cache, text == "G" and "G" or key)
			if previous ~= cache.selected then
				cache.scroll = nil
				notice.clear(cache)
			end
		end
	end
end

return input
