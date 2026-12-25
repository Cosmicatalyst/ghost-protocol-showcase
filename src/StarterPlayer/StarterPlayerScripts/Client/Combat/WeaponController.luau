--[==[
	WeaponController (client only)
	The brain of the weapon system -- owns the trigger. Everything the player
	does with a weapon flows through here:
	  - Input: fire (hold), ADS (hold), reload (R), sprint (LeftShift)
	  - Firing: rate of fire, fire modes (semi/burst/auto), spread cone raycasts
	  - Recoil: walks the per-shot recoil pattern, feeds camera + viewmodel
	  - Ammunition: predicted locally, corrected by the server's AmmoSync
	  - Presentation: drives ViewmodelController, CameraController and HUDController

	The client fires immediately for responsiveness and reports each shot to the
	server, which independently re-validates it (see CombatService).
]==]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local WeaponConfig = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponConfig"))
local Net = require(Shared:WaitForChild("Net"))

local CombatFolder = script.Parent
local CameraController = require(CombatFolder.CameraController)
local HUDController = require(CombatFolder.HUDController)
local ViewmodelController = require(CombatFolder.ViewmodelController)

local WeaponController = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Remotes
local WeaponFire, ReloadEvent, WeaponStateEvent, AmmoSync, EquipEvent, HitConfirm

-- Hotbar: up to five weapon ids, plus rounds left in weapons not in hand
local SLOT_COUNT = 5
local slots = {}
local currentSlot = 1
local storedAmmo = {}
local unlockedSet = {}
local menuOpen = false
local lastWheel = 0

-- Current weapon state
local weapon = nil -- config table for the equipped weapon
local mag, reserve = 0, 0
local reloading = false
local reloadStartedAt = 0
local sliding, slideStart, lastSlideEnd = false, 0, -10
local slideDirection = Vector3.zero
local SLIDE_TIME, SLIDE_COOLDOWN, SLIDE_RECOVERY = 0.9, 1.5, 0.2
local reloadToken = 0 -- invalidates a pending reload after re-equip
local drawnAt = 0

-- Trigger state
local triggerHeld = false
local holstered = false -- Q: weapon put away
local currentWeaponId = nil
local semiReady = true -- semi mode: one shot per click
local burstRemaining = 0
local lastShotTime = 0
local consecutiveShots = 0 -- indexes the recoil pattern
local lastFireTime = 0 -- for resetting the recoil pattern

-- Aim / movement state
local adsHeld = false
local sprintHeld = false
local sprinting = false

local TRACER_WIDTH = 0.03
local TRACER_LIFETIME = 0.08

-- Pickup where a random shot lands inside the spread cone (uniform disc).
local function spreadDirection(baseDirection, spreadDegrees)
	if spreadDegrees <= 0 then
		return baseDirection
	end
	local angle = math.random() * math.pi * 2
	local radius = math.sqrt(math.random()) * math.rad(spreadDegrees)
	-- Build two perpendicular axes and rotate the aim vector off-axis.
	local right = baseDirection:Cross(Vector3.yAxis)
	if right.Magnitude < 0.01 then
		right = Vector3.xAxis
	else
		right = right.Unit
	end
	local up = right:Cross(baseDirection).Unit
	return (baseDirection + right * math.cos(angle) * radius + up * math.sin(angle) * radius).Unit
end

local function currentSpread()
	local ads = ViewmodelController.GetAdsFactor()
	local spread = weapon.spreadHip + (weapon.spreadAds - weapon.spreadHip) * ads
	-- Sustained fire blooms the cone a little; ADS mostly resists it.
	local bloom = math.min(consecutiveShots * 0.08, 0.8) * (1 - ads * 0.7)
	return spread + bloom
end

