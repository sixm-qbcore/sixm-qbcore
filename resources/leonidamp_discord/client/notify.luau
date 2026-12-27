-- Display only. The client never supplies an identity or a role.
net.on("leonidamp:discord:notice", function(text)
	if type(text) ~= "string" then return end
	if not call("leonidamp_core", "discordNotice", text) then ui.notify(text, 5000) end
end)
