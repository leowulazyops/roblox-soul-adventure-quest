--!strict
-- Top-left HUD: red HP bar with a trailing "chip" bar, and the green stamina bar
-- below it. Both read values the server owns (Humanoid.Health, Stamina attribute).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)

local player = Players.LocalPlayer
local Hud = CombatConfig.Hud

local PlayerHud = {}

local BAR_WIDTH = 260
local HP_COLOR = Color3.fromRGB(170, 25, 30)
local CHIP_COLOR = Color3.fromRGB(235, 170, 150) -- lighter bar that trails behind on damage
local STAMINA_COLOR = Color3.fromRGB(70, 160, 70)
local STAMINA_LOW_COLOR = Color3.fromRGB(200, 70, 60)
local STAMINA_SMOOTHING = 12 -- higher = stamina bar catches up faster

-- A bar is a dark background with fill layers stacked inside it (later = on top).
local function createBar(gui: ScreenGui, name: string, y: number, height: number, colors: { Color3 }): { Frame }
	local background = Instance.new("Frame")
	background.Name = name
	background.Position = UDim2.fromOffset(20, y)
	background.Size = UDim2.fromOffset(BAR_WIDTH, height)
	background.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	background.BackgroundTransparency = 0.25
	background.BorderSizePixel = 0
	background.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(120, 105, 80)
	stroke.Thickness = 1
	stroke.Parent = background

	local fills = {}
	for i, color in colors do
		local fill = Instance.new("Frame")
		fill.Name = "Fill" .. i
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = color
		fill.BorderSizePixel = 0
		fill.ZIndex = i
		fill.Parent = background
		table.insert(fills, fill)
	end
	return fills
end

-- Hide Roblox's default health bar. SetCore calls can fail if the core scripts
-- haven't loaded yet, so retry briefly.
local function hideDefaultHealthBar()
	for _ = 1, 10 do
		local ok = pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, false)
		if ok then
			return
		end
		task.wait(0.2)
	end
end

function PlayerHud.start()
	task.spawn(hideDefaultHealthBar)

	local gui = Instance.new("ScreenGui")
	gui.Name = "PlayerHud"
	gui.ResetOnSpawn = false

	local hpFills = createBar(gui, "HealthBar", 20, 14, { CHIP_COLOR, HP_COLOR })
	local chipFill, hpFill = hpFills[1], hpFills[2]
	local staminaFill = createBar(gui, "StaminaBar", 40, 10, { STAMINA_COLOR })[1]

	gui.Parent = player:WaitForChild("PlayerGui")

	local humanoid: Humanoid? = nil
	local chip = 1 -- chip bar fraction
	local lastDamageAt = -math.huge
	local lastHp = 1
	local shownStamina = 1

	local function onCharacter(character: Model)
		humanoid = character:WaitForChild("Humanoid") :: Humanoid
		chip, lastHp = 1, 1
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end

	RunService.RenderStepped:Connect(function(dt)
		-- HP: the red bar snaps to the new value; the chip bar holds, then drains.
		local hp = if humanoid and humanoid.MaxHealth > 0 then math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1) else 0
		if hp < lastHp then
			lastDamageAt = os.clock() -- every new hit restarts the delay
		end
		lastHp = hp
		if hp >= chip then
			chip = hp -- healing: no chip
		elseif os.clock() - lastDamageAt >= Hud.ChipDelay then
			chip = math.max(hp, chip - Hud.ChipDrainPerSecond * dt)
		end
		hpFill.Size = UDim2.fromScale(hp, 1)
		chipFill.Size = UDim2.fromScale(chip, 1)

		-- Stamina: eases toward the server value, which only updates a few times a second.
		local stamina: number = player:GetAttribute(CombatState.STAMINA) or 0
		local target = stamina / CombatConfig.Stamina.Max
		shownStamina += (target - shownStamina) * (1 - math.exp(-STAMINA_SMOOTHING * dt))
		staminaFill.Size = UDim2.fromScale(shownStamina, 1)
		staminaFill.BackgroundColor3 = if target < 0.15 then STAMINA_LOW_COLOR else STAMINA_COLOR
	end)
end

return PlayerHud
