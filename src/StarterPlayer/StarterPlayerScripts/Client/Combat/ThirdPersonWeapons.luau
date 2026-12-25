--[==[
	ThirdPersonWeapons (client only)
	Animates the real character rig of every player (including yourself) holding
	a weapon. Both arms are solved with IK into each joint's Transform after the
	Animator runs, so legs keep their normal walk/run animations. The gun is
	welded to the right hand. Works with R6, R15 Motor6D and AnimationConstraint.
]==]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponConfig = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponConfig"))
local WeaponModelBuilder = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponModelBuilder"))
local Net = require(Shared:WaitForChild("Net"))
local WeaponController = require(script.Parent:WaitForChild("WeaponController"))
local CameraController = require(script.Parent:WaitForChild("CameraController"))

local Locomotion = require(script.Parent:WaitForChild("Locomotion"))

local ThirdPersonWeapons = {}
local player = Players.LocalPlayer

local states = {} -- [player] = animation state

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function approach(a, b, rate, dt)
	return a + (b - a) * (1 - math.exp(-rate * dt))
end

local function findJoints(character)
	local joints = {}
	for _, d in ipairs(character:GetDescendants()) do
		if d:IsA("Motor6D") then
			if d.Part0 and d.Part1 then
				joints[d.Name] = { joint = d, c0 = d.C0, c1 = d.C1 }
			end
		elseif d:IsA("AnimationConstraint") then
			local a0, a1 = d.Attachment0, d.Attachment1
			if a0 and a1 then
				joints[d.Name] = { joint = d, c0 = a0.CFrame, c1 = a1.CFrame }
			end
		end
	end
	return joints
end

-- Child part CFrame for a given Transform
local function childCFrame(j, parent, transform)
	return parent * j.c0 * transform * j.c1:Inverse()
end

-- Blend a joint from its animated pose toward a wanted Transform
local function pose(j, parent, transform, weight)
	local blended = j.joint.Transform:Lerp(transform, weight)
	j.joint.Transform = blended
	return childCFrame(j, parent, blended)
end

local function basis(direction, hint)
	local up = -direction.Unit
	local right = hint:Cross(up)
	if right.Magnitude < 0.01 then right = Vector3.xAxis:Cross(up) end
	return CFrame.fromMatrix(Vector3.zero, right.Unit, up)
end

-- Point a limb: its local vector (joint to tip) runs along `direction`
local function aimLimb(j, parent, localVector, direction, hint, pivot, weight)
	local rotation = basis(direction, hint) * basis(localVector, -Vector3.zAxis):Inverse()
	local part = rotation + (pivot - rotation * j.c1.Position)
	return pose(j, parent, j.c0:Inverse() * parent:Inverse() * part * j.c1, weight)
end

-- R15 arm: returns the hand's CFrame
local function solveR15(joints, side, torso, target, pole, hint, weight)
	local shoulder, elbow, wrist = joints[side .. "Shoulder"], joints[side .. "Elbow"], joints[side .. "Wrist"]
	local upperVector = elbow.c0.Position - shoulder.c1.Position
	local foreVector = wrist.c0.Position - elbow.c1.Position
	local a = upperVector.Magnitude
	local b = foreVector.Magnitude + wrist.c1.Position.Magnitude

	local pivot = torso * shoulder.c0.Position
	local offset = target - pivot
	local direction = offset.Unit
	local distance = offset.Magnitude
	local slide = Vector3.zero
	if distance > a + b - 0.02 then -- reach: let the shoulder give a little
		slide = direction * (distance - (a + b - 0.02))
		distance = a + b - 0.02
	end
	distance = math.max(distance, math.abs(a - b) + 0.05)
	pivot += slide
	local along = (a * a - b * b + distance * distance) / (2 * distance)
	local bend = (pole - direction * pole:Dot(direction)).Unit
	local elbowPoint = pivot + direction * along + bend * math.sqrt(math.max(a * a - along * along, 0))

	local upper = aimLimb(shoulder, torso, upperVector, elbowPoint - pivot, hint, pivot, weight)
	local forePivot = upper * elbow.c0.Position
	local fore = aimLimb(elbow, upper, foreVector, pivot + direction * distance - elbowPoint, hint, forePivot, weight)
	return pose(wrist, fore, CFrame.identity, weight), a + b
end

-- R6 arm: one straight segment whose tip lands on the target
local function solveR6(joints, side, torso, target, hint, weight)
	local shoulder = joints[side .. " Shoulder"]
	local tip = Vector3.new(0, -0.9, 0)
	local localVector = tip - shoulder.c1.Position
	local direction = (target - torso * shoulder.c0.Position).Unit
	local pivot = target - direction * localVector.Magnitude
	local arm = aimLimb(shoulder, torso, localVector, direction, hint, pivot, weight)
	return arm * CFrame.new(tip)
end

