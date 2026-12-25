--[==[
	ViewmodelController (client only)
	First-person rifle and arms, fully procedural. The rifle is posed relative to
	the camera; each arm is a two-joint chain solved every frame from a shoulder
	to a hand target on the rifle, so hands stay on the gun through every motion.
	Sleeves, cuffs, wristwatch, and multi-part hands are driven by SkinConfig.
]==]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SkinConfig = require(Shared:WaitForChild("SkinConfig"))
local WeaponConfig = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponConfig"))
local WeaponModelBuilder = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponModelBuilder"))

local ViewmodelController = {}
local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Arm tuning (camera space for shoulders, weapon space for hands)
local UPPER_LENGTH, FORE_LENGTH = 1.3, 1.3
local SHOULDER_R, SHOULDER_L = Vector3.new(0.75, -1.35, 0.25), Vector3.new(-0.55, -1.35, 0.2)
local POLE_R, POLE_L = Vector3.new(0.6, -1, 0.2), Vector3.new(-0.6, -1, 0.2)
local viewmodel, weaponData, currentWeaponId, arms, magWeld, magBase, slideWeld, slideBase
local reloadKeys
local visible = true

local adsFactor, adsTarget = 0, 0
local sprintFactor, sprintTarget = 0, 0
local equipFactor = 1 -- 1 = fully lowered
local holstering = false
local moveSpeed, moveBlend = 0, 0
local bobTime = 0
local kick = 0
local kickRoll = 0
local swayX, swayY = 0, 0
local airOffset = 0
local landValue, landVelocity = 0, 0
local wasAirborne, lastFallSpeed = false, 0
local reloadStart, reloadDuration = nil, 0

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function approach(current, target, rate, dt)
	return current + (target - current) * (1 - math.exp(-rate * dt))
end

local function destroyViewmodel()
	if viewmodel then viewmodel:Destroy() end
	viewmodel, arms, magWeld, magBase = nil, nil, nil, nil
	slideWeld, slideBase = nil, nil
	reloadStart = nil
end

local function applyVisibility(state)
	if not viewmodel then return end
	for _, d in ipairs(viewmodel:GetDescendants()) do
		if d:IsA("BasePart") then
			if d:GetAttribute("BaseTransparency") == nil then
				d:SetAttribute("BaseTransparency", d.Transparency)
			end
			d.Transparency = state and d:GetAttribute("BaseTransparency") or 1
		end
	end
end

