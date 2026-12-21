-- Jobs. Grades start at 0. `isBoss` opens the company menu (leonidamp_society).
-- society: the job has a shared account. offDutyPay: paid off duty too.
-- Another resource can add one with LeonidaMP.registerJob(name, {...}) in the same shape.

Config.jobs = {
	unemployed = {
		label = "Unemployed",
		defaultDuty = true,
		offDutyPay = true,
		grades = { { name = "unemployed", label = "Unemployed", salary = 50 } },
	},
	police = {
		label = "Police",
		type = "law",
		society = true,
		grades = {
			{ name = "cadet", label = "Cadet", salary = 400 },
			{ name = "officer", label = "Officer", salary = 550 },
			{ name = "sergeant", label = "Sergeant", salary = 700 },
			{ name = "lieutenant", label = "Lieutenant", salary = 850 },
			{ name = "chief", label = "Chief", salary = 1100, isBoss = true },
		},
	},
	ambulance = {
		label = "Ambulance",
		type = "medical",
		society = true,
		grades = {
			{ name = "trainee", label = "Trainee", salary = 400 },
			{ name = "paramedic", label = "Paramedic", salary = 600 },
			{ name = "doctor", label = "Doctor", salary = 850 },
			{ name = "chief", label = "Head doctor", salary = 1100, isBoss = true },
		},
	},
	mechanic = {
		label = "Mechanic",
		type = "mechanic",
		society = true,
		grades = {
			{ name = "apprentice", label = "Apprentice", salary = 300 },
			{ name = "mechanic", label = "Mechanic", salary = 500 },
			{ name = "owner", label = "Garage owner", salary = 750, isBoss = true },
		},
	},
	taxi = {
		label = "Taxi",
		society = true,
		grades = {
			{ name = "driver", label = "Driver", salary = 350 },
			{ name = "owner", label = "Owner", salary = 600, isBoss = true },
		},
	},
	fisher = {
		label = "Fisher",
		society = true,
		grades = {
			{ name = "deckhand", label = "Deckhand", salary = 250 },
			{ name = "owner", label = "Owner", salary = 500, isBoss = true },
		},
	},
	courier = {
		label = "Courier",
		society = true,
		grades = {
			{ name = "courier", label = "Courier", salary = 250 },
			{ name = "owner", label = "Owner", salary = 500, isBoss = true },
		},
	},
	cardealer = {
		label = "Car dealer",
		society = true,
		grades = {
			{ name = "seller", label = "Salesperson", salary = 350 },
			{ name = "owner", label = "Owner", salary = 650, isBoss = true },
		},
	},
}
