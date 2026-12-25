--[==[
	CharacterService (server only)
	Prepares every player character for combat: health, armour, walk speed,
	custom stylised operator skin (normalised blocky rig + crisp outfit parts),
	and the third-person weapon model welded to their hand.
]==]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local SkinConfig = require(Shared:WaitForChild("SkinConfig"))
local WeaponConfig = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponConfig"))
local WeaponModelBuilder = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponModelBuilder"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))

local CharacterService = {}

local function getEquippedWeaponId(player)
	local data = DataService.Get(player)
	if data and data.loadout then
		return data.loadout.primary
	end
	return "Rifle_Standard"
end

local function getEquippedSkinId(player)
	local data = DataService.Get(player)
	if data and data.loadout and data.loadout.skin then
		return data.loadout.skin
	end
	return SkinConfig.DefaultSkin
end

local function makeOutfitPart(parent, attachTo, name, size, offset, color, material)
	if not attachTo then return nil end
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CFrame = attachTo.CFrame * offset
	part.Parent = parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = attachTo
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function stripRobloxAvatar(character)
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Accessory")
			or child:IsA("Shirt")
			or child:IsA("Pants")
			or child:IsA("ShirtGraphic")
			or child:IsA("CharacterMesh")
			or child:IsA("BodyColors") then
			child:Destroy()
		end
	end
	local head = character:FindFirstChild("Head")
	if head then
		for _, d in ipairs(head:GetChildren()) do
			if d:IsA("Decal") then
				d:Destroy()
			end
		end
	end
end

local function normalizeRig(humanoid)
	-- Normalise R15/R6 avatar bundles into a clean, uniform blocky contractor silhouette
	local desc = Instance.new("HumanoidDescription")
	desc.Head = 0
	desc.Torso = 0
	desc.LeftArm = 0
	desc.RightArm = 0
	desc.LeftLeg = 0
	desc.RightLeg = 0
	desc.HeightScale = 1
	desc.WidthScale = 1
	desc.DepthScale = 1
	desc.HeadScale = 1
	desc.ProportionScale = 0
	desc.BodyTypeScale = 0
	pcall(function()
		humanoid:ApplyDescription(desc)
	end)
	desc:Destroy()
end

local function colorPart(part, color, material)
	if part and part:IsA("BasePart") then
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
	end
end

