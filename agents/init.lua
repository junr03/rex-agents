local discovery = require("agents.discovery")

local function index(cache)
	for i, row in ipairs(cache.rows or {}) do
		if row == cache.selected then
			return i
		end
	end
end

local function refresh(b)
	local rows, err = discovery.snapshot()
	local cache = b.cache
	local selected = cache.selected
	cache.message = err
	cache.rows = rows or {}
	cache.selected = nil
	if selected then
		for _, row in ipairs(cache.rows) do
			if row.session_id == selected.session_id and row.block_id == selected.block_id then
				cache.selected = row
			end
		end
	else
		cache.selected = cache.rows[1]
	end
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
			if key == "down" or key == "j" then
				cache.selected = cache.rows[math.min(#cache.rows, (index(cache) or 0) + 1)]
			elseif key == "up" or key == "k" then
				cache.selected = cache.rows[math.max(1, (index(cache) or 2) - 1)]
			end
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
			local first = math.max(1, (index(cache) or 1) - frame.height + 1)
			for i = first, math.min(#cache.rows, first + frame.height - 1) do
				local row = cache.rows[i]
				local marker = row == cache.selected and "> " or "  "
				local path = row.session .. " > " .. row.tab
				if row.agent_session_name then
					path = path .. " > " .. row.agent_session_name
				end
				line(i - first + 1, marker .. "[" .. row.agent .. "/" .. row.host .. "] " .. path)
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
