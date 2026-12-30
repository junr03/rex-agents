local verbs = { codex = { "codex", "resume" }, ["claude-code"] = { "claude", "--resume" } }

local M = { verbs = verbs }
function M.valid(app, id)
	return verbs[app]
		and type(id) == "string"
		and id:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$")
end

-- Resolve on the execution host. A newly created terminal may start
-- with a different PATH than the Rex server (notably on macOS).
function M.executable(app)
	local verb = verbs[app]
	if not verb then
		return
	end
	local result = rex.exec({ "bash", "--noprofile", "--norc", "-c", 'type -P "$1"', "resolve", verb[1] })
	if result and result.code == 0 then
		return result.stdout:match("^(/[^%c]+)\n?$")
	end
end
return M
