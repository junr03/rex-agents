local discovery = require("agents.discovery")
local rows = discovery.rows({
	{
		session_id = "work",
		label = "Work",
		windows = { { window_id = "a", label = "Main" } },
		blocks = {
			{
				block_id = "shell",
				window_id = "a",
				host_id = "machine",
				host = "remote",
				cwd = "/tmp",
				records = {
					{ state = "working", app = "build" },
					{ id = "worker", state = "blocked", effective_app = "codex", title = "Task" },
					{ id = "worker/tool", state = "done", effective_app = "codex" },
				},
			},
			{ block_id = "silent", records = {} },
			{ block_id = "other", records = { { state = "idle", app = "cargo" } } },
			{ block_id = "unknown", records = { { state = "working", title = "Codex" } } },
		},
	},
}, { remote = "studio" })
assert(#rows == 1)
local row = rows[1]
assert(row.session == "Work" and row.tab == "Main" and row.host == "studio")
assert(row.block_id == "shell" and row.application == "codex" and row.agent == "Codex")
assert(#row.records == 2 and row.title == "Task" and row.cwd == "/tmp" and not row.agent_session_name)

-- The same server can have two addresses. IDs alone do not establish that
-- two independent servers with restored sessions are the same destination.
local combined = discovery.combine(
	{ { server_id = "original", session_id = "work", block_id = "shell" } },
	{ { label = "alias" }, { label = "copy" } },
	{
		alias = { { server = "alias", server_id = "original", session_id = "work", block_id = "shell" } },
		copy = { { server = "copy", server_id = "independent", session_id = "work", block_id = "shell" } },
	}
)
assert(#combined == 2 and not combined[1].server and combined[2].server == "copy")

local function reported(app)
	return { records = { { state = "working", app = app } } }
end

local reports = {
	{
		blocks = {
			reported("codex"),
			reported("pi"),
			reported("crush"),
			reported("opencode"),
			reported("claude-code"),
			reported("private"),
		},
	},
}
local defaults = discovery.rows(reports, {})
assert(#defaults == 5)
assert(defaults[2].agent == "Pi" and defaults[3].agent == "Crush" and defaults[4].agent == "OpenCode")
assert(defaults[5].agent == "Claude Code" and defaults[5].application == "claude-code")

discovery.configure({
	agents = { include = { private = "Custom", codex = "Override" }, exclude = { "codex" } },
	hosts = { include = { "studio", "local" }, exclude = { "local" } },
})
assert(#discovery.snapshot() == 0)
assert(not discovery.enabled("unknown") and discovery.enabled("studio"))
local selected = discovery.rows(reports, {}, "studio")
assert(#selected == 1 and selected[1].agent == "Custom")
assert(not pcall(discovery.configure, { hosts = { exclude = { studio = true } } }))
assert(not pcall(discovery.configure, { hosts = { excldue = { "studio" } } }))
assert(not pcall(discovery.configure, { rex_executable = "relative/rex" }))
assert(not pcall(discovery.configure, { rex_executable = false }))

local placed = reported("private")
placed.window_id = "tab-without-label"
local tabs = discovery.rows({ { blocks = { placed, reported("private") } } }, {})
assert(tabs[1].tab == nil and tabs[2].tab == "Detached")
