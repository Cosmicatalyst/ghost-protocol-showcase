--[==[
	HUDController (client only)
	Ghost Protocol HUD: chunky chamfered panels on a dark military palette.
	Health/armour bottom-left, weapon/ammo bottom-right, five-slot hotbar in the
	bottom centre (raised above the panels on narrow screens), plus screen-centre
	reticle and hitmarker feedback. Everything is laid out from the usable screen size.
]==]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Weapons = Shared:WaitForChild("Weapons")
local WeaponConfig = require(Weapons:WaitForChild("WeaponConfig"))
local WeaponModelBuilder = require(Weapons:WaitForChild("WeaponModelBuilder"))

local HUDController = {}
local player = Players.LocalPlayer

local THEME = {
	panel = Color3.fromRGB(24, 28, 26),
	raised = Color3.fromRGB(38, 44, 40),
	edge = Color3.fromRGB(84, 94, 80),
	shadow = Color3.fromRGB(8, 9, 9),
	text = Color3.fromRGB(226, 228, 214),
	muted = Color3.fromRGB(146, 156, 138),
	accent = Color3.fromRGB(214, 158, 74),
	health = Color3.fromRGB(142, 180, 104),
	danger = Color3.fromRGB(198, 82, 66),
	ghost = Color3.fromRGB(230, 214, 176),
	armour = Color3.fromRGB(112, 150, 170),
}
local NUMBERS, WORDS = Enum.Font.Arcade, Enum.Font.GothamBold

local VITALS_W, VITALS_H = 260, 92
local AMMO_W, AMMO_H = 260, 92
local SLOT_W, SLOT_H, GAP = 76, 68, 6
local HOTBAR_W = SLOT_W * 5 + GAP * 4

local gui, crosshair, crossLines
local hitmarkerFrame, hitmarkerTicks, hitmarkerLabel, hitmarkerSounds
local hitmarkerToken = 0
local vitals, ammoPanel, hotbar, devMenu
local scales = {}
local nameLabel, modeLabel, magLabel, reserveLabel, healthLabel, armourLabel, reloadTrack, reloadFill
local healthFill, healthGhost, armourFill
local slotViews = {}
local characterConnections = {}
local selectedSlot, selectedWeapon = 1, nil
local lastHealth = 1

local function new(class, props, parent)
	local object = Instance.new(class)
	for key, value in pairs(props) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function box(parent, x, y, w, h, color, z)
	return new("Frame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z or 1,
	}, parent)
end

-- A rectangle with stepped (pixel-cut) corners
local function chamfer(parent, x, y, w, h, color, z)
	local wide = box(parent, x, y + 4, w, h - 8, color, z)
	local tall = box(parent, x + 4, y, w - 8, h, color, z)
	return function(newColor)
		wide.BackgroundColor3 = newColor
		tall.BackgroundColor3 = newColor
	end
end

-- Chunky raised panel: drop shadow, outline, body, lit top edge
local function panel(parent, w, h)
	local frame = new("Frame", { Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1 }, parent)
	chamfer(frame, 0, 5, w, h, THEME.shadow, 1)
	local setEdge = chamfer(frame, 0, 0, w, h, THEME.edge, 2)
	chamfer(frame, 2, 2, w - 4, h - 4, THEME.panel, 3)
	box(frame, 8, 3, w - 16, 2, THEME.raised, 4)
	return frame, setEdge
end

local function text(parent, x, y, w, h, size, color, align, value, font)
	return new("TextLabel", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1, Font = font or WORDS, TextSize = size,
		TextColor3 = color, TextXAlignment = align, Text = value or "",
		TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 6,
	}, parent)
end

local function tween(object, time, goal, delay)
	TweenService:Create(object, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay or 0), goal):Play()
end

local function scaled(frame)
	table.insert(scales, new("UIScale", {}, frame))
	return frame
end

