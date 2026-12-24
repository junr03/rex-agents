local notice = require("agents.notice")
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
	if not cache.notice_target then
		cache.message = err
	end
	cache.rows = rows or {}
	cache.selected = nil
	if selected then
		for _, row in ipairs(cache.rows) do
			if
				row.server == selected.server
				and row.session_id == selected.session_id
				and row.block_id == selected.block_id
			then
				cache.selected = row
			end
		end
	elseif not cache.rows_initialized then
		cache.selected = cache.rows[1]
	end
	cache.rows_initialized = #cache.rows > 0 or cache.rows_initialized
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
		elseif key == "escape" or key == "esc" or event.text == "\27" then
			notice.clear(cache)
		elseif cache.rows then
			local previous = cache.selected
			if key == "down" or key == "j" then
				cache.selected = cache.rows[math.min(#cache.rows, (index(cache) or 0) + 1)]
			elseif key == "up" or key == "k" then
				cache.selected = cache.rows[math.max(1, (index(cache) or 2) - 1)]
			end
			if previous ~= cache.selected then
				notice.clear(cache)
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
			local height = frame.height - (cache.message and 1 or 0)
			local first = math.max(1, (index(cache) or 1) - height + 1)
			for i = first, math.min(#cache.rows, first + height - 1) do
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
			frame:print(
				1,
				frame.height,
				rex.tui.style({ bold = true, fg = "red" })(rex.text.truncate(cache.message, frame.width))
			)
		end
	end,
	methods = {
		list_agents = function(b)
			return { rows = rex.json.array(b.cache.rows or {}) }
		end,
		get_selection = function(b)
			return { row = b.cache.selected, can_jump = notice.allowed(b.cache) }
		end,
		notice = {
			args = {
				type = "object",
				properties = {
					target = { type = "object" },
					message = { type = "string" },
					reason = { type = "string" },
				},
				required = { "target" },
			},
			run = function(b, args)
				notice.set(b.cache, args.target, args.message, args.reason)
				b:redraw()
				return {}
			end,
		},
	},
})
