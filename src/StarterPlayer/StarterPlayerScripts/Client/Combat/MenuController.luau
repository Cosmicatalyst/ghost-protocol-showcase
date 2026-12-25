--[==[
	MenuController (client only)
	Armoury loadout menu (at the loadout stations) and the contract board
	(at the Operations holo table). Opened with ProximityPrompts.
]==]
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponConfig = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponConfig"))
local ContractConfig = require(Shared:WaitForChild("ContractConfig"))
local Net = require(Shared:WaitForChild("Net"))
local TweenService = game:GetService("TweenService")
local WeaponController = require(script.Parent:WaitForChild("WeaponController"))
local ShopController = require(script.Parent:WaitForChild("ShopController"))

local MenuController = {}
local player = Players.LocalPlayer

local PANEL, RAISED = Color3.fromRGB(24, 28, 26), Color3.fromRGB(38, 44, 40)
local EDGE, SHADOW = Color3.fromRGB(84, 94, 80), Color3.fromRGB(8, 9, 9)
local TEXT, MUTED = Color3.fromRGB(226, 228, 214), Color3.fromRGB(146, 156, 138)
local ACCENT = Color3.fromRGB(214, 158, 74)
local DANGER = Color3.fromRGB(198, 82, 66)
local WIDTH, HEIGHT = 600, 420

local gui, window, anchor, openKind

local function new(class, props, parent)
	local object = Instance.new(class)
	for key, value in pairs(props) do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function box(parent, x, y, w, h, color)
	return new("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color, BorderSizePixel = 0 }, parent)
end

local function label(parent, x, y, w, h, size, color, value, align)
	return new("TextLabel", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1, Font = Enum.Font.GothamBold, TextSize = size, TextColor3 = color,
		Text = value, TextWrapped = true, TextXAlignment = align or Enum.TextXAlignment.Left }, parent)
end

local function button(parent, x, y, w, h, value, onClick)
	local b = new("TextButton", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = RAISED, BorderSizePixel = 0, Font = Enum.Font.GothamBold,
		TextSize = 15, TextColor3 = TEXT, Text = value }, parent)
	local stroke = new("UIStroke", { Color = EDGE, Thickness = 2, LineJoinMode = Enum.LineJoinMode.Miter,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	b.Activated:Connect(onClick)
	-- Hover animation: lift color + pulse stroke
	b.MouseEnter:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundColor3 = ACCENT, TextColor3 = SHADOW }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Color = ACCENT }):Play()
	end)
	b.MouseLeave:Connect(function()
		TweenService:Create(b, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundColor3 = RAISED, TextColor3 = TEXT }):Play()
		TweenService:Create(stroke, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Color = EDGE }):Play()
	end)
	return b, stroke
end

local closing = false

function MenuController.Close()
	if not gui or closing then return end
	closing = true
	local currentGui = gui
	local currentWindow = window
	local scale = currentWindow and currentWindow:FindFirstChildOfClass("UIScale")
	local closeTween = currentWindow and TweenService:Create(currentWindow,
		TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 })
	if scale then
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = scale.Scale * 0.86 }):Play()
	end
	local function finishClose()
		if currentGui then currentGui:Destroy() end
		gui, window, openKind, closing = nil, nil, nil, false
		ProximityPromptService.Enabled = true
		WeaponController.SetUIOpen(false)
	end
	if closeTween then
		closeTween:Play()
		closeTween.Completed:Once(finishClose)
	else
		finishClose()
	end
end

local function openWindow(kind, title, part)
	if gui or WeaponController.IsUIOpen() then return false end
	openKind, anchor = kind, part
	WeaponController.SetUIOpen(true)
	ProximityPromptService.Enabled = false
	gui = new("ScreenGui", { Name = "HQMenu", ResetOnSpawn = false, DisplayOrder = 5,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets }, player:WaitForChild("PlayerGui"))
	window = box(gui, 0, 0, WIDTH, HEIGHT, PANEL)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	new("UIStroke", { Color = EDGE, Thickness = 3, LineJoinMode = Enum.LineJoinMode.Miter }, window)
	local scale = new("UIScale", {}, window)
	local function calcFitScale()
		local size = gui.AbsoluteSize
		if size.X > 0 then
			return math.min(1.4, size.X * 0.94 / WIDTH, size.Y * 0.94 / HEIGHT)
		end
		return 1
	end
	local function fit()
		scale.Scale = calcFitScale()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local targetScale = calcFitScale()
	-- Start slightly smaller and faded for smooth pop-in animation
	window.BackgroundTransparency = 1
	scale.Scale = targetScale * 0.84
	box(window, 0, 0, WIDTH, 52, SHADOW)
	label(window, 18, 12, 340, 28, 22, ACCENT, title)
	button(window, WIDTH - 106, 10, 90, 32, "CLOSE", MenuController.Close)
	TweenService:Create(window, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 0 }):Play()
	TweenService:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = targetScale }):Play()
	return true
