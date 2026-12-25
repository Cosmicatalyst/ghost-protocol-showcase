--[==[
	WeaponModelBuilder
	Builds weapon models procedurally from Parts, driven by WeaponConfig colours.
	Used twice: the first-person viewmodel (camera-scaled) and the
	third-person held weapon (no arms, character-scaled) the server attaches
	to other players' hands.

	All parts are CanCollide/CanQuery/CanTouch false and massless so they never
	interfere with physics or raycasts. Parts are joined with Weld (not
	WeldConstraint) so animation code can tween the C0 joints -- that is how
	the magazine reload animation works.
]==]

local WeaponModelBuilder = {}
WeaponModelBuilder.HELD_SCALE = 1.35

local function makePart(name, size, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.Metal
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	return part
end

-- Weld a part to the root, preserving placement, with a named joint we can animate later.
local function weldToRoot(root, part)
	local weld = Instance.new("Weld")
	weld.Name = part.Name .. "Weld"
	weld.Part0 = root
	weld.Part1 = part
	weld.C0 = root.CFrame:Inverse() * part.CFrame
	weld.Parent = root
end

local function buildWeapon(kind, colors, scale, textureId)
	local model = Instance.new("Model")
	model.Name = "WeaponModel"

	local body = colors.body
	local accent = colors.accent
	local detail = colors.detail

	local root = makePart("WeaponRoot", Vector3.new(0.05, 0.05, 0.05), body)
	root.Transparency = 1
	root.CFrame = CFrame.new(0, 0, 0)
	root.Parent = model
	model.PrimaryPart = root

	-- Apply texture to main body parts if a real texture ID is set
	local function applyTexture(part)
		if not textureId or textureId == "" or textureId == "rbxassetid://0" then return end
		local tex = Instance.new("Texture")
		tex.Texture = textureId
		tex.Face = Enum.NormalId.Front
		tex.StudsPerTileU = 1
		tex.StudsPerTileV = 1
		tex.Parent = part
		local tex2 = tex:Clone()
		tex2.Face = Enum.NormalId.Back
		tex2.Parent = part
	end

	local function addPart(name, size, cframe, color, material)
		local part = makePart(name, size * scale, color, material)
		part.CFrame = root.CFrame * (cframe.Rotation + cframe.Position * scale)
		part.Parent = model
		weldToRoot(root, part)
		return part
	end

	if kind == "pistol" then
		addPart("Slide", Vector3.new(0.09, 0.08, 0.42), CFrame.new(0, 0.05, -0.1), body, Enum.Material.Metal)
		addPart("Frame", Vector3.new(0.08, 0.05, 0.38), CFrame.new(0, -0.012, -0.09), accent)
		addPart("Grip", Vector3.new(0.085, 0.22, 0.12), CFrame.new(0, -0.13, 0.07) * CFrame.Angles(math.rad(-12), 0, 0), accent, Enum.Material.Rubber)
		addPart("Mag", Vector3.new(0.07, 0.25, 0.09), CFrame.new(0, -0.14, 0.075) * CFrame.Angles(math.rad(-12), 0, 0), detail)
		addPart("Panel", Vector3.new(0.092, 0.11, 0.06), CFrame.new(0, -0.13, 0.07) * CFrame.Angles(math.rad(-12), 0, 0), detail, Enum.Material.Rubber)
		addPart("TriggerGuard", Vector3.new(0.025, 0.012, 0.11), CFrame.new(0, -0.098, -0.045), accent)
		addPart("GuardFront", Vector3.new(0.025, 0.07, 0.012), CFrame.new(0, -0.066, -0.1), accent)
		addPart("Trigger", Vector3.new(0.015, 0.05, 0.015), CFrame.new(0, -0.062, -0.02), detail)
		addPart("Accessory", Vector3.new(0.06, 0.02, 0.14), CFrame.new(0, -0.046, -0.2), detail)
		addPart("RearSightL", Vector3.new(0.018, 0.04, 0.02), CFrame.new(-0.028, 0.11, 0.09), accent)
		addPart("RearSightR", Vector3.new(0.018, 0.04, 0.02), CFrame.new(0.028, 0.11, 0.09), accent)
		addPart("FrontSight", Vector3.new(0.012, 0.04, 0.015), CFrame.new(0, 0.11, -0.29), accent)
		addPart("FrontDot", Vector3.new(0.012, 0.012, 0.003), CFrame.new(0, 0.122, -0.281), Color3.fromRGB(255, 190, 80), Enum.Material.Neon)
		local muzzlePart = addPart("Muzzle", Vector3.new(0.045, 0.045, 0.03), CFrame.new(0, 0.05, -0.325), accent)
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Parent = muzzlePart
	elseif kind == "smg" then
		-- Compact PDW/SMG silhouette with extended stick magazine and foregrip
		addPart("Receiver", Vector3.new(0.13, 0.18, 0.56), CFrame.new(0, 0, -0.08), body, Enum.Material.DiamondPlate)
		addPart("Rail", Vector3.new(0.09, 0.035, 0.48), CFrame.new(0, 0.105, -0.11), accent)
		addPart("Handguard", Vector3.new(0.11, 0.13, 0.28), CFrame.new(0, -0.005, -0.46), body)
		addPart("Foregrip", Vector3.new(0.06, 0.16, 0.07), CFrame.new(0, -0.14, -0.46), accent, Enum.Material.Rubber)
		addPart("Barrel", Vector3.new(0.05, 0.05, 0.16), CFrame.new(0, 0.02, -0.68), accent)
		local muzzlePart = addPart("Muzzle", Vector3.new(0.07, 0.07, 0.08), CFrame.new(0, 0.02, -0.78), detail)
		addPart("StockBarL", Vector3.new(0.02, 0.03, 0.28), CFrame.new(-0.04, 0.02, 0.34), detail)
		addPart("StockBarR", Vector3.new(0.02, 0.03, 0.28), CFrame.new(0.04, 0.02, 0.34), detail)
		addPart("StockPad", Vector3.new(0.1, 0.16, 0.045), CFrame.new(0, -0.01, 0.48), accent, Enum.Material.Rubber)
		addPart("Grip", Vector3.new(0.085, 0.21, 0.11), CFrame.new(0, -0.19, 0.1) * CFrame.Angles(math.rad(-14), 0, 0), accent, Enum.Material.Rubber)
		addPart("Mag", Vector3.new(0.065, 0.34, 0.095), CFrame.new(0, -0.29, -0.06) * CFrame.Angles(math.rad(6), 0, 0), accent)
		addPart("MagStrip", Vector3.new(0.07, 0.04, 0.1), CFrame.new(0, -0.38, -0.07) * CFrame.Angles(math.rad(6), 0, 0), detail)
		addPart("ChargingHandle", Vector3.new(0.05, 0.04, 0.1), CFrame.new(-0.08, 0.06, -0.32), detail)
		addPart("Optic", Vector3.new(0.1, 0.015, 0.09), CFrame.new(0, 0.225, -0.06), accent)
		addPart("OpticBase", Vector3.new(0.1, 0.02, 0.12), CFrame.new(0, 0.115, -0.06), accent)
		addPart("OpticLeft", Vector3.new(0.012, 0.105, 0.045), CFrame.new(-0.048, 0.17, -0.06), accent)
		addPart("OpticRight", Vector3.new(0.012, 0.105, 0.045), CFrame.new(0.048, 0.17, -0.06), accent)
		addPart("OpticDot", Vector3.new(0.006, 0.006, 0.002), CFrame.new(0, 0.17, -0.066), Color3.fromRGB(255, 190, 70), Enum.Material.Neon)
		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = Vector3.new(0, 0, -0.05)
		muzzle.Parent = muzzlePart
	else
		-- Rifle / Carbine / DMR base platform
		local longPlatform = (kind == "dmr")
		local suppressed = (kind == "carbine")

		addPart("Receiver", Vector3.new(0.14, 0.2, 0.7), CFrame.new(0, 0, -0.1), body, Enum.Material.DiamondPlate)
		addPart("Rail", Vector3.new(0.1, 0.04, longPlatform and 0.76 or 0.6), CFrame.new(0, 0.12, longPlatform and -0.22 or -0.15), accent)
		addPart("Handguard", Vector3.new(0.12, 0.14, longPlatform and 0.56 or 0.45), CFrame.new(0, 0, longPlatform and -0.68 or -0.62), body, Enum.Material.Granite)
		addPart("Barrel", Vector3.new(0.05, 0.05, longPlatform and 0.42 or 0.28), CFrame.new(0, 0.02, longPlatform and -1.14 or -0.97), accent, Enum.Material.Metal)

		local muzzleSize = suppressed and Vector3.new(0.11, 0.11, 0.36) or Vector3.new(0.08, 0.08, 0.1)
		local muzzleZ = suppressed and -1.24 or (longPlatform and -1.38 or -1.14)
		local muzzlePart = addPart("Muzzle", muzzleSize, CFrame.new(0, 0.02, muzzleZ), suppressed and accent or detail)

		addPart("Stock", Vector3.new(0.1, 0.17, longPlatform and 0.42 or 0.35), CFrame.new(0, -0.01, longPlatform and 0.48 or 0.45), body)
		addPart("StockPad", Vector3.new(0.11, 0.19, 0.05), CFrame.new(0, -0.01, longPlatform and 0.70 or 0.64), accent, Enum.Material.Rubber)
		addPart("Grip", Vector3.new(0.09, 0.22, 0.12), CFrame.new(0, -0.2, 0.12) * CFrame.Angles(math.rad(-15), 0, 0), accent, Enum.Material.Rubber)
		addPart("Mag", Vector3.new(0.1, longPlatform and 0.21 or 0.26, 0.15), CFrame.new(0, longPlatform and -0.23 or -0.26, -0.05) * CFrame.Angles(math.rad(8), 0, 0), accent)
		addPart("ChargingHandle", Vector3.new(0.06, 0.05, 0.12), CFrame.new(0.09, 0.09, 0.12), detail)
		addPart("FrontSight", Vector3.new(0.02, 0.06, 0.02), CFrame.new(0, 0.11, -0.78), accent)

		if longPlatform then
			-- Magnified DMR optic frame centred at Y = 0.17
			addPart("OpticBase", Vector3.new(0.09, 0.03, 0.22), CFrame.new(0, 0.12, -0.08), accent)
			addPart("OpticTop", Vector3.new(0.11, 0.018, 0.24), CFrame.new(0, 0.235, -0.08), accent)
			addPart("OpticLeft", Vector3.new(0.016, 0.11, 0.22), CFrame.new(-0.052, 0.175, -0.08), accent)
			addPart("OpticRight", Vector3.new(0.016, 0.11, 0.22), CFrame.new(0.052, 0.175, -0.08), accent)
			local lens = addPart("OpticLens", Vector3.new(0.088, 0.095, 0.005), CFrame.new(0, 0.17, -0.18), Color3.fromRGB(130, 200, 185), Enum.Material.SmoothPlastic)
			lens.Transparency = 0.88
			addPart("OpticDot", Vector3.new(0.006, 0.006, 0.002), CFrame.new(0, 0.17, -0.09), Color3.fromRGB(255, 80, 60), Enum.Material.Neon)
		else
			-- Open reflex optic centred 0.17 above root
			addPart("Optic", Vector3.new(0.11, 0.015, 0.1), CFrame.new(0, 0.23, -0.05), accent)
			addPart("OpticBase", Vector3.new(0.11, 0.02, 0.14), CFrame.new(0, 0.115, -0.05), accent)
			addPart("OpticLeft", Vector3.new(0.012, 0.11, 0.05), CFrame.new(-0.0525, 0.175, -0.06), accent)
			addPart("OpticRight", Vector3.new(0.012, 0.11, 0.05), CFrame.new(0.0525, 0.175, -0.06), accent)
			local lens = addPart("OpticLens", Vector3.new(0.093, 0.1, 0.005), CFrame.new(0, 0.17, -0.07), Color3.fromRGB(140, 190, 220), Enum.Material.SmoothPlastic)
			lens.Transparency = 0.9
			addPart("OpticDot", Vector3.new(0.006, 0.006, 0.002), CFrame.new(0, 0.17, -0.066), suppressed and Color3.fromRGB(120, 255, 140) or Color3.fromRGB(255, 60, 50), Enum.Material.Neon)
		end

		addPart("EjectionPort", Vector3.new(0.02, 0.08, 0.2), CFrame.new(0.075, 0.01, -0.1), detail)

		local muzzle = Instance.new("Attachment")
		muzzle.Name = "Muzzle"
		muzzle.Position = Vector3.new(0, 0, suppressed and -0.19 or -0.06)
		muzzle.Parent = muzzlePart

		for i = 0, 2 do
			local z = -0.5 - i * 0.12
			addPart("VentR", Vector3.new(0.008, 0.035, 0.07), CFrame.new(0.063, 0.02, z), accent)
			addPart("VentL", Vector3.new(0.008, 0.035, 0.07), CFrame.new(-0.063, 0.02, z), accent)
		end
		addPart("BarrelRing", Vector3.new(0.08, 0.08, 0.035), CFrame.new(0, 0.02, -0.87), detail)
		addPart("CheekRest", Vector3.new(0.08, 0.04, 0.22), CFrame.new(0, 0.085, 0.45), accent)
		addPart("TriggerGuard", Vector3.new(0.03, 0.015, 0.14), CFrame.new(0, -0.175, 0.02), accent)
		addPart("Trigger", Vector3.new(0.018, 0.06, 0.018), CFrame.new(0, -0.135, 0.035), detail)
		addPart("MagWellLip", Vector3.new(0.12, 0.05, 0.18), CFrame.new(0, -0.115, -0.05), detail)
		addPart("Stripe", Vector3.new(0.145, 0.015, 0.3), CFrame.new(0, -0.05, -0.18), detail)
	end

	-- Apply texture to the primary body part of each weapon type
	local bodyPart = model:FindFirstChild("Receiver") or model:FindFirstChild("Slide") or model:FindFirstChild("Frame")
	if bodyPart then applyTexture(bodyPart) end

	return model
end

-- First-person viewmodel: camera-scaled (arms are added by ViewmodelController).
function WeaponModelBuilder.BuildViewmodel(weaponConfig)
	local model = buildWeapon(weaponConfig.model, weaponConfig.colors, 1, weaponConfig.textureId)
	model.PrimaryPart.Anchored = true
	return model
end

-- Third-person held weapon: character-scaled, no arms.
function WeaponModelBuilder.BuildHeldWeapon(weaponConfig)
	local model = buildWeapon(weaponConfig.model, weaponConfig.colors, weaponConfig.heldScale or WeaponModelBuilder.HELD_SCALE, weaponConfig.textureId)
	model.Name = "HeldWeapon"
	return model
end

return WeaponModelBuilder