function CharacterService.ApplySkin(player, skinId)
	local character = player and player.Character
	if not character then return end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local skin = SkinConfig.Get(skinId)
	character:SetAttribute("OperatorSkin", skin.id)

	stripRobloxAvatar(character)

	local existingOutfit = character:FindFirstChild("OperatorOutfit")
	if existingOutfit then
		existingOutfit:Destroy()
	end

	local r6 = humanoid.RigType == Enum.HumanoidRigType.R6
	local head = character:FindFirstChild("Head")
	local torso = character:FindFirstChild(r6 and "Torso" or "UpperTorso")
	local lowerTorso = character:FindFirstChild(r6 and "Torso" or "LowerTorso")
	local rUpper = character:FindFirstChild(r6 and "Right Arm" or "RightUpperArm")
	local lUpper = character:FindFirstChild(r6 and "Left Arm" or "LeftUpperArm")
	local rLower = character:FindFirstChild(r6 and "Right Arm" or "RightLowerArm")
	local lLower = character:FindFirstChild(r6 and "Left Arm" or "LeftLowerArm")
	local rHand = character:FindFirstChild(r6 and "Right Arm" or "RightHand")
	local lHand = character:FindFirstChild(r6 and "Left Arm" or "LeftHand")
	local rLeg = character:FindFirstChild(r6 and "Right Leg" or "RightUpperLeg")
	local lLeg = character:FindFirstChild(r6 and "Left Leg" or "LeftUpperLeg")
	local rShin = character:FindFirstChild(r6 and "Right Leg" or "RightLowerLeg")
	local lShin = character:FindFirstChild(r6 and "Left Leg" or "LeftLowerLeg")
	local rFoot = character:FindFirstChild(r6 and "Right Leg" or "RightFoot")
	local lFoot = character:FindFirstChild(r6 and "Left Leg" or "LeftFoot")

	colorPart(head, skin.skinTone)
	colorPart(torso, skin.torsoColor)
	colorPart(lowerTorso, skin.pantsColor)

	-- Apply skin texture to torso if a real texture ID is set
	if skin.textureId and skin.textureId ~= "" and skin.textureId ~= "rbxassetid://0" then
		local tex = Instance.new("Texture")
		tex.Texture = skin.textureId
		tex.Face = Enum.NormalId.Front
		tex.StudsPerTileU = 1
		tex.StudsPerTileV = 1
		tex.Parent = torso
		local texBack = tex:Clone()
		texBack.Face = Enum.NormalId.Back
		texBack.Parent = torso
		local texLeft = tex:Clone()
		texLeft.Face = Enum.NormalId.Left
		texLeft.Parent = torso
		local texRight = tex:Clone()
		texRight.Face = Enum.NormalId.Right
		texRight.Parent = torso
	end
	colorPart(rUpper, skin.upperSleeveColor)
	colorPart(lUpper, skin.upperSleeveColor)
	colorPart(rLower, skin.sleeveColor)
	colorPart(lLower, skin.sleeveColor)
	if not r6 then
		colorPart(rHand, skin.gloveColor)
		colorPart(lHand, skin.gloveColor)
	end
	colorPart(rLeg, skin.pantsColor)
	colorPart(lLeg, skin.pantsColor)
	colorPart(rShin, skin.pantsColor)
	colorPart(lShin, skin.pantsColor)
	colorPart(rFoot, skin.bootColor)
	colorPart(lFoot, skin.bootColor)

	local outfit = Instance.new("Model")
	outfit.Name = "OperatorOutfit"

	local tSz = torso and torso.Size or Vector3.new(2, 1.4, 1)
	local lSz = lowerTorso and lowerTorso.Size or Vector3.new(2, 0.5, 1)
	local hSz = head and head.Size or Vector3.new(1.2, 1.2, 1.2)

	if skin.style == "suit" then
		-- Tailored suit front: stepped shirt V, tie, collar & pocket square (zero Z-fighting)
		local frontZ = -(tSz.Z * 0.5 + 0.015)
		makeOutfitPart(outfit, torso, "ShirtV", Vector3.new(tSz.X * 0.24, tSz.Y * 0.62, 0.04),
			CFrame.new(0, tSz.Y * 0.14, frontZ), skin.shirtColor)
		makeOutfitPart(outfit, torso, "Tie", Vector3.new(tSz.X * 0.075, tSz.Y * 0.58, 0.05),
			CFrame.new(0, tSz.Y * 0.08, frontZ - 0.015), skin.tieColor)
		makeOutfitPart(outfit, torso, "PocketSquare", Vector3.new(tSz.X * 0.12, 0.05, 0.04),
			CFrame.new(tSz.X * 0.26, tSz.Y * 0.18, frontZ), skin.accentColor)

		-- Crisp sleeve cuffs sized directly to the forearm
		for _, pair in ipairs({ { rLower, "CuffR" }, { lLower, "CuffL" } }) do
			local armPart, cname = pair[1], pair[2]
			if armPart then
				local aSz = armPart.Size
				local cuffY = r6 and -(aSz.Y * 0.36) or -(aSz.Y * 0.34)
				makeOutfitPart(outfit, armPart, cname, Vector3.new(aSz.X + 0.05, 0.11, aSz.Z + 0.05),
					CFrame.new(0, cuffY, 0), skin.cuffColor)
			end
		end

		if lowerTorso and not r6 then
			makeOutfitPart(outfit, lowerTorso, "JacketHem", Vector3.new(lSz.X + 0.04, lSz.Y * 0.7, lSz.Z + 0.04),
				CFrame.new(0, lSz.Y * 0.15, 0), skin.torsoColor)
		end
	else
		-- Crisp tactical plate carrier wrapping UpperTorso + mag pouches + belt + pads
		local vestW = tSz.X * 0.86
		local vestH = r6 and (tSz.Y * 0.68) or (tSz.Y * 0.82)
		local vestD = tSz.Z + 0.14
		local vestY = r6 and (tSz.Y * 0.1) or 0
		makeOutfitPart(outfit, torso, "PlateCarrier", Vector3.new(vestW, vestH, vestD),
			CFrame.new(0, vestY, 0), skin.vestColor)

		-- Shoulder straps
		for _, sx in ipairs({ -1, 1 }) do
			makeOutfitPart(outfit, torso, "Strap", Vector3.new(tSz.X * 0.18, 0.07, vestD * 0.92),
				CFrame.new(sx * tSz.X * 0.28, vestY + vestH * 0.5 + 0.01, 0), skin.vestColor)
		end

		-- Three front mag pouches
		local pouchZ = -(vestD * 0.5 + 0.04)
		for i = -1, 1 do
			makeOutfitPart(outfit, torso, "MagPouch", Vector3.new(vestW * 0.24, vestH * 0.34, 0.09),
				CFrame.new(i * vestW * 0.28, vestY - vestH * 0.22, pouchZ), skin.pouchColor)
		end

		-- Tactical belt
		if lowerTorso then
			local beltY = r6 and -(tSz.Y * 0.32) or 0
			makeOutfitPart(outfit, lowerTorso, "TacticalBelt", Vector3.new(lSz.X + 0.08, 0.18, lSz.Z + 0.08),
				CFrame.new(0, beltY, 0), skin.vestColor)
		end

		-- Knee pads
		for _, pair in ipairs({ { rShin, "KneeR" }, { lShin, "KneeL" } }) do
			local legPart, kname = pair[1], pair[2]
			if legPart then
				local pSz = legPart.Size
				local ky = r6 and 0.05 or (pSz.Y * 0.22)
				makeOutfitPart(outfit, legPart, kname, Vector3.new(pSz.X * 0.72, 0.22, 0.08),
					CFrame.new(0, ky, -(pSz.Z * 0.5 + 0.03)), skin.vestColor)
			end
		end
	end

	-- Clean boots / dress shoes
	for _, pair in ipairs({ { rFoot, "BootR" }, { lFoot, "BootL" } }) do
		local footPart, bname = pair[1], pair[2]
		if footPart then
			local fSz = footPart.Size
			local by = r6 and -(fSz.Y * 0.42) or -(fSz.Y * 0.1)
			makeOutfitPart(outfit, footPart, bname, Vector3.new(fSz.X + 0.05, r6 and 0.34 or (fSz.Y + 0.04), fSz.Z + 0.14),
				CFrame.new(0, by, -0.05), skin.bootColor)
		end
	end

	-- Clean headgear & eyewear
	if head then
		local eyeY = hSz.Y * 0.08
		local frontZ = -(hSz.Z * 0.5 + 0.025)
		if skin.headgear == "helmet" then
			makeOutfitPart(outfit, head, "HelmetShell", Vector3.new(hSz.X + 0.14, hSz.Y * 0.52, hSz.Z + 0.18),
				CFrame.new(0, hSz.Y * 0.30, 0.02), skin.vestColor)
			makeOutfitPart(outfit, head, "NVGShroud", Vector3.new(hSz.X * 0.22, hSz.Y * 0.20, 0.08),
				CFrame.new(0, hSz.Y * 0.34, -(hSz.Z * 0.5 + 0.10)), skin.pouchColor)
			makeOutfitPart(outfit, head, "TacticalVisor", Vector3.new(hSz.X * 0.84, hSz.Y * 0.18, 0.07),
				CFrame.new(0, eyeY, frontZ), Color3.fromRGB(16, 18, 22))
		elseif skin.headgear == "goggles" then
			makeOutfitPart(outfit, head, "GoggleFrame", Vector3.new(hSz.X * 0.90, hSz.Y * 0.22, 0.09),
				CFrame.new(0, eyeY, frontZ), skin.vestColor)
			makeOutfitPart(outfit, head, "GoggleLens", Vector3.new(hSz.X * 0.76, hSz.Y * 0.14, 0.09),
				CFrame.new(0, eyeY, frontZ - 0.02), Color3.fromRGB(36, 30, 24))
			makeOutfitPart(outfit, head, "NeckGaiter", Vector3.new(hSz.X + 0.06, hSz.Y * 0.26, hSz.Z + 0.06),
				CFrame.new(0, -hSz.Y * 0.36, 0), skin.pouchColor)
		elseif skin.headgear == "shades" then
			makeOutfitPart(outfit, head, "Shades", Vector3.new(hSz.X * 0.82, hSz.Y * 0.14, 0.06),
				CFrame.new(0, eyeY, frontZ), Color3.fromRGB(14, 15, 18))
			makeOutfitPart(outfit, head, "Earpiece", Vector3.new(0.08, hSz.Y * 0.16, 0.12),
				CFrame.new(hSz.X * 0.5 + 0.02, -hSz.Y * 0.04, 0.04), skin.accentColor)
		else -- headset
			makeOutfitPart(outfit, head, "HeadsetBand", Vector3.new(hSz.X + 0.10, 0.08, hSz.Z * 0.18),
				CFrame.new(0, hSz.Y * 0.5 + 0.03, 0), skin.vestColor)
			makeOutfitPart(outfit, head, "EarCupL", Vector3.new(0.12, hSz.Y * 0.30, hSz.Z * 0.28),
				CFrame.new(-(hSz.X * 0.5 + 0.04), 0.02, 0), skin.vestColor)
			makeOutfitPart(outfit, head, "EarCupR", Vector3.new(0.12, hSz.Y * 0.30, hSz.Z * 0.28),
				CFrame.new(hSz.X * 0.5 + 0.04, 0.02, 0), skin.vestColor)
			makeOutfitPart(outfit, head, "Shades", Vector3.new(hSz.X * 0.82, hSz.Y * 0.14, 0.06),
				CFrame.new(0, eyeY, frontZ), Color3.fromRGB(18, 20, 22))
		end
	end

	outfit.Parent = character
