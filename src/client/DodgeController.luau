--!strict
-- Client side of the dodge: movement, animation, and camera feel for OUR character.
-- The client moves its own character right away so the roll feels instant, and
-- tells the server, which decides stamina and i-frames.
-- The local checks here only avoid playing dodges the server would refuse.
--
-- Timeline of one dodge (numbers in CombatConfig.Dodge.Roll / .Backstep):
--   Startup   -> standing still, the tumble hasn't started
--   Duration  -> moving: fast at first, easing down; direction is locked. Once the
--                roll slows to walking speed, the player can walk again right away.
--                A backstep is a short hop and hands back control when it lands.
--   Recovery  -> can't dodge, attack or jump yet, but can already walk
-- I-frames are handled by the server on their own timer.
-- A roll can start during an attack's recovery (ActionLock cancels the attack).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)
local DodgeMotion = require(ReplicatedStorage.Shared.DodgeMotion)
local ActionLock = require(script.Parent.ActionLock)
local ProceduralPoses = require(script.Parent.ProceduralPoses)

local Config = CombatConfig.Dodge
local player = Players.LocalPlayer

local DodgeController = {}

local dodgeRemote: RemoteEvent

local rollAnimation: Animation? = nil
if Config.AnimationId ~= "" then
	rollAnimation = Instance.new("Animation")
	rollAnimation.AnimationId = Config.AnimationId
end

local function hasStamina(): boolean
	local stamina: number = player:GetAttribute(CombatState.STAMINA) or 0
	return stamina > 0 and (not Config.RequireFullCost or stamina >= Config.StaminaCost)
end

local function cameraKick(spec: CombatConfig.DodgeSpec)
	if Config.CameraFovKick <= 0 then
		return
	end
	local camera = workspace.CurrentCamera
	local baseFov = camera.FieldOfView
	local out = TweenService:Create(
		camera,
		TweenInfo.new(spec.Startup + spec.Duration * 0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FieldOfView = baseFov + Config.CameraFovKick }
	)
	out.Completed:Once(function()
		TweenService:Create(
			camera,
			TweenInfo.new(spec.Duration * 0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
			{ FieldOfView = baseFov }
		):Play()
	end)
	out:Play()
end

local function dodge()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not ActionLock.isFree() or not character or not humanoid or not root then
		return
	end
	if humanoid.Health <= 0 or humanoid.FloorMaterial == Enum.Material.Air or not hasStamina() then
		return
	end

	-- MoveDirection is already relative to the camera. Read it once: the direction
	-- is locked for the rest of the dodge.
	local moveDirection = humanoid.MoveDirection * Vector3.new(1, 0, 1)
	local kind: DodgeMotion.Kind = if moveDirection.Magnitude > 0.1 then "Roll" else "Backstep"
	local spec = DodgeMotion.spec(kind)
	local direction = if kind == "Roll"
		then moveDirection.Unit
		else (-root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit

	local total = DodgeMotion.totalTime(spec)
	local finish: () -> () -- defined below; also used if something cancels the dodge
	-- Starting the dodge cancels an attack's recovery, if one is playing.
	ActionLock.begin("Dodge", total, function()
		finish()
	end)
	dodgeRemote:FireServer(kind)

	-- Face the roll direction; a backstep keeps facing forward.
	humanoid.AutoRotate = false
	if kind == "Roll" then
		root.CFrame = CFrame.lookAlong(root.Position, direction)
	end
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)

	-- Horizontal-only velocity: gravity and slopes still work. It stays on through
	-- startup and recovery at zero speed, which holds the character in place.
	local attachment = root:FindFirstChild("RootAttachment") :: Attachment
	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	velocity.PrimaryTangentAxis = Vector3.xAxis
	velocity.SecondaryTangentAxis = Vector3.zAxis
	velocity.PlaneVelocity = Vector2.zero
	velocity.MaxForce = math.huge
	velocity.Parent = root

	if rollAnimation and kind == "Roll" then
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			animator:LoadAnimation(rollAnimation):Play(0.05)
		end
	else
		ProceduralPoses.play(character, kind)
	end
	if kind == "Roll" then
		cameraKick(spec)
	end

	-- Give movement back to the player: walking takes over from the roll's speed.
	local movementReleased = false
	local function releaseMovement()
		if movementReleased then
			return
		end
		movementReleased = true
		velocity:Destroy()
		if humanoid.Parent then
			humanoid.AutoRotate = true
		end
	end

	local startedAt = os.clock()
	local connection: RBXScriptConnection

	function finish()
		connection:Disconnect()
		releaseMovement()
		if humanoid.Parent then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
	end

	connection = RunService.PreSimulation:Connect(function()
		local t = os.clock() - startedAt
		if t >= total or not humanoid.Parent then
			-- End of recovery: dodging, attacking and jumping are allowed again.
			finish()
			ActionLock.finish("Dodge")
			return
		end
		if movementReleased then
			return
		end
		local speed = DodgeMotion.speedAt(spec, t)
		local rollSlowedToWalk = kind == "Roll" and t > spec.Startup and speed <= humanoid.WalkSpeed
		-- A backstep is a hop, so it can't be steered until it lands.
		local landed = t >= spec.Startup + spec.Duration
		if rollSlowedToWalk or landed then
			-- Hand over now, so there's no slow crawl or standstill before the
			-- player can move again.
			releaseMovement()
			return
		end
		velocity.PlaneVelocity = Vector2.new(direction.X, direction.Z) * speed
	end)
end

function DodgeController.start(dodgeAction: InputAction)
	local remotes = ReplicatedStorage:WaitForChild(CombatState.REMOTES_FOLDER)
	dodgeRemote = remotes:WaitForChild(CombatState.DODGE_REMOTE) :: RemoteEvent
	dodgeAction.Pressed:Connect(dodge)
end

return DodgeController
