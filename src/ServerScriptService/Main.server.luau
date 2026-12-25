--[==[
	Main (server bootstrap)
	The ONLY top-level server Script. It requires the server modules in order and
	connects the global lifecycle events (player join/leave, server shutdown).
	All gameplay logic lives in ServerScriptService.Modules -- keep this file small.
]==]

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Modules = ServerScriptService:WaitForChild("Modules")
local DataService = require(Modules:WaitForChild("DataService"))
local CombatService = require(Modules:WaitForChild("CombatService"))
local EconomyService = require(Modules:WaitForChild("EconomyService"))
local CharacterService = require(Modules:WaitForChild("CharacterService"))

-- System initialisation (order matters: combat & economy remotes must exist
-- before characters or clients try to use them)
CombatService.Init()
EconomyService.Init()
CharacterService.Init()

-- Player lifecycle --------------------------------------------------------

local function onPlayerAdded(player)
	DataService.LoadPlayer(player)
	EconomyService.Sync(player)
end

local function onPlayerRemoving(player)
	DataService.UnloadPlayer(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

-- Players already present if this script starts late (e.g. Studio playtest race)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

-- Server shutdown: persist everyone's progress before the server dies.
game:BindToClose(function()
	DataService.SaveAll()
end)

print("[Server] Main bootstrap complete")
