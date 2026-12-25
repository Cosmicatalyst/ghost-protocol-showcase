--[==[
	EconomyService (server only)
	Server-authoritative owner of credits, reputation, and unlockedItems via DataService.
	Validates all purchase and shop-equip requests from clients; clients only send
	intent (itemId) and receive EconomySync snapshots back.
]==]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local ShopConfig = require(Shared:WaitForChild("ShopConfig"))
local Net = require(Shared:WaitForChild("Net"))

local DataService = require(script.Parent:WaitForChild("DataService"))
local CombatService = require(script.Parent:WaitForChild("CombatService"))
local CharacterService = require(script.Parent:WaitForChild("CharacterService"))

local EconomyService = {}

local RequestPurchase
local RequestEquip
local EconomySync

local PURCHASE_DEBOUNCE = 0.4
local EQUIP_DEBOUNCE = 0.3
local lastPurchaseAt = {} -- [player] = os.clock()
local lastEquipAt = {} -- [player] = os.clock()

local function hasItem(data, itemId)
	local unlocked = data and data.unlockedItems
	return type(unlocked) == "table" and table.find(unlocked, itemId) ~= nil
end

local function nearShopTerminal(character)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hq = workspace:FindFirstChild("HQ")
	if not root or not hq then return false end
	local maxDist = GameConfig.SHOP_INTERACT_DISTANCE or 22
	for _, descendant in ipairs(hq:GetDescendants()) do
		if (descendant.Name == "StallTop" or descendant.Name == "StationTop")
			and descendant:IsA("BasePart")
			and (descendant.Position - root.Position).Magnitude <= maxDist then
			return true
		end
	end
	return false
end

function EconomyService.GetCredits(player)
	local data = DataService.Get(player)
	return data and data.credits or 0
end

function EconomyService.GetReputation(player)
	local data = DataService.Get(player)
	return data and data.reputation or 0
end

function EconomyService.GetRepTier(player)
	return GameConfig.GetReputationTier(EconomyService.GetReputation(player))
end

function EconomyService.OwnsItem(player, itemId)
	return hasItem(DataService.Get(player), itemId)
end

function EconomyService.Sync(player, feedback)
	if not EconomySync then return end
	local data = DataService.Get(player)
	if not data then return end
	EconomySync:FireClient(player, {
		credits = data.credits,
		reputation = data.reputation,
		unlockedItems = data.unlockedItems,
		loadout = data.loadout,
	}, feedback)
end

function EconomyService.AddCredits(player, amount)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount >= math.huge then
		return false
	end
	local whole = math.floor(amount)
	if whole <= 0 then return false end
	local ok = DataService.Update(player, function(data)
		data.credits = (data.credits or 0) + whole
	end)
	if ok then
		EconomyService.Sync(player)
	end
	return ok
end

function EconomyService.SpendCredits(player, amount)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount >= math.huge then
		return false
	end
	local whole = math.floor(amount)
	local spent = false
	DataService.Update(player, function(data)
		if (data.credits or 0) >= whole then
			data.credits -= whole
			spent = true
		end
	end)
	if spent then
		EconomyService.Sync(player)
	end
	return spent
end

function EconomyService.AddReputation(player, amount)
	if type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount >= math.huge then
		return false
	end
	local whole = math.floor(amount)
	if whole <= 0 then return false end
	local ok = DataService.Update(player, function(data)
		data.reputation = (data.reputation or 0) + whole
	end)
	if ok then
		EconomyService.Sync(player)
	end
	return ok
end

function EconomyService.UnlockItem(player, itemId)
	if type(itemId) ~= "string" or not ShopConfig.Get(itemId) then
		return false
	end
	local unlocked = false
	DataService.Update(player, function(data)
		if not hasItem(data, itemId) then
			table.insert(data.unlockedItems, itemId)
			unlocked = true
		end
	end)
	if unlocked then
		EconomyService.Sync(player)
	end
	return unlocked
end