end

local function openArmoury(part)
	if gui or WeaponController.IsUIOpen() then return end
	-- Armoury: weapons + military utility (Field Gear, Medical) — no skins
	ShopController.Open(part, "Weapons", false, { "Weapons", "Field Gear", "Medical" })
end

local function openContracts(part)
	if not openWindow("contracts", "CONTRACT BOARD", part) then return end
	local list = new("ScrollingFrame", { Position = UDim2.fromOffset(20, 68), Size = UDim2.fromOffset(560, 332),
		BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6,
		CanvasSize = UDim2.fromOffset(0, #ContractConfig.Contracts * 116) }, window)
	-- Divider under title
	box(window, 20, 60, 560, 1, EDGE)
	if #ContractConfig.Contracts == 0 then
		label(list, 0, 110, 560, 30, 22, TEXT, "NO CONTRACTS AVAILABLE", Enum.TextXAlignment.Center)
		label(list, 0, 148, 560, 24, 15, MUTED, "Check back later, operator.", Enum.TextXAlignment.Center)
	end
	for i, contract in ipairs(ContractConfig.Contracts) do
		local card = box(list, 0, (i - 1) * 116, 548, 106, RAISED)
		card.Position = UDim2.new(0, 0, 0, (i - 1) * 116 + 14)
		card.BackgroundTransparency = 1
		local reward = label(card, 476, 14, 58, 24, 16, ACCENT, "+" .. tostring(contract.reward or 150) .. " ", Enum.TextXAlignment.Right)
		for _, d in ipairs(card:GetDescendants()) do
			if d:IsA("TextLabel") then d.TextTransparency = 1 end
		end
		task.delay((i - 1) * 0.04, function()
			TweenService:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Position = UDim2.new(0, 0, 0, (i - 1) * 116), BackgroundTransparency = 0 }):Play()
			for _, d in ipairs(card:GetDescendants()) do
				if d:IsA("TextLabel") then
					TweenService:Create(d, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 }):Play()
				end
			end
		end)
		label(card, 14, 8, 450, 24, 18, ACCENT, contract.title)
		label(card, 14, 36, 520, 20, 14, MUTED,
			string.format("%s  |  Team %s  |  %s", contract.location, contract.teamSize, contract.difficulty))
		label(card, 14, 60, 520, 32, 14, TEXT, contract.description)
		-- Card hover animation
		card.MouseEnter:Connect(function()
			TweenService:Create(card, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundColor3 = ACCENT }):Play()
		end)
		card.MouseLeave:Connect(function()
			TweenService:Create(card, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundColor3 = RAISED }):Play()
		end)
	end
end

local function addPrompt(part)
	if part.Name == "ContractZone" then
		local prompt = new("ProximityPrompt", { ActionText = "View Contracts", ObjectText = "Hangar Plane",
			MaxActivationDistance = 28, RequiresLineOfSight = false, HoldDuration = 0 }, part)
		prompt.Triggered:Connect(function()
			openContracts(part)
		end)
	end
end

function MenuController.Init()
	task.spawn(function()
		local hq = workspace:WaitForChild("HQ")
		hq.DescendantAdded:Connect(addPrompt) -- streaming may deliver parts later
		for _, d in ipairs(hq:GetDescendants()) do
			addPrompt(d)
		end
	end)

	Net.GetEvent("LoadoutApplied").OnClientEvent:Connect(WeaponController.ApplyLoadout)
	player.CharacterAdded:Connect(MenuController.Close)

	-- Close if the player walks away or dies
	RunService.Heartbeat:Connect(function()
		if not openKind then return end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not root or not humanoid or humanoid.Health <= 0 or not anchor.Parent
			or (root.Position - anchor.Position).Magnitude > 18 then
			MenuController.Close()
		end
	end)
end

return MenuController
