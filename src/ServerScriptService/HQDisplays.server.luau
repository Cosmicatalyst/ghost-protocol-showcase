-- Puts real weapon models on the HQ racks. Each invisible part named
-- "Display_<weaponId>" marks one spot.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Weapons = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Weapons")
local WeaponConfig = require(Weapons:WaitForChild("WeaponConfig"))
local WeaponModelBuilder = require(Weapons:WaitForChild("WeaponModelBuilder"))

for _, spot in ipairs(workspace:WaitForChild("HQ"):GetDescendants()) do
	local weaponId = spot.Name:match("^Display_(.+)$")
	local config = weaponId and WeaponConfig.Get(weaponId)
	if config then
		local model = WeaponModelBuilder.BuildHeldWeapon(config)
		model.PrimaryPart.Anchored = true
		model:PivotTo(spot.CFrame * CFrame.Angles(0, math.rad(90), 0))
		model.Parent = spot.Parent
	end
end