-- Side-on 3D render of a weapon
local function weaponIcon(parent, x, y, w, h, weaponId)
	local view = new("ViewportFrame", {
		Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(210, 210, 200), LightColor = Color3.fromRGB(255, 244, 220),
		LightDirection = Vector3.new(-1, -1, -0.5), ZIndex = 6,
	}, parent)
	local model = WeaponModelBuilder.BuildViewmodel(WeaponConfig.Get(weaponId))
	model.Parent = view
	local centre, size = model:GetBoundingBox()
	local camera = new("Camera", { FieldOfView = 20 }, view)
	local halfTan = math.tan(math.rad(10))
	local distance = math.max(math.max(size.Z, 0.9) / 2 / (halfTan * w / h), size.Y / 2 / halfTan) * 1.08
	camera.CFrame = CFrame.lookAt(centre.Position + Vector3.new(distance, 0, 0), centre.Position)
	view.CurrentCamera = camera
	return view
end

local function layout()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then return end
	local scale = math.clamp(math.min(size.X / 1280, size.Y / 720), 0.65, 1.6)
	scale = math.min(scale, size.X / (VITALS_W + AMMO_W + 48))
	for _, uiScale in ipairs(scales) do
		uiScale.Scale = scale
	end
	local margin = 16 * scale
	vitals.Position = UDim2.new(0, margin, 1, -margin)
	ammoPanel.Position = UDim2.new(1, -margin, 1, -margin)
	local narrow = size.X < (VITALS_W + AMMO_W + HOTBAR_W + 72) * scale
	local lift = narrow and (AMMO_H + 16) * scale or 0
	hotbar.Position = UDim2.new(0.5, 0, 1, -margin - lift)
end

function HUDController.SetCrosshairSpread(spreadDegrees)
	if not crossLines then return end
	local gap = math.floor(5 + spreadDegrees * 4)
	crossLines[1].Position = UDim2.new(0.5, 0, 0.5, -gap - 4)
	crossLines[2].Position = UDim2.new(0.5, 0, 0.5, gap + 4)
	crossLines[3].Position = UDim2.new(0.5, -gap - 4, 0.5, 0)
	crossLines[4].Position = UDim2.new(0.5, gap + 4, 0.5, 0)
end

function HUDController.SetCrosshairVisible(visible)
	if crosshair then crosshair.Visible = visible end
end

local function playHitSound(kind)
	if not hitmarkerSounds then return end
	local sound = hitmarkerSounds[kind] or hitmarkerSounds.hit
	if not sound then return end
	pcall(function()
		if kind == "headshot" then
			sound.PlaybackSpeed = 1.4
		elseif kind == "kill" then
			sound.PlaybackSpeed = 0.92
		else
			sound.PlaybackSpeed = 1.05
		end
		SoundService:PlayLocalSound(sound)
	end)
end

function HUDController.ShowHitmarker(hitKind)
	if not hitmarkerFrame or not hitmarkerTicks then return end
	local kind = (hitKind == "kill" or hitKind == "headshot") and hitKind or "hit"
	hitmarkerToken += 1
	local token = hitmarkerToken

	local color = THEME.text
	local startDist = 9
	local endDist = 14
	local length = 8
	local thickness = 2
	local duration = 0.14

	if kind == "headshot" then
		color = THEME.accent
		startDist = 10
		endDist = 17
		length = 10
		duration = 0.2
	elseif kind == "kill" then
		color = THEME.danger
		startDist = 11
		endDist = 20
		length = 12
		thickness = 3
		duration = 0.28
	end

	hitmarkerFrame.Visible = true
	local dirs = {
		{ -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 },
	}
	for i, tick in ipairs(hitmarkerTicks) do
		local dx, dy = dirs[i][1], dirs[i][2]
		tick.BackgroundColor3 = color
		tick.BackgroundTransparency = 0
		tick.Size = UDim2.fromOffset(thickness, length)
		tick.Position = UDim2.new(0.5, dx * startDist, 0.5, dy * startDist)
		tween(tick, duration, {
			Position = UDim2.new(0.5, dx * endDist, 0.5, dy * endDist),
			BackgroundTransparency = 1,
		})
	end

	if hitmarkerLabel then
		if kind == "kill" then
			hitmarkerLabel.Text = "ELIMINATED"
			hitmarkerLabel.TextColor3 = THEME.danger
			hitmarkerLabel.TextTransparency = 0
			hitmarkerLabel.Visible = true
			tween(hitmarkerLabel, 0.35, { TextTransparency = 1 }, 0.15)
		else
			hitmarkerLabel.Visible = false
		end
	end

	playHitSound(kind)

	task.delay(duration + 0.25, function()
		if hitmarkerToken == token and hitmarkerFrame then
			hitmarkerFrame.Visible = false
			if hitmarkerLabel then
				hitmarkerLabel.Visible = false
			end
		end
	end)