end

local function attachHeldWeapon(character, weaponId)
	local weaponConfig = WeaponConfig.Get(weaponId)
	if not weaponConfig then return end

	local existing = character:FindFirstChild("HeldWeapon")
	if existing then existing:Destroy() end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	local r6 = humanoid.RigType == Enum.HumanoidRigType.R6
	local hand = character:WaitForChild(r6 and "Right Arm" or "RightHand", 10)
	if not hand then
		warn("[CharacterService] no right hand on " .. character.Name)
		return
	end

	local model = WeaponModelBuilder.BuildHeldWeapon(weaponConfig)
	model:SetAttribute("WeaponId", weaponId)
	local root = model.PrimaryPart

	local grip = weaponConfig.grips.right * (weaponConfig.heldScale or WeaponModelBuilder.HELD_SCALE)
	local weldC0 = CFrame.new(0, r6 and -0.9 or 0, 0) * CFrame.Angles(math.rad(-90), 0, 0) * CFrame.new(-grip)

	root.CFrame = hand.CFrame * weldC0
	local weld = Instance.new("Weld")
	weld.Name = "HandWeld"
	weld.Part0 = hand
	weld.Part1 = root
	weld.C0 = weldC0
	weld.Parent = root
	model.Parent = character
end

local function onCharacterAdded(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then return end

	humanoid.MaxHealth = GameConfig.BASE_MAX_HEALTH
	humanoid.Health = GameConfig.BASE_MAX_HEALTH
	humanoid.WalkSpeed = GameConfig.BASE_WALK_SPEED
	character:SetAttribute("Armour", GameConfig.BASE_MAX_ARMOUR)
	character:SetAttribute("MaxArmour", GameConfig.BASE_MAX_ARMOUR)

	local weaponId = getEquippedWeaponId(player)
	CombatService.SetWeapon(player, weaponId)

	task.spawn(function()
		character:WaitForChild("Head", 5)
		normalizeRig(humanoid)
		if character.Parent then
			CharacterService.ApplySkin(player, getEquippedSkinId(player))
			attachHeldWeapon(character, weaponId)
		end
	end)

	humanoid.Died:Connect(function()
		DataService.Update(player, function(data)
			data.stats.deaths += 1
		end)
	end)
end

function CharacterService.Init()
	CombatService.OnWeaponChanged = function(player, weaponId)
		if player.Character then
			task.spawn(attachHeldWeapon, player.Character, weaponId)
		end
	end

	CharacterService.OnSkinChanged = function(player, skinId)
		CharacterService.ApplySkin(player, skinId)
	end

	local Players = game:GetService("Players")

	local function hookPlayer(player)
		if player.Character then
			onCharacterAdded(player, player.Character)
		end
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
	end

	Players.PlayerAdded:Connect(hookPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		hookPlayer(player)
	end

	print("[CharacterService] initialised")
end

return CharacterService
