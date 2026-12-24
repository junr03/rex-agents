local discovery = {}
local applications = { codex = "Codex" }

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
		tab = tabs[block.window_id] or "Detached",
		label = block.label,
		server = server,
		host = hosts[block.host] or block.host or server or "local",
		cwd = block.cwd,
		application = app,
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
	local hosts = {}
	for _, host in ipairs(discovery.servers()) do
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
		session.windows = view and view.windows
		session.blocks = list and list.blocks
		for _, block in ipairs(session.blocks or {}) do
			if block.creator_name == "com.superlogical.terminal" then
				local target = {
					session_id = session.session_id,
					block_id = block.block_id,
					args = {},
				}
				local report = rex.call("com.superlogical.terminal.program_status", target)
				block.records = report and report.records
				if block.records and #block.records > 0 then
					local directory = rex.call("com.superlogical.terminal.pwd", target)
					block.cwd = directory and directory.pwd
				end
			end
		end
	end
	local rows = discovery.rows(sessions.sessions, hosts, server)
	local status = rex.call("server.status", {})
	for _, row in ipairs(rows) do
		row.server_id = status and status.instance_id
	end
	return rows
end

function discovery.servers()
	local registry = rex.call("hosts.list", {})
	return registry and registry.hosts or {}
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
			callback(result.rows)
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
			if not seen[key] then
				seen[key] = true
				table.insert(rows, row)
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
