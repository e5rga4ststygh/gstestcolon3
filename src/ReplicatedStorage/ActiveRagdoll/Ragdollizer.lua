--!strict
-- Converts a standard R6 character into a ragdoll-capable rig.
-- Creates one BallSocketConstraint + NoCollisionConstraint per joint, all
-- disabled by default. Toggling ragdoll swaps Motor6Ds for sockets.

local JOINTS = {
	{
		name = "RootJoint",
		part0 = "HumanoidRootPart",
		part1 = "Torso",
		a0 = Vector3.zero,
		a1 = Vector3.zero,
		upper = 30,
		twist = 30,
	},
	{
		name = "Neck",
		part0 = "Torso",
		part1 = "Head",
		a0 = Vector3.new(0, 1, 0),
		a1 = Vector3.new(0, -0.5, 0),
		upper = 45,
		twist = 60,
	},
	{
		name = "Right Shoulder",
		part0 = "Torso",
		part1 = "Right Arm",
		a0 = Vector3.new(1, 0.5, 0),
		a1 = Vector3.new(-0.5, 0.5, 0),
		upper = 90,
		twist = 45,
	},
	{
		name = "Left Shoulder",
		part0 = "Torso",
		part1 = "Left Arm",
		a0 = Vector3.new(-1, 0.5, 0),
		a1 = Vector3.new(0.5, 0.5, 0),
		upper = 90,
		twist = 45,
	},
	{
		name = "Right Hip",
		part0 = "Torso",
		part1 = "Right Leg",
		a0 = Vector3.new(1, -1, 0),
		a1 = Vector3.new(0, 1, 0),
		upper = 80,
		twist = 30,
	},
	{
		name = "Left Hip",
		part0 = "Torso",
		part1 = "Left Leg",
		a0 = Vector3.new(-1, -1, 0),
		a1 = Vector3.new(0, 1, 0),
		upper = 80,
		twist = 30,
	},
}

local LIMB_NAMES = { "Head", "Torso", "Right Arm", "Left Arm", "Right Leg", "Left Leg" }

local Ragdollizer = {}
Ragdollizer.__index = Ragdollizer

export type Ragdollizer = typeof(setmetatable(
	{} :: {
		character: Model,
		humanoid: Humanoid,
		ragdolled: boolean,
		stunned: boolean,
		sockets: { BallSocketConstraint },
		motors: { Motor6D },
		jointsFolder: Folder,
	},
	Ragdollizer
))

function Ragdollizer.new(character: Model): Ragdollizer
	assert(character:FindFirstChild("Torso"), "Ragdollizer only supports R6 rigs")
	assert(character:FindFirstChild("HumanoidRootPart"), "Ragdollizer only supports R6 rigs")

	local self = setmetatable({}, Ragdollizer)

	self.character = character
	self.humanoid = character:WaitForChild("Humanoid") :: Humanoid
	self.ragdolled = false
	self.stunned = false
	self.sockets = {}
	self.motors = {}

	self.jointsFolder = Instance.new("Folder")
	self.jointsFolder.Name = "ActiveRagdollJoints"
	self.jointsFolder.Parent = character

	for _, def in ipairs(JOINTS) do
		local part0 = character:WaitForChild(def.part0) :: BasePart
		local part1 = character:WaitForChild(def.part1) :: BasePart

		local a0 = Instance.new("Attachment")
		a0.Name = def.name .. "_RagdollA0"
		a0.Position = def.a0
		a0.Parent = part0

		local a1 = Instance.new("Attachment")
		a1.Name = def.name .. "_RagdollA1"
		a1.Position = def.a1
		a1.Parent = part1

		local socket = Instance.new("BallSocketConstraint")
		socket.Name = def.name .. "_Socket"
		socket.Attachment0 = a0
		socket.Attachment1 = a1
		socket.LimitsEnabled = true
		socket.UpperAngle = def.upper
		socket.TwistLimitsEnabled = true
		socket.TwistLowerAngle = -def.twist
		socket.TwistUpperAngle = def.twist
		socket.MaxFrictionTorque = 0
		socket.Enabled = false
		socket.Parent = self.jointsFolder

		local noCollide = Instance.new("NoCollisionConstraint")
		noCollide.Part0 = part0
		noCollide.Part1 = part1
		noCollide.Parent = self.jointsFolder

		table.insert(self.sockets, socket)

		local motor = part0:FindFirstChild(def.name) or part1:FindFirstChild(def.name)
		if motor and motor:IsA("Motor6D") then
			table.insert(self.motors, motor)
		end
	end

	return self
end

function Ragdollizer:setRagdoll(on: boolean)
	if self.ragdolled == on then
		return
	end
	self.ragdolled = on

	for _, socket in ipairs(self.sockets) do
		socket.Enabled = on
	end
	for _, motor in ipairs(self.motors) do
		motor.Enabled = not on
	end

	local humanoid = self.humanoid
	for _, name in ipairs(LIMB_NAMES) do
		local part = self.character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			if on then
				part.CanCollide = true
			elseif name ~= "Head" and name ~= "Torso" then
				part.CanCollide = false
			end
		end
	end

	if on then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		humanoid.PlatformStand = true
	else
		for _, motor in ipairs(self.motors) do
			motor.Enabled = true
		end
		humanoid.PlatformStand = false
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

function Ragdollizer:stunMotors(duration: number)
	if self.ragdolled or self.stunned then
		return
	end
	self.stunned = true

	for _, motor in ipairs(self.motors) do
		motor.Enabled = false
	end

	task.delay(duration, function()
		self.stunned = false
		if not self.ragdolled then
			for _, motor in ipairs(self.motors) do
				motor.Enabled = true
			end
		end
	end)
end

function Ragdollizer:flail(strength: number)
	local limbs = {}
	for _, name in ipairs(LIMB_NAMES) do
		local part = self.character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			table.insert(limbs, part)
		end
	end

	for _, limb in ipairs(limbs) do
		local dir = Vector3.new(math.random() - 0.5, math.random() * 0.6, math.random() - 0.5)
		limb:ApplyImpulse(dir.Unit * limb.AssemblyMass * strength)
	end
end

function Ragdollizer:destroy()
	if self.jointsFolder then
		self.jointsFolder:Destroy()
	end
	for _, motor in ipairs(self.motors) do
		motor.Enabled = true
	end
end

return Ragdollizer
