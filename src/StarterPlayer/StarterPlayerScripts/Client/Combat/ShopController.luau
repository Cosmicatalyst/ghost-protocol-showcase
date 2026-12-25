--[==[
	ShopController (client only)
	HQ Supply Market & Armoury Shop UI, matching HUDController's dark military palette.
	Triggered via ProximityPrompts at the Market stalls (StallTop) and Armoury
	stations (StationTop). Clients only dispatch purchase/equip intent; EconomyService
	is the sole authority and pushes EconomySync snapshots back.
]==]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ShopConfig = require(Shared:WaitForChild("ShopConfig"))
local SkinConfig = require(Shared:WaitForChild("SkinConfig"))
local Weapons = Shared:WaitForChild("Weapons")
local WeaponConfig = require(Weapons:WaitForChild("WeaponConfig"))
local WeaponModelBuilder = require(Weapons:WaitForChild("WeaponModelBuilder"))
local Net = require(Shared:WaitForChild("Net"))

local WeaponController = require(script.Parent:WaitForChild("WeaponController"))

local ShopController = {}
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
	armour = Color3.fromRGB(112, 150, 170),
}
local NUMBERS, WORDS = Enum.Font.Arcade, Enum.Font.GothamBold

local WIDTH, HEIGHT = 760, 480

local economyState = {
	credits = 0,
	reputation = 0,
	unlockedSet = {},
	loadout = { primary = "Rifle_Standard", secondary = "Pistol_Standard", gadget = "Gadget_ReconDrone" },
}

local gui, window, anchor
local creditsLabel, repLabel, feedbackLabel
local categoryButtons = {}
local listFrame, detailFrame
local activeCategory = "All"
local selectedItemId = nil
local hideSkinsMode = false
local renderAll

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
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z or 1,
	}, parent)
end

local function label(parent, x, y, w, h, size, color, value, align, font)
	return new("TextLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		Font = font or WORDS,
		TextSize = size,
		TextColor3 = color,
		Text = value or "",
		TextWrapped = true,
		TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
	}, parent)
end

local function button(parent, x, y, w, h, value, onClick, font, textSize)
	local b = new("TextButton", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = THEME.raised,
		BorderSizePixel = 0,
		Font = font or WORDS,
		TextSize = textSize or 14,
		TextColor3 = THEME.text,
		Text = value,
		AutoButtonColor = false,
		ZIndex = 4,
	}, parent)
	local stroke = new("UIStroke", {
		Color = THEME.edge,
		Thickness = 2,
		LineJoinMode = Enum.LineJoinMode.Miter,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, b)
	b.Activated:Connect(onClick)
	return b, stroke
end

local function weaponPreview(parent, x, y, w, h, weaponId)
	local weapon = WeaponConfig.Get(weaponId)
	if not weapon then return nil end
	local view = new("ViewportFrame", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(210, 210, 200),
		LightColor = Color3.fromRGB(255, 244, 220),
		LightDirection = Vector3.new(-1, -1, -0.5),
		ZIndex = 5,
	}, parent)
	local model = WeaponModelBuilder.BuildViewmodel(weapon)
	model.Parent = view
	local centre, size = model:GetBoundingBox()
	local camera = new("Camera", { FieldOfView = 22 }, view)
	local halfTan = math.tan(math.rad(11))
	local distance = math.max(math.max(size.Z, 0.9) / 2 / (halfTan * w / h), size.Y / 2 / halfTan) * 1.12
	camera.CFrame = CFrame.lookAt(centre.Position + Vector3.new(distance, 0.15, 0.25), centre.Position)
	view.CurrentCamera = camera
	return view
end

local function syncState(snapshot)
	if type(snapshot) ~= "table" then return end
	if type(snapshot.credits) == "number" then
		economyState.credits = snapshot.credits
	end
	if type(snapshot.reputation) == "number" then
		economyState.reputation = snapshot.reputation
	end
	if type(snapshot.unlockedItems) == "table" then
		economyState.unlockedSet = {}
		for _, id in ipairs(snapshot.unlockedItems) do
			economyState.unlockedSet[id] = true
		end
		WeaponController.SetUnlockedItems(snapshot.unlockedItems)
	end
	if type(snapshot.loadout) == "table" then
		economyState.loadout = {
			primary = snapshot.loadout.primary or economyState.loadout.primary,
			secondary = snapshot.loadout.secondary or economyState.loadout.secondary,
			gadget = snapshot.loadout.gadget or economyState.loadout.gadget,
			skin = snapshot.loadout.skin or economyState.loadout.skin,
		}
	end
