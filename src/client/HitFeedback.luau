--!strict
-- Feedback on the attacker's screen when a swing lands: a hit spark, a hit sound,
-- and a small camera shake. (Hitstop is handled by AttackController, since it pauses
-- the swing itself.)

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)

local Config = CombatConfig.Attack.HitFeedback

local HitFeedback = {}

local SHAKE_BINDING = "HitCameraShake"

local hitSound: AudioPlayer? = nil
local shakeEndsAt = 0

-- 2D sound through the Audio API: AudioPlayer -> Wire -> AudioDeviceOutput.
-- Only the attacker hears it, so it doesn't need a position in the world.
local function createHitSound(): AudioPlayer
	local audioPlayer = Instance.new("AudioPlayer")
	audioPlayer.Name = "HitSound"
	audioPlayer.Asset = Config.HitSoundId
	audioPlayer.Volume = Config.HitSoundVolume
	audioPlayer.Parent = SoundService

	local output = Instance.new("AudioDeviceOutput")
	output.Name = "HitSoundOutput"
	output.Parent = SoundService

	local wire = Instance.new("Wire")
	wire.SourceInstance = audioPlayer
	wire.TargetInstance = output
	wire.Parent = audioPlayer

	return audioPlayer
end

local function playSpark(position: Vector3)
	-- An Attachment in Terrain is a cheap way to put an emitter at a world position.
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain

	local sparks = Instance.new("ParticleEmitter")
	sparks.Enabled = false -- only bursts via Emit
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 230, 160), Color3.fromRGB(255, 120, 40))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Lifetime = NumberRange.new(0.12, 0.25)
	sparks.Speed = NumberRange.new(14, 26)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Drag = 6
	sparks.Parent = attachment

	sparks:Emit(Config.SparkCount)
	Debris:AddItem(attachment, 0.5)
end

local function shakeCamera()
	local alreadyShaking = os.clock() < shakeEndsAt
	shakeEndsAt = os.clock() + Config.ShakeDuration
	if alreadyShaking then
		return -- the running shake just lasts longer
	end
	-- Runs right after the camera scripts each frame, so the offset never accumulates.
	RunService:BindToRenderStep(SHAKE_BINDING, Enum.RenderPriority.Camera.Value + 1, function()
		local remaining = shakeEndsAt - os.clock()
		if remaining <= 0 then
			RunService:UnbindFromRenderStep(SHAKE_BINDING)
			return
		end
		local strength = Config.ShakeStrength * (remaining / Config.ShakeDuration)
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 2 * strength
		local camera = workspace.CurrentCamera
		camera.CFrame *= CFrame.new(offset)
	end)
end

function HitFeedback.play(position: Vector3)
	playSpark(position)
	shakeCamera()
	if not hitSound then
		hitSound = createHitSound()
	end
	local sound = hitSound :: AudioPlayer
	sound.TimePosition = 0
	sound:Play()
end

return HitFeedback
