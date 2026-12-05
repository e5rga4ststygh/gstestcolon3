--!strict
-- Bootstrap: prepares every character for the active ragdoll system and
-- initializes the server API. Other systems should require RagdollService
-- (e.g. from weapons: RagdollService.ApplyImpulse(target, blastVector * mass)).

local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local serviceModule = ServerScriptService:FindFirstChild("RagdollService")
if not serviceModule then
	warn("[ActiveRagdoll] RagdollService ModuleScript not found in ServerScriptService - add it (see README). Character setup will still run.")
end

local ok, RagdollService = pcall(require, serviceModule)
if not ok then
	warn("[ActiveRagdoll] RagdollService failed to load: " .. tostring(RagdollService))
end

if ok then
	RagdollService.Init()
end

local function onCharacterAdded(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.AutoRotate = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end
end)

for _, player in ipairs(Players:GetPlayers()) do
	player.CharacterAdded:Connect(onCharacterAdded)
	if player.Character then
		onCharacterAdded(player.Character)
	end
end