end

function HUDController.SetAmmo(mag, reserve)
	if not magLabel then return end
	magLabel.Text = tostring(mag)
	local low = selectedWeapon and mag <= selectedWeapon.magSize * 0.25
	magLabel.TextColor3 = low and THEME.danger or THEME.text
	reserveLabel.Text = "/ " .. reserve
	local view = slotViews[selectedSlot]
	view.ammo.Text = mag .. "/" .. reserve
end

function HUDController.SetReloading(progress)
	if not reloadTrack then return end
	reloadTrack.Visible = progress ~= nil
	if progress then
		reloadFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
	end
end

function HUDController.SetWeaponName(name)
	if not nameLabel then return end
	nameLabel.Text = string.upper(name)
	nameLabel.TextTransparency = 1
	tween(nameLabel, 0.25, { TextTransparency = 0 })
end

function HUDController.SetFireMode(mode)
	if modeLabel then modeLabel.Text = string.upper(mode) end
end

function HUDController.SetSlots(slots, selected, storedAmmo)
	selectedSlot = selected
	selectedWeapon = slots[selected] and WeaponConfig.Get(slots[selected])
	for i, view in ipairs(slotViews) do
		local id = slots[i]
		local weapon = id and WeaponConfig.Get(id)
		if view.id ~= id then
			view.id = id
			if view.icon then view.icon:Destroy() end
			view.icon = weapon and weaponIcon(view.frame, 6, 17, SLOT_W - 12, 31, id)
		end
		local active = i == selected
		view.name.Text = weapon and weapon.shortName or "EMPTY"
		view.name.TextColor3 = active and THEME.accent or THEME.muted
		view.setEdge(active and THEME.accent or THEME.edge)
		view.marker.Visible = active
		tween(view.frame, 0.12, { Position = UDim2.fromOffset((i - 1) * (SLOT_W + GAP), active and -8 or 0) })
		if not weapon then
			view.ammo.Text = ""
		elseif not active then
			local stored = storedAmmo and storedAmmo[id]
			view.ammo.Text = stored and (stored[1] .. "/" .. stored[2]) or (weapon.magSize .. "/" .. weapon.reserveSize)
		end
	end
end

function HUDController.IsDevMenuOpen()
	return devMenu ~= nil
end

-- Studio-only weapon testing menu
function HUDController.SetDevMenu(open, onPick)
	if devMenu then
		devMenu:Destroy()
		devMenu = nil
	end
	if not open or not RunService:IsStudio() then return end

	local ids = {}
	for id in pairs(WeaponConfig.Weapons) do
		table.insert(ids, id)
	end
	table.sort(ids)

	local width, height = 420, 58 + #ids * 82
	devMenu = panel(gui, width, height)
	devMenu.AnchorPoint = Vector2.new(0.5, 0.5)
	devMenu.Position = UDim2.fromScale(0.5, 0.45)
	local size = gui.AbsoluteSize
	new("UIScale", { Scale = math.min(scales[1].Scale, size.X * 0.95 / width, size.Y * 0.8 / height) }, devMenu)
	text(devMenu, 16, 14, width - 32, 24, 18, THEME.accent, Enum.TextXAlignment.Left, "WEAPON TEST  /  [P] CLOSE")

	for i, id in ipairs(ids) do
		local weapon = WeaponConfig.Get(id)
		local card = new("TextButton", {
			Position = UDim2.fromOffset(12, 48 + (i - 1) * 82), Size = UDim2.fromOffset(width - 24, 74),
			BackgroundColor3 = THEME.raised, BorderSizePixel = 0, Text = "", ZIndex = 5,
		}, devMenu)
		weaponIcon(card, 8, 10, 130, 54, id)
		text(card, 148, 12, 240, 22, 17, THEME.text, Enum.TextXAlignment.Left, string.upper(weapon.displayName))
		text(card, 148, 40, 244, 20, 15, THEME.muted, Enum.TextXAlignment.Left,
			string.format("DMG %d  RPM %d  MAG %d  RLD %.1fs", weapon.damage, weapon.rpm, weapon.magSize, weapon.reloadTime), NUMBERS)
		card.Activated:Connect(function()
			onPick(id)
		end)
	end
