local discovery = require("agents.discovery")
local state = require("agents.state")
local notice = require("agents.notice")
local live = {}
local index = require("agents.index")

-- One subscription per server for the plugin, independent selections per block.
local blocks, servers, snapshots = {}, {}, {}
local unreachable, grace = {}, {}
local outage_grace_seconds = 2
local rows, err
local delay_local = 0.5
local generation, pending, subscription = 0, false, nil

local history, local_host
local histories, host_ids = {}, {}

local function route(row)
	if not row.host_id or not row.conversation_id or row.unreachable or not discovery.enabled(row.server) then
		return
	end
	if row.host_id == local_host and history then
		return history
	end
	for _, host in ipairs(servers) do
		local label = host.label
		if host_ids[label] == row.host_id and histories[label] and not unreachable[label] then
			return histories[label], label
		end
	end
end

function live.owner(id)
	if id and local_host == id and discovery.enabled() then
		return { local_server = true }
	end
	for _, host in ipairs(discovery.servers()) do
		if id and host_ids[host.label] == id and not unreachable[host.label] then
			return host
		end
	end
end

function live.suggestions(assigned)
	local names, seen = {}, {}
	local function add(name)
		local key = name:lower()
		if not seen[key] then
			seen[key] = true
			table.insert(names, name)
		end
	end
	for _, name in ipairs(assigned or {}) do
		add(name)
	end
	local function collect(label, host_id, entries)
		if not host_id or unreachable[label] or not discovery.enabled(label) then
			return
		end
		for _, entry in pairs(entries or {}) do
			if entry.host_id == host_id and discovery.tracks(entry.application) then
				for _, name in ipairs(entry.tags or {}) do
					add(name)
				end
			end
		end
	end
	collect("local", local_host, history)
	for _, host in ipairs(servers) do
		collect(host.label, host_ids[host.label], histories[host.label])
	end
	table.sort(names, function(a, b)
		return a:lower() < b:lower()
	end)
	return names
end

function live.can_tag(row)
	return route(row) ~= nil
end

function live.edit_tags(row, name, batch)
	local entries, label = route(row)
	if not entries then
		return false
	end
	local result = rex.call("client.action", {
		action = label and "agents_route_tag" or "agents_toggle_tag",
		args = {
			label = label,
			host_id = row.host_id,
			application = row.application,
			conversation_id = row.conversation_id,
			tag = name,
			batch = batch and rex.json.encode(batch),
			parked = row.parked,
		},
	})
	if label then
		live.refresh()
	else
		live.invalidate()
	end
	local reply = result and result.result
	return reply and reply.ok, reply and reply.stale
end

local function identity(row)
	if row.conversation_id and row.host_id then
		return row.host_id .. "/" .. row.application .. "/" .. row.conversation_id
	end
end

-- A remote terminal also has a detached backing block on its execution host.
local function reconcile(sources)
	local combined, positions, placed = {}, {}, {}
	for _, row in ipairs(sources) do
		local id = identity(row)
		if id then
			positions[id] = true
			if row.window_id then
				placed[row.block_id] = id
			end
		end
	end
	for _, row in ipairs(sources) do
		local entries = not row.window_id and route(row)
		local entry = entries and entries[row.application .. "/" .. row.conversation_id]
		local backing = entry
			and entry.detached
			and entry.block_id == row.block_id
			and entry.owner_block_id
			and placed[entry.owner_block_id] == identity(row)
		if not backing then
			table.insert(combined, row)
		end
	end
	return combined, positions
end

local function append_history(combined, positions)
	local seen = {}
	local function add(label, host_id, entries)
		if not host_id or not entries or seen[host_id] then
			return
		end
		seen[host_id] = true
		for _, row in pairs(entries) do
			if
				row.parked
				and not row.archived
				and row.host_id == host_id
				and discovery.tracks(row.application)
				and not positions[identity(row)]
			then
				row.server, row.host = label, label or "local"
				row.unreachable = unreachable[row.host]
				row.agent, row.label = discovery.agent(row.application), row.conversation_id
				table.insert(combined, row)
			end
		end
	end
	add(nil, local_host, history)
	for _, host in ipairs(servers) do
		if not unreachable[host.label] then
			add(host.label, host_ids[host.label], histories[host.label])
		end
	end
	for _, host in ipairs(servers) do
		if unreachable[host.label] then
			add(host.label, host_ids[host.label], histories[host.label])
		end
	end
end

local function publish(recovered)
	if recovered then
		grace[recovered] = nil
	end
	local combined, positions = reconcile(discovery.combine(rows, servers, snapshots))
	for _, row in ipairs(combined) do
		local entries = route(row)
		local entry = entries and entries[row.application .. "/" .. row.conversation_id]
		if not row.unreachable and not unreachable[row.host] then
			row.tags = nil
		end
		if entry and entry.host_id == row.host_id then
			row.tags = entry.tags
		end
	end
	append_history(combined, positions)
	for _, b in pairs(blocks) do
		local cache = b.cache
		if recovered and cache.reason == "unreachable" and (cache.notice_target.server or "local") == recovered then
			notice.clear(cache)
		end
		if not cache.notice_target then
			cache.message = not grace["local"] and err or nil
		end
		cache.unreachable = unreachable
		cache.grace = grace
		state.update(cache, combined)
		b:redraw()
	end
