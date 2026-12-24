local notice = require("agents.notice")
local discovery = require("agents.discovery")
local state = require("agents.state")

local function refresh(b)
	local cache = b.cache
	local generation = {}
	cache.generation = generation
	local rows, err = discovery.snapshot()
	local servers = discovery.servers()
	local snapshots = cache.snapshots or {}
	cache.snapshots = snapshots
	if not cache.notice_target then
		cache.message = err
	end
	local function publish(block)
		state.update(cache, discovery.combine(rows, servers, snapshots))
		block:redraw()
	end
	publish(b)
	for _, host in ipairs(servers) do
		discovery.remote(b, host, function(block, result)
			if cache.generation == generation then
				snapshots[host.label] = result
				publish(block)
			end
		end)
	end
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
			state.move(cache, key)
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
			local height = frame.height - (cache.message and 1 or 0)
			local first = math.max(1, selected - height + 1)
			for i = first, math.min(#lines, first + height - 1) do
				line(i - first + 1, lines[i])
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
