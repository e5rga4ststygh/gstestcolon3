--!strict
-- Active ragdoll movement controller (client, per-character).
-- The character lives in Roblox's Physics humanoid state: movement is applied
-- as real forces, balance is a springy AlignOrientation that can be broken,
-- limbs flail on hard landings and knockbacks, and the rig gets up on its own.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local activeRagdollFolder = ReplicatedStorage:WaitForChild("ActiveRagdoll")
local Config = require(activeRagdollFolder:WaitForChild("Config"))
local Ragdollizer = require(activeRagdollFolder:WaitForChild("Ragdollizer"))

local character = script.Parent
local humanoid = character:WaitForChild("Humanoid") :: Humanoid
local rootPart = character:WaitForChild("HumanoidRootPart") :: BasePart
local camera = workspace.CurrentCamera

local rig = Ragdollizer.new(character)

local remotesFolder = ReplicatedStorage:WaitForChild("ActiveRagdollRemotes", 10)
local ragdollRemote = remotesFolder and remotesFolder:WaitForChild("Ragdoll", 5)
local impulseRemote = remotesFolder and remotesFolder:WaitForChild("Impulse", 5)

if not (ragdollRemote and impulseRemote) then
	warn("[ActiveRagdoll] server remotes missing - knockback/ragdoll API disabled. Is ActiveRagdollServer running in ServerScriptService?")
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.FilterDescendantsInstances = { character }

local state = "Active"
local grounded = false
local lastGrounded = true
local peakFallSpeed = 0
local lastJumpTime = 0
local clock = 0

-- Force actuators -----------------------------------------------------------

local forceAttachment = Instance.new("Attachment")
forceAttachment.Name = "ActiveRagdollAttachment"
forceAttachment.Parent = rootPart

local moveForce = Instance.new("VectorForce")
moveForce.Name = "ActiveRagdollMoveForce"
moveForce.Attachment0 = forceAttachment
moveForce.RelativeTo = Enum.ActuatorRelativeTo.World
moveForce.ApplyAtCenterOfMass = true
moveForce.Force = Vector3.zero
moveForce.Parent = rootPart

local balance = Instance.new("AlignOrientation")
balance.Name = "ActiveRagdollBalance"
balance.Mode = Enum.OrientationAlignmentMode.OneAttachment
balance.Attachment0 = forceAttachment
balance.RigidityEnabled = false
balance.MaxTorque = Config.Balance.MaxTorque
balance.MaxAngularVelocity = math.huge
balance.Responsiveness = Config.Balance.Responsiveness
balance.Parent = rootPart

-- Helpers -------------------------------------------------------------------

local function getGrounded(): boolean
	local result = workspace:Raycast(rootPart.Position, Vector3.new(0, -Config.Movement.GroundRayLength, 0), rayParams)
	return result ~= nil
end

local function getCameraYaw(): number
	local look = camera.CFrame.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function getSprinting(): boolean
	return UserInputService:IsKeyDown(Config.Movement.SprintKey)
end

-- State transitions ---------------------------------------------------------

local function enterRagdoll()
	if state == "Dead" then
		return
	end
	state = "Ragdolled"
	moveForce.Force = Vector3.zero
	balance.Enabled = false
	rig:setRagdoll(true)
end

local function getUp()
	if state ~= "Ragdolled" or humanoid.Health <= 0 then
		return
	end
	state = "GettingUp"
	rig:setRagdoll(false)
	balance.Enabled = true

	local start = os.clock()
	while os.clock() - start < Config.Balance.RecoveryTime do
		local alpha = (os.clock() - start) / Config.Balance.RecoveryTime
		balance.MaxTorque = Config.Balance.MaxTorque * alpha
		balance.Responsiveness = Config.Balance.Responsiveness * alpha
		task.wait()
	end

	balance.MaxTorque = Config.Balance.MaxTorque
	balance.Responsiveness = Config.Balance.Responsiveness

	if state == "GettingUp" then
		humanoid.PlatformStand = true
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		state = "Active"
	end
end

local function tryGetUpAfter(duration: number)
	task.delay(Config.Ragdoll.AutoGetUpDelay + duration, function()
		if state == "Ragdolled" and humanoid.Health > 0 then
			getUp()
		end
	end)
end

