--[==[
	WeaponConfig
	Data-driven weapon definitions. Adding a weapon = adding one entry here.
	The viewmodel, the weapon controller and the server-side validation all read
	from this table, so no framework code changes when the arsenal grows.

	Distances are studs, angles are degrees, times are seconds.
]==]

local WeaponConfig = {}

WeaponConfig.Weapons = {
	Rifle_Standard = {
		displayName = "ZR-7 Vanguard",
		shortName = "ZR-7",
		model = "rifle",
		equipTime = 0.35,
		soundPitch = 1,
		-- hand positions in weapon space: first person, then third person
		grips = {
			fpRight = Vector3.new(0.03, -0.2, 0.13), fpLeft = Vector3.new(-0.04, -0.11, -0.6), fpMag = Vector3.new(-0.04, -0.36, -0.05),
			right = Vector3.new(0, -0.2, 0.12), left = Vector3.new(0, -0.1, -0.42), mag = Vector3.new(0, -0.36, -0.05),
		},
		third = {
			hip = Vector3.new(0.35, -0.45, -0.85), ads = Vector3.new(0.15, 0.15, -0.85), sprint = Vector3.new(0.1, -0.75, -0.6),
			sprintTurn = CFrame.Angles(math.rad(20), math.rad(55), math.rad(10)),
		},
		category = "Assault Rifle",

		-- Firing behaviour
		fireMode = "auto", -- "semi" | "burst" | "auto"
		burstCount = 3, -- shots per trigger pull (burst mode only)
		rpm = 620,
		damage = 22,
		headshotMultiplier = 1.75,
		range = 600,

		-- Ammunition
		magSize = 30,
		reserveSize = 150,
		reloadTime = 2.3,

		-- Accuracy: half-angle of the fire cone, degrees
		spreadHip = 2.0,
		spreadAds = 0.35,

		-- Aiming
		adsFov = 55,
		adsTime = 0.16,

		-- Recoil: distinct per-shot pattern (pitchKick, yawKick) in degrees.
		recoil = {
			pattern = {
				{0.55, 0.06}, {0.62, -0.08}, {0.68, 0.12}, {0.72, -0.16}, {0.75, 0.20},
				{0.70, 0.30}, {0.65, -0.34}, {0.60, 0.40}, {0.56, -0.44}, {0.50, 0.50},
			},
			recovery = 9,
			viewKick = 0.45,
			viewKickRecovery = 15,
		},

		handling = {
			sightHeight = 0.17,
			hipCFrame = CFrame.new(0.95, -0.95, -1.15) * CFrame.Angles(math.rad(3), math.rad(-6), 0),
			adsCFrame = CFrame.new(0, -0.17, -0.55),
			sprintCFrame = CFrame.new(0.75, -1.05, -0.85) * CFrame.Angles(math.rad(28), math.rad(24), math.rad(8)),
			swayAmount = 1,
			bobAmount = 1,
		},

		colors = {
			body = Color3.fromRGB(45, 47, 52),
			accent = Color3.fromRGB(24, 25, 28),
			detail = Color3.fromRGB(96, 102, 110),
		},

		soundId = "rbxassetid://123769276894569",
		soundVolume = 0.2,
		textureId = "rbxassetid://0",  -- placeholder: upload gun texture in Roblox Studio
	},

	SMG_Specter = {
		displayName = "VX-4 Specter",
		shortName = "VX-4",
		model = "smg",
		equipTime = 0.25,
		soundPitch = 1.28,
		grips = {
			fpRight = Vector3.new(0.03, -0.19, 0.12), fpLeft = Vector3.new(-0.03, -0.14, -0.45), fpMag = Vector3.new(-0.04, -0.35, -0.06),
			right = Vector3.new(0, -0.19, 0.12), left = Vector3.new(0, -0.12, -0.36), mag = Vector3.new(0, -0.35, -0.06),
		},
		third = {
			hip = Vector3.new(0.35, -0.42, -0.82), ads = Vector3.new(0.15, 0.16, -0.82), sprint = Vector3.new(0.1, -0.72, -0.58),
			sprintTurn = CFrame.Angles(math.rad(22), math.rad(52), math.rad(10)),
		},
		category = "SMG",

		fireMode = "auto",
		burstCount = 3,
		rpm = 820,
		damage = 17,
		headshotMultiplier = 1.65,
		range = 380,

		magSize = 35,
		reserveSize = 210,
		reloadTime = 1.85,

		spreadHip = 1.35,
		spreadAds = 0.45,

		adsFov = 60,
		adsTime = 0.12,

		recoil = {
			pattern = {
				{0.38, 0.08}, {0.42, -0.10}, {0.46, 0.12}, {0.48, -0.14},
				{0.44, 0.18}, {0.40, -0.20}, {0.42, 0.22}, {0.38, -0.22},
			},
			recovery = 11,
			viewKick = 0.34,
			viewKickRecovery = 17,
		},

		handling = {
			sightHeight = 0.17,
			hipCFrame = CFrame.new(0.90, -0.90, -1.08) * CFrame.Angles(math.rad(2), math.rad(-5), 0),
			adsCFrame = CFrame.new(0, -0.17, -0.50),
			sprintCFrame = CFrame.new(0.70, -1.00, -0.82) * CFrame.Angles(math.rad(26), math.rad(22), math.rad(8)),
			swayAmount = 0.85,
			bobAmount = 0.9,
		},

		colors = {
			body = Color3.fromRGB(52, 56, 62),
			accent = Color3.fromRGB(22, 24, 27),
			detail = Color3.fromRGB(186, 140, 68),
		},

		soundId = "rbxassetid://123769276894569",
		soundVolume = 0.18,
		textureId = "rbxassetid://0",  -- placeholder: upload gun texture in Roblox Studio
	},

	Carbine_Ghost = {
		displayName = "MK-12 Whisper",
		shortName = "MK-12",
		model = "carbine",
		equipTime = 0.32,
		soundPitch = 0.82,
		grips = {
			fpRight = Vector3.new(0.03, -0.2, 0.13), fpLeft = Vector3.new(-0.04, -0.11, -0.58), fpMag = Vector3.new(-0.04, -0.36, -0.05),
			right = Vector3.new(0, -0.2, 0.12), left = Vector3.new(0, -0.1, -0.42), mag = Vector3.new(0, -0.36, -0.05),
		},
		third = {
			hip = Vector3.new(0.35, -0.45, -0.85), ads = Vector3.new(0.15, 0.15, -0.85), sprint = Vector3.new(0.1, -0.75, -0.6),
			sprintTurn = CFrame.Angles(math.rad(20), math.rad(55), math.rad(10)),
		},
		category = "Carbine",

		fireMode = "burst",
		burstCount = 3,
		rpm = 700,
		damage = 24,
		headshotMultiplier = 1.85,
		range = 650,

		magSize = 30,
		reserveSize = 150,
		reloadTime = 2.0,

		spreadHip = 1.6,
		spreadAds = 0.2,

		adsFov = 52,
		adsTime = 0.15,

		recoil = {
			pattern = {
				{0.42, 0.04}, {0.46, -0.05}, {0.50, 0.06}, {0.48, -0.08},
				{0.46, 0.10}, {0.44, -0.10},
			},
			recovery = 11,
			viewKick = 0.36,
			viewKickRecovery = 16,
		},

		handling = {
			sightHeight = 0.17,
			hipCFrame = CFrame.new(0.94, -0.94, -1.14) * CFrame.Angles(math.rad(3), math.rad(-6), 0),
			adsCFrame = CFrame.new(0, -0.17, -0.54),
			sprintCFrame = CFrame.new(0.75, -1.04, -0.85) * CFrame.Angles(math.rad(28), math.rad(24), math.rad(8)),
			swayAmount = 0.9,
			bobAmount = 0.95,
		},

		colors = {
			body = Color3.fromRGB(64, 70, 58),
			accent = Color3.fromRGB(24, 26, 24),
			detail = Color3.fromRGB(118, 124, 108),
		},

		soundId = "rbxassetid://123769276894569",
		soundVolume = 0.14,
		textureId = "rbxassetid://0",  -- placeholder: upload gun texture in Roblox Studio
	},

	DMR_Marksman = {
		displayName = "M-90 Longshot",
		shortName = "M-90",
		model = "dmr",
		equipTime = 0.42,
		soundPitch = 0.76,
		grips = {
			fpRight = Vector3.new(0.03, -0.2, 0.13), fpLeft = Vector3.new(-0.04, -0.11, -0.62), fpMag = Vector3.new(-0.04, -0.34, -0.05),
			right = Vector3.new(0, -0.2, 0.12), left = Vector3.new(0, -0.1, -0.44), mag = Vector3.new(0, -0.34, -0.05),
		},
		third = {
			hip = Vector3.new(0.35, -0.46, -0.88), ads = Vector3.new(0.15, 0.15, -0.88), sprint = Vector3.new(0.1, -0.76, -0.62),
			sprintTurn = CFrame.Angles(math.rad(18), math.rad(56), math.rad(10)),
		},
		category = "Marksman Rifle",

		fireMode = "semi",
		burstCount = 1,
		rpm = 240,
		damage = 46,
		headshotMultiplier = 2.0,
		range = 900,

		magSize = 15,
		reserveSize = 75,
		reloadTime = 2.4,

		spreadHip = 2.6,
		spreadAds = 0.08,

		adsFov = 38,
		adsTime = 0.2,

		recoil = {
			pattern = {
				{1.35, 0.08}, {1.45, -0.10}, {1.40, 0.12}, {1.50, -0.12},
			},
			recovery = 8,
			viewKick = 0.65,
			viewKickRecovery = 12,
		},

		handling = {
			sightHeight = 0.17,
			hipCFrame = CFrame.new(0.96, -0.96, -1.16) * CFrame.Angles(math.rad(3), math.rad(-6), 0),
			adsCFrame = CFrame.new(0, -0.17, -0.48),
			sprintCFrame = CFrame.new(0.75, -1.06, -0.86) * CFrame.Angles(math.rad(28), math.rad(24), math.rad(8)),
			swayAmount = 1.15,
			bobAmount = 1.05,
		},

		colors = {
			body = Color3.fromRGB(78, 72, 60),
			accent = Color3.fromRGB(26, 26, 28),
			detail = Color3.fromRGB(132, 136, 128),
		},

		soundId = "rbxassetid://123769276894569",
		soundVolume = 0.24,
		textureId = "rbxassetid://0",  -- placeholder: upload gun texture in Roblox Studio
	},

	Pistol_Standard = {
		displayName = "P-9 Sidearm",
		shortName = "P-9",
		category = "Pistol",
		model = "pistol",
		heldScale = 2.1, -- third-person size; small guns vanish inside the hand
		equipTime = 0.2,
		fireMode = "semi",
		burstCount = 1,
		rpm = 380,
		damage = 34,
		headshotMultiplier = 2,
		range = 300,
		magSize = 12,
		reserveSize = 60,
		reloadTime = 1.5,
		spreadHip = 1.4,
		spreadAds = 0.5,
		adsFov = 62,
		adsTime = 0.1,
		recoil = {
			pattern = { {1.5, 0.15}, {1.7, -0.2}, {1.6, 0.25}, {1.8, -0.15} },
			recovery = 12,
			viewKick = 0.6,
			viewKickRecovery = 13,
		},
		handling = {
			sightHeight = 0.13,
			hipCFrame = CFrame.new(0.55, -0.62, -1.2) * CFrame.Angles(math.rad(2), math.rad(-4), 0),
			adsCFrame = CFrame.new(0, -0.13, -0.8),
			sprintCFrame = CFrame.new(0.6, -0.95, -0.95) * CFrame.Angles(math.rad(-35), math.rad(12), 0),
			swayAmount = 1.25,
			bobAmount = 0.8,
		},
		grips = {
			fpRight = Vector3.new(0.02, -0.14, 0.09), fpLeft = Vector3.new(-0.05, -0.18, 0.06), fpMag = Vector3.new(-0.02, -0.3, 0.1),
			right = Vector3.new(0, -0.21, 0.15), left = Vector3.new(-0.08, -0.3, 0.12), mag = Vector3.new(0, -0.34, 0.12),
		},
		third = {
			hip = Vector3.new(0.25, -0.25, -1.15), ads = Vector3.new(0.1, 0.25, -1.2), sprint = Vector3.new(0.35, -0.9, -0.55),
			sprintTurn = CFrame.Angles(math.rad(-50), math.rad(15), 0),
		},
		colors = {
			body = Color3.fromRGB(62, 64, 70),
			accent = Color3.fromRGB(28, 29, 33),
			detail = Color3.fromRGB(128, 118, 96),
		},
		soundId = "rbxassetid://123769276894569",
		soundPitch = 1.45,
		soundVolume = 0.2,
		textureId = "rbxassetid://0",  -- placeholder: upload gun texture in Roblox Studio
	},

	Pistol_Heavy = {
		displayName = "K-45 Enforcer",
		shortName = "K-45",
		category = "Pistol",
		model = "pistol",
		heldScale = 2.25,
		equipTime = 0.24,
		fireMode = "semi",
		burstCount = 1,
		rpm = 260,
		damage = 44,
		headshotMultiplier = 2.1,
		range = 340,
		magSize = 8,
		reserveSize = 48,
		reloadTime = 1.65,
		spreadHip = 1.6,
		spreadAds = 0.35,
		adsFov = 60,
		adsTime = 0.12,
		recoil = {
			pattern = { {2.0, 0.18}, {2.2, -0.22}, {2.1, 0.25}, {2.3, -0.18} },
			recovery = 10,
			viewKick = 0.72,
			viewKickRecovery = 12,
		},
		handling = {
			sightHeight = 0.13,
			hipCFrame = CFrame.new(0.55, -0.62, -1.2) * CFrame.Angles(math.rad(2), math.rad(-4), 0),
			adsCFrame = CFrame.new(0, -0.13, -0.8),
			sprintCFrame = CFrame.new(0.6, -0.95, -0.95) * CFrame.Angles(math.rad(-35), math.rad(12), 0),
			swayAmount = 1.3,
			bobAmount = 0.85,
		},
		grips = {
			fpRight = Vector3.new(0.02, -0.14, 0.09), fpLeft = Vector3.new(-0.05, -0.18, 0.06), fpMag = Vector3.new(-0.02, -0.3, 0.1),
			right = Vector3.new(0, -0.21, 0.15), left = Vector3.new(-0.08, -0.3, 0.12), mag = Vector3.new(0, -0.34, 0.12),
		},
		third = {
			hip = Vector3.new(0.25, -0.25, -1.15), ads = Vector3.new(0.1, 0.25, -1.2), sprint = Vector3.new(0.35, -0.9, -0.55),
			sprintTurn = CFrame.Angles(math.rad(-50), math.rad(15), 0),
		},
		colors = {
			body = Color3.fromRGB(140, 142, 148),
			accent = Color3.fromRGB(24, 25, 28),
			detail = Color3.fromRGB(204, 152, 72),
		},
		soundId = "rbxassetid://123769276894569",
		soundPitch = 1.12,
		soundVolume = 0.22,
		textureId = "rbxassetid://0",  -- placeholder: upload gun texture in Roblox Studio
	},
}

function WeaponConfig.Get(id)
	return WeaponConfig.Weapons[id]
end

-- Seconds between shots at the weapon's fire rate.
function WeaponConfig.FireInterval(weapon)
	return 60 / weapon.rpm
end

return WeaponConfig
