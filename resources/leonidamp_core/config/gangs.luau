-- Gangs: like jobs, without salaries or duty. "none" must stay.

Config.gangs = {
	none = { label = "None", grades = { { name = "none", label = "None" } } },
	causeway = {
		label = "Causeway Crew",
		grades = {
			{ name = "runner", label = "Runner" },
			{ name = "soldier", label = "Soldier" },
			{ name = "boss", label = "Boss", isBoss = true },
		},
	},
	saltwater = {
		label = "Saltwater Kings",
		grades = {
			{ name = "runner", label = "Runner" },
			{ name = "soldier", label = "Soldier" },
			{ name = "boss", label = "Boss", isBoss = true },
		},
	},
}
