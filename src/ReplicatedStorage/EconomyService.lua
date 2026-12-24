-- EconomyService: money, reputation, ownership.
-- Lives in ReplicatedStorage as a ModuleScript so WeaponService can require it.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local Store = DataStoreService:GetDataStore("GhostProtocol_v1")

local EconomyService = {}

local CACHE = {}

local DEFAULT_PROFILE = {
coins = 1500,
rep = 0,
owned = {},
}

local function defaultProfile()
local p = {}
for k, v in DEFAULT_PROFILE do
if typeof(v) == "table" then
p[k] = table.clone(v)
else
p[k] = v
end
end
return p
end

function EconomyService.load(player)
local ok, data = pcall(function()
return Store:GetAsync("Profile_" .. player.UserId)
end)

local profile = if ok and typeof(data) == "table" then data else defaultProfile()
CACHE[player] = profile
return profile
end

function EconomyService.save(player)
local profile = CACHE[player]
if not profile then return end

local ok, err = pcall(function()
Store:UpdateAsync("Profile_" .. player.UserId, function()
return profile
end)
end)

if not ok then
warn("Economy save failed for " .. player.Name .. ": " .. tostring(err))
end
end

function EconomyService.getCoins(player)
local profile = CACHE[player]
return if profile then profile.coins else nil
end

function EconomyService.grant(player, coins, rep)
local profile = CACHE[player]
if not profile then return false, "No profile" end

profile.coins += coins
profile.rep += math.max(rep or 0, 0)
return true
end

function EconomyService.purchase(player, itemId, price)
local profile = CACHE[player]
if not profile then return false, "No profile" end
if type(price) ~= "number" or price < 0 then return false, "Bad price" end
if profile.coins < price then return false, "Insufficient funds" end
if profile.owned[itemId] then return false, "Already owned" end

profile.coins -= price
profile.owned[itemId] = true
return true
end

Players.PlayerAdded:Connect(function(player)
EconomyService.load(player)
end)

Players.PlayerRemoving:Connect(function(player)
EconomyService.save(player)
CACHE[player] = nil
end)

game:BindToClose(function()
for _, player in Players:GetPlayers() do
EconomyService.save(player)
end
end)

return EconomyService