local function applyImpulse(impulse: Vector3, stunTime: number)
	local clamped = impulse.Magnitude > Config.Ragdoll.MaxAcceptedImpulse
		and impulse.Unit * Config.Ragdoll.MaxAcceptedImpulse
		or impulse

	if state == "Ragdolled" or state == "Dead" then
		rootPart:ApplyImpulse(clamped)
		return
	end

	rootPart:ApplyImpulse(clamped)
	rig:stunMotors(stunTime)
	rig:flail(clamped.Magnitude / 120)

	if clamped.Magnitude >= Config.Ragdoll.KnockbackRagdollImpulse then
		enterRagdoll()
		tryGetUpAfter(Config.Ragdoll.KnockbackRagdollTime)
	end
end

-- Input / events ------------------------------------------------------------

UserInputService.JumpRequest:Connect(function()
	if state ~= "Active" or not grounded then
		return
	end
	if os.clock() - lastJumpTime < Config.Movement.JumpCooldown then
		return
	end
	lastJumpTime = os.clock()
	rootPart:ApplyImpulse(Vector3.new(0, rootPart.AssemblyMass * Config.Movement.JumpSpeed, 0))
end)

if ragdollRemote then
	(ragdollRemote :: RemoteEvent).OnClientEvent:Connect(function(duration: number?)
		enterRagdoll()
		if duration then
			tryGetUpAfter(duration)
		end
	end)
end

if impulseRemote then
	(impulseRemote :: RemoteEvent).OnClientEvent:Connect(function(impulse: Vector3, stunTime: number?)
		applyImpulse(impulse, stunTime or 0)
	end)
end

humanoid.Died:Connect(function()
	enterRagdoll()
	state = "Dead"
end)

humanoid.StateChanged:Connect(function(_, new)
	if new == Enum.HumanoidStateType.Physics or new == Enum.HumanoidStateType.Seated then
		return
	end
	if state == "Active" then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
end)

-- Main loop -----------------------------------------------------------------

RunService.Heartbeat:Connect(function(dt: number)
	clock += dt
	camera = workspace.CurrentCamera
	grounded = getGrounded()

	if state == "Active" then
		local velocity = rootPart.AssemblyLinearVelocity
		local horizontalVel = Vector3.new(velocity.X, 0, velocity.Z)

		-- Hard landing: limbs go limp and flail, extreme landings break balance.
		if grounded and not lastGrounded then
			if peakFallSpeed > Config.Movement.HardLandingSpeed * 1.6 then
				rig:stunMotors(Config.Ragdoll.MotorStunTime)
				rig:flail(peakFallSpeed / 8)
				enterRagdoll()
				tryGetUpAfter(0)
			elseif peakFallSpeed > Config.Movement.HardLandingSpeed then
				rig:stunMotors(Config.Ragdoll.MotorStunTime)
				rig:flail(peakFallSpeed / 8)
			end
			peakFallSpeed = 0
		elseif not grounded then
			peakFallSpeed = math.max(peakFallSpeed, -velocity.Y)
		end
		lastGrounded = grounded

		-- Camera-relative movement force with simple velocity matching.
		local moveDir = humanoid.MoveDirection
		local targetSpeed = getSprinting() and Config.Movement.SprintSpeed or Config.Movement.MaxSpeed
		local targetVel = moveDir * targetSpeed
		local control = grounded and 1 or Config.Movement.AirControl
		local force = (targetVel - horizontalVel) * rootPart.AssemblyMass * Config.Movement.Acceleration * control
		moveForce.Force = Vector3.new(force.X, 0, force.Z)

		-- Springy balance: upright at camera yaw, leaning into motion, wobbling.
		local yaw = getCameraYaw()
		local speed = horizontalVel.Magnitude
		local forward = Vector3.new(math.sin(yaw), 0, math.cos(yaw))
		local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
		local forwardSpeed = horizontalVel:Dot(forward)
		local sideSpeed = horizontalVel:Dot(right)

		local wobbleX = math.sin(clock * Config.Balance.WobbleSpeed) * Config.Balance.WobbleAmplitude * (0.3 + speed / Config.Movement.MaxSpeed)
		local wobbleZ = math.cos(clock * Config.Balance.WobbleSpeed * 1.3) * Config.Balance.WobbleAmplitude * (0.3 + speed / Config.Movement.MaxSpeed)
		local pitch = math.clamp(-forwardSpeed * Config.Balance.ForwardLean, -0.3, 0.3)
		local roll = math.clamp(-sideSpeed * Config.Balance.SideLean, -0.25, 0.25)

		balance.CFrame = CFrame.fromEulerAnglesYXZ(pitch + wobbleX, yaw, roll + wobbleZ)
	else
		moveForce.Force = Vector3.zero
	end
end)
