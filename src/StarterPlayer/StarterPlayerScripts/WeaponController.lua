-- Client-side weapon controller. Recoil is a placeholder, not a real curve.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
local FireRemote = if Remotes then Remotes:FindFirstChild("FireWeapon") else nil

local WEAPON = "carbine"
local state = { rounds = 30, reloading = false }

local function startReload()
state.reloading = true
task.wait(2.0)
state.rounds = 30
state.reloading = false
end

-- Placeholder: one-frame camera kick, no recovery spring.
-- Replace with a lerp or spring pulling the camera back over ~150ms.
local function applyRecoil(camera, magnitude)
local base = camera.CFrame
camera.CFrame = base * CFrame.new(0, magnitude, 0)
end

local function fire()
if state.reloading then return end
if state.rounds <= 0 then
startReload()
return
end
if not FireRemote then
warn("FireWeapon remote missing - cannot fire")
return
end

local camera = workspace.CurrentCamera
local origin = camera.CFrame.Position
local direction = camera.CFrame.LookVector

local ok = FireRemote:InvokeServer(WEAPON, origin, direction)
if not ok then return end

state.rounds -= 1
applyRecoil(camera, 0.06)

-- Hitmarker and SFX hooks go here.
end

UserInputService.InputBegan:Connect(function(input, processed)
if processed then return end
if input.KeyCode == Enum.KeyCode.ButtonR2 or input.UserInputType == Enum.UserInputType.MouseButton1 then
task.spawn(fire)
end
end)