local function armPart(name, size, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = viewmodel
	return part
end

local function getActiveSkin()
	local character = player.Character
	local skinId = character and character:GetAttribute("OperatorSkin")
	return SkinConfig.Get(skinId)
end

local function buildArm(side, skin)
	local fingerColor = skin.fingerless and skin.skinTone or skin.gloveColor
	local arm = {
		side = side,
		upper = armPart(side .. "UpperArm", Vector3.new(0.185, 0.185, UPPER_LENGTH), skin.upperSleeveColor, Enum.Material.SmoothPlastic),
		fore = armPart(side .. "Forearm", Vector3.new(0.145, 0.145, FORE_LENGTH), skin.sleeveColor, Enum.Material.SmoothPlastic),
		cuff = armPart(side .. "Cuff", Vector3.new(0.156, 0.156, 0.075), skin.cuffColor, Enum.Material.SmoothPlastic),
		wrist = armPart(side .. "Wrist", Vector3.new(0.108, 0.064, 0.075), skin.gloveColor, Enum.Material.SmoothPlastic),
		palm = armPart(side .. "Palm", Vector3.new(0.116, 0.068, 0.125), skin.gloveColor, Enum.Material.SmoothPlastic),
		knuckle = armPart(side .. "Knuckle", Vector3.new(0.118, 0.022, 0.042), skin.knuckleColor, Enum.Material.SmoothPlastic),
		fingers = armPart(side .. "Fingers", Vector3.new(0.108, 0.048, 0.078), fingerColor, Enum.Material.SmoothPlastic),
		thumb = armPart(side .. "Thumb", Vector3.new(0.038, 0.038, 0.074), fingerColor, Enum.Material.SmoothPlastic),
	}
	if side == "Left" then
		arm.watchBand = armPart("LeftWatchBand", Vector3.new(0.162, 0.162, 0.048), skin.watchColor, Enum.Material.SmoothPlastic)
		arm.watchFace = armPart("LeftWatchFace", Vector3.new(0.082, 0.018, 0.066), Color3.fromRGB(16, 20, 22), Enum.Material.SmoothPlastic)
	end
	return arm
end

local function rebuildArms()
	if not viewmodel then return end
	if arms then
		for _, arm in pairs(arms) do
			for _, part in pairs(arm) do
				if typeof(part) == "Instance" then
					part:Destroy()
				end
			end
		end
	end
	local skin = getActiveSkin()
	arms = {
		right = buildArm("Right", skin),
		left = buildArm("Left", skin),
	}
	applyVisibility(visible)
end

local function segment(part, from, to)
	local length = (to - from).Magnitude
	part.Size = Vector3.new(part.Size.X, part.Size.Y, length)
	part.CFrame = CFrame.lookAt((from + to) / 2, to, camera.CFrame.UpVector)
end

-- Two-joint IK. The shoulder slides if the hand is out of reach, so the arm
-- can never come apart.
local function solveArm(arm, shoulder, hand, pole)
	local offset = hand - shoulder
	local direction = offset.Unit
	local reach = UPPER_LENGTH + FORE_LENGTH - 0.02
	local distance = offset.Magnitude
	if distance > reach then
		shoulder = hand - direction * reach
		distance = reach
	end
	distance = math.max(distance, 0.25)
	local along = (UPPER_LENGTH ^ 2 - FORE_LENGTH ^ 2 + distance ^ 2) / (2 * distance)
	local height = math.sqrt(math.max(UPPER_LENGTH ^ 2 - along ^ 2, 0))
	local bend = (pole - direction * pole:Dot(direction)).Unit
	local elbow = shoulder + direction * along + bend * height

	local foreDir = (hand - elbow).Unit
	local wristPoint = hand - foreDir * 0.08
	segment(arm.upper, shoulder, elbow)
	segment(arm.fore, elbow, wristPoint)

	local wristCF = CFrame.lookAt(wristPoint, hand, camera.CFrame.UpVector)
	arm.cuff.CFrame = wristCF * CFrame.new(0, 0, 0.05)
	arm.wrist.CFrame = wristCF * CFrame.new(0, 0, -0.02)
	if arm.watchBand and arm.watchFace then
		arm.watchBand.CFrame = wristCF * CFrame.new(0, 0, 0.115)
		arm.watchFace.CFrame = wristCF * CFrame.new(0, 0.078, 0.115)
	end

	local handCF = CFrame.lookAt(hand, hand + foreDir, camera.CFrame.UpVector)
	arm.palm.CFrame = handCF
	arm.knuckle.CFrame = handCF * CFrame.new(0, 0.026, -0.036)
	arm.fingers.CFrame = handCF * CFrame.new(0, -0.02, -0.082) * CFrame.Angles(math.rad(-26), 0, 0)
	local thumbSign = (arm.side == "Left") and 1 or -1
	arm.thumb.CFrame = handCF * CFrame.new(thumbSign * 0.06, 0.012, -0.032) * CFrame.Angles(0, math.rad(thumbSign * -18), 0)
end

-- Reload keyframes: { progress, left hand (weapon space) }
local function buildReloadKeys(data)
	local rest, mag = data.grips.fpLeft, data.grips.fpMag
	local keys = {
		{ 0.00, rest }, { 0.14, mag },
		{ 0.28, mag + Vector3.new(0, -0.3, 0.03) }, -- pull magazine
		{ 0.42, mag + Vector3.new(-0.35, -1.3, 0.2) }, -- to pouch
		{ 0.60, mag + Vector3.new(0, -0.4, 0.03) }, -- fresh magazine up
		{ 0.72, mag }, -- seat it
	}
	if data.model == "pistol" then -- rack the slide
		table.insert(keys, { 0.84, Vector3.new(-0.06, 0.08, 0) })
		table.insert(keys, { 0.90, Vector3.new(-0.06, 0.08, 0.1) })
	else -- tap the magazine
		table.insert(keys, { 0.79, mag + Vector3.new(0, -0.07, 0) })
		table.insert(keys, { 0.83, mag + Vector3.new(0, 0.02, 0) })
	end
	table.insert(keys, { 1.00, rest })
	return keys
end

local function sampleReload(p)
	local mag = weaponData.grips.fpMag
	for i = 2, #reloadKeys do
		local a, b = reloadKeys[i - 1], reloadKeys[i]
		if p <= b[1] then
			local hand = a[2]:Lerp(b[2], smooth((p - a[1]) / (b[1] - a[1])))
			local carried = p > 0.14 and p < 0.72
			return hand, carried and (hand - mag) or Vector3.zero
		end
	end
	return weaponData.grips.fpLeft, Vector3.zero
end

function ViewmodelController.GetAdsFactor()
	return adsFactor
end

function ViewmodelController.GetViewmodel()
	return viewmodel
end

function ViewmodelController.SetVisible(state)
	if state == visible then return end
	visible = state
	applyVisibility(state)
end

function ViewmodelController.SetWeapon(weaponId)
	destroyViewmodel()
	currentWeaponId = weaponId
	weaponData = weaponId and WeaponConfig.Get(weaponId) or nil
	if not weaponData then return end

	viewmodel = WeaponModelBuilder.BuildViewmodel(weaponData)
	local skin = getActiveSkin()
	arms = {
		right = buildArm("Right", skin),
		left = buildArm("Left", skin),
	}
	local mag = viewmodel:FindFirstChild("Mag")
	magWeld = viewmodel.PrimaryPart:FindFirstChild("MagWeld")
	magBase = mag and magWeld and magWeld.C0
	slideWeld = viewmodel.PrimaryPart:FindFirstChild("SlideWeld")
	slideBase = slideWeld and slideWeld.C0
	reloadKeys = buildReloadKeys(weaponData)

	equipFactor, holstering = 1, false
	adsFactor, adsTarget = 0, 0
	sprintFactor, sprintTarget = 0, 0
	kick, swayX, swayY = 0, 0, 0
	landValue, landVelocity, airOffset = 0, 0, 0
	viewmodel.Parent = camera
	applyVisibility(visible)
end

-- Lower the weapon, then remove it
function ViewmodelController.Holster()
	holstering = true
	adsTarget, sprintTarget = 0, 0
	reloadStart = nil
end

local slideFactor, slideTarget = 0, 0
function ViewmodelController.SetSliding(active)
	slideTarget = active and 1 or 0
end

function ViewmodelController.SetAds(active)
	adsTarget = active and 1 or 0
end

function ViewmodelController.SetSprinting(active)
	sprintTarget = active and 1 or 0
end

function ViewmodelController.SetMoving(speed)
	moveSpeed = speed
end

function ViewmodelController.FireKick()
	local add = weaponData and weaponData.recoil.viewKick or 0.45
	kick = math.min(kick + add * 1.35, 1.25)
	kickRoll = math.clamp(kickRoll + (math.random() * 2 - 1) * add * 5.0, -4.5, 4.5)
end

function ViewmodelController.PlayReload(reloadTime, elapsed)
	reloadStart = os.clock() - (elapsed or 0)
	reloadDuration = reloadTime
end

function ViewmodelController.IsReloading()
	return reloadStart ~= nil
end

local function update(dt)
	if not viewmodel or not weaponData then return end
	dt = math.min(dt, 1 / 30)
	local handling = weaponData.handling

	local adsRate = dt / math.max(weaponData.adsTime, 0.01)
	adsFactor += math.clamp(adsTarget - adsFactor, -adsRate, adsRate)
	sprintFactor = approach(sprintFactor, sprintTarget, 10, dt)
	if holstering then
		equipFactor = math.min(equipFactor + dt / 0.22, 1)
		if equipFactor >= 1 then
			destroyViewmodel()
			return
		end
	else
		equipFactor = math.max(equipFactor - dt / weaponData.equipTime, 0)
	end

	local ads = smooth(adsFactor)
	local calm = 1 - ads * 0.95
	local equip = smooth(equipFactor)

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local airborne = humanoid ~= nil and humanoid.FloorMaterial == Enum.Material.Air
	local vertical = root and root.AssemblyLinearVelocity.Y or 0
	if airborne then
		lastFallSpeed = math.max(-vertical, 0)
	elseif wasAirborne then
		landVelocity -= math.clamp(lastFallSpeed / 30, 0.4, 2) * 1.6
	end
	wasAirborne = airborne
	airOffset = approach(airOffset, airborne and math.clamp(-vertical * 0.003, -0.09, 0.09) or 0, 8, dt)
	landVelocity += (-140 * landValue - 18 * landVelocity) * dt
	landValue += landVelocity * dt

	local walking = airborne and 0 or math.clamp(moveSpeed / 16, 0, 1.5)
	moveBlend = approach(moveBlend, walking, 10, dt)
	bobTime += dt * (5 + moveBlend * 4.5)
	local bobScale = moveBlend * handling.bobAmount * calm
	local bob = CFrame.new(
		math.sin(bobTime) * 0.045 * bobScale,
		-math.abs(math.cos(bobTime)) * 0.04 * bobScale,
		0
	) * CFrame.Angles(math.rad(math.sin(bobTime * 2) * 0.6 * bobScale), 0, math.rad(math.sin(bobTime) * 1.4 * bobScale))
	local breathe = CFrame.new(0, math.sin(os.clock() * 1.7) * 0.006 * calm, 0)

	local delta = UserInputService:GetMouseDelta()
	swayX = approach(swayX, math.clamp(delta.X * 0.12, -4, 4), 12, dt)
	swayY = approach(swayY, math.clamp(delta.Y * 0.12, -4, 4), 12, dt)
	local swayScale = handling.swayAmount * calm
	local sway = CFrame.Angles(math.rad(-swayY * swayScale), math.rad(-swayX * swayScale), math.rad(-swayX * 0.5 * swayScale))

	kick = approach(kick, 0, weaponData.recoil.viewKickRecovery * 0.85, dt)
	kickRoll = approach(kickRoll, 0, 14, dt)
	local recoil = CFrame.new(0, 0.03 * kick * (1 - ads * 0.5), 0.42 * kick * (1 - ads * 0.35))
		* CFrame.Angles(math.rad(12.5 * kick * (1 - ads * 0.58)), 0, math.rad(kickRoll * (1 - ads * 0.6)))

	local leftHand, magOffset, reloadTilt = weaponData.grips.fpLeft, Vector3.zero, 0
	local rack = 0
	if reloadStart then
		local p = (os.clock() - reloadStart) / reloadDuration
		if p >= 1 then
			reloadStart = nil
		else
			leftHand, magOffset = sampleReload(p)
			rack = smooth((p - 0.84) / 0.06) * smooth((0.96 - p) / 0.04)
			reloadTilt = smooth(p / 0.15) * smooth((1 - p) / 0.2)
		end
	end
	if magBase then
		magWeld.C0 = CFrame.new(magOffset) * magBase
	end
	if slideBase then
		local travel = math.max(math.min(kick / weaponData.recoil.viewKick, 1), rack)
		slideWeld.C0 = CFrame.new(0, 0, 0.09 * travel) * slideBase
	end
	local reloadPose = CFrame.new(-0.12 * reloadTilt, 0.08 * reloadTilt, 0)
		* CFrame.Angles(math.rad(8) * reloadTilt, math.rad(5) * reloadTilt, math.rad(20) * reloadTilt)

	local base = handling.hipCFrame:Lerp(handling.adsCFrame, ads)
	base = base:Lerp(handling.sprintCFrame, sprintFactor * (1 - ads))
	base *= CFrame.new(0, -0.7 * equip, 0.2 * equip) * CFrame.Angles(math.rad(-30) * equip, 0, math.rad(20) * equip)

	local air = CFrame.new(0, (airOffset + landValue) * calm, 0)
	slideFactor = approach(slideFactor, slideTarget, 10, dt)
	base *= CFrame.Angles(0, 0, math.rad(14) * slideFactor * (1 - ads))
	local SIGHT = CFrame.new(0, handling.sightHeight, 0)
	local pose = air * breathe * bob * base * reloadPose * SIGHT * sway * recoil * SIGHT:Inverse()
	local weaponCFrame = camera.CFrame * pose
	viewmodel:PivotTo(weaponCFrame)

	local cam = camera.CFrame
	solveArm(arms.right, cam:PointToWorldSpace(SHOULDER_R), weaponCFrame:PointToWorldSpace(weaponData.grips.fpRight), cam:VectorToWorldSpace(POLE_R))
	solveArm(arms.left, cam:PointToWorldSpace(SHOULDER_L), weaponCFrame:PointToWorldSpace(leftHand), cam:VectorToWorldSpace(POLE_L))
end

local function watchCharacterSkin(character)
	if not character then return end
	character:GetAttributeChangedSignal("OperatorSkin"):Connect(function()
		rebuildArms()
	end)
	rebuildArms()
end

function ViewmodelController.Init()
	player.CharacterAdded:Connect(watchCharacterSkin)
	if player.Character then
		watchCharacterSkin(player.Character)
	end
	-- Runs immediately after CameraController (Camera + 1)
	RunService:BindToRenderStep("VanguardViewmodel", Enum.RenderPriority.Camera.Value + 2, update)
end

return ViewmodelController
