-- Use the same key for configured pairs and live apps. Labels alone can
-- be shared, and client IDs can change when the app reconnects.
local function identity(p, info)
	info = info or p
	if not info.label or info.label == "" or not info.platform or info.platform == "" then
		return
	end
	local key = { p.kind, info.platform, info.label }
	if p.kind == "peer" and p.uid then
		key[4] = p.uid
	elseif p.kind == "tailscale" and p.user_id and p.user_id ~= "" and p.node and p.node ~= "" then
		key[4], key[5] = p.user_id, p.node
	else
		return
	end
	return rex.json.encode(key)
end

local function connected(client)
	return client.connection_state == "connected" and client.info and client.info.kind == "app"
end

local function same_device(a, b)
	return a.kind == "tailscale"
		and b.kind == a.kind
		and a.user_id
		and a.user_id ~= ""
		and a.user_id == b.user_id
		and a.node
		and a.node ~= ""
		and a.node == b.node
end

-- The worker runs on the block host. Its principal identifies the invoking
-- machine only for a local peer. A remote caller must match its own node.
local function same_origin(source, dest, worker)
	if source.kind == "peer" then
		if dest.kind == "peer" then
			return worker.kind == "peer"
				and source.uid
				and source.uid == dest.uid
				and source.pid
				and source.pid > 0
				and source.pid == dest.pid
		end
		return same_device(worker, dest)
	end
	return same_device(source, dest)
end

local function automatic(id, apps, peers)
	local source
	for _, app in ipairs(apps.clients or {}) do
		if app.client_id == id and connected(app) then
			source = app
		end
	end
	assert(source and source.principal and source.info.platform and source.info.name, "Invoking app unavailable")
	local function matches(app)
		return connected(app)
			and app.info.platform == source.info.platform
			and app.info.name == source.info.name
			and app.info.label == source.info.label
	end
	for _, app in ipairs(apps.clients or {}) do
		if app ~= source and matches(app) then
			local a, b = source.principal, app.principal or {}
			if (a.kind == "peer" and b.kind == "peer") or same_device(a, b) then
				error("Multiple matching source apps")
			end
		end
	end
	local found
	for _, app in ipairs(peers.clients or {}) do
		if matches(app) and same_origin(source.principal, app.principal or {}, peers.worker or {}) then
			assert(not found, "Multiple matching destination apps")
			found = app.client_id
		end
	end
	assert(found, "Connect this app to the destination server")
	return found
end

local function index(clients)
	local by_id, unique = {}, {}
	for _, client in ipairs(clients) do
		if connected(client) then
			local id, key = client.client_id, identity(client.principal or {}, client.info)
			by_id[id] = key or false
			if key then
				unique[key] = unique[key] == nil and id or false
			end
		end
	end
	return by_id, unique
end

return function(target, id, apps, peers, learned)
	if not target.client_pairs and not target.clients then
		return automatic(id, apps, peers)
	end
	learned = learned or {}
	local configured = {}
	if target.client_pairs then
		assert(not target.clients, "Configure either client_pairs or clients")
		local used = {}
		for _, pair in ipairs(target.client_pairs) do
			local source = assert(identity(pair.source or {}), "Incomplete source identity")
			local dest = assert(identity(pair.destination or {}), "Incomplete destination identity")
			assert(not configured[source] and not used[dest], "Duplicate client pairing")
			configured[source], used[dest] = dest, true
		end
	end

	local sources, unique_source = index(apps.clients or {})
	local source = sources[id]
	if target.client_pairs then
		local key = source and unique_source[source] == id and configured[source]
		assert(key, "No unique source app matches client_pairs")
		local _, matches = index(peers.clients or {})
		local destination = assert(matches[key], "No unique destination app matches client_pairs")
		return destination
	end
	local original = target.clients and target.clients[id]
	local pair = source and unique_source[source] == id and learned[source]
	if not original then
		assert(pair, "No destination connection configured for this client")
		assert(sources[pair.id] == nil, "Original source client is still connected")
	elseif pair and pair.id ~= id then
		-- Never borrow another configured client's learned destination.
		pair = nil
	end

	local destinations, unique_dest = index(peers.clients or {})
	local dest = original
	if not dest or destinations[dest] == nil then
		dest = pair and unique_dest[pair.destination]
		if dest then
			for configured_source, configured_dest in pairs(target.clients) do
				if configured_dest == dest and configured_source ~= pair.id then
					error("Destination is paired with a different source client")
				end
			end
		end
	end
	assert(dest, "Check the destination client ID in agents/target.lua and reload. No unique connected match.")
	if original and dest == original and source and unique_source[source] == id then
		local key = destinations[dest]
		if key and unique_dest[key] == dest then
			return dest, source, { id = id, destination = key }
		end
	end
	return dest
end
