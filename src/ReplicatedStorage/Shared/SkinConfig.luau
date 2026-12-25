--[==[
	SkinConfig
	Custom stylised operator skins for both third-person character rigs (replacing
	default Roblox avatars) and first-person viewmodel sleeves, cuffs, watches, and hands.
]==]

local SkinConfig = {}

SkinConfig.DefaultSkin = "Skin_TacOlive"

SkinConfig.Skins = {
	Skin_TacOlive = {
		id = "Skin_TacOlive",
		name = "Vanguard BDU",
		style = "military",
		tag = "BDU",
		skinTone = Color3.fromRGB(212, 174, 144),
		sleeveColor = Color3.fromRGB(68, 78, 56),
		upperSleeveColor = Color3.fromRGB(58, 66, 48),
		cuffColor = Color3.fromRGB(46, 52, 40),
		gloveColor = Color3.fromRGB(110, 96, 74),
		knuckleColor = Color3.fromRGB(36, 38, 34),
		fingerless = false,
		watchColor = Color3.fromRGB(34, 36, 34),
		torsoColor = Color3.fromRGB(68, 78, 56),
		vestColor = Color3.fromRGB(42, 46, 38),
		pouchColor = Color3.fromRGB(94, 84, 64),
		pantsColor = Color3.fromRGB(48, 52, 44),
		bootColor = Color3.fromRGB(28, 28, 26),
		headgear = "headset",
		accentColor = Color3.fromRGB(214, 158, 74),
		textureId = "rbxassetid://0",  -- placeholder: upload skin texture in Roblox Studio
	},

	Skin_SuitCharcoal = {
		id = "Skin_SuitCharcoal",
		name = "Black Tie Contractor",
		style = "suit",
		tag = "SUIT",
		skinTone = Color3.fromRGB(216, 178, 148),
		sleeveColor = Color3.fromRGB(32, 34, 38),
		upperSleeveColor = Color3.fromRGB(32, 34, 38),
		cuffColor = Color3.fromRGB(232, 232, 226),
		gloveColor = Color3.fromRGB(26, 26, 28),
		knuckleColor = Color3.fromRGB(42, 44, 48),
		fingerless = false,
		watchColor = Color3.fromRGB(182, 186, 192),
		torsoColor = Color3.fromRGB(32, 34, 38),
		shirtColor = Color3.fromRGB(232, 232, 226),
		tieColor = Color3.fromRGB(168, 46, 46),
		pantsColor = Color3.fromRGB(26, 28, 32),
		bootColor = Color3.fromRGB(18, 18, 20),
		headgear = "shades",
		accentColor = Color3.fromRGB(168, 46, 46),
		textureId = "rbxassetid://0",  -- placeholder: upload skin texture in Roblox Studio
	},

	Skin_MilitaryNight = {
		id = "Skin_MilitaryNight",
		name = "Shadow Ops",
		style = "military",
		tag = "SPEC",
		skinTone = Color3.fromRGB(205, 168, 138),
		sleeveColor = Color3.fromRGB(34, 38, 44),
		upperSleeveColor = Color3.fromRGB(26, 29, 34),
		cuffColor = Color3.fromRGB(22, 24, 28),
		gloveColor = Color3.fromRGB(30, 32, 36),
		knuckleColor = Color3.fromRGB(68, 74, 82),
		fingerless = true,
		watchColor = Color3.fromRGB(44, 48, 54),
		torsoColor = Color3.fromRGB(34, 38, 44),
		vestColor = Color3.fromRGB(20, 22, 26),
		pouchColor = Color3.fromRGB(44, 48, 54),
		pantsColor = Color3.fromRGB(26, 28, 32),
		bootColor = Color3.fromRGB(18, 18, 20),
		headgear = "helmet",
		accentColor = Color3.fromRGB(112, 150, 170),
		textureId = "rbxassetid://0",  -- placeholder: upload skin texture in Roblox Studio
	},

	Skin_SuitNavy = {
		id = "Skin_SuitNavy",
		name = "Executive Detail",
		style = "suit",
		tag = "EXEC",
		skinTone = Color3.fromRGB(218, 182, 152),
		sleeveColor = Color3.fromRGB(28, 38, 58),
		upperSleeveColor = Color3.fromRGB(28, 38, 58),
		cuffColor = Color3.fromRGB(204, 220, 236),
		gloveColor = Color3.fromRGB(48, 34, 26),
		knuckleColor = Color3.fromRGB(64, 46, 36),
		fingerless = false,
		watchColor = Color3.fromRGB(214, 158, 74),
		torsoColor = Color3.fromRGB(28, 38, 58),
		shirtColor = Color3.fromRGB(204, 220, 236),
		tieColor = Color3.fromRGB(214, 158, 74),
		pantsColor = Color3.fromRGB(22, 30, 46),
		bootColor = Color3.fromRGB(36, 24, 18),
		headgear = "shades",
		accentColor = Color3.fromRGB(214, 158, 74),
		textureId = "rbxassetid://0",  -- placeholder: upload skin texture in Roblox Studio
	},

	Skin_MilitaryDesert = {
		id = "Skin_MilitaryDesert",
		name = "Sandstorm PMC",
		style = "military",
		tag = "PMC",
		skinTone = Color3.fromRGB(198, 158, 126),
		sleeveColor = Color3.fromRGB(156, 138, 108),
		upperSleeveColor = Color3.fromRGB(140, 122, 94),
		cuffColor = Color3.fromRGB(116, 100, 76),
		gloveColor = Color3.fromRGB(118, 98, 72),
		knuckleColor = Color3.fromRGB(64, 54, 42),
		fingerless = true,
		watchColor = Color3.fromRGB(58, 52, 44),
		torsoColor = Color3.fromRGB(156, 138, 108),
		vestColor = Color3.fromRGB(112, 96, 72),
		pouchColor = Color3.fromRGB(82, 70, 54),
		pantsColor = Color3.fromRGB(122, 106, 82),
		bootColor = Color3.fromRGB(72, 58, 44),
		headgear = "goggles",
		accentColor = Color3.fromRGB(214, 158, 74),
		textureId = "rbxassetid://0",  -- placeholder: upload skin texture in Roblox Studio
	},

	Skin_SuitWhite = {
		id = "Skin_SuitWhite",
		name = "Ghost Formal",
		style = "suit",
		tag = "VIP",
		skinTone = Color3.fromRGB(214, 176, 146),
		sleeveColor = Color3.fromRGB(218, 216, 206),
		upperSleeveColor = Color3.fromRGB(218, 216, 206),
		cuffColor = Color3.fromRGB(28, 30, 32),
		gloveColor = Color3.fromRGB(24, 24, 26),
		knuckleColor = Color3.fromRGB(214, 158, 74),
		fingerless = false,
		watchColor = Color3.fromRGB(214, 158, 74),
		torsoColor = Color3.fromRGB(218, 216, 206),
		shirtColor = Color3.fromRGB(28, 30, 32),
		tieColor = Color3.fromRGB(214, 158, 74),
		pantsColor = Color3.fromRGB(32, 34, 38),
		bootColor = Color3.fromRGB(18, 18, 20),
		headgear = "shades",
		accentColor = Color3.fromRGB(214, 158, 74),
		textureId = "rbxassetid://0",  -- placeholder: upload skin texture in Roblox Studio
	},
}

function SkinConfig.Get(id)
	return SkinConfig.Skins[id] or SkinConfig.Skins[SkinConfig.DefaultSkin]
end

return SkinConfig
