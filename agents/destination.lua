-- Explicit method arguments name a registered route. Retained UI selection
-- can follow another alias only when Rex identifies the same server.
return function(a, b, explicit)
	if a and b and (a.parked or b.parked) then
		return a.parked
			and b.parked
			and a.host_id == b.host_id
			and a.application == b.application
			and a.conversation_id == b.conversation_id
	end
	if not a or not b or a.session_id ~= b.session_id or a.block_id ~= b.block_id then
		return false
	end
	if explicit then
		return a.server == b.server and (not b.server_id or a.server_id == b.server_id)
	end
	if a.server_id or b.server_id then
		return a.server_id == b.server_id
	end
	return a.server == b.server
end
