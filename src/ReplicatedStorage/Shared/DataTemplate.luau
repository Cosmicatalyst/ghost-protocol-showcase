--[==[
	DataTemplate
	Defines the shape of a player's persistent data and provides the default
	copy every new contractor starts with. The server merges saved data onto this
	template so that when we add new fields in future updates, existing players
	get the new defaults automatically instead of broken nil values.
]==]

local GameConfig = require(script.Parent:WaitForChild("GameConfig"))

local DataTemplate = {}

function DataTemplate.Default()
	return {
		version = 1,

		-- Economy & progression
		credits = GameConfig.STARTING_CREDITS,
		reputation = 0,
		xp = 0,

		-- Career record
		stats = {
			contractsCompleted = 0,
			contractsFailed = 0,
			eliminations = 0,
			deaths = 0,
			resurrections = 0, -- teammates revived
		},

		-- Client relationships: reputation per organisation, unlocked over time
		clientStanding = {},

		-- Equipment the player owns and currently has equipped
		unlockedItems = {
			"Rifle_Standard",
			"Pistol_Standard",
			"Gadget_ReconDrone",
			"Skin_TacOlive",
			"Skin_SuitCharcoal",
		},
		loadout = {
			primary = "Rifle_Standard",
			secondary = "Pistol_Standard",
			gadget = "Gadget_ReconDrone",
			skin = "Skin_TacOlive",
		},

		-- Per-weapon mastery XP: { ["Rifle_Standard"] = 0, ... } created on first use
		weaponMastery = {},

		-- Achievements: { [achievementId] = true }
		achievements = {},

		-- Player preferences
		settings = {
			preferredCamera = "first", -- "first" | "third"
		},
	}
end

local function cloneTable(tbl)
	local copy = {}
	for key, value in pairs(tbl) do
		if type(value) == "table" then
			copy[key] = cloneTable(value)
		else
			copy[key] = value
		end
	end
	return copy
end

-- Recursively merges saved data onto a fresh default template.
-- Saved values win; missing keys fall back to defaults. Lists are replaced, not merged.
function DataTemplate.MergeWithDefaults(saved)
	local function merge(defaults, savedTable)
		local result = {}
		for key, defaultValue in pairs(defaults) do
			if type(defaultValue) == "table" then
				local savedValue = type(savedTable) == "table" and savedTable[key]
				if #defaultValue > 0 then
					if type(savedValue) == "table" and #savedValue > 0 then
						local list = {}
						for _, entry in ipairs(savedValue) do
							if type(entry) == type(defaultValue[1]) then
								table.insert(list, entry)
							end
						end
						result[key] = #list > 0 and list or cloneTable(defaultValue)
					else
						result[key] = cloneTable(defaultValue)
					end
				elseif next(defaultValue) == nil then
					result[key] = type(savedValue) == "table" and cloneTable(savedValue) or {}
				else
					result[key] = merge(defaultValue, type(savedValue) == "table" and savedValue or {})
				end
			elseif savedTable ~= nil and savedTable[key] ~= nil then
				if type(savedTable[key]) == type(defaultValue) then
					result[key] = savedTable[key]
				else
					result[key] = defaultValue
				end
			else
				result[key] = defaultValue
			end
		end
		return result
	end

	if type(saved) ~= "table" then
		return DataTemplate.Default()
	end
	return merge(DataTemplate.Default(), saved)
end

return DataTemplate
