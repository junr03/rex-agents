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
	if args.start and (not job or not job.handle:running()) then
		local host = find(label)
		if not host then
			return {}
		end
		job = { host = host, index = 0 }
		jobs[label] = job
	end
	if not job then
		return {}
	end
	if job.handle then
		if job.handle:running() then
			return { pending = true }
		end
		local result = job.handle:wait()
		if result and result.ok then
			local ok, data = pcall(rex.json.decode, result.stdout)
			if ok and data and data.rows then
				return data
			end
		end
	end
	job.index = job.index + 1
	local endpoint = job.host.endpoints[job.index]
	if endpoint then
		job.handle = rex.exec.start({
			"rex",
			"--autostart=false",
			"--timeout=5s",
			"-S",
			endpoint,
			"do",
			script,
			"--args",
			rex.json.encode({ label = label }),
			"--json",
		}, { detach = true, timeout = 15, stderr = false })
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
	args = { label = "string", start = "boolean" },
	run = snapshot,
})

return function(label)
	local host = find(label)
	local job = jobs[label]
	if host then
		return host.endpoints[job and job.index or 1]
	end
end