-- A short neon streak from the muzzle to the impact point.
local function spawnTracer(from, to)
	local distance = (to - from).Magnitude
	if distance < 2 then return end
	local tracer = Instance.new("Part")
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanQuery = false
	tracer.CanTouch = false
	tracer.CastShadow = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 220, 150)
	tracer.Transparency = 0.2
	tracer.Size = Vector3.new(TRACER_WIDTH, TRACER_WIDTH, distance)
	tracer.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -distance / 2)
	tracer.Parent = camera

	local fade = TweenService:Create(tracer, TweenInfo.new(TRACER_LIFETIME), { Transparency = 1 })
	fade:Play()
	fade.Completed:Once(function()
		tracer:Destroy()
	end)
end

-- Brief neon pop on the muzzle part + a point light.
local muzzleFlashLight = nil
local function muzzleFlash()
	local viewmodel = ViewmodelController.GetViewmodel()
	local muzzlePart = viewmodel and viewmodel:FindFirstChild("Muzzle")
	if not muzzlePart then return end

	if not muzzleFlashLight or muzzleFlashLight.Parent ~= muzzlePart then
		muzzleFlashLight = Instance.new("PointLight")
		muzzleFlashLight.Color = Color3.fromRGB(255, 200, 120)
		muzzleFlashLight.Range = 8
		muzzleFlashLight.Brightness = 3
		muzzleFlashLight.Parent = muzzlePart
	end
	muzzleFlashLight.Enabled = true
	muzzlePart.Material = Enum.Material.Neon
	task.delay(0.04, function()
		if muzzlePart and muzzlePart.Parent then
			muzzlePart.Material = Enum.Material.Metal
		end
		if muzzleFlashLight then
			muzzleFlashLight.Enabled = false
		end
	end)
end

local function playSound()
	local viewmodel = ViewmodelController.GetViewmodel()
	local muzzlePart = viewmodel and viewmodel:FindFirstChild("Muzzle")
	if not muzzlePart then return end
	-- One reusable Sound: calling Play() while still playing restarts it, so
	-- rapid fire can never stack clips into a loud amorphous blob.
	local sound = muzzlePart:FindFirstChild("Gunshot")
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "Gunshot"
		sound.SoundId = weapon.soundId
		sound.Volume = weapon.soundVolume
		sound.RollOffMode = Enum.RollOffMode.Inverse
		sound.RollOffMinDistance = 10
		sound.RollOffMaxDistance = 120
		sound.Parent = muzzlePart
	end
	-- Slight pitch variation keeps sustained fire punchy, not machine-like.
	sound.PlaybackSpeed = weapon.soundPitch * 0.96 + math.random() * 0.08
	sound:Play()
end

-- State broadcast for third-person animation on other clients.
local function reportState(stateName)
	if WeaponStateEvent then
		WeaponStateEvent:FireServer(stateName)
	end
end

local function canFire()
	return weapon
		and not holstered
		and not menuOpen
		and not CameraController.IsFreeCamera()
		and not reloading
		and not sprinting
		and os.clock() - lastSlideEnd > SLIDE_RECOVERY
		and mag > 0
		and os.clock() - drawnAt > weapon.equipTime
end

