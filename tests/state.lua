local discovery = require("agents.discovery")
local state = require("agents.state")

assert(state.age(nil, 0) == "")
assert(state.age("1970-01-01T01:00:00+01:00", 59) == "now")
assert(state.age("1969-12-31T19:00:00-05:00", 60) == "1m ago")
assert(state.age("1970-01-01T00:00:00Z", 7200) == "2h ago")
assert(state.age("1970-01-01T00:00:00Z", 86400) == "1d ago")

local function rows(blocks)
	return discovery.rows({ { session_id = "work", blocks = blocks } }, {})
end

local function block(id, status, time, ...)
	return { block_id = id, records = { { app = "codex", state = status, updated_at = time }, ... } }
end

local cache = {}
state.update(
	cache,
	rows({
		block(
			"parent",
			"working",
			nil,
			{ id = "a", effective_app = "codex", state = "error" },
			{ id = "b", app = "codex", state = "done" },
			{ id = "c", state = "blocked" }
		),
		block("waiting", "idle", nil, { id = "worker", effective_app = "codex", state = "blocked" }),
		block("gone", "clear"),
		block(
			"workers",
			"clear",
			nil,
			{ id = "a", app = "codex", state = "idle" },
			{ id = "b", app = "codex", state = "error" }
		),
		block("finished", "done"),
		block("ready", "idle"),
	})
)
assert(#cache.rows == 5)
for i, group in ipairs({ "Awaiting input", "Error", "Done", "Working", "Idle" }) do
	assert(cache.rows[i].group == group)
end
local parent = cache.rows[4]
assert(parent.block_id == "parent" and parent.children == 2)
assert(parent.child_states.error == 1 and parent.child_states.done == 1)
assert(cache.rows[2].block_id == "workers" and cache.rows[2].children == 2)

state.update(
	cache,
	rows({
		block("z", "idle", "2026-01-01T00:00:00Z"),
		block("a", "idle", "2025-12-31T19:00:00-05:00"),
		block(
			"b",
			"idle",
			"2026-01-01T03:00:00+03:00",
			{ id = "task", app = "codex", state = "done", updated_at = "2025-12-31T19:00:00.000001-05:00" }
		),
	})
)
assert(cache.rows[1].block_id == "b" and cache.rows[1].updated_at == "2025-12-31T19:00:00.000001-05:00")
assert(cache.rows[2].block_id == "a" and cache.rows[3].block_id == "z")

cache = {}
state.update(cache, {})
state.update(cache, rows({ block("a", "done"), block("b", "idle") }))
assert(cache.selected.block_id == "a")
state.update(cache, rows({ block("b", "error"), block("a", "working") }))
assert(cache.selected == cache.rows[2] and state.index(cache) == 2)
local replacement = rows({ block("a", "working"), block("b", "error") })
replacement[1].server = "other"
state.update(cache, replacement)
assert(not cache.selected)
state.update(cache, rows({ block("a", "done") }))
assert(not cache.selected)
state.move(cache, "next")
assert(cache.selected.block_id == "a")
state.update(cache, rows({ block("b", "error"), block("a", "idle") }))
state.move(cache, "previous")
assert(cache.selected.block_id == "b")
state.move(cache, "last")
assert(cache.selected.block_id == "a")
state.move(cache, "first")
assert(cache.selected.block_id == "b")

local outage = rows({ block("urgent", "blocked"), block("healthy", "idle"), block("stale", "working") })
outage[1].server, outage[1].unreachable = "owner", true
outage[3].server, outage[3].unreachable = "owner", true
local offline = { grace = { owner = true } }
state.update(offline, outage)
assert(offline.rows[1].block_id == "urgent" and offline.rows[1].group == "Awaiting input")
assert(offline.rows[1].unreachable and offline.rows[2].block_id == "stale")
offline.grace = nil
state.update(offline, outage)
assert(offline.rows[1].block_id == "healthy")
assert(offline.rows[2].group == "Unreachable" and offline.rows[3].group == "Unreachable")

local first, second = block("a", "working"), block("b", "idle")
second.cwd = "/work/架構"
second.records[1].title = "Fix [regression]"
second.host = "North"
cache = {}
state.update(cache, rows({ first, second }))
state.filter(cache, "REGRESSION]")
assert(#cache.rows == 1 and cache.rows[1].block_id == "b" and not cache.selected)
state.move(cache, "next")
state.update(cache, rows({ second, first }))
assert(#cache.rows == 1 and cache.selected == cache.rows[1])
for _, query in ipairs({ "north", "架構", "Codex", "[", "work/" }) do
	state.filter(cache, query)
	assert(cache.selected.block_id == "b")
end
state.update(cache, rows({ first }))
state.filter(cache, "")
assert(#cache.rows == 1 and not cache.selected)

local routes = { { label = "first" }, { label = "second" } }
local original, alias = rows({ block("same", "working") })[1], rows({ block("same", "done") })[1]
original.server, original.server_id = "first", "owner"
alias.server, alias.server_id = "second", "owner"
local selection = {}
state.update(selection, { original })
original.unreachable = true
state.update(selection, discovery.combine({}, routes, { first = { original }, second = { alias } }))
assert(#selection.rows == 1 and selection.rows[1] == alias and selection.selected == alias)
local copy = rows({ block("same", "working") })[1]
copy.server, copy.server_id = "second", "different"
state.update(selection, { copy })
assert(not selection.selected)
