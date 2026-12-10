--!strict
-- Server side of the dodge. The client asks to roll or backstep; the server checks
-- the lock-out time and stamina, charges stamina, schedules the i-frames, and
-- announces the dodge on the character so every client can animate it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)
local DodgeMotion = require(ReplicatedStorage.Shared.DodgeMotion)
local StaminaService = require(script.Parent.StaminaService)

local Config = CombatConfig.Dodge

-- Requests can arrive a little closer together than they were sent, because of
-- network jitter. Allow this much slack so honest players are not rejected.
local TIMING_TOLERANCE = 0.1

local DodgeService = {}

-- When each player's current dodge (including recovery) ends.
local busyUntil: { [Player]: number } = {}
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

	local now = os.clock()
	if now < (busyUntil[player] or 0) - TIMING_TOLERANCE then
		return
	end

	if not StaminaService.trySpend(player, Config.StaminaCost, Config.RequireFullCost) then
		return
	end

	local spec = DodgeMotion.spec(kind)
	busyUntil[player] = now + DodgeMotion.totalTime(spec)
	local thisDodge = (dodgeCount[player] or 0) + 1
	dodgeCount[player] = thisDodge

	character:SetAttribute(CombatState.DODGE_KIND, kind)
	character:SetAttribute(CombatState.DODGE_STARTED_AT, workspace:GetServerTimeNow())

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
	local remotes = Instance.new("Folder")
	remotes.Name = CombatState.REMOTES_FOLDER

	local dodgeRemote = Instance.new("RemoteEvent")
	dodgeRemote.Name = CombatState.DODGE_REMOTE
	dodgeRemote.Parent = remotes

	remotes.Parent = ReplicatedStorage

	dodgeRemote.OnServerEvent:Connect(onDodgeRequest)

	Players.PlayerRemoving:Connect(function(player)
		busyUntil[player] = nil
		dodgeCount[player] = nil
	end)
end

return DodgeService
