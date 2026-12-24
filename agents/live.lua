local discovery = require("agents.discovery")
local state = require("agents.state")
local notice = require("agents.notice")
local live = {}

-- One subscription per server for the plugin, independent selections per block.
local blocks, servers, snapshots = {}, {}, {}
local unreachable = {}
local rows, err
local generation, pending, subscription = 0, false, nil

local function publish(recovered)
	for _, b in pairs(blocks) do
		local cache = b.cache
		if recovered and cache.reason == "unreachable" and cache.notice_target.server == recovered then
			notice.clear(cache)
		end
		if not cache.notice_target then
			cache.message = err
		end
		cache.unreachable = unreachable
		state.update(cache, discovery.combine(rows, servers, snapshots))
		b:redraw()
	end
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
		local current, failure = discovery.snapshot()
		if version == generation then
			rows, err = current, failure
			publish()
		end
	end)
end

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
		discovery.remote(host, active, function(result)
			local recovered = result and unreachable[label] and label
			if result then
				snapshots[label], unreachable[label] = result, nil
				delay = 0.5
			else
				unreachable[label] = true
				for _, row in ipairs(snapshots[label] or {}) do
					row.unreachable = true
				end
				rex.after(delay, start)
				delay = math.min(30, delay * 2)
			end
			publish(recovered)
		end)
	end
	start()
end

function live.refresh()
	invalidate()
	local token = {}
	subscription = token
	-- Never wait for a config action under a block timer. An Enter binding
	-- may already hold the config lock and be requesting get_selection.
	rex.after(0.01, function()
		if subscription ~= token then
			return
		end
		local current = discovery.servers()
		if subscription ~= token then
			return
		end
		local retained, registered, offline = {}, {}, {}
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
		rows, snapshots, unreachable = nil, {}, {}
		subscription = nil
		rex.after(0.01, function()
			if not next(blocks) then
				stop()
				servers = {}
			end
		end)
	end
end

require("agents.events")(function(_, event)
	if event.type == "block_closed" and blocks[event.block_id] then
		live.stop(blocks[event.block_id])
	elseif event.type == "hosts_changed" and next(blocks) then
		live.refresh()
	else
		invalidate()
	end
end)

return live
