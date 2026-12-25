--[==[
	CombatService (server only)
	The authority for everything combat-related:
	  - Validates every shot a client reports (rate of fire, ammo, raycast plausibility).
	  - Enforces HQ safe-zone damage immunity while keeping FiringRange targets active.
	  - Applies damage, health and armour are server-owned, tracks eliminations.
	  - Sends HitConfirm feedback (hit / headshot / kill) to the shooter.
	  - Relays third-person weapon animations between players.

	Security model: the client raycasts for responsiveness, but the server
	REPEATS the raycast from the reported camera origin/direction and only
	accepts hits it can reproduce. Fire rate and ammo are tracked server-side
	independently of what the client claims.
]==]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local WeaponConfig = require(Shared:WaitForChild("Weapons"):WaitForChild("WeaponConfig"))
local Net = require(Shared:WaitForChild("Net"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local CombatService = {}

-- Per-player combat state: { weaponId, mag, reserve, shotTimes, reloadUntil, lastStateSend }
local combatState = {}

local WeaponFire -- RemoteEvent: client reports a shot
local ReloadEvent -- RemoteEvent: client requests a magazine reload
local WeaponState -- RemoteEvent: client reports animation state, relayed to others
local AmmoSync -- RemoteEvent: server corrects the client's predicted ammo
local HitConfirm -- RemoteEvent: server confirms hit / headshot / kill to shooter

local DAMAGE_TOLERANCE_STUDS = 3 -- server hit must land within this of the reported hit
-- Reported camera origin must be near the character. In third person the
-- camera orbits up to 12 studs back plus the shoulder offset, so the window
-- must cover the full zoom range, not just the head.
local ORIGIN_TOLERANCE_STUDS = 16

local cachedHQ, cachedHQCFrame, cachedHQSize

local function isFiniteVector3(v)
	return v == v
		and math.abs(v.X) < math.huge
		and math.abs(v.Y) < math.huge
		and math.abs(v.Z) < math.huge
end

local function isInHQSafeZone(player)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return false end

	local hq = workspace:FindFirstChild("HQ")
	if not hq then return false end

	if hq ~= cachedHQ or not cachedHQCFrame or not cachedHQSize then
		cachedHQ = hq
		cachedHQCFrame, cachedHQSize = hq:GetBoundingBox()
	end

	local rel = cachedHQCFrame:PointToObjectSpace(root.Position)
	return math.abs(rel.X) <= cachedHQSize.X * 0.5 + 1
		and math.abs(rel.Y) <= cachedHQSize.Y * 0.5 + 4
		and math.abs(rel.Z) <= cachedHQSize.Z * 0.5 + 1
end

-- Safe-zone hook: players inside the HQ safe zone cannot deal or take PvP damage.
-- FiringRange RangeTarget hits bypass this path so weapon testing stays live.
function CombatService.CanDamage(attackerPlayer, victimPlayer)
	if not attackerPlayer or not victimPlayer or attackerPlayer == victimPlayer then
		return false
	end
	if isInHQSafeZone(attackerPlayer) or isInHQSafeZone(victimPlayer) then
		return false
	end
	return true
end

local function getState(player)
	local state = combatState[player]
	if not state then
		state = {}
		combatState[player] = state
	end
	return state
end

local function hasUnlockedItem(data, itemId)
	local unlocked = data and data.unlockedItems
	if type(unlocked) ~= "table" then return false end
	return table.find(unlocked, itemId) ~= nil
end

function CombatService.SetWeapon(player, weaponId)
	local weapon = WeaponConfig.Get(weaponId)
	if not weapon then
		warn("[CombatService] unknown weapon id: " .. tostring(weaponId))
		return
	end
	local state = getState(player)
	state.weaponId = weaponId
	state.mag = weapon.magSize
	state.reserve = weapon.reserveSize
	state.shotTimes = {}
	state.reloadUntil = 0
	state.ammo = {} -- stored rounds for weapons not in hand
	state.token = (state.token or 0) + 1
end

-- Shared server helper to apply an owned primary/secondary loadout and sync client state.
function CombatService.ApplyEquipLoadout(player, primary, secondary, activeSlot)
	local first, second = WeaponConfig.Get(primary), WeaponConfig.Get(secondary)
	if not first or not second or first.category == "Pistol" or second.category ~= "Pistol" then
		return false
	end
	local data = DataService.Get(player)
	if not data or not data.loadout then return false end
	if not hasUnlockedItem(data, primary) or not hasUnlockedItem(data, secondary) then
		return false
	end

	DataService.Update(player, function(d)
		d.loadout.primary = primary
		d.loadout.secondary = secondary
	end)

	local slot = (activeSlot == 2) and 2 or 1
	local activeWeapon = slot == 2 and secondary or primary
	CombatService.SetWeapon(player, activeWeapon)
	if CombatService.OnWeaponChanged then
		CombatService.OnWeaponChanged(player, activeWeapon)
	end

	local loadoutApplied = Net.GetEvent("LoadoutApplied")
	if loadoutApplied then
		loadoutApplied:FireClient(player, primary, secondary, slot)
	end
	return true
end

local function ownsWeapon(player, weaponId)
	local data = DataService.Get(player)
	local loadout = data and data.loadout
	return loadout ~= nil and (loadout.primary == weaponId or loadout.secondary == weaponId)
end

local function onEquipWeapon(player, weaponId, refill)
	if type(weaponId) ~= "string" then return end
	local weapon = WeaponConfig.Get(weaponId)
	if not weapon then return end
	-- Studio may equip anything for testing; live servers only the loadout
	local studio = RunService:IsStudio()
	if not studio and not ownsWeapon(player, weaponId) then return end

	local state = getState(player)
	state.ammo = state.ammo or {}
	if state.weaponId then
		state.ammo[state.weaponId] = { state.mag, state.reserve }
	end
	local stored = not (studio and refill == true) and state.ammo[weaponId]
	local changed = state.weaponId ~= weaponId
	state.weaponId = weaponId
	state.mag = stored and stored[1] or weapon.magSize
	state.reserve = stored and stored[2] or weapon.reserveSize
	state.reloadUntil = 0
	state.token = (state.token or 0) + 1 -- cancels a pending reload
	state.shotTimes = {}
	if changed and CombatService.OnWeaponChanged then
		CombatService.OnWeaponChanged(player, weaponId)
	end
end

local function applyDamage(attacker, victimCharacter, damage, isHeadshot)
	local victim = Players:GetPlayerFromCharacter(victimCharacter)
	if victim then
		if not CombatService.CanDamage(attacker, victim) then
			return
		end
	end

	local humanoid = victimCharacter:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return
	end

	-- Armour absorbs damage 1:1 until depleted.
	local armour = victimCharacter:GetAttribute("Armour") or 0
	if armour > 0 then
		local absorbed = math.min(armour, damage)
		victimCharacter:SetAttribute("Armour", armour - absorbed)
		damage = damage - absorbed
	end

	if damage > 0 then
		humanoid:TakeDamage(damage)
	end

	local killed = humanoid.Health <= 0
	if killed and attacker then
		DataService.Update(attacker, function(data)
			if data.stats then
				data.stats.eliminations = (data.stats.eliminations or 0) + 1
			end
		end)
	end

	if HitConfirm and attacker then
		local kind = killed and "kill" or (isHeadshot and "headshot" or "hit")
		HitConfirm:FireClient(attacker, kind)
	end
end

local function onWeaponFire(player, origin, direction, hitInstance, hitPosition)
	-- 1. Shape & NaN/Inf validation -- never trust remote arguments.
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then return end
	if origin ~= origin or direction ~= direction then return end
	if not isFiniteVector3(origin) or not isFiniteVector3(direction) then return end
	if hitPosition ~= nil then
		if typeof(hitPosition) ~= "Vector3" or hitPosition ~= hitPosition or not isFiniteVector3(hitPosition) then
			return
		end
	end
	if hitInstance ~= nil and typeof(hitInstance) ~= "Instance" then return end
	if direction.Magnitude < 0.95 or direction.Magnitude > 1.05 then return end -- must be unit

	local state = getState(player)
	local weapon = WeaponConfig.Get(state.weaponId)
	if not weapon then return end

	local character = player.Character
	if not character then return end
	local head = character:FindFirstChild("Head")
	if not head then return end

	-- 2. Origin plausibility & wall-obstruction guard: camera must be near the
	-- shooter's head and must not sit on the far side of a solid wall.
	local toOrigin = origin - head.Position
	if toOrigin.Magnitude > ORIGIN_TOLERANCE_STUDS then return end
	if toOrigin.Magnitude > 0.05 then
		local wallParams = RaycastParams.new()
		wallParams.FilterType = Enum.RaycastFilterType.Exclude
		wallParams.FilterDescendantsInstances = { character }
		wallParams.RespectCanCollide = true
		if workspace:Raycast(head.Position, toOrigin, wallParams) then
			return
		end
	end

	-- 3. Rate of fire: count shots in the last second, allow 50% jitter tolerance.
	local now = os.clock()
	local maxShotsPerSecond = math.ceil(weapon.rpm / 60 * 1.5) + 2
	local recent = {}
	for _, t in ipairs(state.shotTimes or {}) do
		if now - t < 1 then
			table.insert(recent, t)
		end
	end
	if #recent >= maxShotsPerSecond then return end
	table.insert(recent, now)
	state.shotTimes = recent

	-- 4. Ammo: server tracks the magazine independently.
	if (state.mag or 0) <= 0 then
		if AmmoSync then AmmoSync:FireClient(player, state.mag, state.reserve, state.weaponId) end
		return
	end
	state.mag -= 1

	-- 5. Reproduce the raycast. Only accept hits the server can see too.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = workspace:Raycast(origin, direction * weapon.range, params)
	if not result then return end

	-- The server's hit must agree with the client's report (same instance or
	-- a hit position close to what the client reported).
	if hitInstance and result.Instance ~= hitInstance then
		if not hitPosition or (result.Position - hitPosition).Magnitude > DAMAGE_TOLERANCE_STUDS then
			return
		end
	end

	-- Firing range targets flash when hit and emit a standard hit confirm.
	local target = result.Instance
	if target.Name == "RangeTarget" then
		if not target:GetAttribute("Hit") then
			target:SetAttribute("Hit", true)
			local colour = target.Color
			target.Color = Color3.fromRGB(255, 196, 70)
			task.delay(0.25, function()
				if target.Parent then
					target.Color = colour
					target:SetAttribute("Hit", nil)
				end
			end)
		end
		if HitConfirm then
			HitConfirm:FireClient(player, "hit")
		end
		return
	end

	-- 6. Damage. Headshots multiply.
	local hitCharacter = result.Instance.Parent
	if not hitCharacter or not hitCharacter:FindFirstChildOfClass("Humanoid") then
		local parent = hitCharacter and hitCharacter.Parent
		if parent and parent:FindFirstChildOfClass("Humanoid") then
			hitCharacter = parent -- accessory handle hit
		else
			return
		end
	end
	if hitCharacter == character then return end

	local isHeadshot = result.Instance.Name == "Head"
	local damage = weapon.damage
	if isHeadshot then
		damage *= weapon.headshotMultiplier
	end
	applyDamage(player, hitCharacter, damage, isHeadshot)
end

local function onReloadRequest(player)
	local state = getState(player)
	local weapon = WeaponConfig.Get(state.weaponId)
	if not weapon then return end

	local now = os.clock()
	if now < (state.reloadUntil or 0) then return end -- already reloading
	if (state.mag or 0) >= weapon.magSize then return end -- magazine full
	if (state.reserve or 0) <= 0 then return end -- nothing to reload with

	state.reloadUntil = now + weapon.reloadTime
	local token = state.token

	-- Transfer ammo when the reload would finish. The client predicts the
	-- same timing; AmmoSync corrects any drift afterwards.
	task.delay(weapon.reloadTime, function()
		if not combatState[player] or state.token ~= token then return end
		local needed = weapon.magSize - state.mag
		local taken = math.min(needed, state.reserve)
		state.mag += taken
		state.reserve -= taken
		if AmmoSync then AmmoSync:FireClient(player, state.mag, state.reserve, state.weaponId) end
	end)
end

local STATE_WHITELIST = { fire = true, reload = true, ads = true, sprint = true, equip = true, idle = true }

local function onWeaponState(player, stateName)
	if type(stateName) ~= "string" or not STATE_WHITELIST[stateName] then return end
	local state = getState(player)
	local now = os.clock()
	-- Throttle animation relay to a sane rate.
	if stateName == "fire" and state.lastFireRelay and now - state.lastFireRelay < 0.04 then return end
	state.lastFireRelay = now

	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			WeaponState:FireClient(other, player, stateName)
		end
	end
end

local function onAimState(player, pitch, aiming, holstered, sliding)
	if type(pitch) ~= "number" or pitch ~= pitch then return end
	local state = getState(player)
	local now = os.clock()
	if now - (state.lastAim or 0) < 0.05 then return end
	state.lastAim = now
	local character = player.Character
	if not character then return end
	character:SetAttribute("AimPitch", math.clamp(pitch, -85, 88))
	character:SetAttribute("Aiming", aiming == true)
	character:SetAttribute("Holstered", holstered == true)
	character:SetAttribute("Sliding", sliding == true)
end

local function nearStation(character)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hq = workspace:FindFirstChild("HQ")
	if not root or not hq then return false end
	for _, d in ipairs(hq:GetDescendants()) do
		if d.Name == "StationTop" and (d.Position - root.Position).Magnitude < 20 then
			return true
		end
	end
	return false
end

-- Change loadout at an armoury station; also resupplies ammo.
-- Validates ownership against data.unlockedItems so locked shop weapons cannot be equipped.
local function onSetLoadout(player, primary, secondary)
	if type(primary) ~= "string" or type(secondary) ~= "string" then return end
	local first, second = WeaponConfig.Get(primary), WeaponConfig.Get(secondary)
	if not first or not second or first.category == "Pistol" or second.category ~= "Pistol" then return end

	local state = getState(player)
	if os.clock() - (state.lastLoadout or 0) < 1 then return end
	state.lastLoadout = os.clock()

	local data = DataService.Get(player)
	if not data or not data.loadout or not nearStation(player.Character) then return end
	if not hasUnlockedItem(data, primary) or not hasUnlockedItem(data, secondary) then return end

	CombatService.ApplyEquipLoadout(player, primary, secondary, 1)
end

function CombatService.Init()
	Net.CreateEvent("LoadoutApplied")
	Net.CreateEvent("SetLoadout").OnServerEvent:Connect(onSetLoadout)
	Net.CreateEvent("EquipWeapon").OnServerEvent:Connect(onEquipWeapon)
	Net.CreateEvent("AimState").OnServerEvent:Connect(onAimState)
	WeaponFire = Net.CreateEvent("WeaponFire")
	ReloadEvent = Net.CreateEvent("ReloadEvent")
	WeaponState = Net.CreateEvent("WeaponState")
	AmmoSync = Net.CreateEvent("AmmoSync")
	HitConfirm = Net.CreateEvent("HitConfirm")

	WeaponFire.OnServerEvent:Connect(onWeaponFire)
	ReloadEvent.OnServerEvent:Connect(onReloadRequest)
	WeaponState.OnServerEvent:Connect(onWeaponState)

	Players.PlayerRemoving:Connect(function(player)
		combatState[player] = nil
	end)

	print("[CombatService] initialised")
end

return CombatService
