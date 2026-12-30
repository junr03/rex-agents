-- A placement can change without changing the execution-host identity.
return function(a, b)
	return a.host_id == b.host_id and a.application == b.application and a.conversation_id == b.conversation_id
end
