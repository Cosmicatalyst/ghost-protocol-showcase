-- WeaponService: authoritative fire validation. The client only requests.
-- NOTE: create a Remotes folder in ReplicatedStorage containing an
-- Empty RemoteFunction named "FireWeapon". This script warns and idles
-- gracefully if that remote is missing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local FireRemote = if Remotes then Remotes:FindFirstChild("FireWeapon") else nil

local WEAPONS = {
pistol  = { damage = 24, rpm = 320, mag = 15, range = 45,  reload = 1.6, penetration = 0 },
carbine = { damage = 31, rpm = 600, mag = 30, range = 70,  reload = 2.0, penetration = 0.25 },
shotgun = { damage = 12, rpm = 90,  mag = 6,  range = 22,  reload = 2.8, penetration = 0 },
dmr     = { damage = 62, rpm = 150, mag = 10, range = 120, reload = 1.9, penetration = 0.5 },
}

local HEADSHOT_MULTIPLIER = 1.8
local FIRE_COOLDOWN = 0.05

local lastFired = {}
local ammo = {}

local function resolveHit(origin, direction, cfg)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = {}

local result = workspace:Raycast(origin, direction * cfg.range, params)
if not result then return nil end

local part = result.Instance
local damage = cfg.damage
local isHead = part.Name == "Head"
if isHead then damage *= HEADSHOT_MULTIPLIER end

return { part = part, position = result.Position, damage = damage, isHead = isHead }
end

Players.PlayerAdded:Connect(function(player)
ammo[player] = { weapon = "carbine", rounds = WEAPONS.carbine.mag }
end)

Players.PlayerRemoving:Connect(function(player)
lastFired[player] = nil
ammo[player] = nil
end)

if not FireRemote then
warn("FireWeapon remote missing - WeaponService is idle")
return WEAPONS
end

FireRemote.OnServerInvoke = function(player, weaponId, origin, direction)
if type(origin) ~= "Vector3" or type(direction) ~= "Vector3" then
return false, "Bad payload"
end

local cfg = WEAPONS[weaponId]
if not cfg then return false, "Unknown weapon" end

local now = os.clock()
if lastFired[player] and (now - lastFired[player]) < FIRE_COOLDOWN then
return false, "Rate limited"
end
lastFired[player] = now

local state = ammo[player]
if not state or state.rounds <= 0 then
return false, "No ammo"
end

local range = math.clamp((direction :: Vector3).Magnitude, 1, cfg.range)
local hit = resolveHit(origin, direction * (range / cfg.range), cfg)

state.rounds -= 1
return true, if hit then hit.damage else 0
end

return WEAPONS
