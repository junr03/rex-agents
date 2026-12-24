local function check()
	local render = require("agents.render")
	local row = {
		group = "Working",
		agent = "Codex",
		host = "界mac",
		session = "Café",
		tab = "Code",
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
	local wide = draw(80, 8)
	assert(wide[1]:match("^Agents · 1 pane +Rex$"))
	assert(wide[3] == "● Working  1")
	assert(wide[4]:match("^› Fix +$"))
	assert(wide[5]:match("^  Codex @ 界mac · Café / Code +$"))
	assert(wide[8]:match("Enter Jump$"))
	local narrow = draw(16, 3)
	assert(narrow[2]:match("^› Fix +$"))
	assert(narrow[3]:match("^  Codex @ 界mac"))
	local cropped = draw(16, 2)
	assert(cropped[1] == narrow[2] and cropped[2] == narrow[3])
	assert(draw(16, 1)[1] == narrow[2])
	for width = 1, 60 do
		draw(width, 4)
	end
	row.agent_session_name = nil
	row.title = "Build"
	assert(draw(80, 3)[2]:match("^› Task · Build +$"))
	row.title = nil
	row.records = { { icon = "★" } }
	assert(draw(80, 3)[2]:match("^› Café / Code +$"))
	row.records = nil
	row.agent = string.rep("界", 80)
	row.host = string.rep("é", 80)
	assert(draw(16, 3)[3]:find("界") and draw(16, 3)[3]:find("é"))
	local last = { group = "Working", agent = "Claude", host = "studio", session = "store", tab = "api", children = 2 }
	cache.rows = { row, row, last }
	cache.selected = last
	local scrolled = draw(32, 3)
	assert(scrolled[1] == "● Working  3")
	assert(scrolled[2]:match("^› store / api +%+2$"))
	assert(scrolled[3]:match("^  Claude @ studio +$"))
	for height = 1, 10 do
		for width = 12, 60 do
			local screen = table.concat(draw(width, height), "\n")
			assert(screen:find("› store", 1, true), screen)
			if height > 1 then
				assert(screen:find("Claude", 1, true) or width < 18, screen)
			end
		end
	end
	cache.selected = row
	cache.rows = nil
	assert(draw(80, 4)[1] == "Loading agents…")
	cache.rows = {}
	assert(draw(80, 4)[1] == "No reporting agents")
	cache.filter = "界"
	assert(draw(80, 4)[1] == "No matches")
	cache.filter = nil
	cache.unreachable = { west = true }
	assert(draw(80, 4)[1] == "Unreachable: west")
	row.unreachable = true
	row.server = "west"
	cache.rows = { row }
	assert(draw(80, 4)[1] == "Unreachable: west  1")
	cache.filtering = true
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
