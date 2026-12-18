--!strict
-- Client side of the light attack: combo, movement, swing motion and hit feedback
-- for OUR character. The swing starts right away so it feels instant; the server
-- decides stamina, the combo step, the hitbox and damage.
--
-- Timeline of one swing (numbers in CombatConfig.Attack.Swings):
--   Startup   -> wind-up. Can't be cancelled.
--   Active    -> the strike; the server's hitbox is live. Can't be cancelled.
--   Recovery  -> follow-through. Press attack to chain the next swing, or roll to cancel.
-- After recovery, pressing within ComboWindow continues the combo; otherwise it resets.
-- Pressing during startup/active is remembered and chains when recovery begins.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AttackMotion = require(ReplicatedStorage.Shared.AttackMotion)
local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)
local ActionLock = require(script.Parent.ActionLock)
local HitFeedback = require(script.Parent.HitFeedback)
local ProceduralPoses = require(script.Parent.ProceduralPoses)

local Config = CombatConfig.Attack
local player = Players.LocalPlayer

local AttackController = {}

local attackRemote: RemoteEvent

-- Combo state
local lastIndex = 0 -- last swing played (0 = none)
local commitEndsAt = -math.huge -- when the last swing's active frames end
local recoveryEndsAt = -math.huge -- when the last swing's recovery ends
local queued = false -- attack pressed during startup/active

-- The swing in progress, if any
type Swing = {
	startedAt: number,
	spec: CombatConfig.AttackSwing,
	cleanup: () -> (),
	track: AnimationTrack?,
}
local swing: Swing? = nil

local animations: { [number]: Animation } = {}
for index, spec in Config.Swings do
	if spec.AnimationId ~= "" then
		local animation = Instance.new("Animation")
		animation.AnimationId = spec.AnimationId
		animations[index] = animation
	end
end

local function hasStamina(): boolean
	if Config.StaminaCost <= 0 then
		return true -- free attacks
	end
	local stamina: number = player:GetAttribute(CombatState.STAMINA) or 0
	return stamina > 0 and (not Config.RequireFullCost or stamina >= Config.StaminaCost)
end

local startSwing: (index: number) -> ()

function startSwing(index: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root then
		return
	end

	-- Chaining: end the previous swing quietly (finish first, so its cancel doesn't
	-- reset the combo), then start the next one.
	if swing then
		ActionLock.finish("Attack")
		swing.cleanup()
		swing = nil
	end

	local spec = AttackMotion.spec(index)
	local commit = AttackMotion.commitTime(spec)
	local total = AttackMotion.totalTime(spec)
	queued = false

	-- Face where the player is steering (relative to the camera), if anywhere.
	local moveDirection = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	if moveDirection.Magnitude > 0.1 then
		root.CFrame = CFrame.lookAlong(root.Position, moveDirection.Unit)
	end
	local forward = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	humanoid.AutoRotate = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)

	-- Holds the character in place, except for the small lunge during the active frames.
	local attachment = root:FindFirstChild("RootAttachment") :: Attachment
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.PlaneVelocity = Vector2.zero
	velocity.MaxForce = math.huge
	velocity.Parent = root

	local track: AnimationTrack? = nil
	local animation = animations[index]
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animation and animator then
		track = animator:LoadAnimation(animation)
		;(track :: AnimationTrack):Play(0.05)
	else
		ProceduralPoses.play(character, "Attack" .. index)
	end

	local connection: RBXScriptConnection
	local function releaseMovement()
		if velocity.Parent then
			velocity:Destroy()
		end
		if humanoid.Parent then
			humanoid.AutoRotate = true
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
	end
	local function cleanup()
		connection:Disconnect()
		releaseMovement()
		if humanoid.Parent then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
		if track then
			track:Stop(0.1)
		end
	end

	local thisSwing: Swing = { startedAt = os.clock(), spec = spec, cleanup = cleanup, track = track }
	swing = thisSwing
	lastIndex = index
	commitEndsAt = thisSwing.startedAt + commit
	recoveryEndsAt = thisSwing.startedAt + total

	-- A roll during recovery cancels the swing and resets the combo.
	ActionLock.begin("Attack", commit, function()
		cleanup()
		ProceduralPoses.stop(character)
		swing = nil
		lastIndex = 0
		recoveryEndsAt = -math.huge
		queued = false
	end)
	attackRemote:FireServer()

	connection = RunService.PreSimulation:Connect(function()
		local t = os.clock() - thisSwing.startedAt
		if t >= commit and queued then
			startSwing(AttackMotion.nextIndex(index)) -- buffered press: chain now
			return
		end
		if t >= total or not humanoid.Parent then
			cleanup()
			swing = nil
			ActionLock.finish("Attack")
			return
		end
		if t >= commit and not Config.RootDuringRecovery then
			releaseMovement()
			return
		end
		if velocity.Parent then
			velocity.PlaneVelocity = Vector2.new(forward.X, forward.Z) * AttackMotion.lungeSpeedAt(spec, t)
		end
	end)
end

local function onAttackPressed()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	if not ActionLock.isFree() then
		-- Mid-swing (startup/active): remember the press. Mid-dodge: ignore it.
		-- The final swing can't be chained out of, so its presses aren't remembered.
		if swing and lastIndex < AttackMotion.count() then
			queued = true
		end
		return
	end
	if humanoid.FloorMaterial == Enum.Material.Air or not hasStamina() then
		return
	end
	-- After the final swing's hit, wait out ComboEndDelay.
	local finishedCombo = lastIndex == AttackMotion.count() and ActionLock.lastStarted() == "Attack"
	if finishedCombo and os.clock() < commitEndsAt + Config.ComboEndDelay then
		return
	end

	local continuesCombo = lastIndex > 0
		and ActionLock.lastStarted() == "Attack" -- a dodge in between resets the combo (same as the server)
		and os.clock() <= recoveryEndsAt + Config.ComboWindow
	startSwing(if continuesCombo then AttackMotion.nextIndex(lastIndex) else 1)
end

-- Hitstop: freeze the swing briefly when it lands, then show the hit feedback.
local function onHit(position: Vector3)
	local current = swing
	local character = player.Character
	if current and character then
		local hitstop = Config.HitFeedback.HitstopTime
		current.startedAt += hitstop
		commitEndsAt += hitstop
		recoveryEndsAt += hitstop
		ActionLock.extend(hitstop)
		ProceduralPoses.pause(character, hitstop)
		local track = current.track
		if track then
			track:AdjustSpeed(0)
			task.delay(hitstop, function()
				track:AdjustSpeed(1)
			end)
		end
	end
	HitFeedback.play(position)
end

function AttackController.start(attackAction: InputAction)
	local remotes = ReplicatedStorage:WaitForChild(CombatState.REMOTES_FOLDER)
	attackRemote = remotes:WaitForChild(CombatState.ATTACK_REMOTE) :: RemoteEvent
	local hitRemote = remotes:WaitForChild(CombatState.HIT_REMOTE) :: RemoteEvent

	attackAction.Pressed:Connect(onAttackPressed)
	hitRemote.OnClientEvent:Connect(onHit)
	player.CharacterAdded:Connect(function()
		swing, lastIndex, recoveryEndsAt, queued = nil, 0, -math.huge, false
	end)
end

return AttackController
