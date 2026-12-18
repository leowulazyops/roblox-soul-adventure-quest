--!strict
-- Training dummies for testing attacks. Every BasePart with the attribute
-- TrainingDummySpawn = true gets a dummy standing on it. A dummy has HP, shows a
-- health bar above its head, and respawns a few seconds after it dies.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.CombatConfig)
local CombatState = require(ReplicatedStorage.Shared.CombatState)

local Config = CombatConfig.Dummy

local DummyService = {}

local function createHealthBar(head: BasePart, humanoid: Humanoid)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "HealthBar"
	billboard.Adornee = head
	billboard.Size = UDim2.fromOffset(140, 34)
	billboard.StudsOffset = Vector3.new(0, 2.2, 0)
	billboard.MaxDistance = 80

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, 0, 0, 16)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = "Training Dummy"
	nameLabel.TextColor3 = Color3.fromRGB(235, 225, 200)
	nameLabel.TextStrokeTransparency = 0.4
	nameLabel.Font = Enum.Font.GothamMedium
	nameLabel.TextSize = 13
	nameLabel.Parent = billboard

	local background = Instance.new("Frame")
	background.Position = UDim2.fromOffset(0, 20)
	background.Size = UDim2.new(1, 0, 0, 10)
	background.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
	background.BackgroundTransparency = 0.2
	background.BorderSizePixel = 0
	background.Parent = billboard

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(170, 25, 30)
	fill.BorderSizePixel = 0
	fill.Parent = background

	humanoid.HealthChanged:Connect(function(health)
		fill.Size = UDim2.fromScale(math.clamp(health / humanoid.MaxHealth, 0, 1), 1)
	end)

	billboard.Parent = head
end

local function spawnDummy(marker: BasePart)
	local dummy = Players:CreateHumanoidModelFromDescription(
		Instance.new("HumanoidDescription"),
		Enum.HumanoidRigType.R15
	)
	dummy.Name = "TrainingDummy"

	local humanoid = dummy:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = dummy:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = dummy:FindFirstChild("Head") :: BasePart
	humanoid.MaxHealth = Config.MaxHealth
	humanoid.Health = Config.MaxHealth
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- we draw our own bar

	-- Stand on top of the marker, facing the way the marker faces; anchored so hits don't push it.
	local standHeight = humanoid.HipHeight + root.Size.Y / 2 + marker.Size.Y / 2
	dummy:PivotTo(marker.CFrame * CFrame.new(0, standHeight, 0))
	root.Anchored = true

	createHealthBar(head, humanoid)

	humanoid.Died:Once(function()
		task.delay(Config.RespawnTime, function()
			dummy:Destroy()
			spawnDummy(marker)
		end)
	end)

	dummy.Parent = workspace
end

function DummyService.start()
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute(CombatState.TRAINING_DUMMY_SPAWN) == true then
			task.spawn(spawnDummy, descendant)
		end
	end
end

return DummyService
