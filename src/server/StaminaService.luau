--!strict
-- Server-owned stamina. Stamina lives in a Player attribute so it replicates
-- to the client for the UI, but only this module ever changes it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)

local Config = CombatConfig.Stamina

local StaminaService = {}

-- Time (os.clock) each player last spent stamina, used for the regen delay.
local lastSpentAt: { [Player]: number } = {}

function StaminaService.get(player: Player): number
	return player:GetAttribute(CombatState.STAMINA) or 0
end

local function set(player: Player, value: number)
	player:SetAttribute(CombatState.STAMINA, math.clamp(value, 0, Config.Max))
end

-- Try to spend stamina. Returns true if the action is allowed.
-- With requireFull = false, any stamina above 0 is enough (it clamps at 0).
function StaminaService.trySpend(player: Player, amount: number, requireFull: boolean): boolean
	local current = StaminaService.get(player)
	if current <= 0 or (requireFull and current < amount) then
		return false
	end
	set(player, current - amount)
	lastSpentAt[player] = os.clock()
	return true
end

function StaminaService.refill(player: Player)
	set(player, Config.Max)
end

function StaminaService.start()
	local function onPlayerAdded(player: Player)
		StaminaService.refill(player)
		player.CharacterAdded:Connect(function()
			StaminaService.refill(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	-- Players who joined before this script ran (common in Studio playtests).
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastSpentAt[player] = nil
	end)

	-- Regen on a fixed tick instead of every frame, to keep network traffic low.
	-- The client smooths the bar between updates.
	task.spawn(function()
		while true do
			local dt = task.wait(Config.TickRate)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local current = StaminaService.get(player)
				local sinceSpend = now - (lastSpentAt[player] or 0)
				if current < Config.Max and sinceSpend >= Config.RegenDelay then
					set(player, current + Config.RegenPerSecond * dt)
				end
			end
		end
	end)
end

return StaminaService