-- Left hand through a reload, in scaled weapon space
local function reloadHand(p, rest, mag)
	local keys = {
		{ 0, rest }, { 0.14, mag }, { 0.28, mag + Vector3.new(0, -0.4, 0) },
		{ 0.42, mag + Vector3.new(-0.25, -0.9, 0) }, { 0.6, mag + Vector3.new(0, -0.5, 0) },
		{ 0.72, mag }, { 0.83, mag }, { 1, rest },
	}
	for i = 2, #keys do
		local a, b = keys[i - 1], keys[i]
		if p <= b[1] then
			local hand = a[2]:Lerp(b[2], smooth((p - a[1]) / (b[1] - a[1])))
			return hand, (p > 0.14 and p < 0.72) and hand - mag or Vector3.zero
		end
	end
	return rest, Vector3.zero
end

local function animate(who, dt)
	local character = who.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local model = character and character:FindFirstChild("HeldWeapon")
	local gunRoot = model and model.PrimaryPart
	local weld = gunRoot and gunRoot:FindFirstChild("HandWeld")
	if not humanoid or not root or humanoid.Health <= 0 then return end

	local state = states[who]
	if not state or state.character ~= character then
		state = { character = character, joints = findJoints(character), ads = 0, sprint = 0, weight = 0, shot = 0, slide = 0, legYaw = 0 }
		states[who] = state
	end
	local joints = state.joints
	local r6 = humanoid.RigType == Enum.HumanoidRigType.R6
	local needed = r6 and { "RootJoint", "Right Shoulder", "Left Shoulder" }
		or { "Root", "Waist", "RightShoulder", "RightElbow", "RightWrist", "LeftShoulder", "LeftElbow", "LeftWrist" }
	for _, name in ipairs(needed) do
		local j = joints[name]
		if not j or not j.joint.Parent then
			state.joints = findJoints(character) -- rig still loading or rebuilt
			return
		end
	end

	local sliding
	if who == player then
		sliding = WeaponController.GetState().sliding
	else
		sliding = character:GetAttribute("Sliding") == true
	end
	Locomotion.Apply(state, joints, character, humanoid, root, sliding, dt)
	if not weld or not weld.Part0 then return end

	-- Gather state
	local aiming, sprinting, holstered, reloadStart, lastShot, yawLook, pitch
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	yawLook = root.CFrame.LookVector
	if who == player then
		local own = WeaponController.GetState()
		aiming, sprinting, holstered = own.aiming, own.sprinting, own.holstered
		reloadStart, lastShot = own.reloadStart, own.lastShot
		pitch = CameraController.GetAimPitch()
	else
		aiming, holstered = character:GetAttribute("Aiming"), character:GetAttribute("Holstered")
		sprinting = speed > 19
		reloadStart, lastShot = state.reloadStart, state.lastShot or 0
		pitch = character:GetAttribute("AimPitch") or 0
	end

	local config = WeaponConfig.Get(model:GetAttribute("WeaponId"))
	if not config then return end
	if state.model ~= model then -- weapon switched
		state.model = model
		state.reloadStart = nil
		if who ~= player then reloadStart = nil end
	end
	local grips, third = config.grips, config.third
	local S = config.heldScale or WeaponModelBuilder.HELD_SCALE
	local gripRight, gripLeft, gripMag = grips.right * S, grips.left * S, grips.mag * S
	local reloadTime = config.reloadTime
	local p = reloadStart and (os.clock() - reloadStart) / reloadTime or 1
	if p >= 1 then reloadStart = nil end

	state.ads = approach(state.ads, aiming and 1 or 0, 14, dt)
	state.sprint = approach(state.sprint, (sprinting and not reloadStart) and 1 or 0, 10, dt)
	state.weight = approach(state.weight, holstered and 0 or 1, 12, dt)
	local ads, sprint, weight = state.ads, state.sprint * (1 - state.ads), state.weight
	local shotAge = os.clock() - (lastShot or 0)
	local kick = math.exp(-shotAge * 18)

	-- Aim direction
	local pitchRad = math.rad(pitch)
	local flat = Vector3.new(yawLook.X, 0, yawLook.Z).Unit
	local aimDirection = flat * math.cos(pitchRad) + Vector3.yAxis * math.sin(pitchRad)
	if who == player then
		-- converge on whatever the crosshair is over
		local camera = workspace.CurrentCamera
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character, camera }
		local look = camera.CFrame.LookVector
		local hit = workspace:Raycast(camera.CFrame.Position, look * 600, params)
		local point = hit and hit.Position or camera.CFrame.Position + look * 600
		local from = root.Position + Vector3.new(0, 1, 0)
		if (point - from).Magnitude > 8 then aimDirection = (point - from).Unit end
	end
	local aim = CFrame.lookAt(Vector3.zero, aimDirection)
	local hint = aim.LookVector + aim.UpVector

	-- Torso
	local torso
	if r6 then
		torso = childCFrame(joints.RootJoint, root.CFrame, joints.RootJoint.joint.Transform)
	else
		local lower = childCFrame(joints.Root, root.CFrame, joints.Root.joint.Transform)
		local upright = 1 - sprint
		local waist = CFrame.Angles(pitchRad * 0.35 * upright - 0.25 * state.slide, math.rad(-50) * upright - state.legYaw, 0)
		torso = pose(joints.Waist, lower, waist, weight)
		if joints.Neck then
			pose(joints.Neck, torso, CFrame.Angles(pitchRad * 0.3 * upright, math.rad(48) * upright, 0), weight)
		end
	end

	-- Where the right hand goes, and how the gun is turned
	local reloadBlend = reloadStart and smooth(p / 0.15) * smooth((1 - p) / 0.2) or 0
	local step = math.clamp(speed / 16, 0, 1.5) * (1 - ads)
	local t = os.clock() * 9
	local offset = third.hip:Lerp(third.ads, ads):Lerp(third.sprint, sprint)
		+ Vector3.new(math.sin(t) * 0.05 * step, math.abs(math.cos(t)) * 0.06 * step, 0.12 * kick)
		+ Vector3.new(0.05, -0.05, 0.1) * reloadBlend
	local turn = CFrame.identity:Lerp(third.sprintTurn, sprint)
		* CFrame.Angles(math.rad(5 * kick + 12 * reloadBlend), 0, math.rad(25) * reloadBlend)
	local gunRotation = aim * turn

	local shoulder = joints[r6 and "Right Shoulder" or "RightShoulder"]
	local target = torso * shoulder.c0.Position + aim:VectorToWorldSpace(offset)
	local hand
	if r6 then
		hand = solveR6(joints, "Right", torso, target, hint, weight)
	else
		hand = solveR15(joints, "Right", torso, target, aim:VectorToWorldSpace(Vector3.new(0.7, -1, 0.3)), hint, weight)
	end

	-- The gun sits in the hand; only its rotation follows the aim
	local held = gunRotation + (hand.Position - gunRotation * gripRight)
	local slung = torso * CFrame.new(0, 0, 0.75) * CFrame.Angles(0, 0, math.rad(35))
		* CFrame.Angles(math.rad(-90), math.rad(90), 0)
	local gun = slung:Lerp(held, weight)
	weld.C0 = hand:Inverse() * gun
	if r6 then -- weld is to the arm part, not the hand point
		weld.C0 = (hand * CFrame.new(0, 0.9, 0)):Inverse() * gun
	end

	-- Left hand on the handguard, or running the reload
	local leftGrip, magOffset = gripLeft, Vector3.zero
	if reloadStart then leftGrip, magOffset = reloadHand(p, gripLeft, gripMag) end
	local leftTarget = gun * leftGrip
	if reloadStart then -- never let the hand pass into or behind the chest
		local relative = torso:PointToObjectSpace(leftTarget)
		leftTarget = torso:PointToWorldSpace(Vector3.new(relative.X, math.max(relative.Y, -1), math.min(relative.Z, -0.9)))
	end
	if r6 then
		solveR6(joints, "Left", torso, leftTarget, hint, weight)
	else
		solveR15(joints, "Left", torso, leftTarget, aim:VectorToWorldSpace(Vector3.new(-0.7, -1, -0.2)), hint, weight)
	end

	local mag = model:FindFirstChild("Mag")
	local magWeld = gunRoot:FindFirstChild("MagWeld")
	if mag and magWeld then
		local base = magWeld:GetAttribute("Base")
		if not base then
			base = magWeld.C0
			magWeld:SetAttribute("Base", base)
		end
		magWeld.C0 = CFrame.new(magOffset) * base
	end
