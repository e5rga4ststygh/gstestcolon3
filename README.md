# Active Ragdoll Movement System (Gunsaw-style)

A physics-driven movement system for a Roblox shooter fangame. The character is
a real ragdoll that keeps itself standing with its own "muscles": movement is
applied as forces, balance is a breakable spring, limbs flail on hard landings
and knockbacks, and the rig picks itself back up. Nothing is faked with canned
animations on a stiff humanoid.

## How it works

- **Humanoid in `Physics` state** — the default walk controller is disabled.
  A `VectorForce` matches the character's horizontal velocity to a
  camera-relative target speed, so running, stopping, and air control are all
  real physics.
- **Balance = `AlignOrientation` spring** — the root is torqued upright at the
  camera's yaw with a springy responsiveness. The character leans into
  acceleration, wobbles at speed, and can be knocked over.
- **Ragdoll rig (`Ragdollizer`)** — at spawn, one `BallSocketConstraint` +
  `NoCollisionConstraint` is built per R6 joint (root, neck, shoulders, hips),
  all disabled. Ragdolling swaps the `Motor6D`s for the sockets; getting up
  ramps balance torque back in over `RecoveryTime`.
- **Flailing** — hard landings and knockbacks temporarily disable the joint
  motors (`stunMotors`) and apply random impulses to limbs (`flail`), so the
  body reacts to impacts like an active ragdoll should.
- **Server API (`RagdollService`)** — knockbacks and forced ragdolls are
  validated server-side, then applied by the physics owner (the client for
  players, the server for NPCs).

## Files

| File | Instance | Location |
| --- | --- | --- |
| `src/ReplicatedStorage/ActiveRagdoll/Config.lua` | ModuleScript | `ReplicatedStorage/ActiveRagdoll` |
| `src/ReplicatedStorage/ActiveRagdoll/Ragdollizer.lua` | ModuleScript | `ReplicatedStorage/ActiveRagdoll` |
| `src/StarterPlayer/StarterCharacterScripts/ActiveRagdollController.client.lua` | LocalScript | `StarterPlayer/StarterCharacterScripts` |
| `src/ServerScriptService/RagdollService.lua` | ModuleScript | `ServerScriptService` |
| `src/ServerScriptService/ActiveRagdollServer.server.lua` | Script | `ServerScriptService` |

## Install

### Option A — Rojo (recommended)

```
rojo serve default.project.json
```

Then connect from the Rojo plugin in Studio.

### Option B — Manual

1. In Studio, set the avatar type to **R6**: Game Settings → Avatar → Body Type
   → R6. The rig converter only supports R6 right now.
2. Create the instances from the table above and paste each file's contents in.
3. Play test: WASD to move, Shift to sprint, Space to jump. Land hard off a
   tall ledge and the body flops, then gets up.

## Using it from gameplay code (server)

```lua
local RagdollService = require(game.ServerScriptService.RagdollService)

-- Full ragdoll for 1.4s, then auto get-up
RagdollService.Ragdoll(targetCharacter, 1.4)

-- Knockback from a gun hit (impulse, motor stun time)
RagdollService.ApplyImpulse(targetCharacter, hitDirection.Unit * 450, 0.3)

-- Explosions: bigger impulse crosses the ragdoll threshold automatically
RagdollService.ApplyImpulse(targetCharacter, blastDir * 1100, 0.5)
```

Impulses above `Config.Ragdoll.MaxAcceptedImpulse` are rejected server-side;
impulses above `KnockbackRagdollImpulse` trigger a full ragdoll on the client.

## Tuning

Everything lives in `Config.lua`:

- `Movement` — speed, sprint, acceleration, air control, jump, hard-landing
  threshold.
- `Balance` — spring torque/responsiveness, lean and wobble amounts, how fast
  the character recovers its footing.
- `Ragdoll` — get-up timing, motor stun duration, knockback thresholds.

If the character feels too stiff, lower `Balance.MaxTorque` or
`Responsiveness`. If it falls over while sprinting and never gets up, raise
`Balance.RecoveryTime` tolerance or lower `Movement.MaxSpeed`.

## Known limits / next steps

- **R6 only** — the `Ragdollizer` joint table would need R15 part names and
  offsets to support R15.
- **Weapon aiming** — the next layer is pointing the torso/arms at the camera
  pitch by adding an `AlignOrientation` target on the shoulder joints, which
  plugs straight into this system.
- **NPC movement** — `Ragdollizer` + forces already work server-side; a
  server variant of the controller is the natural follow-up.