local function onRequestPurchase(player, itemId)
	local now = os.clock()
	if now - (lastPurchaseAt[player] or 0) < PURCHASE_DEBOUNCE then
		return
	end
	lastPurchaseAt[player] = now

	if type(itemId) ~= "string" then return end

	local data = DataService.Get(player)
	if not data then return end

	local item = ShopConfig.Get(itemId)
	if not item then
		EconomyService.Sync(player, { ok = false, itemId = itemId, message = "Unknown item." })
		return
	end

	if not nearShopTerminal(player.Character) then
		EconomyService.Sync(player, { ok = false, itemId = itemId, message = "Move closer to a Market or Armoury terminal." })
		return
	end

	if hasItem(data, itemId) then
		EconomyService.Sync(player, { ok = false, itemId = itemId, message = "Already owned." })
		return
	end

	local repRequired = item.repRequired or 0
	if (data.reputation or 0) < repRequired then
		local tier = GameConfig.GetReputationTier(repRequired)
		EconomyService.Sync(player, {
			ok = false,
			itemId = itemId,
			message = string.format("Requires %s tier (%d Rep).", tier.name, repRequired),
		})
		return
	end

	if (data.credits or 0) < item.price then
		EconomyService.Sync(player, { ok = false, itemId = itemId, message = "Insufficient credits." })
		return
	end

	local purchased = false
	DataService.Update(player, function(d)
		if not hasItem(d, itemId)
			and (d.reputation or 0) >= repRequired
			and (d.credits or 0) >= item.price then
			d.credits -= item.price
			table.insert(d.unlockedItems, itemId)
			purchased = true
		end
	end)

	if purchased then
		EconomyService.Sync(player, {
			ok = true,
			itemId = itemId,
			message = "Purchased " .. item.name .. ".",
		})
	else
		EconomyService.Sync(player, { ok = false, itemId = itemId, message = "Purchase could not be completed." })
	end
end

local function onRequestEquip(player, itemId)
	local now = os.clock()
	if now - (lastEquipAt[player] or 0) < EQUIP_DEBOUNCE then
		return
	end
	lastEquipAt[player] = now

	if type(itemId) ~= "string" then return end

	local data = DataService.Get(player)
	if not data or not data.loadout then return end

	local item = ShopConfig.Get(itemId)
	if not item then return end

	if not nearShopTerminal(player.Character) then
		EconomyService.Sync(player, { ok = false, itemId = itemId, message = "Move closer to a Market or Armoury terminal." })
		return
	end

	if not hasItem(data, itemId) then
		EconomyService.Sync(player, { ok = false, itemId = itemId, message = "Item is locked." })
		return
	end

	if item.slot == "primary" then
		CombatService.ApplyEquipLoadout(player, itemId, data.loadout.secondary, 1)
	elseif item.slot == "secondary" then
		CombatService.ApplyEquipLoadout(player, data.loadout.primary, itemId, 2)
	elseif item.slot == "gadget" then
		DataService.Update(player, function(d)
			d.loadout.gadget = itemId
		end)
	elseif item.slot == "skin" then
		DataService.Update(player, function(d)
			d.loadout.skin = itemId
		end)
		CharacterService.ApplySkin(player, itemId)
	else
		return
	end

	EconomyService.Sync(player, {
		ok = true,
		itemId = itemId,
		message = "Equipped " .. item.name .. ".",
	})
end

function EconomyService.Init()
	RequestPurchase = Net.CreateEvent("RequestPurchase")
	RequestEquip = Net.CreateEvent("RequestEquip")
	EconomySync = Net.CreateEvent("EconomySync")

	RequestPurchase.OnServerEvent:Connect(onRequestPurchase)
	RequestEquip.OnServerEvent:Connect(onRequestEquip)

	Players.PlayerRemoving:Connect(function(player)
		lastPurchaseAt[player] = nil
		lastEquipAt[player] = nil
	end)

	print("[EconomyService] initialised")
end

return EconomyService
