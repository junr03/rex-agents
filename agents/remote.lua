-- Only a configuration action can keep a command alive between callbacks.
-- Resolve the registered host here so callers cannot supply an arbitrary
-- connection string or script. Tie each navigation worker to its scan job.
local discovery = require("agents.discovery")
discovery.configure(require("agents.settings"))
local connect = require("agents.connection")
local navigate = require("agents.navigate")
local routes = require("agents.routes")
local same = require("agents.destination")
local jobs = {}
local script = debug.getinfo(1).source:gsub("remote.lua$", "scan.lua")
local function find(label)
	for _, host in ipairs(discovery.servers()) do
		if host.label == label then
			return host
		end
	end
end

local function disconnect(job)
	if job.connection then
		job.connection.close()
		job.connection = nil
	end
end

local function snapshot(_, args)
	local label = args.label
	local job = jobs[label]
	if job and (args.start or args.stop) then
		disconnect(job)
		if job.handle:running() then
			job.handle:kill()
		end
		jobs[label], job = nil, nil
	end
	if args.start then
		local host = find(label)
		if not host then
			return {}
		end
		job = { host = host, index = 0, revision = 0 }
		jobs[label] = job
	end
	if not job then
		return {}
	end
	if job.handle and not job.handle:wait(0.001) then
		if job.rows and args.revision ~= job.revision then
			-- Start connecting before publishing the first selectable row.
			if not job.rows[1] then
				disconnect(job)
			elseif not job.connection then
				local remote, close = connect({ endpoint = job.host.endpoints[job.index] })
				job.connection = { remote = remote, close = close, learned = {} }
			end
			return { rows = job.rows, revision = job.revision, host_id = job.host_id, history = job.history }
		end
		return { pending = true }
	end
	disconnect(job)
	job.index = job.index + 1
	local endpoint = job.host.endpoints[job.index]
	if endpoint then
		local buffer = ""
		job.rows = nil
		job.handle = rex.exec.start({
			require("agents.settings").rex_executable or "rex",
			"--autostart=false",
			"--timeout=5s",
			"-S",
			endpoint,
			"do",
			script,
			"--args",
			rex.json.encode({ label = label }),
			"--all",
		}, {
			detach = true,
			timeout = 300,
			stderr = false,
			stdout = function(chunk)
				buffer = buffer .. chunk
				while true do
					local newline = buffer:find("\n", 1, true)
					if not newline then
						break
					end
					local line = buffer:sub(1, newline - 1)
					buffer = buffer:sub(newline + 1)
					local ok, data = pcall(rex.json.decode, line)
					if ok and data.rows then
						job.rows, job.host_id, job.history = data.rows, data.host_id, data.history
						job.revision = job.revision + 1
					end
				end
			end,
		})
		if job.handle then
			return { pending = true }
		end
	end
	jobs[label] = nil
	return {}
end

rex.action({
	name = "agents_snapshot",
	title = "Read a registered server's agent status",
	args = { label = "string", start = "boolean", stop = "boolean", revision = "integer" },
	run = snapshot,
})

-- A client.action from a Lua block runs as the plugin's own connection.
-- Match Rex's authenticated local peer PID to its running plugin before
-- trusting the app ID forwarded by the native method.
local function from_plugin(ctx)
	local result = rex.call("client.inspect", { client_id = ctx.client_id })
	local peer = result and result.client and result.client.principal
	if not peer or peer.kind ~= "peer" or not peer.pid or peer.pid <= 0 then
		return false
	end
	local status = rex.call("server.status", {})
	for _, plugin in ipairs(status and status.plugins or {}) do
		if plugin.name == "com.junr03.agents" and plugin.pid == peer.pid then
			return true
		end
	end
	return false
end

local function jump(ctx, args)
	if not from_plugin(ctx) then
		return { reason = "identity", message = "Jump from the Agents block." }
	end
	local job = jobs[args.server]
	if job and job.connection and job.handle:running() then
		for _, row in ipairs(job.rows) do
			if args.server_id and same(row, args, true) then
				local route = routes[args.server]
				local ok, message, reason = navigate({ client_id = args.client_id }, nil, {
					server = args.server,
					server_id = row.server_id,
					session_id = row.session_id,
					block_id = row.block_id,
					client_pairs = route and route.client_pairs,
					connection = job.connection,
				}, args.new_tab)
				return { ok = ok, message = message, reason = reason }
			end
		end
	end
	return { reason = "unreachable", message = "Destination unavailable. Refresh the agent list." }
end

rex.action({
	name = "agents_remote_jump",
	title = "Jump from Agents to a registered server",
	args = {
		server = "string",
		server_id = "string",
		session_id = "string",
		block_id = "string",
		client_id = "string",
		new_tab = "boolean",
	},
	run = jump,
})

local owner_args = { registration = "string" }
for key, kind in pairs(require("agents.metadata")) do
	owner_args[key] = kind
end
rex.action({
	name = "agents_route_owner",
	title = "Record the session owner on the execution host",
	args = owner_args,
	run = function(ctx, args)
		if not from_plugin(ctx) then
			return {}
		end
		for _, host in ipairs(discovery.servers()) do
			if host.id == args.registration and host.endpoints[1] then
				local send, close = connect({ endpoint = host.endpoints[1] })
				args.registration = nil
				local ok, reply = pcall(send, { owner = args })
				close()
				return ok and reply or {}
			end
		end
		return {}
	end,
})

rex.action({
	name = "agents_route_tag",
	title = "Edit a tag from the Agents block",
	args = {
		label = "string",
		host_id = "string",
		application = "string",
		conversation_id = "string",
		tag = "string",
		batch = "string",
		parked = "boolean",
	},
	run = function(ctx, args)
		if not from_plugin(ctx) then
			return {}
		end
		local host = find(args.label)
		local job = jobs[args.label]
		if not host or not job or not job.history or job.host_id ~= args.host_id or not job.handle:running() then
			return {}
		end
		local endpoint = host.endpoints[job.index]
		if not endpoint or endpoint ~= job.host.endpoints[job.index] then
			return {}
		end
		local send, close = connect({ endpoint = endpoint })
		args.label = nil
		local ok, reply = pcall(send, { edit_tag = args })
		close()
		return ok and reply or {}
	end,
})

require("agents.remote_resume").setup(from_plugin)
