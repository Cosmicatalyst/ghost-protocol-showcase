--[==[
	CameraController (client only)
	Fully scriptable first/third-person camera:
	  - Spring-based recoil that kicks up and recovers smoothly
	  - Smooth ADS FOV transitions
	  - Perspective toggle (V key) for locked over-the-shoulder combat third-person
	  - Unlocked third-person mode (F5 key): frees cursor, right-drag orbits 360°,
	    scroll zooms, and AutoRotate lets you walk freely while inspecting your skin
	  - Third-person camera collision so walls never block the view
	  - Shift-lock style character rotation while the mouse is locked
]==]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local CameraController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Spring: critically damped oscillator for smooth recoil kick/recovery.
local Spring = {}
Spring.__index = Spring
function Spring.new(stiffness)
	return setmetatable({ value = 0, velocity = 0, stiffness = stiffness, damping = 2 * math.sqrt(stiffness) }, Spring)
end
function Spring:impulse(amount)
	self.velocity += amount
end
function Spring:update(dt)
	-- Small fixed steps: a long frame (tabbed out) would otherwise make the
	-- spring overshoot more each time and spin the camera
	local remaining = math.min(dt, 0.1)
	while remaining > 0 do
		local step = math.min(remaining, 1 / 120)
		local accel = -self.stiffness * self.value - self.damping * self.velocity
		self.velocity += accel * step
		self.value += self.velocity * step
		remaining -= step
	end
end

-- State
local yaw = 0
local pitch = 0
local firstPerson = true
local freeThirdPerson = false
local prevFirstPerson = true
local orbiting = false
local thirdPersonDistance = GameConfig.CAMERA_THIRD_PERSON_DISTANCE
local targetFov = GameConfig.CAMERA_DEFAULT_FOV
local pitchRecoil = Spring.new(180)
local yawRecoil = Spring.new(180)
local rollRecoil = Spring.new(220)
local fovRecoil = Spring.new(260)

-- UI mode: while a menu is open the cursor is freed and the camera ignores the
-- mouse entirely. SetUIMode(false) restores locked combat aiming.
local uiMode = false

-- The first mouse movement after refocusing can be a huge jump
local focused, ignoreMouseUntil = true, 0

function CameraController.SetUIMode(active)
	uiMode = active
	if uiMode then
		orbiting = false
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	elseif not freeThirdPerson then
		UserInputService.MouseIconEnabled = false
	end
end

local aimPitch = 0
local slideTarget, slideDrop = 0, 0
function CameraController.SetSliding(active)
	slideTarget = active and 1.3 or 0
end

function CameraController.GetAimPitch()
	return aimPitch
end

function CameraController.IsFirstPerson()
	return firstPerson
end

function CameraController.IsFreeCamera()
	return freeThirdPerson
end

-- Tactical FPS recoil: permanent camera climb (must pull down to control spray)
-- combined with a snappy spring kick, micro camera roll, and subtle FOV punch.
function CameraController.ApplyRecoil(pitchDegrees, yawDegrees, recovery, adsFactor)
	local ads = math.clamp(adsFactor or 0, 0, 1)
	-- Hip-fire kicks harder; ADS tightens recoil to reward aimed bursts.
	local scale = 1.25 - 0.50 * ads
	local pDeg = pitchDegrees * scale
	local yDeg = yawDegrees * scale

	-- 1. Sustained climb: permanently shifts aim upward/sideways so sprays need control
	pitch = math.clamp(pitch + pDeg * 0.58, -80, 85)
	yaw = (yaw + yDeg * 0.42) % 360

	-- 2. Snappy spring kick + settle
	local stiffness = 175 * ((recovery or 9) / 9)
	pitchRecoil.stiffness = stiffness
	pitchRecoil.damping = 1.85 * math.sqrt(stiffness)
	yawRecoil.stiffness = stiffness
	yawRecoil.damping = 1.9 * math.sqrt(stiffness)
	pitchRecoil:impulse(pDeg * 54)
	yawRecoil:impulse(yDeg * 46)

	-- 3. Crisp camera roll & FOV punch for physical gun weight
	local rollSign = yDeg >= 0 and 1 or -1
	rollRecoil:impulse((math.abs(yDeg) * 18 + pDeg * 8) * rollSign * (1 - ads * 0.35))
	fovRecoil:impulse(math.clamp(pDeg * 14, 6, 26))
