--[==[
	Net
	Single registry for all client-server communication. The server creates every
	remote at startup inside ReplicatedStorage.Remotes; this module is the only way
	code on either side touches them. That means every message channel in the game
	is visible in one place -- essential for validating traffic and preventing
	stray, unaccounted-for remotes later.
]==]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = {}

local remotesFolder = ReplicatedStorage:WaitForChild("Remotes", 10)

-- Server-only: create a RemoteEvent if it does not already exist (idempotent).
function Net.CreateEvent(name)
	assert(RunService:IsServer(), "Net.CreateEvent can only be called on the server")
	local existing = remotesFolder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = remotesFolder
	return event
end

-- Get an existing RemoteEvent by name. Waits briefly on the client in case
-- replication has not caught up yet, but never blocks forever.
function Net.GetEvent(name)
	local event = remotesFolder:FindFirstChild(name)
	if event and event:IsA("RemoteEvent") then
		return event
	end
	if RunService:IsClient() then
		event = remotesFolder:WaitForChild(name, 10)
		if event and event:IsA("RemoteEvent") then
			return event
		end
	end
	return nil
end

return Net