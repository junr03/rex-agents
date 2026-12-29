local discovery = require("agents.discovery")
local connect = require("agents.connection")
local M = {}

local function matches(row, args)
	return row.host_id == args.host_id
		and row.application == args.application
		and row.conversation_id == args.conversation_id
end

-- Only the execution host may supply cwd. Re-read its live records and
-- require the same parked observation and owner before opening a tab.
local function prepare(_, args)
	local status = rex.call("server.status", {})
	if
		not status
		or not args.host_id
		or status.host_id ~= args.host_id
		or not discovery.enabled()
		or not discovery.tracks(args.application)
		or not args.conversation_id
	then
		return {}
	end
	local rows = discovery.snapshot()
	if not rows then
		return {}
	end
	for _, row in ipairs(rows) do
		if matches(row, args) then
			return { live = true }
		end
	end
	local entries = require("agents.index").read()
	local row = entries and entries[args.application .. "/" .. args.conversation_id]
	if not row or not matches(row, args) or not row.parked or row.archived or row.updated_at ~= args.updated_at then
		return {}
	end
	local owner, session = row.host_id, row.session_id
	if row.detached then
		owner, session = row.owner_host_id, row.owner_session_id
	end
	if not session or not owner or owner ~= args.owner_host_id or session ~= args.owner_session_id then
		return {}
	end
	local result = row.cwd and row.cwd:sub(1, 1) == "/" and rex.exec({ "test", "-d", row.cwd })
	if not result or result.code ~= 0 then
		return { missing = true }
	end
	return { cwd = row.cwd, executable = require("agents.native").executable(row.application) }
end

local function send(host, args, launch)
	local endpoint = host.endpoints[1]
	if not endpoint then
		return {}
	end
	local request, close = connect({ endpoint = endpoint })
	local ok, reply =
		pcall(request, { resume = args, expected = launch and args.owner_host_id or args.host_id, launch = launch })
	close()
	return ok and reply or {}
end

-- Resolve the owner's own registration. The connection verifies the
-- expected host before sending identifiers. Never route by label alone.
local function launch(_, args)
	local status = rex.call("server.status", {})
	if not status or not args.owner_host_id or status.host_id ~= args.owner_host_id or not discovery.enabled() then
		return {}
	end
	local registration, reply
	if args.host_id == status.host_id then
		reply = prepare(nil, args)
	else
		for _, host in ipairs(discovery.servers()) do
			reply = send(host, args)
			if next(reply) then
				registration = host.id
				break
			end
		end
		if not registration then
			return {}
		end
	end
	if not reply.cwd then
		return reply
	end
	args.cwd = reply.cwd
	local target, message = require("agents.launch")(args, args.owner_session_id, registration, reply.executable)
	return { target = target, message = message }
end

function M.setup(from_plugin)
	local fields = {
		host_id = "string",
		application = "string",
		conversation_id = "string",
		updated_at = "string",
		owner_host_id = "string",
		owner_session_id = "string",
	}
	rex.action({ name = "agents_prepare", title = "Check a remembered conversation", args = fields, run = prepare })
	rex.action({ name = "agents_launch", title = "Resume a remembered conversation", args = fields, run = launch })
	local routed = { label = "string", launch = "boolean" }
	for k, v in pairs(fields) do
		routed[k] = v
	end
	rex.action({
		name = "agents_route_resume",
		title = "Resume from Agents",
		args = routed,
		run = function(ctx, args)
			if not from_plugin(ctx) then
				return {}
			end
			for _, host in ipairs(discovery.servers()) do
				if host.label == args.label then
					local create = args.launch
					args.label, args.launch = nil, nil
					return send(host, args, create)
				end
			end
			return {}
		end,
	})
end

local function route(host, args, create)
	if host.local_server then
		if not create then
			return prepare(nil, args)
		end
		local reply = rex.call("client.action", { action = "agents_launch", args = args })
		return reply and reply.result or {}
	end
	args.label, args.launch = host.label, create
	local reply = rex.call("client.action", { action = "agents_route_resume", args = args })
	args.label, args.launch = nil, nil
	return reply and reply.result or {}
end

-- The next scan must see the native ID on the placed block. A successful
-- session.new_window only establishes that Rex created a terminal.
local function wait(b, row, target, finish, attempts)
	rex.after(0.15, function()
		for _, live in ipairs(b.cache.all_rows or {}) do
			if
				not live.parked
				and live.window_id
				and matches(live, row)
				and (not target or target.block_id == live.block_id and target.session_id == live.session_id)
			then
				return finish(live, nil, target ~= nil)
			end
		end
		if attempts > 1 then
			wait(b, row, target, finish, attempts - 1)
		else
			finish(nil, "Could not confirm native resume. Check the new tab.")
		end
	end)
end

function M.resume(b, row, finish)
	local args = {
		host_id = row.host_id,
		application = row.application,
		conversation_id = row.conversation_id,
		updated_at = row.updated_at,
		owner_host_id = row.host_id,
		owner_session_id = row.session_id,
	}
	if row.detached then
		args.owner_host_id, args.owner_session_id = row.owner_host_id, row.owner_session_id
	end
	local live = require("agents.live")
	local owner = live.owner(args.owner_host_id)
	local execution = live.owner(args.host_id)
	if not owner or not execution or row.unreachable then
		return finish(nil, "Cannot verify owner or execution host.")
	end
	local reply = route(execution, args, false)
	if reply.cwd and require("agents.destination")(b.cache.selected, row) then
		reply = route(owner, args, true)
	end
	if reply.missing then
		return finish(nil, "Directory unavailable on " .. row.host .. ": " .. (row.cwd or "unknown"))
	end
	if not reply.live and not reply.target then
		return finish(nil, reply.message or "Cannot verify the remote conversation. Refresh and try again.")
	end
	wait(b, row, reply.target, finish, 80)
	return { ok = true, pending = true }
end
return M