end

function CameraController.SetFov(fov)
	targetFov = fov
end

function CameraController.TogglePerspective()
	if freeThirdPerson then
		freeThirdPerson = false
		orbiting = false
		firstPerson = true
	else
		firstPerson = not firstPerson
	end
end

local function getHeadPosition(character)
	local head = character and character:FindFirstChild("Head")
	if head then
		return head.Position
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root then
		return root.Position + Vector3.new(0, 1.5, 0)
	end
	return camera.CFrame.Position
end

local function hideCharacterInFirstPerson(character, hidden)
	if not character then return end
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = hidden and 1 or 0
		end
	end
end

local function setAutoRotate(character, enabled)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.AutoRotate = enabled
	end
end

function CameraController.Init()
	camera.CameraType = Enum.CameraType.Scriptable

	-- Mouse look (always active when locked; requires right-drag in F5 free third-person)
	UserInputService.InputChanged:Connect(function(input)
		if uiMode then return end -- free cursor: menus own the mouse
		if freeThirdPerson and not orbiting then return end
		if not focused or os.clock() < ignoreMouseUntil then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			yaw = (yaw - input.Delta.X * GameConfig.CAMERA_SENSITIVITY) % 360
			pitch = math.clamp(pitch - input.Delta.Y * GameConfig.CAMERA_SENSITIVITY, -80, 85)
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		focused = false
		orbiting = false
	end)
	UserInputService.WindowFocused:Connect(function()
		focused = true
		ignoreMouseUntil = os.clock() + 0.2
	end)

	-- Perspective toggles (V = locked combat 1st/3rd, F5 = unlocked 3rd-person orbit)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if uiMode then return end
		if input.UserInputType == Enum.UserInputType.MouseButton2 and freeThirdPerson and not gameProcessed then
			orbiting = true
			return
		end
		if gameProcessed then return end
		if input.KeyCode == Enum.KeyCode.V then
			CameraController.TogglePerspective()
			local character = player.Character
			if character then
				hideCharacterInFirstPerson(character, firstPerson)
				setAutoRotate(character, false)
			end
		elseif input.KeyCode == Enum.KeyCode.F5 then
			freeThirdPerson = not freeThirdPerson
			orbiting = false
			if freeThirdPerson then
				prevFirstPerson = firstPerson
				firstPerson = false
			else
				firstPerson = prevFirstPerson
			end
			local character = player.Character
			if character then
				hideCharacterInFirstPerson(character, firstPerson)
				setAutoRotate(character, freeThirdPerson)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			orbiting = false
		end
	end)

	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if gameProcessed or uiMode or firstPerson then return end
		if input.UserInputType == Enum.UserInputType.MouseWheel
			and (freeThirdPerson or UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt)) then
			thirdPersonDistance = math.clamp(thirdPersonDistance - input.Position.Z * 1.1, 2.5, 14)
		end
	end)

	-- Keep character hidden through respawns and part changes
	player.CharacterAdded:Connect(function(character)
		if firstPerson then
			task.defer(hideCharacterInFirstPerson, character, true)
		end
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid then
			humanoid.AutoRotate = freeThirdPerson
		end
	end)
	if player.Character then
		setAutoRotate(player.Character, freeThirdPerson)
		if firstPerson then
			task.defer(hideCharacterInFirstPerson, player.Character, true)
		end
	end

	RunService:BindToRenderStep("VanguardCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		-- Keep the mouse locked in combat, or unlocked in UI / F5 free third-person.
		if not uiMode then
			if freeThirdPerson then
				if orbiting then
					UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
					UserInputService.MouseIconEnabled = false
				else
					UserInputService.MouseBehavior = Enum.MouseBehavior.Default
					UserInputService.MouseIconEnabled = true
				end
			else
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
				UserInputService.MouseIconEnabled = false
			end
		end

		-- The default camera script can reclaim the camera (e.g. on respawn);
		-- re-assert scriptable every frame so it can never fight our CFrame writes.
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end

		pitchRecoil:update(dt)
		yawRecoil:update(dt)
		rollRecoil:update(dt)
		fovRecoil:update(dt)

		-- Smooth FOV + recoil punch
		local desiredFov = math.clamp(targetFov + math.clamp(fovRecoil.value, 0, 3.5), 35, 95)
		camera.FieldOfView = camera.FieldOfView + (desiredFov - camera.FieldOfView) * math.min(dt * 16, 1)

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		slideDrop += (slideTarget - slideDrop) * math.min(dt * 10, 1)
		local headPos = root and (root.Position + Vector3.new(0, 1.5 - slideDrop, 0)) or getHeadPosition(character)

		local totalPitch = math.clamp(pitch + pitchRecoil.value, -85, 88)
		local totalYaw = yaw + yawRecoil.value
		aimPitch = totalPitch
		local rollDeg = math.clamp(rollRecoil.value, -3.5, 3.5)
		local look = CFrame.fromEulerAnglesYXZ(math.rad(totalPitch), math.rad(totalYaw), math.rad(rollDeg))

		if firstPerson or not root then
			-- Anchor the eye to the root part (the animated head bobs and would
			-- jitter the camera), nudged forward so the near plane never clips.
			local eyePos = root and (root.Position + Vector3.new(0, 1.45 - slideDrop, 0)) or headPos
			camera.CFrame = (look + eyePos) * CFrame.new(0, 0, -0.3)

			-- Re-apply every frame: parts added after spawn (accessories, the
			-- held weapon) must stay invisible in first person too.
			if character then
				hideCharacterInFirstPerson(character, true)
			end
		elseif freeThirdPerson then
			-- Unlocked F5 third-person: orbit cleanly around the character without
			-- forcing character rotation so you can inspect your operator from any angle.
			local pivot = headPos + Vector3.new(0, 0.25, 0)
			local desired = pivot - look.LookVector * thirdPersonDistance
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local exclude = { camera }
			if character then table.insert(exclude, character) end
			params.FilterDescendantsInstances = exclude
			local ray = workspace:Raycast(pivot, desired - pivot, params)
			if ray then
				desired = pivot + (desired - pivot).Unit * math.max((ray.Position - pivot).Magnitude - 0.3, 0.5)
			end
			camera.CFrame = look + desired
		else
			-- Locked combat third-person: over-the-right-shoulder.
			local offset = GameConfig.CAMERA_SHOULDER_OFFSET
			local pivot = headPos + look.RightVector * offset.X + look.UpVector * offset.Y
			local desired = pivot - look.LookVector * thirdPersonDistance
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			local exclude = { camera }
			if character then table.insert(exclude, character) end
			params.FilterDescendantsInstances = exclude
			local ray = workspace:Raycast(pivot, desired - pivot, params)
			if ray then
				desired = pivot + (desired - pivot).Unit * math.max((ray.Position - pivot).Magnitude - 0.3, 0.5)
			end
			camera.CFrame = look + desired

			-- Face where the camera looks. The body only turns; aiming up and
			-- down is done by the arms and waist (ThirdPersonWeapons).
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, math.rad(totalYaw), 0)
		end

		-- In first person the body is hidden; rotate it to match aim so the
		-- third-person silhouettes other players see stay accurate.
		if root and firstPerson then
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, math.rad(totalYaw), 0)
		end
	end)
end

return CameraController
