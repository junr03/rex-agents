-- Copy to agents/target.lua alongside the installed block. Use full Rex IDs.
return {
	label = "Jump to demo",
	session_id = "session:REPLACE_ME",
	block_id = "block:REPLACE_ME",

	-- If another server owns the target session, set both fields below.
	-- Identify each Mac's two connections explicitly, even if labels match.
	-- server = "studio",
	-- clients = { ["client:SOURCE_ID"] = "client:DESTINATION_ID" },
}
