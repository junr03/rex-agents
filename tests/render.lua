local input = require("agents.input")
local function check()
	local render = require("agents.render")
	local row = {
		group = "Working",
		agent = "Codex",
		host = "界mac",
		session = "Café",
		tab = "Code",
		label = "Review",
		title = "Build",
		agent_session_name = "Fix",
	}
	local cache = { rows = { row }, selected = row }
	local function draw(width, height)
		local lines = {}
		for y = 1, height do
			lines[y] = ""
		end
		render.draw({ cache = cache }, {
			width = width,
			height = height,
			print = function(_, x, y, s)
				assert(x >= 1 and y >= 1 and y <= height)
				local prefix = lines[y] or ""
				local gap = x - 1 - rex.text.width(prefix)
				assert(gap >= 0)
				lines[y] = prefix .. string.rep(" ", gap) .. tostring(s)
				assert(rex.text.width(lines[y]) <= width, lines[y])
			end,
		})
		return lines
	end
	local incompatible = require("agents.compatibility")
	for _, version in ipairs({ "1.0.2", "1.1.0-preview.2", "1.1.0-preview.3" }) do
		assert(incompatible(version) == version)
	end
	for _, version in ipairs({ "1.1.0-preview.4", "1.1.0-preview.10", "1.1.0", "1.1.1-preview.1", "2.0.0", "dev" }) do
		assert(not incompatible(version))
	end
	cache.incompatible = incompatible("1.1.0-preview.2")
	local banner = draw(80, 9)
	assert(banner[1] == "Shortcuts unavailable · Rex Server 1.1.0-preview.2")
	assert(banner[2] == "Upgrade Rex Server to 1.1.0-preview.4 or later")
	assert(banner[3] == "Agents · 1 pane" and banner[9] == "")
	assert(draw(20, 2)[2] == "Use 1.1.0-preview.4+")
	assert(draw(12, 1)[1] == "Upgrade Rex ")
	cache.incompatible = nil
	local configure = require("agents.layout")
	local custom = configure({
		first = { "pane", "dir", { field = "host", separator = " @ " }, right = { "children" } },
		second = { "server", "tab", { field = "task", prefix = "[", suffix = "]" }, separator = " / " },
	})
	assert(custom.first(row, 40, 0) == "Review @ 界mac")
	assert(custom.second(row, 40, 0) == "local / Code / [Build]")
	assert(configure({ first = { "age", "children", "agent" } }).first(row, 40, 0) == "Codex")
	assert(configure({ second = false }).second == nil)
	for _, invalid in ipairs({
		{ first = {} }, { first = { "unknown" } }, { second = { [2] = "host" } },
		{ second = { "agent", right = { "bad" } } }, { dots = 1 }, { typo = {} },
		{ first = { { field = "agent", bogus = "yes" } } },
	}) do
		assert(not pcall(configure, invalid))
	end
	local wide = draw(80, 8)
	assert(wide[1] == "Agents · 1 pane")
	assert(wide[3] == "● Working  1")
	assert(wide[4]:match("^Café / Code / Review +$"))
	assert(wide[5]:match("^Codex @ 界mac +$"))
	row.cwd = "/tmp/repo"
	row.updated_at = os.date("!%Y-%m-%dT%H:%M:%SZ", os.time() - 185)
	assert(draw(80, 8)[5]:find("Codex @ 界mac · repo · 3m ago", 1, true))
	assert(draw(24, 3)[3]:find("Codex @ 界mac · 3m ago", 1, true))
	row.cwd, row.updated_at = nil, nil
	assert(wide[8]:match("Enter Jump$"))
	assert(draw(16, 1)[1]:match("^….* / Review *$"))
	cache.suggestions = { "future work", "界" }
	assert(draw(16, 2)[1]:match("^….* / Review *$"))
	local editing = draw(16, 4)
	assert(editing[1]:find("Review", 1, true))
	assert(editing[3] == "#1 future work" and editing[4] == "")
	assert(draw(12, 4)[3] == "#2 界")
	cache.suggestions = nil
	row.tags, row.children = { string.rep("界", 40) }, 2
	assert(draw(24, 1)[1]:match("Review +%+2 *$"))
	row.tags, row.children = nil, nil
	row.label = nil
	assert(draw(80, 3)[2]:match("^Café / Code +$"))
	row.label = "界review"
	local last = { group = "Working", agent = "Claude", host = "studio", session = "store", tab = "api", label = "tests", children = 2 }
	assert(custom.first(last, 50, 0):match("^tests @ studio +%+2 children$"))
	assert(custom.second(last, 40, 0) == "local / api")
	for cells = 1, 50 do
		assert(rex.text.width(custom.first(last, cells, 0)) <= cells)
	end
	cache.rows = { row, last }
	cache.selected = last
	local compact = draw(80, 7)
	assert(compact[2] == "● Working  2")
	assert(compact[3] == "· Café / Code / 界review")
	assert(compact[4] == "  Codex @ 界mac")
	assert(compact[5]:match("^store / api / tests +%+2 children$"))
	assert(compact[6]:match("^Claude @ studio +$"))
	assert(draw(11, 5)[2] == "· …界review")
	assert(draw(5, 5)[2] == "…view")
	last.group = "Idle"
	local grouped = draw(16, 8)
	assert(grouped[4] == "" and grouped[5] == "○ Idle  1")
	assert(draw(16, 7)[4] == "○ Idle  1")
	last.group = "Working"
	cache.rows = { row, row, row, last }
	local scrolled = draw(32, 3)
	assert(scrolled[1] == "● Working  4")
	assert(scrolled[2]:match("^store / api / tests +%+2$"))
	assert(scrolled[3]:match("^Claude @ studio +$"))
	assert(draw(32, 2)[2] == scrolled[3])
	for height = 1, 10 do
		for width = 1, 60 do
			local screen = table.concat(draw(width, height), "\n")
			if width >= 6 then
				assert(screen:find("tests", 1, true), screen)
			end
		end
	end
	cache.help = true
	local drawer = draw(76, 20)
	assert(table.concat(drawer, "\n", 1, 13):find("Claude") and drawer[14]:find("Help"))
	assert(drawer[15]:find("Navigation") and drawer[15]:find("Conversations") and drawer[15]:find("List"))
	assert(drawer[19]:find("Check Park") and drawer[19]:find("Toggle help"))
	assert(drawer[20]:find("Close help"))
	local block = { cache = cache, redraw = function() end }
	assert(draw(34, 10)[6]:find("Navigation"))
	input.select_last.run(block)
	assert(draw(34, 10)[9]:find("Toggle help") and cache.selected == last)
	input.select_first.run(block)
	assert(draw(34, 10)[6]:find("Navigation"))
	cache.help_query = "missing"
	assert(draw(34, 10)[9]:find("No matching"))
	input.dismiss.run(block)
	assert(cache.help and cache.help_query == "")
	input.dismiss.run(block)
	assert(not cache.help)
	cache.selected = row
	cache.rows = nil
	assert(draw(80, 4)[1] == "Loading agents…")
	cache.rows = {}
	assert(draw(80, 4)[1] == "No reporting agents")
	cache.filter = "界"
	assert(draw(80, 4)[1] == "No matches")
	cache.filter = nil
	cache.unreachable = { west = true }
	cache.grace = { west = true }
	assert(draw(80, 4)[1] == "No reporting agents")
	cache.grace = nil
	assert(draw(80, 4)[1] == "Unreachable: west")
	row.group = "Unreachable"
	row.unreachable = true
	row.server = "west"
	cache.rows = { row }
	assert(draw(80, 4)[1] == "Unreachable: west  1")
	cache.filter = "abcdef"
	assert(draw(7, 4)[4] == "/abcdef")
	assert(draw(6, 4)[4] == "/…cdef")
	assert(draw(2, 4)[4] == "/f")
	assert(draw(1, 4)[4] == "f")
	assert(draw(7, 4)[4] == "/abcdef")
	cache.filter = "long界éz"
	assert(draw(6, 4)[4] == "/…界éz")
	assert(draw(5, 4)[4] == "/…éz")
	assert(draw(4, 4)[4] == "/…éz")
	assert(cache.filter == "long界éz")
	cache.filter = string.rep("界", 80)
	assert(draw(3, 4)[4] == "/界")
	assert(draw(2, 4)[4] == "界")
	assert(draw(1, 4)[4] == "/")
	cache.message = string.rep("Error\n", 50)
	for width = 1, 80 do
		for height = 1, 8 do
			draw(width, height)
			cache.help = true
			draw(width, height)
			cache.help = false
		end
	end
	return {}
end
rex.block_type({ name = "com.junr03.agents", title = "Agents", draw = function() end, methods = { check = check } })
