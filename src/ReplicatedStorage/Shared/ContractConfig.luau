--[==[
	ContractConfig
	Add contracts to this list and they appear on the Operations contract board.
	Example:
	{ id = "nightglass", title = "Operation Nightglass", location = "Docks",
	  teamSize = "1-4", difficulty = "Hard", description = "Recover the drive." },
]==]
return {
	Contracts = {
		{
			id = "nightglass",
			title = "Operation Nightglass",
			location = "Docks",
			teamSize = "1-4",
			difficulty = "Hard",
			description = "Infiltrate the docks and recover the stolen drive before extraction.",
			reward = 500,
		},
		{
			id = "ironclad",
			title = "Ironclad",
			location = "Industrial District",
			teamSize = "2-6",
			difficulty = "Extreme",
			description = "Neutralize the heavy armor convoy.",
			reward = 800,
		},
		{
			id = "shadowveil",
			title = "Shadow Veil",
			location = "Downtown",
			teamSize = "1-2",
			difficulty = "Medium",
			description = "Stealth reconnaissance of enemy comms array.",
			reward = 350,
		},
		{
			id = "breakout",
			title = "Breakout",
			location = "Black Site",
			teamSize = "2-4",
			difficulty = "Hard",
			description = "Extract the high-value detainee.",
			reward = 600,
		},
		{
			id = "deadfall",
			title = "Deadfall",
			location = "Power Plant",
			teamSize = "1-3",
			difficulty = "Medium",
			description = "Sabotage the facility and escape.",
			reward = 450,
		},
	},
}
