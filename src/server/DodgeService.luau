--!strict
-- Server side of the dodge. The client asks to roll or backstep; the server checks
-- the action lock and stamina, charges stamina, and schedules the i-frames.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)
local DodgeMotion = require(ReplicatedStorage.Shared.DodgeMotion)
local ActionState = require(script.Parent.ActionState)
local Remotes = require(script.Parent.Remotes)
local StaminaService = require(script.Parent.StaminaService)

local Config = CombatConfig.Dodge

local DodgeService = {}

-- Counts dodges per player, so an older dodge's timer can't change a newer dodge's i-frames.
local dodgeCount: { [Player]: number } = {}

local function onDodgeRequest(player: Player, kind: unknown)
	if kind ~= "Roll" and kind ~= "Backstep" then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return
	end
	-- Locked during startup/active of an attack, or during another dodge.
	if not ActionState.isFree(player) then
		return
	end
	if not StaminaService.trySpend(player, Config.StaminaCost, Config.RequireFullCost) then
		return
	end

	local spec = DodgeMotion.spec(kind)
	ActionState.begin(player, character, kind, DodgeMotion.totalTime(spec))
	local thisDodge = (dodgeCount[player] or 0) + 1
	dodgeCount[player] = thisDodge

	local function isCurrent()
		return dodgeCount[player] == thisDodge and character.Parent ~= nil
	end
	task.delay(spec.IFrameStart, function()
		if isCurrent() then
			character:SetAttribute(CombatState.INVULNERABLE, true)
		end
	end)
	task.delay(spec.IFrameStart + spec.IFrameDuration, function()
		if isCurrent() then
			character:SetAttribute(CombatState.INVULNERABLE, false)
		end
	end)
end

function DodgeService.start()
	Remotes[CombatState.DODGE_REMOTE].OnServerEvent:Connect(onDodgeRequest)
	Players.PlayerRemoving:Connect(function(player)
		dodgeCount[player] = nil
	end)
end

return DodgeService
