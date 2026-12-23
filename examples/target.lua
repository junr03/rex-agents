-- Copy to agents/target.lua alongside the installed block. Use full Rex IDs.
return {
	label = "Jump to demo",
	session_id = "session:REPLACE_ME",
	block_id = "block:REPLACE_ME",

	-- If another server owns the target session, set both fields below.
	-- Pair live IDs once. A successful jump learns unique matches for
	-- reconnects until the next config reload. See docs/navigation.md.
	-- server = "studio",
	-- clients = { ["client:SOURCE_ID"] = "client:DESTINATION_ID" },
}
