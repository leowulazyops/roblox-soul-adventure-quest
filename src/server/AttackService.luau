--!strict
-- Server side of the light attack. The client asks to attack; the server decides
-- which combo step it is, charges stamina, and runs the hitbox during the active
-- frames. All damage goes through HealthService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AttackMotion = require(ReplicatedStorage.Shared.AttackMotion)
local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)
local ActionState = require(script.Parent.ActionState)
local HealthService = require(script.Parent.HealthService)
local Remotes = require(script.Parent.Remotes)
local StaminaService = require(script.Parent.StaminaService)

local Config = CombatConfig.Attack
local COMBO_TOLERANCE = 0.1 -- slack for network jitter on the combo window

local AttackService = {}

type ComboState = { lastIndex: number, commitEndsAt: number, recoveryEndsAt: number }
local combos: { [Player]: ComboState } = {}

-- Finds the character model (a Model with a Humanoid) that a hit part belongs to.
local function findCharacter(part: BasePart): Model?
	local model = part:FindFirstAncestorWhichIsA("Model")
	while model and not model:FindFirstChildOfClass("Humanoid") do
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return model
end

-- Runs during the active frames: each physics step, checks a box in front of the
-- attacker and damages each character in it once.
local function runHitbox(player: Player, character: Model, spec: CombatConfig.AttackSwing)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }

	local alreadyHit: { [Model]: boolean } = {}
	local endsAt = os.clock() + spec.Active
	while os.clock() < endsAt and character.Parent and humanoid.Health > 0 do
		local boxCFrame = root.CFrame * CFrame.new(0, 0, -Config.Hitbox.Forward)
		for _, part in workspace:GetPartBoundsInBox(boxCFrame, Config.Hitbox.Size, params) do
			local target = findCharacter(part)
			if target and not alreadyHit[target] then
				alreadyHit[target] = true
				local isPlayer = Players:GetPlayerFromCharacter(target) ~= nil
				if (Config.FriendlyFire or not isPlayer) and HealthService.applyDamage(target, spec.Damage) then
					local hitPosition = part:GetClosestPointOnSurface(boxCFrame.Position)
					Remotes[CombatState.HIT_REMOTE]:FireClient(player, hitPosition)
				end
			end
		end
		RunService.Heartbeat:Wait()
	end
end

local function onAttackRequest(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	-- Locked during a dodge, or during the startup/active of the previous swing.
	if not ActionState.isFree(player) then
		return
	end

	-- The server picks the combo step itself, so a client can't skip to the last hit.
	local combo = combos[player] or { lastIndex = 0, commitEndsAt = -math.huge, recoveryEndsAt = -math.huge }
	combos[player] = combo
	local now = os.clock()
	local lastWasAttack = CombatState.isAttackAction(ActionState.current(player)) -- a dodge in between resets it

	-- After the final swing's hit, wait out ComboEndDelay.
	local finishedCombo = combo.lastIndex == AttackMotion.count() and lastWasAttack
	if finishedCombo and now < combo.commitEndsAt + Config.ComboEndDelay - COMBO_TOLERANCE then
		return
	end

	local continuesCombo = combo.lastIndex > 0
		and lastWasAttack
		and now <= combo.recoveryEndsAt + Config.ComboWindow + COMBO_TOLERANCE
	local index = if continuesCombo then AttackMotion.nextIndex(combo.lastIndex) else 1

	if Config.StaminaCost > 0 and not StaminaService.trySpend(player, Config.StaminaCost, Config.RequireFullCost) then
		return
	end

	local spec = AttackMotion.spec(index)
	ActionState.begin(player, character, "Attack" .. index, AttackMotion.commitTime(spec))
	combo.lastIndex = index
	combo.commitEndsAt = now + AttackMotion.commitTime(spec)
	combo.recoveryEndsAt = now + AttackMotion.totalTime(spec)

	task.delay(spec.Startup, runHitbox, player, character, spec)
end

function AttackService.start()
	Remotes[CombatState.ATTACK_REMOTE].OnServerEvent:Connect(onAttackRequest)
	Players.PlayerRemoving:Connect(function(player)
		combos[player] = nil
	end)
end

return AttackService
