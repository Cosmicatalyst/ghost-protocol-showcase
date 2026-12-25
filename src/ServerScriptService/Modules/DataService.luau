--[==[
	DataService (server only)
	Owns every player's persistent data. Responsibilities:
	  - Load from DataStoreService on join, with retries against transient errors.
	  - Merge saved data onto the DataTemplate so new fields get default values.
	  - Save on leave, on explicit awaitable SavePlayer calls (e.g. before
	    ReserveServerAsync Mission Place teleports), and on server shutdown.
	  - All mutations go through DataService:Update so we can add validation,
	    logging and anti-cheat checks in one place later.
	In Studio, DataStores are unavailable unless API access is on, so we
	transparently fall back to session-only data for testing.
]==]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local DataTemplate = require(Shared:WaitForChild("DataTemplate"))
local Net = require(Shared:WaitForChild("Net"))

local DataService = {}

local dataStore = nil
local sessionData = {} -- [player] = current data table
local dataLoadedFor = {} -- [player] = true once initial load finished
local savingPlayers = {} -- [player] = true while UpdateAsync is in flight
local saveWaiters = {} -- [player] = { thread, ... }

pcall(function()
	dataStore = DataStoreService:GetDataStore(GameConfig.DATASTORE_NAME)
end)

local function getKey(player)
	-- "u_<userId>" leaves room for other key prefixes (guilds, crews) later
	return "u_" .. player.UserId
end

-- Retry a DataStore call a few times; Roblox DataStores occasionally fail transiently.
local function withRetries(attempts, operation)
	local lastError
	for attempt = 1, attempts do
		local ok, result = pcall(operation)
		if ok then
			return true, result
		end
		lastError = result
		task.wait(attempt) -- growing backoff: 1s, 2s, 3s...
	end
	warn("[DataService] operation failed after " .. attempts .. " attempts: " .. tostring(lastError))
	return false, lastError
end

function DataService.IsLoaded(player)
	return dataLoadedFor[player] == true
end

-- Returns the live data table for a player, or nil if not loaded yet.
-- Mutations must go through DataService:Update so they can be audited.
function DataService.Get(player)
	return sessionData[player]
end

-- Apply a change to a player's data. The mutator receives the data table.
-- Returns true on success, false if the player's data is not loaded.
function DataService.Update(player, mutator)
	local data = sessionData[player]
	if not data then
		warn("[DataService] Update called for " .. player.Name .. " before data loaded")
		return false
	end
	local ok, err = pcall(mutator, data)
	if not ok then
		error("[DataService] mutator errored: " .. tostring(err))
	end
	return true
end

function DataService.LoadPlayer(player)
	local data

	if dataStore then
		local ok, saved = withRetries(GameConfig.DATA_RETRY_ATTEMPTS, function()
			return dataStore:GetAsync(getKey(player))
		end)
		if ok then
			data = DataTemplate.MergeWithDefaults(saved)
		end
	end

	-- No DataStore or load failed: play with fresh defaults (session only).
	-- A failed load never kicks the player mid-session in this phase; we can
	-- tighten this to reject the join once the game is live.
	if not data then
		data = DataTemplate.Default()
	end

	sessionData[player] = data
	dataLoadedFor[player] = true

	-- Tell the client their data is ready. The client uses it for UI; the
	-- server table remains the single source of truth.
	local event = Net.GetEvent("DataLoaded")
	if event then
		event:FireClient(player, data)
	end

	print("[DataService] loaded data for " .. player.Name)
	return data
end

-- Clean, serialized, awaitable save for a single player.
-- Safe to yield on before TeleportService:ReserveServerAsync / TeleportAsync.
function DataService.SavePlayer(player)
	if not player then
		return false, "Invalid player"
	end

	-- Queue behind any in-flight save so concurrent calls (e.g. teleport + PlayerRemoving)
	-- never race or drop recent mutations.
	if savingPlayers[player] then
		local waiters = saveWaiters[player]
		if not waiters then
			waiters = {}
			saveWaiters[player] = waiters
		end
		table.insert(waiters, coroutine.running())
		coroutine.yield()
	end

	local data = sessionData[player]
	if not data then
		return false, "No session data"
	end
	if not dataStore then
		return false, "DataStore unavailable"
	end

	savingPlayers[player] = true

	local ok, result = withRetries(GameConfig.DATA_RETRY_ATTEMPTS, function()
		return dataStore:UpdateAsync(getKey(player), function(_old)
			-- Write our latest current state; the old value is irrelevant except
			-- for conflict detection, which we will add with session locking later.
			return sessionData[player] or data
		end)
	end)

	savingPlayers[player] = nil
	local waiters = saveWaiters[player]
	if waiters and #waiters > 0 then
		local nextThread = table.remove(waiters, 1)
		if #waiters == 0 then
			saveWaiters[player] = nil
		end
		task.spawn(nextThread)
	else
		saveWaiters[player] = nil
	end

	return ok, result
end

function DataService.UnloadPlayer(player)
	DataService.SavePlayer(player)
	sessionData[player] = nil
	dataLoadedFor[player] = nil
	saveWaiters[player] = nil
end

-- Save everyone in parallel and wait until all saves settle; used on server shutdown.
function DataService.SaveAll()
	local playersToSave = {}
	for _, player in ipairs(Players:GetPlayers()) do
		if sessionData[player] then
			table.insert(playersToSave, player)
		end
	end

	local remaining = #playersToSave
	if remaining == 0 then return end

	local mainThread = coroutine.running()
	for _, player in ipairs(playersToSave) do
		task.spawn(function()
			DataService.SavePlayer(player)
			remaining -= 1
			if remaining <= 0 then
				task.spawn(mainThread)
			end
		end)
	end

	if remaining > 0 then
		coroutine.yield()
	end
end

return DataService
