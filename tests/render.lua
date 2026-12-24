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
		render.draw({ cache = cache }, {
			width = width,
			height = height,
			print = function(_, x, y, s)
				assert(x == 1 and y >= 1 and y <= height)
				lines[y] = tostring(s)
				assert(rex.text.width(lines[y]) <= width, lines[y])
			end,
		})
		return lines
	end
	assert(draw(80, 4)[2]:find("[Codex/界mac] Café > Code > Fix", 1, true))
	local narrow = draw(16, 3)
	assert(narrow[2]:find("[Codex/界mac]", 1, true))
	assert(narrow[3]:find("Café > Code", 1, true))
	local cropped = draw(16, 2)
	assert(cropped[1] == narrow[2] and cropped[2] == narrow[3])
	for width = 1, 60 do
		draw(width, 4)
	end
	row.agent_session_name = nil
	row.title = "not a conversation"
	row.records = { { icon = "★" } }
	assert(draw(80, 3)[2] == "> [★/界mac] Café > Code")
	row.records = nil
	row.agent = string.rep("界", 80)
	row.host = string.rep("é", 80)
	assert(draw(16, 3)[2]:find("界") and draw(16, 3)[2]:find("é"))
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
	assert(draw(80, 4)[1] == "Unreachable: west")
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
