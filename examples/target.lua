-- Copy to agents/target.lua alongside the installed block. Use full Rex IDs.
return {
	label = "Jump to demo",
	session_id = "session:REPLACE_ME",
	block_id = "block:REPLACE_ME",

	-- For remote jumps, set server and one pair per Mac. Copy the fields
	-- from each server's client list. Keep these details in the local copy.
	-- server = "studio",
	-- client_pairs = {
	--     {
	--         source = { kind = "peer", uid = 501, platform = "macos", label = "My Mac" },
	--         destination = {
	--             kind = "tailscale", user_id = "REPLACE_ME", node = "REPLACE_ME",
	--             platform = "macos", label = "My Mac",
	--         },
	--     },
	-- },
}