local function fireOneShot()
	mag -= 1
	lastShotTime = os.clock()
	lastFireTime = os.clock()
	consecutiveShots += 1

	-- Recoil: walk the pattern, loop on repeat sustained fire.
	local pattern = weapon.recoil.pattern
	local kick = pattern[((consecutiveShots - 1) % #pattern) + 1]
	CameraController.ApplyRecoil(kick[1], kick[2], weapon.recoil.recovery, ViewmodelController.GetAdsFactor())
	ViewmodelController.FireKick()

	-- Raycast from the camera through the spread cone.
	local origin = camera.CFrame.Position
	local direction = spreadDirection(camera.CFrame.LookVector, currentSpread())

	local params = RaycastParams.new()
	local exclude = {}
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude

	local result = workspace:Raycast(origin, direction * weapon.range, params)
	local hitPosition = result and result.Position or (origin + direction * weapon.range)

	-- Presentation: first person draws effects from the viewmodel muzzle; third
	-- person draws them from the character's held weapon so bullets visibly
	-- leave the gun while still landing on the crosshair.
	playSound()
	muzzleFlash()
	local tracerOrigin
	if CameraController.IsFirstPerson() then
		local viewmodel = ViewmodelController.GetViewmodel()
		local muzzlePart = viewmodel and viewmodel:FindFirstChild("Muzzle")
		if muzzlePart then tracerOrigin = muzzlePart.Position end
	else
		local character = player.Character
		local held = character and character:FindFirstChild("HeldWeapon")
		local muzzlePart = held and held:FindFirstChild("Muzzle")
		if muzzlePart then tracerOrigin = muzzlePart.Position end
	end
	if tracerOrigin then
		spawnTracer(tracerOrigin, hitPosition)
	end

	-- Tell the server what we saw.
	if WeaponFire then
		WeaponFire:FireServer(origin, direction, result and result.Instance or nil, result and result.Position or nil)
	end
	reportState("fire")

	HUDController.SetAmmo(mag, reserve)
	HUDController.SetCrosshairSpread(currentSpread())
	HUDController.SetReloading(reloading and weapon and (os.clock() - reloadStartedAt) / weapon.reloadTime or nil)

	-- Auto-reload when the magazine runs dry.
	if mag <= 0 then
		WeaponController.StartReload()
	end
end

local function updateFiring(dt)
	if not weapon then return end

	-- Burst queue continues regardless of the trigger.
	if burstRemaining > 0 then
		if os.clock() - lastShotTime >= WeaponConfig.FireInterval(weapon) then
			burstRemaining -= 1
			if canFire() then
				fireOneShot()
			else
				burstRemaining = 0
			end
		end
		return
	end

	if not triggerHeld then
		semiReady = true
		-- Reset the recoil pattern after a pause in fire.
		if os.clock() - lastFireTime > 0.35 then
			consecutiveShots = 0
		end
		return
	end

	local interval = WeaponConfig.FireInterval(weapon)
	if os.clock() - lastShotTime < interval then return end
	if not canFire() then
		if mag <= 0 and not reloading then
			WeaponController.StartReload()
		end
		return
	end

	local mode = weapon.fireMode
	if mode == "semi" then
		if not semiReady then return end
		semiReady = false
		fireOneShot()
	elseif mode == "burst" then
		if not semiReady then return end
		semiReady = false
		burstRemaining = weapon.burstCount - 1
		fireOneShot()
	else -- auto
		fireOneShot()
	end
end

local function updateSprint(dt)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local wantsSprint = sprintHeld
		and not adsHeld
		and not triggerHeld
		and not reloading
		and not sliding
		and humanoid.MoveDirection.Magnitude > 0.1
		and humanoid.Health > 0

	if wantsSprint ~= sprinting then
		sprinting = wantsSprint
		ViewmodelController.SetSprinting(sprinting)
		reportState(sprinting and "sprint" or "idle")
		humanoid.WalkSpeed = sprinting and GameConfig.BASE_SPRINT_SPEED or GameConfig.BASE_WALK_SPEED
	end

	-- Feed movement speed to the viewmodel for bob intensity.
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		local velocity = root.AssemblyLinearVelocity
		ViewmodelController.SetMoving(Vector3.new(velocity.X, 0, velocity.Z).Magnitude)
	end
end

local function getHumanoid()
	return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
end

local function endSlide()
	if not sliding then return end
	sliding = false
	lastSlideEnd = os.clock()
	sprinting = false
	ViewmodelController.SetSliding(false)
	ViewmodelController.SetSprinting(false)
	CameraController.SetSliding(false)
	local humanoid = getHumanoid()
	if humanoid then humanoid.WalkSpeed = GameConfig.BASE_WALK_SPEED end
end

local function startSlide()
	local humanoid = getHumanoid()
	if not humanoid or humanoid.Health <= 0 then return end
	if sliding or reloading or os.clock() - lastSlideEnd < SLIDE_COOLDOWN then return end
	if humanoid.FloorMaterial == Enum.Material.Air then return end
	if humanoid.MoveDirection.Magnitude < 0.1 then return end
	sliding = true
	slideStart = os.clock()
	slideDirection = humanoid.MoveDirection.Unit
	sprinting = false
	ViewmodelController.SetSprinting(false)
	ViewmodelController.SetSliding(true)
	CameraController.SetSliding(true)
end

-- Runs after the default controls, so it overrides their movement input
local function updateSlide(dt)
	if not sliding then return end
	local humanoid = getHumanoid()
	local progress = (os.clock() - slideStart) / SLIDE_TIME
	if not humanoid or humanoid.Health <= 0 or progress >= 1 then
		endSlide()
		return
	end
	-- limited steering while sliding
	if humanoid.MoveDirection.Magnitude > 0.1 then
		local steered = slideDirection:Lerp(humanoid.MoveDirection.Unit, math.min(dt * 1.2, 1))
		if steered.Magnitude > 0.5 then slideDirection = steered.Unit end
	end
	humanoid.WalkSpeed = 32 - 20 * progress * progress
	humanoid:Move(slideDirection, false)
end

local function updateAds()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local freeCam = CameraController.IsFreeCamera()
	local allowed = weapon ~= nil
		and not holstered
		and not menuOpen
		and not freeCam
		and not reloading
		and not sprinting
		and humanoid ~= nil and humanoid.Health > 0

	local active = adsHeld and allowed
	ViewmodelController.SetAds(active)
	CameraController.SetFov(active and weapon.adsFov or GameConfig.CAMERA_DEFAULT_FOV)
	-- Crosshair fades out as the sights come up, and vanishes when holstered or in F5 free camera.
	HUDController.SetCrosshairVisible(not holstered and not freeCam
		and (not CameraController.IsFirstPerson() or ViewmodelController.GetAdsFactor() < 0.5))
end

-- Tell the server first, then update the local weapon
local function Equip_(weaponId, refill)
	if EquipEvent then
		EquipEvent:FireServer(weaponId, refill)
	end
	WeaponController.Equip(weaponId)
end

-- Equip a weapon by config id. Reloads the viewmodel and HUD.
function WeaponController.Equip(weaponId)
	local config = WeaponConfig.Get(weaponId)
	if not config then
		warn("[WeaponController] unknown weapon id: " .. tostring(weaponId))
		return
	end
	weapon = config
	currentWeaponId = weaponId
	holstered = false
	local stored = storedAmmo[weaponId]
	mag = stored and stored[1] or config.magSize
	reserve = stored and stored[2] or config.reserveSize
	semiReady = true
	triggerHeld = false
	reloading = false
	reloadToken += 1
	drawnAt = os.clock()
	burstRemaining = 0
	consecutiveShots = 0

	ViewmodelController.SetWeapon(weaponId)
	HUDController.SetWeaponName(config.displayName)
	HUDController.SetFireMode(config.fireMode)
	HUDController.SetAmmo(mag, reserve)
	HUDController.SetSlots(slots, currentSlot, storedAmmo)
	reportState("equip")
end

local function storeAmmo()
	if currentWeaponId then
		storedAmmo[currentWeaponId] = { mag, reserve }
	end
end

function WeaponController.SelectSlot(index)
	local weaponId = slots[index]
	if not weaponId or (index == currentSlot and not holstered) then return end
	storeAmmo()
	currentSlot = index
	Equip_(weaponId, false)
end

local function setMenu(open)
	menuOpen = open
	triggerHeld, adsHeld = false, false
	CameraController.SetUIMode(open)
	HUDController.SetDevMenu(open, function(weaponId) -- picked from the menu
		storeAmmo()
		slots[currentSlot] = weaponId
		storedAmmo[weaponId] = nil
		currentWeaponId = nil
		Equip_(weaponId, true)
		setMenu(false)
	end)
end

function WeaponController.StartReload()
	if not weapon or reloading or holstered or sliding then return end
	if mag >= weapon.magSize or reserve <= 0 then return end

	reloading = true
	reloadStartedAt = os.clock()
	reloadToken += 1
	local token = reloadToken
	ViewmodelController.PlayReload(weapon.reloadTime)
	if ReloadEvent then
		ReloadEvent:FireServer()
	end
	reportState("reload")

	-- Predict the ammo transfer; AmmoSync corrects any drift afterwards.
	local predictedMag, predictedReserve = mag, reserve
	task.delay(weapon.reloadTime, function()
		if not weapon or not reloading or token ~= reloadToken then return end
		local needed = weapon.magSize - predictedMag
		local taken = math.min(needed, predictedReserve)
		mag = predictedMag + taken
		reserve = predictedReserve - taken
		reloading = false
		HUDController.SetAmmo(mag, reserve)
	end)
end

-- Holster (Q): puts the weapon away or brings it back. The viewmodel and
-- crosshair follow immediately so the state always reads clearly.
function WeaponController.ToggleHolster()
	if not weapon then return end
	holstered = not holstered
	if holstered then
		triggerHeld = false
		adsHeld = false
		ViewmodelController.Holster()
		CameraController.SetFov(GameConfig.CAMERA_DEFAULT_FOV)
		reportState("idle")
	else
		ViewmodelController.SetWeapon(currentWeaponId)
		drawnAt = os.clock()
		if reloading then
			ViewmodelController.PlayReload(weapon.reloadTime, os.clock() - reloadStartedAt)
		end
		reportState("equip")
	end
end

-- Used by the HQ menus: frees the mouse and stops the gun firing
function WeaponController.SetUIOpen(open)
	menuOpen = open
	triggerHeld, adsHeld = false, false
	CameraController.SetUIMode(open)
end

function WeaponController.IsUIOpen()
	return menuOpen
end

function WeaponController.SetUnlockedItems(list)
	unlockedSet = {}
	if type(list) == "table" then
		for _, id in ipairs(list) do
			unlockedSet[id] = true
		end
	end
end

function WeaponController.IsItemUnlocked(itemId)
	return unlockedSet[itemId] == true
end

function WeaponController.GetLoadout()
	return slots[1], slots[2]
end

function WeaponController.ApplyLoadout(primary, secondary, activeSlot)
	slots[1], slots[2] = primary, secondary
	storedAmmo = {}
	currentWeaponId = nil
	currentSlot = (activeSlot == 2 and secondary) and 2 or 1
	WeaponController.Equip(slots[currentSlot]) -- the server has already switched
end

function WeaponController.GetState()
	return {
		aiming = adsHeld and not holstered and not reloading and not sprinting,
		sprinting = sprinting,
		sliding = sliding,
		holstered = holstered,
		reloadStart = reloading and reloadStartedAt or nil,
		lastShot = lastShotTime,
	}
end

function WeaponController.IsSprinting()
	return sprinting
end

function WeaponController.Init(data)
	WeaponController.SetUnlockedItems(data and data.unlockedItems)
	local loadout = data and data.loadout
	slots[1] = loadout and WeaponConfig.Get(loadout.primary) and loadout.primary or "Rifle_Standard"
	slots[2] = loadout and WeaponConfig.Get(loadout.secondary) and loadout.secondary or "Pistol_Standard"
	EquipEvent = Net.GetEvent("EquipWeapon")

	WeaponFire = Net.GetEvent("WeaponFire")
	ReloadEvent = Net.GetEvent("ReloadEvent")
	WeaponStateEvent = Net.GetEvent("WeaponState")
	AmmoSync = Net.GetEvent("AmmoSync")
	HitConfirm = Net.GetEvent("HitConfirm")

	-- Server is the authority on ammo -- accept corrections.
	if AmmoSync then
		AmmoSync.OnClientEvent:Connect(function(serverMag, serverReserve, weaponId)
			if weaponId ~= currentWeaponId then return end
			if typeof(serverMag) == "number" and typeof(serverReserve) == "number" then
				mag = serverMag
				reserve = serverReserve
				HUDController.SetAmmo(mag, reserve)
			end
		end)
	end

	-- Server-confirmed hitmarkers (hit / headshot / kill).
	if HitConfirm then
		HitConfirm.OnClientEvent:Connect(function(hitKind)
			HUDController.ShowHitmarker(hitKind)
		end)
	end

	-- Input ------------------------------------------------------------------
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if UserInputService:GetFocusedTextBox() then return end
		if gameProcessed and input.KeyCode ~= Enum.KeyCode.Space and input.KeyCode ~= Enum.KeyCode.LeftControl then return end
		local slotKeys = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }
		local slot = table.find(slotKeys, input.KeyCode)
		if input.KeyCode == Enum.KeyCode.P and RunService:IsStudio() and (not menuOpen or HUDController.IsDevMenuOpen()) then
			setMenu(not menuOpen)
		elseif menuOpen then
			return
		elseif slot then
			WeaponController.SelectSlot(slot)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not CameraController.IsFreeCamera() then
				triggerHeld = true
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			if not CameraController.IsFreeCamera() then
				adsHeld = true
			end
		elseif input.KeyCode == Enum.KeyCode.R then
			WeaponController.StartReload()
		elseif input.KeyCode == Enum.KeyCode.Q then
			WeaponController.ToggleHolster()
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			sprintHeld = true
		elseif input.KeyCode == Enum.KeyCode.LeftControl then
			startSlide()
		elseif input.KeyCode == Enum.KeyCode.Space then
			local humanoid = getHumanoid()
			if humanoid and humanoid.FloorMaterial ~= Enum.Material.Air then
				endSlide() -- jumping cancels a slide
				humanoid.Jump = true
			end
		end
	end)

	-- Mouse wheel cycles filled slots (Left Alt + wheel is third-person zoom)
	UserInputService.InputChanged:Connect(function(input, gameProcessed)
		if gameProcessed or menuOpen then return end
		if input.UserInputType ~= Enum.UserInputType.MouseWheel then return end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) then return end
		if input.Position.Z == 0 or os.clock() - lastWheel < 0.1 then return end
		lastWheel = os.clock()
		local step = input.Position.Z > 0 and -1 or 1
		local index = currentSlot
		for _ = 1, SLOT_COUNT do
			index = (index - 1 + step) % SLOT_COUNT + 1
			if slots[index] then break end
		end
		WeaponController.SelectSlot(index)
	end)

	-- Button releases are lost while tabbed out, so let go of everything
	UserInputService.WindowFocusReleased:Connect(function()
		triggerHeld, adsHeld, sprintHeld = false, false, false
		burstRemaining = 0
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			adsHeld = false
		elseif input.KeyCode == Enum.KeyCode.LeftShift then
			sprintHeld = false
		end
	end)

	-- Per-frame simulation ----------------------------------------------------
	RunService:BindToRenderStep("VanguardWeapon", Enum.RenderPriority.Camera.Value + 3, function(dt)
		if not weapon then return end
		-- The viewmodel only exists on screen in first person.
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		ViewmodelController.SetVisible(CameraController.IsFirstPerson() and humanoid ~= nil and humanoid.Health > 0)
		updateSprint(dt)
		updateAds()
		updateFiring(dt)
	end)

	RunService:BindToRenderStep("VanguardSlide", Enum.RenderPriority.Input.Value + 1, updateSlide)

	-- A respawn refills server ammo, so reset the client to match
	player.CharacterAdded:Connect(function()
		endSlide()
		lastSlideEnd = -10
		sprinting = false
		storedAmmo = {}
		currentWeaponId = nil
		currentSlot = 1
		Equip_(slots[1], true)
	end)

	Equip_(slots[1], true)
end

return WeaponController
