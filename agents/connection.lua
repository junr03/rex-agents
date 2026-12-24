-- A long-lived rex do script owns the authenticated connection. Only data
-- goes over its private pipes. The script never evaluates a request as Lua.
local script = [[
-- The authenticated principal is fixed for this connection. Refresh the
-- app list on every jump, including the first one after an app reconnect.
local me = rex.call("server.whoami", {})
local function request(input)
    if input.list then
        local reply = rex.call("client.list", { kinds = {"app"} })
        if not reply then return { error = "connection" } end
        return { clients = reply.clients or {}, worker = me and me.principal }
    end

    local method, args = input.method, input.args
    if method == "client.perform" then
        assert(args.action == "session.select" and args.args.session_id == rex.args.session_id)
    else
        assert(method == "session.describe_block" or method == "session.list_blocks"
            or method == "session.focus_block")
        assert(args.session_id == rex.args.session_id)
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
	pipe.handle = rex.exec.start({
		require("agents.settings").rex_executable or "rex",
		"--autostart=false",
		"--timeout=5s",
		"-S",
		target.endpoint or target.server,
		"do",
		"-s",
		target.session_id,
		"-e",
		script,
		"--args",
		rex.json.encode({ session_id = target.session_id }),
	}, {
		stdin = true,
		detach = not target.block_method,
		-- Rex stops non-detached children when a block method returns. Bound the
		-- lifetime of detached connections even if the config is replaced.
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
	for _ = 1, 600 do
		local exited = handle:wait(0.01)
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
	local pipe
	local function request_remote(request)
		-- Retry only the read-only client list. Losing a selection reply
		-- does not mean the Mac failed to act on the first request.
		for _ = 1, request.list and 2 or 1 do
			if not pipe or not pipe.handle:running() then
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
			if pipe.handle:running() then
				pipe.handle:kill()
			end
			pipe = nil
		end
		if target.block_method then
			return { error = "connection" }
		end
		error("Lost the jump connection. Check the destination before retrying.")
	end
	return request_remote, function()
		if pipe and pipe.handle:running() then
			pipe.handle:kill()
		end
	end
end
