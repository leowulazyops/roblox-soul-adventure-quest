--!strict
-- Draws the procedural tumble/backstep for EVERY rolling character, not just ours.
-- A joint Transform written on one client only shows on that client, so each client
-- animates everyone: our own roll starts instantly (from DodgeController), and other
-- players' rolls start from the attributes the server puts on their characters.
--
-- It works by multiplying an offset into the Root joint's Transform every frame,
-- on top of whatever the Animator is playing. This works for both the new R15
-- AnimationConstraint joints and older Motor6D joints (writing C0 would error on
-- AnimationConstraint).
--
-- When CombatConfig.Dodge.AnimationId is set, this module does nothing: a real
-- animation played by the owning client already replicates to everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)
local DodgeMotion = require(ReplicatedStorage.Shared.DodgeMotion)

local RollVisuals = {}

type ActiveDodge = {
	kind: DodgeMotion.Kind,
	startedAt: number, -- os.clock() time of the button press
	joint: any, -- the Root AnimationConstraint or Motor6D (both have Transform)
	animator: Animator?,
}

local active: { [Model]: ActiveDodge } = {}

local function usesProcedural(): boolean
	return CombatConfig.Dodge.AnimationId == ""
end

local function findRootJoint(character: Model): Instance?
	local joint = character:FindFirstChild("Root", true)
	if joint and (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) then
		return joint
	end
	return nil
end

-- Start drawing a dodge on `character`. `elapsed` is how long ago it started.
function RollVisuals.play(character: Model, kind: DodgeMotion.Kind, elapsed: number?)
	if not usesProcedural() then
		return
	end
	local joint = findRootJoint(character)
	if not joint then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	active[character] = {
		kind = kind,
		startedAt = os.clock() - (elapsed or 0),
		joint = joint,
		animator = humanoid and humanoid:FindFirstChildOfClass("Animator"),
	}
end

local function watchCharacter(player: Player, character: Model)
	if player == Players.LocalPlayer then
		return -- our own rolls are started locally, without waiting for the server
	end
	character:GetAttributeChangedSignal(CombatState.DODGE_STARTED_AT):Connect(function()
		local kind = character:GetAttribute(CombatState.DODGE_KIND)
		local startedAt = character:GetAttribute(CombatState.DODGE_STARTED_AT)
		if (kind == "Roll" or kind == "Backstep") and typeof(startedAt) == "number" then
			RollVisuals.play(character, kind, workspace:GetServerTimeNow() - startedAt)
		end
	end)
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		watchCharacter(player, character)
	end)
	if player.Character then
		watchCharacter(player, player.Character)
	end
end

function RollVisuals.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	-- PreSimulation runs after the Animator writes Transform, so we layer on top of it.
	RunService.PreSimulation:Connect(function()
		for character, dodge in active do
			local t = os.clock() - dodge.startedAt
			local spec = DodgeMotion.spec(dodge.kind)
			if t >= spec.Startup + spec.Duration or not character.Parent or not dodge.joint.Parent then
				active[character] = nil
			elseif not (dodge.animator and dodge.animator.EvaluationThrottled) then
				dodge.joint.Transform = DodgeMotion.rootOffsetAt(dodge.kind, t) * dodge.joint.Transform
			end
		end
	end)
end

return RollVisuals
