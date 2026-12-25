--[==[
	GameConfig
	Central place for every tunable game constant. Shared by client and server
	so both sides always agree on the rules. Change a value here, it changes everywhere.
]==]

local GameConfig = {}

-- Squad / social
GameConfig.MAX_SQUAD_SIZE = 5

-- Economy
GameConfig.STARTING_CREDITS = 500
GameConfig.SHOP_INTERACT_DISTANCE = 22

-- Reputation tiers: thresholds are cumulative totals. Progression rewards skill
-- and experience WITHOUT raw stat power, so tiers unlock cosmetics, contracts and
-- equipment variety -- never damage or health bonuses.
GameConfig.REPUTATION_TIERS = {
	{ name = "Rookie", threshold = 0 },
	{ name = "Operator", threshold = 500 },
	{ name = "Specialist", threshold = 1500 },
	{ name = "Veteran", threshold = 4000 },
	{ name = "Elite", threshold = 9000 },
	{ name = "Legendary", threshold = 20000 },
}

-- Returns the active reputation tier and optional next tier for a cumulative rep total.
function GameConfig.GetReputationTier(reputation)
	local rep = type(reputation) == "number" and reputation or 0
	local current = GameConfig.REPUTATION_TIERS[1]
	local nextTier = GameConfig.REPUTATION_TIERS[2]

	for i, tier in ipairs(GameConfig.REPUTATION_TIERS) do
		if rep >= tier.threshold then
			current = tier
			nextTier = GameConfig.REPUTATION_TIERS[i + 1]
		else
			break
		end
	end

	return current, nextTier
end

-- Combat
GameConfig.BASE_MAX_HEALTH = 100
GameConfig.BASE_MAX_ARMOUR = 50
GameConfig.BASE_WALK_SPEED = 16
GameConfig.BASE_SPRINT_SPEED = 24
GameConfig.SPRINT_STAMINA = 100

-- Feedback audio (built-in engine sounds; replace with custom asset IDs anytime)
GameConfig.HITMARKER_SOUND_ID = "rbxasset://sounds/switch.wav"
GameConfig.HEADSHOT_SOUND_ID = "rbxasset://sounds/electronicpingshort.wav"
GameConfig.KILL_SOUND_ID = "rbxasset://sounds/electronicpingshort.wav"

-- Camera (degrees per pixel of mouse movement, view distances in studs)
GameConfig.CAMERA_SENSITIVITY = 0.22
GameConfig.CAMERA_DEFAULT_FOV = 70
GameConfig.CAMERA_FIRST_PERSON_DISTANCE = 0.4
GameConfig.CAMERA_THIRD_PERSON_DISTANCE = 5
-- Over-the-shoulder offset in third person: X = right, Y = up. Applied in
-- camera space so the view stays glued to the character's right shoulder.
GameConfig.CAMERA_SHOULDER_OFFSET = Vector3.new(1.75, 0.35, 0)

-- Deployment
GameConfig.OPERATION_TEAM_SIZES = { solo = 1, duo = 2, crew = 5 }

-- Data
GameConfig.DATASTORE_NAME = "ContractorData_v1"
GameConfig.DATA_RETRY_ATTEMPTS = 3

return GameConfig
