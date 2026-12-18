--!strict
-- Builds the combat inputs with the Input Action System. Each action has a binding
-- per device:
--   Attack: left click / R1 (RB) / on-screen ATTACK button
--   Dodge:  Q          / B          / on-screen ROLL button
-- Returns the InputActions so controllers can listen to their Pressed events.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local CombatInput = {}

export type Actions = { Attack: InputAction, Dodge: InputAction }

-- A round, semi-transparent touch button anchored to the bottom-right corner.
local function createTouchButton(gui: ScreenGui, text: string, position: UDim2, size: number): GuiButton
	local button = Instance.new("TextButton")
	button.Name = text .. "Button"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = position
	button.Size = UDim2.fromOffset(size, size)
	button.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	button.BackgroundTransparency = 0.3
	button.Text = text
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextScaled = true
	button.Font = Enum.Font.GothamBold
	button.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.2, 0)
	padding.PaddingRight = UDim.new(0.2, 0)
	padding.Parent = button

	return button
end

local function createTouchButtons(): (GuiButton, GuiButton)
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatButtonsGui"
	gui.ResetOnSpawn = false

	-- Attack is the big main button, left of the default jump button; roll sits above
	-- them, so the thumb can rock between the two.
	local attack = createTouchButton(gui, "ATTACK", UDim2.new(1, -175, 1, -35), 84)
	local roll = createTouchButton(gui, "ROLL", UDim2.new(1, -110, 1, -140), 64)

	-- Only show the buttons when the player is actually using touch.
	local function updateVisibility()
		gui.Enabled = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateVisibility)
	updateVisibility()

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return attack, roll
end

local function createAction(context: InputContext, name: string, key: Enum.KeyCode, pad: Enum.KeyCode, button: GuiButton): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool

	local bindings = {
		KeyboardBinding = function(b: InputBinding)
			b.KeyCode = key
		end,
		GamepadBinding = function(b: InputBinding)
			b.KeyCode = pad
		end,
		TouchBinding = function(b: InputBinding)
			b.UIButton = button
		end,
	}
	for bindingName, configure in bindings do
		local binding = Instance.new("InputBinding")
		binding.Name = bindingName
		configure(binding)
		binding.Parent = action
	end

	action.Parent = context
	return action
end

function CombatInput.create(): Actions
	local attackButton, rollButton = createTouchButtons()

	local context = Instance.new("InputContext")
	context.Name = "CombatContext"
	local actions = {
		Attack = createAction(context, "Attack", Enum.KeyCode.MouseLeftButton, Enum.KeyCode.ButtonR1, attackButton),
		Dodge = createAction(context, "Dodge", Enum.KeyCode.Q, Enum.KeyCode.ButtonB, rollButton),
	}
	-- Input contexts only work inside the DataModel; PlayerScripts keeps it client-only.
	context.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")
	return actions
end

return CombatInput
