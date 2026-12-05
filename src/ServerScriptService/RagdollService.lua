--!strict
-- Server-side API for the active ragdoll system.
-- Require this from any server script to ragdoll or launch characters
-- (players are driven through remotes to the physics owner, NPCs directly).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local activeRagdollFolder = ReplicatedStorage:WaitForChild("ActiveRagdoll")
local Config = require(activeRagdollFolder:WaitForChild("Config"))
local Ragdollizer = require(activeRagdollFolder:WaitForChild("Ragdollizer"))

local RagdollService = {}

local remotes: { Ragdoll: RemoteEvent, Impulse: RemoteEvent }? = nil
local npcRigs: { [Model]: any } = {}

function RagdollService.Init()
	if remotes then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "ActiveRagdollRemotes"

	local ragdollEvent = Instance.new("RemoteEvent")
	ragdollEvent.Name = "Ragdoll"
	ragdollEvent.Parent = folder

	local impulseEvent = Instance.new("RemoteEvent")
	impulseEvent.Name = "Impulse"
	impulseEvent.Parent = folder

	folder.Parent = ReplicatedStorage
	remotes = { Ragdoll = ragdollEvent, Impulse = impulseEvent }
end

local function getRemotes()
	if not remotes then
		RagdollService.Init()
	end
	return remotes :: { Ragdoll: RemoteEvent, Impulse: RemoteEvent }
end

function RagdollService.Ragdoll(character: Model, duration: number?)
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		getRemotes().Ragdoll:FireClient(player, duration or Config.Ragdoll.KnockbackRagdollTime)
		return
	end

	local rig = npcRigs[character]
	if not rig then
		rig = Ragdollizer.new(character)
		npcRigs[character] = rig
	end
	rig:setRagdoll(true)
	if duration then
		task.delay(duration + Config.Ragdoll.AutoGetUpDelay, function()
			if npcRigs[character] == rig then
				rig:setRagdoll(false)
			end
		end)
	end
end

function RagdollService.ApplyImpulse(character: Model, impulse: Vector3, stunTime: number?)
	assert(impulse.Magnitude <= Config.Ragdoll.MaxAcceptedImpulse, "impulse exceeds server sanity cap")

	local player = Players:GetPlayerFromCharacter(character)
	if player then
		getRemotes().Impulse:FireClient(player, impulse, stunTime or Config.Ragdoll.MotorStunTime)
		return
	end

	local torso = character:FindFirstChild("Torso") or character.PrimaryPart
	if torso and torso:IsA("BasePart") then
		torso:ApplyImpulse(impulse)
		local rig = npcRigs[character]
		if rig then
			rig:stunMotors(stunTime or Config.Ragdoll.MotorStunTime)
		end
	end
end

return RagdollService
