-- Only associate a status root with a trusted report from its own process.
local verbs = { codex = { "codex", "resume" }, ["claude-code"] = { "claude", "--resume" } }
return function(root, reports)
	local verb = verbs[root.effective_app or root.app]
	if not verb or (root.id and root.id ~= "") then
		return nil, "Unsupported agent or worker"
	end
	local records = reports and reports.records or {}
	if #records ~= 1 then
		return nil, #records == 0 and "No resume ID" or "Ambiguous resume IDs"
	end
	local report = records[1]
	local argv = report.command or {}
	local id = argv[3]
	if
		report.trusted
		and report.chosen
		and root.owner
		and report.owner
		and root.owner.pid
		and root.owner.pid == report.owner.pid
		and #argv == 3
		and argv[1]:match("[^/]+$") == verb[1]
		and argv[2] == verb[2]
		and id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")
	then
		return id
	end
	return nil, "Unverified resume ID"
end