end

local function playShot(shooter)
	local character = shooter.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local model = character and character:FindFirstChild("HeldWeapon")
	local weapon = model and WeaponConfig.Get(model:GetAttribute("WeaponId"))
	if not root or not weapon then return end
	local sound = root:FindFirstChild("TPGunshot")
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "TPGunshot"
		sound.RollOffMode = Enum.RollOffMode.Inverse
		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = 200
		sound.Parent = root
	end
	sound.SoundId = weapon.soundId
	sound.Volume = weapon.soundVolume * 0.45
	sound.PlaybackSpeed = weapon.soundPitch * 0.96 + math.random() * 0.08
	sound:Play()
end

function ThirdPersonWeapons.Init()
	local weaponStateEvent = Net.GetEvent("WeaponState")
	if weaponStateEvent then
		weaponStateEvent.OnClientEvent:Connect(function(shooter, stateName)
			if typeof(shooter) ~= "Instance" or shooter == player then return end
			local state = states[shooter]
			if stateName == "fire" then
				if state then state.lastShot = os.clock() end
				playShot(shooter)
			elseif stateName == "reload" and state then
				state.reloadStart = os.clock()
			end
		end)
	end

	Players.PlayerRemoving:Connect(function(who)
		states[who] = nil
	end)

	local aimEvent = Net.GetEvent("AimState")
	local sendTimer = 0
	-- PreSimulation runs after the Animator, so these Transforms win
	RunService.PreSimulation:Connect(function(dt)
		for _, who in ipairs(Players:GetPlayers()) do
			animate(who, dt)
		end
		sendTimer += dt
		if aimEvent and sendTimer >= 0.1 then
			sendTimer = 0
			local own = WeaponController.GetState()
			aimEvent:FireServer(CameraController.GetAimPitch(), own.aiming, own.holstered, own.sliding)
		end
	end)
end

return ThirdPersonWeapons
