-- Principal shapes reported by client.list and server.whoami on macOS.
local resolve = require("agents.pairing")
local function app(id, principal)
	return {
		client_id = id,
		connection_state = "connected",
		info = { kind = "app", platform = "macos", name = "Rex", label = "Laptop" },
		principal = principal,
	}
end

local mac = { kind = "tailscale", user_id = "user", node = "mac" }
local other = { kind = "tailscale", user_id = "user", node = "other" }
local source = app("source", { kind = "peer", uid = 501, pid = 100 })
local apps = { clients = { source } }
local receiver = app("receiver", mac)
local bystander = app("other", other)
local peers = { clients = { bystander, receiver }, worker = mac }
local function jump()
	return resolve({}, "source", apps, peers)
end

assert(jump() == "receiver")
receiver.connection_state = "lost"
assert(not pcall(jump))
peers.clients[3] = app("reconnected", mac)
assert(jump() == "reconnected")
receiver.connection_state = "connected"
assert(not pcall(jump))
peers.clients[3] = nil
peers.worker = nil
assert(not pcall(jump))
peers.worker = { kind = "tailscale", user_id = "different", node = "mac" }
assert(not pcall(jump))

-- A remote caller's own device takes precedence over the worker's device.
source.principal = mac
peers.worker = other
assert(jump() == "receiver")
apps.clients[2] = app("second", mac)
assert(not pcall(jump))
