local navigate = require("agents.navigate")
local discovery = require("agents.discovery")
discovery.configure(require("agents.settings"))
local M = {}
local flavor = "com.junr03.agents"
local last = {}

function M.remember(ctx)
	if ctx.client_id then
		last[ctx.client_id] = { block_id = ctx.block_id, at = rex.time.now() }
	end
end

local inventory = require("agents.inventory")
local home_script = debug.getinfo(1).source:gsub("return.lua$", "home.lua")

local function choose(rows, previous)
	local items, by_id = {}, {}
	for _, row in ipairs(rows) do
		if #rows == 1 or previous and previous.block_id == row.block_id then
			return row
		end
		items[#items + 1] = {
			id = row.block_id,
			title = row.session .. " / " .. row.label,
			subtitle = row.window_id,
			detail = row.block_id:sub(-8),
		}
		by_id[row.block_id] = row
	end
	local id, why = rex.ui.pick({ title = "Return to Agents", items = items })
	if why ~= "cancelled" then
		return assert(by_id[id], "Could not choose an Agents pane. Try Return again.")
	end
end

local function remote_call(endpoint, ...)
	local result = rex.exec(
		{ require("agents.settings").rex_executable or "rex", "--autostart=false", "--timeout=3s", "-S", endpoint, ... },
		{ timeout = 4, stderr = false }
	)
	assert(result and result.code == 0, "Check the server connection and Return setup.")
	return rex.json.decode(result.stdout)
end

-- Read the other configuration runtime's history only for this paired app.
-- Navigation checks the pairing again after the user answers the picker.
local function remote_inventory(endpoint, route, client_id)
	assert(endpoint and route.client_pairs, "Missing Agents route.")
	local apps = assert(rex.call("client.list", { kinds = { "app" } }))
	local peers = remote_call(endpoint, "api", "call", "client.list", '{"kinds":["app"]}')
	local id = require("agents.pairing")(route, client_id, apps, peers)
	return remote_call(endpoint, "do", "agents_instances", "--json", "--args", rex.json.encode({ client_id = id }))
end

local function read_route(endpoints, route, client_id)
	for _, endpoint in ipairs(endpoints or {}) do
		local ok, data = pcall(remote_inventory, endpoint, route, client_id)
		if ok then
			return data, endpoint
		end
	end
end

local function collect(snapshot, routes, client_id)
	if not next(routes) then
		return
	end
	local endpoints = {}
	for _, host in ipairs(discovery.servers()) do
		endpoints[host.label] = host.endpoints
	end
	for label, route in pairs(routes) do
		if discovery.enabled(label) then
			local data, endpoint = read_route(endpoints[label], route, client_id)
			if data then
				for _, row in ipairs(data.rows or {}) do
					row.server = endpoint
					row.client_pairs = route.client_pairs
					row.session = label .. " / " .. row.session
					table.insert(snapshot.rows, row)
				end
				if data.last and (not snapshot.last or data.last.at > snapshot.last.at) then
					snapshot.last = data.last
				end
			else
				snapshot.unavailable = label
			end
		end
	end
end

-- For Mac actions with a remote session, rex.call targets the remote
-- server. Ask the bundled server for its own panes using the local CLI.
local function home(ctx, target)
	local args = { client_id = ctx.client_id, last = last[ctx.client_id], target = target }
	local result = rex.exec({
		require("agents.settings").rex_executable or "rex",
		"--autostart=false",
		"--timeout=3s",
		"do",
		home_script,
		"--all",
		"--json",
		"--args",
		rex.json.encode(args),
	}, { timeout = 4, stderr = false })
	assert(result and result.code == 0, "Could not reach the local Agents pane. Check the local Rex server.")
	return rex.json.decode(result.stdout)
end

local function run(ctx, routes)
	assert(ctx.client_id and ctx.session_id, "Run Return from a Rex session.")
	if ctx.server then
		local snapshot = home(ctx)
		assert(snapshot.rows and snapshot.rows[1], "Open Agents on the local server first.")
		local target = choose(snapshot.rows, snapshot.last)
		if target then
			local location = home(ctx, target)
			rex.client.queue("session.select", location)
			M.remember({ client_id = ctx.client_id, block_id = target.block_id })
		end
		return
	end
	local snapshot, source = inventory(ctx.client_id, ctx.block_id, last[ctx.client_id])
	collect(snapshot, routes, ctx.client_id)
	if #snapshot.rows == 0 then
		-- Never create a duplicate just because a server could not be checked.
		if snapshot.unavailable then
			error("Check the connection and app pairing for " .. snapshot.unavailable .. ". Retry Return.")
		end
		local split = assert(rex.call("session.new_split", {
			session_id = ctx.session_id,
			anchor_id = ctx.block_id,
			direction = "horizontal",
			side = "after",
			layout = { block = { flavor = flavor } },
			focus = true,
		}))
		M.remember({ client_id = ctx.client_id, block_id = split.block_ids[1] })
	else
		local target = choose(snapshot.rows, snapshot.last)
		if target then
			assert(navigate(ctx, source, target))
			M.remember({ client_id = ctx.client_id, block_id = target.block_id })
		end
	end
end

function M.setup(options)
	options = options or {}
	-- A nested rex.invoke from a key binding can lose the invoking client ID.
	local function return_to_agents(ctx)
		run(ctx, options.routes or require("agents.routes"))
	end
	if options.shortcut then
		rex.bind(options.shortcut, function(ctx)
			return_to_agents(ctx)
			return true
		end)
	end
	rex.action({
		name = "agents_instances",
		title = "List Agents panes",
		args = { client_id = "string" },
		run = function(_, args)
			local snapshot = inventory(args.client_id, nil, last[args.client_id])
			return snapshot
		end,
	})
	rex.action({
		name = "return_to_agents",
		title = "Return to Agents",
		run = return_to_agents,
	})
	if options.shortcut then
		-- Prefer the bundled server's action when the Mac advertises it.
		-- Remote keymaps without that action can still forward the key.
		rex.bind(options.shortcut, "return_to_agents")
	end
end

return M