end

local function isOwned(itemId)
	return economyState.unlockedSet[itemId] == true
end

local function isEquipped(item)
	return economyState.loadout[item.slot] == item.id
end

local function setFeedback(message, ok)
	if not feedbackLabel then return end
	feedbackLabel.Text = message or ""
	feedbackLabel.TextColor3 = ok == true and THEME.health or (ok == false and THEME.danger or THEME.muted)
end

local function clearChildren(frame)
	for _, child in ipairs(frame:GetChildren()) do
		child:Destroy()
	end
end

local function renderHeader()
	if not gui then return end
	creditsLabel.Text = string.format("CREDITS  %d", economyState.credits)
	local tier, nextTier = GameConfig.GetReputationTier(economyState.reputation)
	if nextTier then
		repLabel.Text = string.format("REP: %s (%d/%d)", string.upper(tier.name), economyState.reputation, nextTier.threshold)
	else
		repLabel.Text = string.format("REP: %s (%d)", string.upper(tier.name), economyState.reputation)
	end

	for cat, entry in pairs(categoryButtons) do
		local selected = (cat == activeCategory)
		entry.button.BackgroundColor3 = selected and THEME.accent or THEME.raised
		entry.button.TextColor3 = selected and THEME.shadow or THEME.text
		entry.stroke.Color = selected and THEME.accent or THEME.edge
	end
end

local function renderDetails(item)
	clearChildren(detailFrame)
	if not item then
		label(detailFrame, 16, 140, 260, 24, 15, THEME.muted, "SELECT AN ITEM", Enum.TextXAlignment.Center)
		return
	end

	local previewBox = box(detailFrame, 14, 14, 262, 108, THEME.shadow, 2)
	new("UIStroke", { Color = THEME.edge, Thickness = 2, LineJoinMode = Enum.LineJoinMode.Miter }, previewBox)
	if item.weaponId then
		weaponPreview(previewBox, 8, 8, 246, 92, item.weaponId)
	elseif item.skinId then
		local skin = SkinConfig.Get(item.skinId)
		box(previewBox, 16, 18, 72, 72, skin.torsoColor, 3)
		box(previewBox, 98, 18, 72, 72, skin.style == "suit" and skin.cuffColor or skin.vestColor, 3)
		box(previewBox, 180, 18, 66, 72, skin.gloveColor, 3)
		label(previewBox, 0, 36, 262, 36, 22, THEME.text, item.tag or "SKIN", Enum.TextXAlignment.Center, NUMBERS)
	else
		label(previewBox, 0, 34, 262, 36, 26, THEME.accent, item.tag or "GEAR", Enum.TextXAlignment.Center, NUMBERS)
	end

	label(detailFrame, 14, 132, 262, 24, 18, THEME.text, string.upper(item.name))
	label(detailFrame, 14, 156, 262, 18, 12, THEME.accent,
		string.format("%s  //  SLOT: %s", string.upper(item.category), string.upper(item.slot)))

	local statsStr = item.statsText or ""
	if item.weaponId then
		local w = WeaponConfig.Get(item.weaponId)
		if w then
			statsStr = string.format("DMG %d  |  RPM %d  |  MAG %d\nMODE %s  |  RELOAD %.1fs",
				w.damage, w.rpm, w.magSize, string.upper(w.fireMode), w.reloadTime)
		end
	end
	label(detailFrame, 14, 180, 262, 36, 12, THEME.armour, statsStr, Enum.TextXAlignment.Left, NUMBERS)
	label(detailFrame, 14, 222, 262, 68, 13, THEME.muted, item.description)

	local owned = isOwned(item.id)
	local equipped = isEquipped(item)
	local repRequired = item.repRequired or 0
	local hasRep = economyState.reputation >= repRequired
	local hasCredits = economyState.credits >= item.price

	local actionText, actionColor, textColor, enabled, onAction
	if owned then
		if equipped then
			actionText = "EQUIPPED"
			actionColor = THEME.panel
			textColor = THEME.health
			enabled = false
		else
			actionText = "EQUIP TO " .. string.upper(item.slot)
			actionColor = THEME.health
			textColor = THEME.shadow
			enabled = true
			onAction = function()
				local req = Net.GetEvent("RequestEquip")
				if req then
					setFeedback("Equipping...", nil)
					req:FireServer(item.id)
				end
			end
		end
	elseif not hasRep then
		local reqTier = GameConfig.GetReputationTier(repRequired)
		actionText = string.format("LOCKED: %s (%d REP)", string.upper(reqTier.name), repRequired)
		actionColor = THEME.raised
		textColor = THEME.danger
		enabled = false
	elseif not hasCredits then
		actionText = string.format("NEED %d CREDITS", item.price)
		actionColor = THEME.raised
		textColor = THEME.danger
		enabled = false
	else
		actionText = string.format("BUY  —  %d CR", item.price)
		actionColor = THEME.accent
		textColor = THEME.shadow
		enabled = true
		onAction = function()
			local req = Net.GetEvent("RequestPurchase")
			if req then
				setFeedback("Processing purchase...", nil)
				req:FireServer(item.id)
			end
		end
	end

	local actionBtn, actionStroke = button(detailFrame, 14, 304, 262, 42, actionText, function()
		if enabled and onAction then
			onAction()
		end
	end, WORDS, 14)
	actionBtn.BackgroundColor3 = actionColor
	actionBtn.TextColor3 = textColor
	actionBtn.Active = enabled
	actionStroke.Color = enabled and actionColor or THEME.edge
