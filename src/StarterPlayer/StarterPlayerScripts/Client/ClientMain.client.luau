--[==[
	ClientMain (client bootstrap)
	The ONLY top-level LocalScript. It waits for the server to confirm our data is
	loaded, then starts client systems in order. All client logic lives in sibling
	modules under this folder -- keep this file small.
]==]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))

local CombatFolder = script.Parent:WaitForChild("Combat")
local CameraController = require(CombatFolder:WaitForChild("CameraController"))
local HUDController = require(CombatFolder:WaitForChild("HUDController"))
local ViewmodelController = require(CombatFolder:WaitForChild("ViewmodelController"))
local WeaponController = require(CombatFolder:WaitForChild("WeaponController"))
local ShopController = require(CombatFolder:WaitForChild("ShopController"))
local MenuController = require(CombatFolder:WaitForChild("MenuController"))
local ThirdPersonWeapons = require(CombatFolder:WaitForChild("ThirdPersonWeapons"))

local dataLoadedEvent = Net.GetEvent("DataLoaded")

if not dataLoadedEvent then
	warn("[Client] DataLoaded remote never appeared; cannot start client systems")
	return
end

local function startSystems(data)
	-- Client systems receive the player's initial data snapshot here.
	-- Order matters: the camera must be scriptable before anything positions
	-- itself relative to it, and the HUD must exist before the weapon
	-- controller pushes ammo/spread updates into it.
	CameraController.Init()
	HUDController.Init()
	ViewmodelController.Init()
	WeaponController.Init(data)
	ShopController.Init(data)
	MenuController.Init()
	ThirdPersonWeapons.Init()

	print("[Client] systems started for contractor with " .. tostring(data.credits) .. " credits")
end

dataLoadedEvent.OnClientEvent:Connect(startSystems)

-- Safety net: if the event fired before we connected (replication race), the
-- server will not re-send, so systems that need data also wait on it via Net.
print("[Client] bootstrap ready, waiting for data")
