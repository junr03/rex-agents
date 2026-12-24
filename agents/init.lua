local discovery = require("agents.discovery")
local state = require("agents.state")

local function refresh(b)
	local rows, err = discovery.snapshot()
	b.cache.message = err
	state.update(b.cache, rows or {})
	b:redraw()
end

rex.block_type({
	name = "com.junr03.agents",
	title = "Agents",
	create = function(b)
		b:after(0.01, refresh)
	end,
	key = function(b, event)
		local cache = b.cache
		local key = event.key
		if key == "r" then
			b:after(0.01, refresh)
		elseif key == "escape" then
			cache.message, cache.reason = nil, nil
		elseif cache.rows then
			state.move(cache, key)
		end
	end,
	draw = function(b, frame)
		local cache = b.cache
		local function line(y, text)
			frame:print(1, y, rex.text.truncate(text, frame.width))
		end
		if not cache.rows then
			line(1, "Loading agents…")
		elseif #cache.rows == 0 then
			line(1, "No reporting agents")
		else
			local lines, group, selected = {}, nil, 1
			for _, row in ipairs(cache.rows) do
				if row.group ~= group then
					group = row.group
					table.insert(lines, group)
				end
				if row == cache.selected then
					selected = #lines + 1
				end
				local marker = row == cache.selected and "> " or "  "
				local path = row.session .. " > " .. row.tab
				if row.agent_session_name then
					path = path .. " > " .. row.agent_session_name
				end
				if row.children > 0 then
					path = path .. string.format(" (%d %s)", row.children, row.children == 1 and "child" or "children")
				end
				table.insert(lines, marker .. "[" .. row.agent .. "/" .. row.host .. "] " .. path)
			end
			local first = math.max(1, selected - frame.height + 1)
			for i = first, math.min(#lines, first + frame.height - 1) do
				line(i - first + 1, lines[i])
			end
		end
		if cache.message then
			line(frame.height, cache.message)
		end
	end,
	methods = {
		list_agents = function(b)
			return { rows = rex.json.array(b.cache.rows or {}) }
		end,
		get_selection = function(b)
			return { row = b.cache.selected }
		end,
		notice = function(b, args)
			b.cache.message, b.cache.reason = args.message, args.reason
			b:redraw()
			return {}
		end,
	},
})
