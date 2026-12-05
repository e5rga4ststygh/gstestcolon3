--!strict
-- Shared tuning for the active ragdoll system. Tweak everything here.

local Config = {}

Config.Movement = {
	MaxSpeed = 18,
	SprintSpeed = 27,
	SprintKey = Enum.KeyCode.LeftShift,
	Acceleration = 9,
	AirControl = 0.3,
	JumpSpeed = 52,
	JumpCooldown = 0.15,
	GroundRayLength = 3.6,
	HardLandingSpeed = 70,
}

Config.Balance = {
	MaxTorque = 60000,
	Responsiveness = 25,
	WobbleAmplitude = 0.045,
	WobbleSpeed = 1.7,
	ForwardLean = 0.09,
	SideLean = 0.05,
	RecoveryTime = 0.55,
}

Config.Ragdoll = {
	GetUpTime = 0.4,
	MotorStunTime = 0.35,
	AutoGetUpDelay = 0.45,
	KnockbackRagdollImpulse = 900,
	KnockbackRagdollTime = 1.4,
	MaxAcceptedImpulse = 5000,
}

Config.Collision = {
	RagdolledLimbsCollide = true,
}

return Config
