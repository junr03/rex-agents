-- Only a configuration action can keep a command alive between callbacks.
-- Resolve the registered host here so callers cannot supply an arbitrary
-- connection string or script. Keep one bounded job per server.
local discovery = require("agents.discovery")
discovery.configure(require("agents.settings"))
local jobs = {}
local script = debug.getinfo(1).source:gsub("remote.lua$", "scan.lua")
local function find(label)
	for _, host in ipairs(discovery.servers()) do
		if host.label == label then
			return host
		end
	end
end

local function snapshot(_, args)
	local label = args.label
	local job = jobs[label]
	if job and (args.start or args.stop) then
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
			return { rows = job.rows, revision = job.revision, index = job.index }
		end
		return { pending = true }
	end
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
						job.rows = data.rows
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

return function(label)
	local host = find(label)
	local job = jobs[label]
	if host then
		return host.endpoints[job and job.index or 1]
	end
end
