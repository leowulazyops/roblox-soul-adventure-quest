--!strict
-- Server-owned HP. HP is the Humanoid's Health: only the server changes it, and
-- Roblox replicates it to every client. All damage should go through applyDamage
-- so that i-frames are respected in one place.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)

local HealthService = {}

-- Returns true if the damage landed (false while dead or during i-frames).
function HealthService.applyDamage(character: Model, amount: number): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or CombatState.isInvulnerable(character) then
		return false
	end
	humanoid.Health = math.max(humanoid.Health - amount, 0)
	return true
end

-- Any BasePart with a ContactDamage attribute hurts players who touch it.
-- The test pad in default.project.json uses this.
local function setUpDamagePart(part: BasePart)
	local lastHit: { [Player]: number } = {}
	part.Touched:Connect(function(hit)
		local character = hit.Parent
		local player = character and Players:GetPlayerFromCharacter(character)
		if not player or not character or not character:IsA("Model") then
			return
		end
		local damage: number = part:GetAttribute(CombatState.CONTACT_DAMAGE) or 0
		local cooldown: number = part:GetAttribute(CombatState.CONTACT_DAMAGE_COOLDOWN) or 1
		local now = os.clock()
		if now - (lastHit[player] or -math.huge) < cooldown then
			return
		end
		-- Only start the cooldown if the hit landed, so rolling through doesn't use it up.
		if HealthService.applyDamage(character, damage) then
			lastHit[player] = now
		end
	end)
end

local function onCharacterAdded(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.MaxHealth = CombatConfig.Health.Max
	humanoid.Health = CombatConfig.Health.Max
end

function HealthService.start()
	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(onCharacterAdded)
		if player.Character then
			onCharacterAdded(player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end

	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute(CombatState.CONTACT_DAMAGE) then
			setUpDamagePart(descendant)
		end
	end
end

return HealthService
