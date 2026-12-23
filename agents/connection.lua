-- A long-lived rex do script owns the authenticated connection. Only data
-- goes over its private pipes. The script never evaluates a request as Lua.
local script = [[
local function request(input)
    if input.list then
        local reply = rex.call("client.list", { kinds = {"app"} })
        if not reply then return { error = "connection" } end
        return { clients = reply.clients or {} }
    end

    local dest = { session_id = rex.args.session_id, block_id = rex.args.block_id }
    local info = rex.call("session.describe_block", dest)
    if not (info and info.block.window_id) then return { error = "target" } end
    if not rex.call("session.focus_block", dest) then return { error = "focus" } end
    local selected = rex.call("client.perform", {
        client_id = input.client_id,
        action = "session.select",
        args = { session_id = dest.session_id, window_id = info.block.window_id },
        timeout_ms = 2000,
    })
    if not selected then return { error = "select" } end
    return { selected = true }
end

for line in io.lines() do
    print(rex.json.encode(request(rex.json.decode(line))))
    io.stdout:flush()
end
]]

local function start(target)
	local pipe = { buffer = "" }
	pipe.handle = assert(rex.exec.start({
		"rex",
		"--autostart=false",
		"--timeout=5s",
		"-S",
		target.server,
		"do",
		"-s",
		target.session_id,
		"-e",
		script,
		"--args",
		rex.json.encode({ session_id = target.session_id, block_id = target.block_id }),
	}, {
		stdin = true,
		detach = true,
		-- Rex stops non-detached children when Enter returns. Bound the
		-- lifetime of detached connections even if the config is replaced.
		timeout = target.connection_lifetime_seconds or 300,
		stderr = false,
		stdout = function(chunk)
			pipe.buffer = pipe.buffer .. chunk
		end,
	}))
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
	return function(request)
		-- Retry only the read-only client list. Losing a selection reply
		-- does not mean the Mac failed to act on the first request.
		for _ = 1, request.list and 2 or 1 do
			if not pipe or not pipe.handle:running() then
				pipe = start(target)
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
		error("Lost the jump connection. Check the destination before retrying.")
	end
end
