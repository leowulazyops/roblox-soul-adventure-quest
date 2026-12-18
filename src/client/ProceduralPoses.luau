--!strict
-- Draws procedural motion (rolls, backsteps, attack swings) for EVERY character,
-- not just ours. A joint Transform written on one client only shows on that client,
-- so each client animates everyone: our own actions start instantly (from the
-- controllers), and other players' start from the Action attributes the server sets.
--
-- It works by multiplying offsets into joint Transforms every frame, on top of
-- whatever the Animator is playing. This works for both the new R15
-- AnimationConstraint joints and older Motor6D joints (writing C0 would error on
-- AnimationConstraint).
--
-- Actions with a real AnimationId in CombatConfig are skipped here: a real
-- animation played by the owning client already replicates to everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AttackMotion = require(ReplicatedStorage.Shared.AttackMotion)
local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)
local DodgeMotion = require(ReplicatedStorage.Shared.DodgeMotion)

local ProceduralPoses = {}

type PoseFn = (t: number) -> { [string]: CFrame }

type ActivePose = {
	pose: PoseFn,
	duration: number,
	startedAt: number, -- os.clock() time the action started (pushed back by pauses)
	joints: { [string]: any }, -- joint name -> AnimationConstraint or Motor6D (both have Transform)
	animator: Animator?,
}

local active: { [Model]: ActivePose } = {}

-- What to draw for an action, and for how long. Returns nil if it isn't procedural.
local function poseFor(action: string): (PoseFn?, number)
	if action == "Roll" or action == "Backstep" then
		if action == "Roll" and CombatConfig.Dodge.AnimationId ~= "" then
			return nil, 0
		end
		local spec = DodgeMotion.spec(action)
		return function(t)
			return { Root = DodgeMotion.rootOffsetAt(action, t) }
		end, spec.Startup + spec.Duration
	end

	local index = tonumber(string.match(action, "^Attack(%d+)$"))
	if index and AttackMotion.spec(index) then
		local spec = AttackMotion.spec(index)
		if spec.AnimationId ~= "" then
			return nil, 0
		end
		return function(t)
			return AttackMotion.jointOffsetsAt(index, t)
		end, AttackMotion.totalTime(spec)
	end
	return nil, 0
end

local function findJoint(character: Model, name: string): Instance?
	local joint = character:FindFirstChild(name, true)
	if joint and (joint:IsA("AnimationConstraint") or joint:IsA("Motor6D")) then
		return joint
	end
	return nil
end

-- Start drawing `action` on `character`. `elapsed` is how long ago it started.
-- Replaces whatever was being drawn on that character.
function ProceduralPoses.play(character: Model, action: string, elapsed: number?)
	local pose, duration = poseFor(action)
	if not pose then
		active[character] = nil
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	active[character] = {
		pose = pose,
		duration = duration,
		startedAt = os.clock() - (elapsed or 0),
		joints = {},
		animator = humanoid and humanoid:FindFirstChildOfClass("Animator"),
	}
end

function ProceduralPoses.stop(character: Model)
	active[character] = nil
end

-- Freeze the current pose for `seconds` (used for hitstop).
function ProceduralPoses.pause(character: Model, seconds: number)
	local entry = active[character]
	if entry then
		entry.startedAt += seconds
	end
end

local function watchCharacter(player: Player, character: Model)
	if player == Players.LocalPlayer then
		return -- our own actions are started locally, without waiting for the server
	end
	character:GetAttributeChangedSignal(CombatState.ACTION_STARTED_AT):Connect(function()
		local action = character:GetAttribute(CombatState.ACTION)
		local startedAt = character:GetAttribute(CombatState.ACTION_STARTED_AT)
		if typeof(action) == "string" and typeof(startedAt) == "number" then
			ProceduralPoses.play(character, action, workspace:GetServerTimeNow() - startedAt)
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

function ProceduralPoses.start()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end

	-- PreSimulation runs after the Animator writes Transform, so we layer on top of it.
	RunService.PreSimulation:Connect(function()
		for character, entry in active do
			local t = os.clock() - entry.startedAt
			if t >= entry.duration or not character.Parent then
				active[character] = nil
			elseif not (entry.animator and entry.animator.EvaluationThrottled) then
				for jointName, offset in entry.pose(math.max(t, 0)) do
					local joint = entry.joints[jointName]
					if joint == nil or joint.Parent == nil then
						joint = findJoint(character, jointName)
						entry.joints[jointName] = joint
					end
					if joint then
						joint.Transform = offset * joint.Transform
					end
				end
			end
		end
	end)
end

return ProceduralPoses