end

local function setHealth(health, maxHealth)
	local fraction = math.clamp(health / math.max(maxHealth, 1), 0, 1)
	healthLabel.Text = math.ceil(health) .. " / " .. math.ceil(maxHealth)
	healthFill.BackgroundColor3 = fraction <= 0.3 and THEME.danger or THEME.health
	local goal = { Size = UDim2.fromScale(fraction, 1) }
	if fraction < lastHealth then -- damage: fill drops, pale trail follows
		tween(healthFill, 0.1, goal)
		tween(healthGhost, 0.45, goal, 0.25)
	else
		tween(healthFill, 0.35, goal)
		tween(healthGhost, 0.35, goal)
	end
	lastHealth = fraction
end

local function watchCharacter(character)
	for _, connection in ipairs(characterConnections) do
		connection:Disconnect()
	end
	characterConnections = {}
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then return end

	local function update()
		setHealth(humanoid.Health, humanoid.MaxHealth)
		local armour = character:GetAttribute("Armour") or 0
		local maxArmour = character:GetAttribute("MaxArmour") or 0
		armourLabel.Text = math.ceil(armour) .. " / " .. math.ceil(maxArmour)
		tween(armourFill, 0.2, { Size = UDim2.fromScale(math.clamp(armour / math.max(maxArmour, 1), 0, 1), 1) })
	end
	table.insert(characterConnections, humanoid.HealthChanged:Connect(update))
	table.insert(characterConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(update))
	table.insert(characterConnections, character:GetAttributeChangedSignal("Armour"):Connect(update))
	table.insert(characterConnections, character:GetAttributeChangedSignal("MaxArmour"):Connect(update))
	update()
end

local function bar(parent, x, y, w, h)
	box(parent, x - 2, y - 2, w + 4, h + 4, THEME.shadow, 4)
	return box(parent, x, y, w, h, THEME.raised, 5)
end

local function barFill(track, color, z)
	local frame = box(track, 0, 0, 0, 0, color, z)
	frame.Size = UDim2.fromScale(1, 1)
	return frame
end

