-- Access policy comes from server.toml. Keep credentials out of this file.
Config = {
	refreshCooldownSeconds = 15,
}

D = D or {}
D.locales = {}
D.sessions = {}

function D.text(key, ...)
	local words = D.locales[D.locale] or D.locales.en
	return string.format(words[key] or D.locales.en[key], ...)
end

function D.event(name, ...)
	emit("leonidamp:discord:" .. name, ...)
end
