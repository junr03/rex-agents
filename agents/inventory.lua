return function(client_id, source_id, previous)
	local rows, source = {}, nil
	for _, session in ipairs(assert(rex.call("session.list", {})).sessions or {}) do
		local args = { session_id = session.session_id }
		for _, block in ipairs(assert(rex.call("session.list_blocks", args)).blocks or {}) do
			if block.block_id == source_id then
				source = block.window_id
			end
			if block.flavor == "com.junr03.agents" and block.window_id then
				rows[#rows + 1] = {
					session_id = session.session_id,
					block_id = block.block_id,
					session = session.label or session.session_id,
					label = block.label or "Agents",
					window_id = block.window_id,
				}
			end
		end
	end
	if rows[1] then
		local result = rex.call("block.method", {
			session_id = rows[1].session_id,
			block_id = rows[1].block_id,
			method = "last_jump",
			args = { client_id = client_id },
		})
		if result and result.last and (not previous or result.last.at > previous.at) then
			previous = result.last
		end
	end
	return { rows = rows, last = previous }, source
end