function HUDController.Init()
	local playerGui = player:WaitForChild("PlayerGui")
	task.spawn(function() -- CoreGui may not accept this on the first frames
		for _ = 1, 10 do
			local ok = pcall(function()
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			end)
			if ok then break end
			task.wait(0.5)
		end
	end)

	gui = new("ScreenGui", { Name = "CombatHUD", ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets }, playerGui)

	-- The crosshair uses the true screen centre so it matches where shots go
	local centre = new("ScreenGui", { Name = "Crosshair", ResetOnSpawn = false,
		IgnoreGuiInset = true, ScreenInsets = Enum.ScreenInsets.None }, playerGui)
	crosshair = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, centre)
	local function pip(w, h)
		local frame = box(crosshair, 0, 0, w, h, THEME.text)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(0.5, 0.5)
		new("UIStroke", { Color = THEME.shadow, Thickness = 1 }, frame)
		return frame
	end
	pip(2, 2)
	crossLines = { pip(2, 8), pip(2, 8), pip(8, 2), pip(8, 2) }
	HUDController.SetCrosshairSpread(2)

	-- Hitmarker overlay (independent of crosshair ADS fade so ADS hits still flash)
	hitmarkerFrame = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false }, centre)
	local angles = { -45, 45, 45, -45 }
	hitmarkerTicks = {}
	for i = 1, 4 do
		local tick = new("Frame", {
			Size = UDim2.fromOffset(2, 8),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Rotation = angles[i],
			BackgroundColor3 = THEME.text,
			BorderSizePixel = 0,
			ZIndex = 10,
		}, hitmarkerFrame)
		new("UIStroke", { Color = THEME.shadow, Thickness = 1 }, tick)
		hitmarkerTicks[i] = tick
	end
	hitmarkerLabel = new("TextLabel", {
		Position = UDim2.new(0.5, 0, 0.5, 30),
		Size = UDim2.fromOffset(160, 18),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Font = WORDS,
		TextSize = 12,
		TextColor3 = THEME.danger,
		Text = "ELIMINATED",
		Visible = false,
		ZIndex = 10,
	}, hitmarkerFrame)
	new("UIStroke", { Color = THEME.shadow, Thickness = 1.5 }, hitmarkerLabel)

	hitmarkerSounds = {
		hit = new("Sound", { Name = "HitSfx", SoundId = GameConfig.HITMARKER_SOUND_ID, Volume = 0.4 }, centre),
		headshot = new("Sound", { Name = "HeadshotSfx", SoundId = GameConfig.HEADSHOT_SOUND_ID, Volume = 0.45 }, centre),
		kill = new("Sound", { Name = "KillSfx", SoundId = GameConfig.KILL_SOUND_ID, Volume = 0.55 }, centre),
	}

	vitals = scaled(panel(gui, VITALS_W, VITALS_H))
	vitals.AnchorPoint = Vector2.new(0, 1)
	text(vitals, 14, 12, 90, 20, 15, THEME.muted, Enum.TextXAlignment.Left, "HEALTH")
	healthLabel = text(vitals, 106, 10, 140, 24, 22, THEME.text, Enum.TextXAlignment.Right, "", NUMBERS)
	local healthTrack = bar(vitals, 14, 38, 232, 16)
	healthGhost = barFill(healthTrack, THEME.ghost, 6)
	healthFill = barFill(healthTrack, THEME.health, 7)
	for i = 1, 9 do -- pixel notches
		box(healthTrack, math.floor(i * 23.2) - 1, 0, 2, 16, THEME.panel, 8)
	end
	text(vitals, 14, 62, 90, 16, 13, THEME.muted, Enum.TextXAlignment.Left, "ARMOUR")
	armourLabel = text(vitals, 106, 62, 140, 16, 15, THEME.text, Enum.TextXAlignment.Right, "", NUMBERS)
	armourFill = barFill(bar(vitals, 14, 80, 232, 5), THEME.armour, 6)

	ammoPanel = scaled(panel(gui, AMMO_W, AMMO_H))
	ammoPanel.AnchorPoint = Vector2.new(1, 1)
	nameLabel = text(ammoPanel, 14, 12, 232, 20, 15, THEME.muted, Enum.TextXAlignment.Right)
	magLabel = text(ammoPanel, 76, 34, 98, 42, 42, THEME.text, Enum.TextXAlignment.Right, "", NUMBERS)
	reserveLabel = text(ammoPanel, 182, 46, 66, 26, 20, THEME.muted, Enum.TextXAlignment.Left, "", NUMBERS)
	modeLabel = text(ammoPanel, 14, 52, 58, 18, 14, THEME.accent, Enum.TextXAlignment.Left)
	reloadTrack = bar(ammoPanel, 14, 80, 232, 5)
	reloadFill = barFill(reloadTrack, THEME.accent, 6)
	reloadTrack.Visible = false

	hotbar = scaled(new("Frame", { Size = UDim2.fromOffset(HOTBAR_W, SLOT_H),
		AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1 }, gui))
	for i = 1, 5 do
		local frame, setEdge = panel(hotbar, SLOT_W, SLOT_H)
		frame.Position = UDim2.fromOffset((i - 1) * (SLOT_W + GAP), 0)
		text(frame, 7, 4, 14, 14, 15, THEME.text, Enum.TextXAlignment.Left, tostring(i), NUMBERS)
		slotViews[i] = {
			frame = frame,
			setEdge = setEdge,
			ammo = text(frame, 22, 4, SLOT_W - 29, 14, 13, THEME.muted, Enum.TextXAlignment.Right, "", NUMBERS),
			name = text(frame, 3, 48, SLOT_W - 6, 15, 13, THEME.muted, Enum.TextXAlignment.Center, "EMPTY"),
			marker = box(frame, 14, SLOT_H - 4, SLOT_W - 28, 4, THEME.accent, 7),
		}
		slotViews[i].marker.Visible = false
	end

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()

	player.CharacterAdded:Connect(function(character)
		lastHealth = 1
		watchCharacter(character)
	end)
	if player.Character then task.spawn(watchCharacter, player.Character) end
end

return HUDController
