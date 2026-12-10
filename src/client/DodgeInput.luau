--!strict
-- Builds the dodge input with the Input Action System: one InputAction with a
-- binding for each device (Q on keyboard, B on gamepad, an on-screen button on touch).
-- Returns the InputAction so other code can listen to its Pressed event.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local DodgeInput = {}

local function createTouchButton(): GuiButton
	local gui = Instance.new("ScreenGui")
	gui.Name = "DodgeButtonGui"
	gui.ResetOnSpawn = false

	-- Sits to the left of the default jump button, in thumb reach.
	local button = Instance.new("TextButton")
	button.Name = "DodgeButton"
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = UDim2.new(1, -170, 1, -40)
	button.Size = UDim2.fromOffset(72, 72)
	button.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	button.BackgroundTransparency = 0.3
	button.Text = "ROLL"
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

	-- Only show the button when the player is actually using touch.
	local function updateVisibility()
		gui.Enabled = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateVisibility)
	updateVisibility()

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return button
end

local function addBinding(action: InputAction, name: string, configure: (InputBinding) -> ())
	local binding = Instance.new("InputBinding")
	binding.Name = name
	configure(binding)
	binding.Parent = action
end

function DodgeInput.create(): InputAction
	local context = Instance.new("InputContext")
	context.Name = "CombatContext"

	local action = Instance.new("InputAction")
	action.Name = "Dodge"
	action.Type = Enum.InputActionType.Bool
	action.Parent = context

	addBinding(action, "KeyboardBinding", function(b)
		b.KeyCode = Enum.KeyCode.Q
	end)
	addBinding(action, "GamepadBinding", function(b)
		b.KeyCode = Enum.KeyCode.ButtonB
	end)
	local touchButton = createTouchButton()
	addBinding(action, "TouchBinding", function(b)
		b.UIButton = touchButton
	end)

	-- Input contexts only work inside the DataModel; PlayerScripts keeps it client-only.
	context.Parent = Players.LocalPlayer:WaitForChild("PlayerScripts")
	return action
end

return DodgeInput
