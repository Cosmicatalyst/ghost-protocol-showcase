--[==[
	ShopConfig
	Data-driven catalogue for the HQ Supply Market and Armoury.
	Both the server (EconomyService) and client (ShopController) read prices,
	reputation requirements, and slot types from this single source of truth.
]==]

local ShopConfig = {}

ShopConfig.Categories = { "All", "Weapons", "Skins", "Field Gear", "Medical" }

ShopConfig.Items = {
	-- Weapons -----------------------------------------------------------------
	{
		id = "Rifle_Standard",
		name = "ZR-7 Vanguard",
		category = "Weapons",
		slot = "primary",
		weaponId = "Rifle_Standard",
		price = 0,
		repRequired = 0,
		description = "Standard-issue modular assault rifle. Balanced handling and reliable stopping power.",
	},
	{
		id = "Pistol_Standard",
		name = "P-9 Sidearm",
		category = "Weapons",
		slot = "secondary",
		weaponId = "Pistol_Standard",
		price = 0,
		repRequired = 0,
		description = "Lightweight semi-automatic 9mm backup pistol issued to all contractors.",
	},
	{
		id = "SMG_Specter",
		name = "VX-4 Specter",
		category = "Weapons",
		slot = "primary",
		weaponId = "SMG_Specter",
		price = 350,
		repRequired = 0,
		description = "High-cadence CQB submachine gun with tight hip-fire control and rapid reload.",
	},
	{
		id = "Pistol_Heavy",
		name = "K-45 Enforcer",
		category = "Weapons",
		slot = "secondary",
		weaponId = "Pistol_Heavy",
		price = 450,
		repRequired = 0,
		description = "Heavy-calibre tactical sidearm engineered for high per-shot impact.",
	},
	{
		id = "Carbine_Ghost",
		name = "MK-12 Whisper",
		category = "Weapons",
		slot = "primary",
		weaponId = "Carbine_Ghost",
		price = 1200,
		repRequired = 500,
		description = "Integrally suppressed 3-round burst carbine built for tight mid-range precision.",
	},
	{
		id = "DMR_Marksman",
		name = "M-90 Longshot",
		category = "Weapons",
		slot = "primary",
		weaponId = "DMR_Marksman",
		price = 2500,
		repRequired = 1500,
		description = "Semi-automatic marksman rifle with magnified optic and high headshot lethality.",
	},

	-- Operator Skins (custom third-person + first-person hands/sleeves) -------
	{
		id = "Skin_TacOlive",
		name = "Vanguard BDU",
		category = "Skins",
		slot = "skin",
		skinId = "Skin_TacOlive",
		price = 0,
		repRequired = 0,
		tag = "BDU",
		statsText = "STYLE: MILITARY  |  FULL GLOVES + RIG",
		description = "Standard olive drab combat uniform with charcoal plate carrier, headset, and full tactical gloves.",
	},
	{
		id = "Skin_SuitCharcoal",
		name = "Black Tie Contractor",
		category = "Skins",
		slot = "skin",
		skinId = "Skin_SuitCharcoal",
		price = 0,
		repRequired = 0,
		tag = "SUIT",
		statsText = "STYLE: SUIT  |  DRESS CUFFS + WATCH",
		description = "Tailored charcoal suit with crisp white cuffs, crimson tie, silver timepiece, and leather gloves.",
	},
	{
		id = "Skin_MilitaryNight",
		name = "Shadow Ops",
		category = "Skins",
		slot = "skin",
		skinId = "Skin_MilitaryNight",
		price = 500,
		repRequired = 0,
		tag = "SPEC",
		statsText = "STYLE: MILITARY  |  FINGERLESS + HELMET",
		description = "Matte black night-raid kit featuring ballistic helmet, slate combat sleeves, and fingerless gloves.",
	},
	{
		id = "Skin_SuitNavy",
		name = "Executive Detail",
		category = "Skins",
		slot = "skin",
		skinId = "Skin_SuitNavy",
		price = 650,
		repRequired = 0,
		tag = "EXEC",
		statsText = "STYLE: SUIT  |  NAVY TAILORED + GOLD",
		description = "Midnight navy protection suit with pale blue cuffs, gold tie, and brown leather driving gloves.",
	},
	{
		id = "Skin_MilitaryDesert",
		name = "Sandstorm PMC",
		category = "Skins",
		slot = "skin",
		skinId = "Skin_MilitaryDesert",
		price = 900,
		repRequired = 500,
		tag = "PMC",
		statsText = "STYLE: MILITARY  |  DESERT RIG + GOGGLES",
		description = "Arid-theatre PMC loadout with coyote plate carrier, ballistic goggles, and fingerless gloves.",
	},
	{
		id = "Skin_SuitWhite",
		name = "Ghost Formal",
		category = "Skins",
		slot = "skin",
		skinId = "Skin_SuitWhite",
		price = 1500,
		repRequired = 1500,
		tag = "VIP",
		statsText = "STYLE: SUIT  |  IVORY JACKET + GOLD TRIM",
		description = "High-profile ivory jacket over black dress shirt, gold trim, and black tactical leather gloves.",
	},

	-- Field Gear --------------------------------------------------------------
	{
		id = "Gadget_ReconDrone",
		name = "Recon Drone",
		category = "Field Gear",
		slot = "gadget",
		price = 0,
		repRequired = 0,
		tag = "UAV",
		statsText = "SLOT: GADGET  |  STARTER ISSUE",
		description = "Compact tactical micro-UAV for scouting hostile sightlines ahead of a breach.",
	},
	{
		id = "Gadget_Flashbang",
		name = "M84 Stun Grenade",
		category = "Field Gear",
		slot = "gadget",
		price = 400,
		repRequired = 0,
		tag = "STUN",
		statsText = "SLOT: GADGET  |  BREACH ORDNANCE",
		description = "Concussive flash-bang charge designed to disorient defenders before room entry.",
	},
	{
		id = "Gadget_ArmourPlate",
		name = "Ceramic Plate Kit",
		category = "Field Gear",
		slot = "gadget",
		price = 600,
		repRequired = 500,
		tag = "PLATE",
		statsText = "SLOT: GADGET  |  BALLISTIC PROTECTION",
		description = "Field-replaceable composite ballistic plates for sustained firefights.",
	},

	-- Medical -----------------------------------------------------------------
	{
		id = "Gadget_Medkit",
		name = "Trauma Kit",
		category = "Medical",
		slot = "gadget",
		price = 300,
		repRequired = 0,
		tag = "MED",
		statsText = "SLOT: GADGET  |  FIELD TRIAGE",
		description = "Compact trauma pack stocked with haemostatic dressings for emergency stabilisation.",
	},
	{
		id = "Gadget_StimInjector",
		name = "Adrenal Injector",
		category = "Medical",
		slot = "gadget",
		price = 850,
		repRequired = 1500,
		tag = "STIM",
		statsText = "SLOT: GADGET  |  COMBAT STIMULANT",
		description = "Single-dose combat autoinjector providing rapid field recovery under fire.",
	},
}

local itemsById = {}
for _, item in ipairs(ShopConfig.Items) do
	itemsById[item.id] = item
end

function ShopConfig.Get(id)
	return itemsById[id]
end

function ShopConfig.GetByCategory(category)
	if not category or category == "All" then
		return ShopConfig.Items
	end
	local filtered = {}
	for _, item in ipairs(ShopConfig.Items) do
		if item.category == category then
			table.insert(filtered, item)
		end
	end
	return filtered
end

return ShopConfig
