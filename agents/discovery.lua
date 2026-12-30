local identity = require((... == "discovery" and "" or "agents.") .. "identity")
local discovery = {}
local defaults = { ["claude-code"] = "Claude Code", codex = "Codex", pi = "Pi", crush = "Crush", opencode = "OpenCode" }
local applications = defaults
local included, excluded = nil, {}

local function check_keys(options, types)
	for key, value in pairs(options) do
		assert(types[key] == type(value), "Invalid Agents setting: " .. tostring(key))
	end
end

local function names(list)
	local set = {}
	for key, name in pairs(list) do
		assert(type(key) == "number" and key >= 1 and key <= #list and key % 1 == 0, "Expected an array of names")
		assert(type(name) == "string" and name ~= "", "Expected a nonempty name")
		set[name] = true
	end
	return set
end

function discovery.configure(settings)
	check_keys(settings, { agents = "table", hosts = "table", layout = "table", rex_executable = "string" })
	if settings.rex_executable then
		assert(settings.rex_executable:sub(1, 1) == "/", "Expected an absolute Rex executable path")
	end
	local agents, hosts = settings.agents or {}, settings.hosts or {}
	local filters = { include = "table", exclude = "table" }
	check_keys(agents, filters)
	check_keys(hosts, filters)
	local registry = {}
	for id, label in pairs(agents.include or defaults) do
		assert(
			type(id) == "string" and id ~= "" and type(label) == "string" and label ~= "",
			"Expected application ID to name mapping"
		)
		registry[id] = label
	end
	for id in pairs(names(agents.exclude or {})) do
		registry[id] = nil
	end
	included, excluded = hosts.include and names(hosts.include), names(hosts.exclude or {})
	applications = registry
end

function discovery.tracks(app)
	return applications[app] ~= nil
end

function discovery.agent(app)
	return applications[app]
end

function discovery.enabled(server)
	local label = server or "local"
	return not excluded[label] and (not included or included[label] == true)
end

local function summarize(session, tabs, block, hosts, server)
	local records = {}
	for _, record in ipairs(block.records or {}) do
		if record.state ~= "clear" and applications[record.effective_app or record.app] then
			table.insert(records, record)
		end
	end
	-- Rex returns the root first, followed by its children in ID order.
	local first = records[1]
	if not first then
		return
	end
	local app = first.effective_app or first.app
	return {
		session_id = session.session_id,
		block_id = block.block_id,
		window_id = block.window_id,
		host_id = block.host_id,
		session = session.label,
		tab = not block.window_id and "Detached" or tabs[block.window_id],
		label = block.label,
		server = server,
		host = hosts[block.host] or block.host or server or "local",
		cwd = block.cwd,
		application = app,
		conversation_id = block.conversation_id,
		conversation_error = block.conversation_error,
		agent = applications[app],
		title = first.title,
		records = records,
	}
end

function discovery.rows(sessions, hosts, server)
	local rows = {}
	for _, session in ipairs(sessions) do
		local tabs = {}
		for _, window in ipairs(session.windows or {}) do
			tabs[window.window_id] = window.label
		end
		for _, block in ipairs(session.blocks or {}) do
			local row = summarize(session, tabs, block, hosts, server)
			if row then
				table.insert(rows, row)
			end
		end
	end
	return rows
end

function discovery.snapshot(server)
	if not discovery.enabled(server) then
		return {}
	end
	local hosts = {}
	local registry = rex.call("hosts.list", {})
	for _, host in ipairs(registry and registry.hosts or {}) do
		hosts[host.id] = host.label
	end
	local sessions = rex.call("session.list", {})
	if not sessions then
		return nil, "Server unavailable. Press r to retry."
	end
	for _, session in ipairs(sessions.sessions) do
		local params = { session_id = session.session_id }
		local view = rex.call("session.view", params)
		local list = rex.call("session.list_blocks", params)
		if not view or not list then
			return nil, "Session unavailable. Press r to retry."
		end
		session.windows = view.windows
		session.blocks = list.blocks
		for _, block in ipairs(session.blocks or {}) do
			if block.creator_name == "com.superlogical.terminal" then
				local target = {
					session_id = session.session_id,
					block_id = block.block_id,
					args = {},
				}
				local report = rex.call("com.superlogical.terminal.program_status", target)
				if not report then
					return nil, "Status unavailable. Press r to retry."
				end
				block.records = report.records
				if block.records and #block.records > 0 then
					block.conversation_id, block.conversation_error =
						identity(block.records[1], rex.call("com.superlogical.terminal.program_resume_records", target))
					local process = rex.call("com.superlogical.terminal.process", target)
					block.cwd = process and process.foreground and process.foreground.cwd
					if not block.cwd then
						local directory = rex.call("com.superlogical.terminal.pwd", target)
						block.cwd = directory and directory.pwd
					end
				end
			end
		end
	end
	local rows = discovery.rows(sessions.sessions, hosts, server)
	local status = rex.call("server.status", {})
	for _, row in ipairs(rows) do
		row.server_id = status and status.instance_id
	end
	return rows, nil, status and status.host_id
end

function discovery.servers()
	local registry = rex.call("hosts.list", {})
	local servers = {}
	for _, host in ipairs(registry and registry.hosts or {}) do
		if discovery.enabled(host.label) then
			table.insert(servers, host)
		end
	end
	return servers
end

function discovery.stop(host)
	rex.call("client.action", { action = "agents_snapshot", args = { label = host.label, stop = true } })
end

function discovery.remote(host, active, callback)
	local revision = 0
	local function poll(start)
		if not active() then
			return
		end
		local response = rex.call("client.action", {
			action = "agents_snapshot",
			args = { label = host.label, start = start, revision = revision },
		})
		if not active() then
			return
		end
		local result = response and response.result
		if result and result.rows then
			revision = result.revision
			callback(result.rows, nil, result.host_id, result.history)
		elseif not (result and result.pending) then
			callback(nil, "Server unavailable. Press r to retry.")
			return
		end
		rex.after(revision == 0 and 0.05 or 0.25, function()
			poll(false)
		end)
	end
	poll(true)
end

function discovery.combine(local_rows, servers, snapshots)
	local rows, seen = {}, {}
	local function add(snapshot)
		for _, row in ipairs(snapshot or {}) do
			local key = (row.server_id or row.server or "") .. "/" .. row.session_id .. "/" .. row.block_id
			local index = seen[key]
			if not index then
				table.insert(rows, row)
				seen[key] = #rows
			elseif rows[index].unreachable and not row.unreachable then
				rows[index] = row
			end
		end
	end
	add(local_rows)
	for _, host in ipairs(servers) do
		add(snapshots[host.label])
	end
	return rows
end

return discovery