end

local function renderList()
	clearChildren(listFrame)
	local rawItems = ShopConfig.GetByCategory(activeCategory)
	local items = {}
	for _, item in ipairs(rawItems) do
		if not (hideSkinsMode and item.category == "Skins") then
			table.insert(items, item)
		end
	end
	local selectedValid = false
	for _, item in ipairs(items) do
		if item.id == selectedItemId then
			selectedValid = true
			break
		end
	end
	if not selectedValid then
		selectedItemId = items[1] and items[1].id or nil
	end

	local rowH = 68
	local gap = 8
	listFrame.CanvasSize = UDim2.fromOffset(0, math.max(#items * (rowH + gap), 1))

	for i, item in ipairs(items) do
		local y = (i - 1) * (rowH + gap)
		local selected = (item.id == selectedItemId)
		local owned = isOwned(item.id)
		local equipped = isEquipped(item)
		local repLocked = not owned and economyState.reputation < (item.repRequired or 0)

		local card = new("TextButton", {
			Position = UDim2.fromOffset(2, y + 2),
			Size = UDim2.fromOffset(406, rowH),
			BackgroundColor3 = selected and Color3.fromRGB(46, 54, 48) or THEME.raised,
			BorderSizePixel = 0,
			Text = "",
			AutoButtonColor = false,
			ZIndex = 3,
		}, listFrame)
		new("UIStroke", {
			Color = selected and THEME.accent or THEME.edge,
			Thickness = selected and 2 or 1,
			LineJoinMode = Enum.LineJoinMode.Miter,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, card)

		if item.weaponId then
			weaponPreview(card, 8, 8, 108, 52, item.weaponId)
		elseif item.skinId then
			local skin = SkinConfig.Get(item.skinId)
			local tagBox = box(card, 8, 10, 108, 48, skin.torsoColor, 4)
			box(tagBox, 0, 38, 108, 10, skin.accentColor, 5)
			new("UIStroke", { Color = THEME.edge, Thickness = 1 }, tagBox)
			label(tagBox, 0, 8, 108, 24, 15, THEME.text, item.tag or "SKIN", Enum.TextXAlignment.Center, NUMBERS)
		else
			local tagBox = box(card, 8, 10, 108, 48, THEME.panel, 4)
			new("UIStroke", { Color = THEME.edge, Thickness = 1 }, tagBox)
			label(tagBox, 0, 12, 108, 24, 16, THEME.accent, item.tag or "GEAR", Enum.TextXAlignment.Center, NUMBERS)
		end

		label(card, 126, 10, 180, 22, 15, THEME.text, string.upper(item.name))
		label(card, 126, 36, 180, 18, 12, THEME.muted, string.upper(item.slot) .. "  //  " .. string.upper(item.category))

		local statusText, statusColor
		if equipped then
			statusText, statusColor = "EQUIPPED", THEME.accent
		elseif owned then
			statusText, statusColor = "OWNED", THEME.health
		elseif repLocked then
			local reqTier = GameConfig.GetReputationTier(item.repRequired)
			statusText, statusColor = string.upper(reqTier.name), THEME.danger
		else
			statusText = item.price .. " CR"
			statusColor = economyState.credits >= item.price and THEME.accent or THEME.danger
		end
		label(card, 304, 22, 92, 22, 14, statusColor, statusText, Enum.TextXAlignment.Right, NUMBERS)

		card.Activated:Connect(function()
			selectedItemId = item.id
			renderAll()
		end)
	end

	renderDetails(selectedItemId and ShopConfig.Get(selectedItemId) or nil)
end

renderAll = function()
	if not gui then return end
	renderHeader()
	renderList()
end

function ShopController.Close()
	if not gui then return end
	gui:Destroy()
	gui, window, anchor = nil, nil, nil
	creditsLabel, repLabel, feedbackLabel = nil, nil, nil
	listFrame, detailFrame = nil, nil
	categoryButtons = {}
	ProximityPromptService.Enabled = true
	WeaponController.SetUIOpen(false)
end

function ShopController.Open(part, initialCategory, hideSkins, allowedCategories)
	if gui or WeaponController.IsUIOpen() then return false end
	anchor = part
	hideSkinsMode = hideSkins == true
	ShopController._allowedCategories = allowedCategories
	activeCategory = initialCategory or "All"
	if hideSkinsMode and activeCategory == "Skins" then
		activeCategory = "Weapons"
	end
	selectedItemId = nil
	WeaponController.SetUIOpen(true)
	ProximityPromptService.Enabled = false

	gui = new("ScreenGui", {
		Name = "HQShopMenu",
		ResetOnSpawn = false,
		DisplayOrder = 6,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	}, player:WaitForChild("PlayerGui"))

	window = box(gui, 0, 0, WIDTH, HEIGHT, THEME.panel, 1)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	new("UIStroke", { Color = THEME.edge, Thickness = 3, LineJoinMode = Enum.LineJoinMode.Miter }, window)

	local scale = new("UIScale", {}, window)
	local function fit()
		local size = gui.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			scale.Scale = math.min(1.35, size.X * 0.94 / WIDTH, size.Y * 0.94 / HEIGHT)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	-- Header bar
	box(window, 0, 0, WIDTH, 54, THEME.shadow, 2)
	label(window, 18, 13, 240, 28, 20, THEME.accent, hideSkinsMode and "ARMOURY SUPPLY" or "SUPPLY MARKET")
	creditsLabel = label(window, 260, 15, 180, 24, 16, THEME.accent, "", Enum.TextXAlignment.Right, NUMBERS)
	repLabel = label(window, 452, 16, 194, 22, 13, THEME.armour, "", Enum.TextXAlignment.Right, NUMBERS)
	button(window, WIDTH - 98, 11, 82, 32, "CLOSE", ShopController.Close, WORDS, 13)

	-- Category tabs. When allowedCategories is set, only those tabs appear.
	categoryButtons = {}
	local tabX = 18
	for _, cat in ipairs(ShopConfig.Categories) do
		local allowed = true
		if ShopController._allowedCategories then
			allowed = table.find(ShopController._allowedCategories, cat) ~= nil
		end
		if allowed and not (hideSkinsMode and cat == "Skins") then
			local tabW = 82
			local b, s = button(window, tabX, 66, tabW, 30, string.upper(cat), function()
				activeCategory = cat
				selectedItemId = nil
				renderAll()
			end, WORDS, 11)
			categoryButtons[cat] = { button = b, stroke = s }
			tabX += tabW + 6
		end
	end

	-- Item list & details pane
	listFrame = new("ScrollingFrame", {
		Position = UDim2.fromOffset(18, 108),
		Size = UDim2.fromOffset(424, 356),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = THEME.edge,
		ZIndex = 2,
	}, window)

	detailFrame = box(window, 454, 108, 290, 356, THEME.raised, 2)
	new("UIStroke", { Color = THEME.edge, Thickness = 2, LineJoinMode = Enum.LineJoinMode.Miter }, detailFrame)

	feedbackLabel = label(window, 454, 68, 290, 26, 13, THEME.muted, "", Enum.TextXAlignment.Right)

	renderAll()
	return true
end

local function inferMarketCategory(stallTop)
	local parent = stallTop.Parent
	if not parent then return "All", "Supply Market" end
	for _, sibling in ipairs(parent:GetDescendants()) do
		if sibling:IsA("TextLabel") and sibling.Name == "Line1" then
			local txt = string.upper(sibling.Text)
			if string.find(txt, "FIELD") then
				return "Field Gear", "Field Gear"
			elseif string.find(txt, "MEDICAL") then
				return "Medical", "Medical"
			elseif string.find(txt, "QUARTERMASTER") then
				return "Weapons", "Quartermaster"
			end
		end
	end
	return "All", "Supply Market"
end

local function attachPrompt(part)
	if not part:IsA("BasePart") then return end
	if part.Name == "StallTop" then
		if part:FindFirstChild("ShopPrompt") then return end
		local category, title = inferMarketCategory(part)
		local prompt = new("ProximityPrompt", {
			Name = "ShopPrompt",
			ActionText = "Open Shop",
			ObjectText = title,
			MaxActivationDistance = 11,
			RequiresLineOfSight = false,
			HoldDuration = 0,
		}, part)
		prompt.Triggered:Connect(function()
			-- Market: skins and cosmetics only
			ShopController.Open(part, "Skins", false, { "Skins" })
		end)
	elseif part.Name == "StationTop" then
		if part:FindFirstChild("ArmouryShopPrompt") then return end
		local prompt = new("ProximityPrompt", {
			Name = "ArmouryShopPrompt",
			ActionText = "Open Armoury",
			ObjectText = "Armoury Terminal",
			KeyboardKeyCode = Enum.KeyCode.F,
			MaxActivationDistance = 11,
			RequiresLineOfSight = false,
			HoldDuration = 0,
		}, part)
		prompt.Triggered:Connect(function()
			-- Armoury: weapons + military utility (Field Gear, Medical) -- no skins
			ShopController.Open(part, "Weapons", false, { "Weapons", "Field Gear", "Medical" })
		end)
	end
end

function ShopController.Init(initialData)
	syncState(initialData)

	local economySync = Net.GetEvent("EconomySync")
	if economySync then
		economySync.OnClientEvent:Connect(function(snapshot, feedback)
			syncState(snapshot)
			if gui then
				if feedback and feedback.message then
					setFeedback(feedback.message, feedback.ok)
				end
				renderAll()
			end
		end)
	end

	local loadoutApplied = Net.GetEvent("LoadoutApplied")
	if loadoutApplied then
		loadoutApplied.OnClientEvent:Connect(function(primary, secondary)
			economyState.loadout.primary = primary
			economyState.loadout.secondary = secondary
			if gui then
				renderAll()
			end
		end)
	end

	task.spawn(function()
		local hq = workspace:WaitForChild("HQ")
		hq.DescendantAdded:Connect(attachPrompt)
		for _, d in ipairs(hq:GetDescendants()) do
			attachPrompt(d)
		end
	end)

	player.CharacterAdded:Connect(ShopController.Close)

	RunService.Heartbeat:Connect(function()
		if not gui then return end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 or not anchor or not anchor.Parent
			or (root.Position - anchor.Position).Magnitude > 18 then
			ShopController.Close()
		end
	end)
end

return ShopController
