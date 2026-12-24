-- Only the server hosting the block handles its native shortcuts.
return function(version)
	if type(version) ~= "string" then
		return
	end
	local major, minor, patch, suffix = version:match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
	if not major then
		return
	end
	major, minor = tonumber(major), tonumber(minor)
	if major < 1 or (major == 1 and minor < 1) then
		return version
	end
	if major == 1 and minor == 1 and tonumber(patch) == 0 then
		local preview = suffix:match("^%-preview%.(%d+)")
		if preview and tonumber(preview) < 4 then
			return version
		end
	end
end
