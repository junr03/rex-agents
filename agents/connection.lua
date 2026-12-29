-- A long-lived rex do script owns the authenticated connection. Only data
-- goes over its private pipes. The script never evaluates a request as Lua.
local script = [[
-- The authenticated principal is fixed for this connection. Refresh the
-- app list on every jump, including the first one after an app reconnect.
local me = rex.call("server.whoami", {})
local instance
if not rex.args.session_id then
    instance = rex.call("server.status", {})
    assert(rex.call("session.attach_all", { event_scope = "session" }))
end
local session
local function request(input)
    if input.resume then
        local status = rex.call("server.status", {})
        if not status or not status.host_id or status.host_id ~= input.expected then return {} end
        local action = input.launch and "agents_launch" or "agents_prepare"
        local reply = rex.call("client.action", { action = action, args = input.resume })
        return reply and reply.result or {}
    end
    if input.edit_tag or input.owner then
        local args = input.edit_tag or input.owner
        local status = rex.call("server.status", {})
        if not status or not status.host_id or status.host_id ~= args.host_id then return {} end
        local action = input.owner and "agents_record_owner" or "agents_toggle_tag"
        local reply = rex.call("client.action", { action = action, args = args })
        return reply and reply.result or {}
    end
    if input.list then
        session = rex.args.session_id or input.session_id
        assert(session and session == input.session_id)
        local reply = rex.call("client.list", { kinds = {"app"} })
        if not reply then return { error = "connection" } end
        return {
            clients = reply.clients or {},
            worker = me and me.principal,
            server_id = instance and instance.instance_id,
        }
    end

    local method, args = input.method, input.args
    if method == "client.perform" then
        assert(args.action == "session.select" and args.args.session_id == session)
    else
        assert(method == "session.describe_block" or method == "session.list_blocks"
            or method == "session.focus_block")
        assert(args.session_id == session)
    end
    local reply, err = rex.call(method, args)
    if method == "session.describe_block" and reply then
        reply = { block = { window_id = reply.block.window_id } }
    end
    return { reply = reply, error = err }
end

for line in io.lines() do
    print(rex.json.encode(request(rex.json.decode(line))))
    io.stdout:flush()
end
]]

local function start(target)
	local pipe = { buffer = "" }
	local argv = {
		require("agents.settings").rex_executable or "rex",
		"--autostart=false",
		"--timeout=5s",
		"-S",
		target.endpoint or target.server,
		"do",
	}
	if target.session_id then
		table.insert(argv, "-s")
		table.insert(argv, target.session_id)
	else
		table.insert(argv, "--all")
	end
	table.insert(argv, "-e")
	table.insert(argv, script)
	table.insert(argv, "--args")
	table.insert(argv, rex.json.encode({ session_id = target.session_id }))
	pipe.handle = rex.exec.start(argv, {
		stdin = true,
		detach = true,
		-- Bound the lifetime even if the configuration is replaced.
		timeout = target.connection_lifetime_seconds or 300,
		stderr = false,
		stdout = function(chunk)
			pipe.buffer = pipe.buffer .. chunk
		end,
	})
	return pipe
end

local function exchange(pipe, request)
	local handle = pipe.handle
	if not handle:write(rex.json.encode(request) .. "\n") then
		return
	end
	-- A key handler cannot use rex.sleep. A bounded wait also pumps stdout
	-- callbacks, which may receive only part of a JSON line.
	-- Poll closely for the first 100 ms, then allow another 5.9 s for
	-- a slow connection or a client waiting for a permission prompt.
	for i = 1, 790 do
		local exited = handle:wait(i <= 200 and 0.0005 or 0.01)
		if pipe.buffer:find("\n", 1, true) then
			local line = pipe.buffer
			pipe.buffer = ""
			return rex.json.decode(line)
		end
		if exited then
			return
		end
	end
end

return function(target)
	local pipe = start(target)
	local function close()
		if pipe and pipe.handle and pipe.handle:running() then
			-- The worker can be blocked in io.lines even after SIGTERM.
			pipe.handle:close_stdin()
			pipe.handle:kill()
		end
		pipe = nil
	end
	local function request_remote(request)
		-- Retry only the read-only client list. Losing a selection reply
		-- does not mean the Mac failed to act on the first request.
		for _ = 1, request.list and 2 or 1 do
			if not pipe or not pipe.handle or not pipe.handle:running() then
				-- Never continue an in-flight jump on a different connection.
				if not request.list then
					break
				end
				pipe = start(target)
			end
			if not pipe.handle then
				pipe = nil
				break
			end
			local result = exchange(pipe, request)
			if result and result.error ~= "connection" then
				return result
			end
			close()
		end
		error("Lost the jump connection. Check the destination before retrying.")
	end
	return request_remote, close
end