end

local function mark_offline(label, snapshot)
	if unreachable[label] then
		return
	end
	-- Block jumps immediately. Only delay the visual change, once per outage.
	unreachable[label] = true
	for _, row in ipairs(snapshot or {}) do
		row.unreachable = true
	end
	local token = {}
	grace[label] = token
	rex.after(outage_grace_seconds, function()
		if grace[label] == token then
			grace[label] = nil
			publish()
		end
	end)
end

local function invalidate()
	generation = generation + 1
	if pending or not next(blocks) then
		return
	end
	pending = true
	rex.after(0.01, function()
		pending = false
		if not next(blocks) then
			return
		end
		local version = generation
		local current, failure, host_id = discovery.snapshot()
		if version == generation then
			err = failure
			if current then
				local_host = host_id
				history = host_id and index.visible(index.read() or {}, host_id)
				local recovered = unreachable["local"]
				rows, unreachable["local"], delay_local = current, nil, 0.5
				publish(recovered and "local")
			else
				mark_offline("local", rows)
				publish()
				rex.after(delay_local, function()
					if generation == version then
						invalidate()
					end
				end)
				delay_local = math.min(30, delay_local * 2)
			end
		end
	end)
end

live.invalidate = invalidate

local function stop()
	subscription = nil
	for _, host in ipairs(servers) do
		discovery.stop(host)
	end
end

local function subscribe(host, token)
	local label, delay = host.label, 0.5
	local function active()
		return subscription == token
	end
	local function start()
		discovery.remote(host, active, function(result, _, host_id, entries)
			local recovered = result and unreachable[label] and label
			if result then
				snapshots[label], unreachable[label] = result, nil
				host_ids[label], histories[label] = host_id, entries
				delay = 0.5
			else
				mark_offline(label, snapshots[label])
				rex.after(delay, start)
				delay = math.min(30, delay * 2)
			end
			publish(recovered)
		end)
	end
	start()
end

-- Refresh relative times without rescanning servers.
local function tick(token)
	rex.after(30, function()
		if subscription ~= token then
			return
		end
		for _, b in pairs(blocks) do
			b:redraw()
		end
		tick(token)
	end)
end

local function watch_tags(token, previous)
	rex.after(1, function()
		if subscription ~= token or not local_host then
			return
		end
		local reply = rex.call("client.action", { action = "agents_metadata_revision", args = {} })
		local revision = reply and reply.result and reply.result.revision
		if subscription ~= token or not revision then
			return
		end
		if revision ~= previous then
			history = index.visible(index.read() or {}, local_host)
			publish()
		end
		watch_tags(token, revision)
	end)
end

function live.refresh()
	invalidate()
	local token = {}
	subscription = token
	tick(token)
	if discovery.enabled() then
		watch_tags(token)
	end
	rex.after(0.01, function()
		if subscription ~= token then
			return
		end
		local current = discovery.servers()
		if subscription ~= token then
			return
		end
		local retained, registered, offline = {}, {}, { ["local"] = unreachable["local"] }
		for _, host in ipairs(current) do
			retained[host.label] = snapshots[host.label]
			registered[host.label] = true
			offline[host.label] = unreachable[host.label]
		end
		local previous = servers
		servers, snapshots, unreachable = current, retained, offline
		if rows then
			publish()
		end
		for _, host in ipairs(previous) do
			if not registered[host.label] then
				grace[host.label] = nil
				discovery.stop(host)
			end
		end
		for _, host in ipairs(current) do
			subscribe(host, token)
		end
	end)
end

function live.start(b)
	local first = not next(blocks)
	blocks[b.id] = b
	if first then
		live.refresh()
	else
		invalidate()
	end
end

function live.stop(b)
	blocks[b.id] = nil
	if not next(blocks) then
		generation = generation + 1
		grace = {}
		history, local_host = nil, nil
		histories, host_ids = {}, {}
		rows, snapshots, unreachable, err, delay_local = nil, {}, {}, nil, 0.5
		subscription = nil
		rex.after(0.01, function()
			if not next(blocks) then
				stop()
				servers = {}
			end
		end)
	end
end

local listener = require("agents.listener")
require("agents.events")(function(ctx, event, name)
	if
		name == "terminal.program_resume_changed"
		or name == "terminal.program_status_changed"
		or name == "terminal.program_status_removed"
	then
		listener.observe(ctx, event, name, invalidate)
	end
	if event.type == "block_closed" and blocks[event.block_id] then
		live.stop(blocks[event.block_id])
	elseif event.type == "hosts_changed" and next(blocks) then
		live.refresh()
	else
		invalidate()
	end
end)

rex.after(0, listener.reconcile)
return live
