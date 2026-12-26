-- Disposable, single-server experiment. Loaded only by tests/parked.py.
local path = assert(os.getenv("HOME")) .. "/parked-probe.json"
local function load_rows()
	local file = assert(io.open(path, "r"))
	local data = file:read("*a")
	file:close()
	return rex.json.decode(data)
end

rex.action({
	name = "probe_remember",
	title = "Remember a fixture conversation and optional tag",
	args = { id = "string", tag = "string" },
	run = function(_, args)
		local rows = load_rows()
		local key = "fixture/" .. args.id
		local tags = rows[key] or {}
		if args.tag ~= "" then
			tags[string.lower(args.tag)] = args.tag
		end
		rows[key] = tags
		local data = rex.json.encode(rows)
		local file = assert(io.open(path .. ".tmp", "w"))
		assert(file:write(data))
		assert(file:close())
		assert(os.rename(path .. ".tmp", path))
		return { ok = true }
	end,
})

rex.action({
	name = "probe_list",
	title = "Read fixture tags",
	run = function()
		return { rows = load_rows() }
	end,
})

-- Keep duplicates visible across config reloads so the test can detect them.
rex.action({
	name = "probe_seen",
	title = "Record a fixture observation",
	args = { id = "string" },
	run = function(_, args)
		local file = assert(io.open(path .. ".seen", "a"))
		assert(file:write(args.id .. "\n"))
		assert(file:close())
		return { ok = true }
	end,
})
