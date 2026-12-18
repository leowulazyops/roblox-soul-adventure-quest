--!strict
-- Idle motion for the decorative lobby creatures. They are anchored models tagged
-- "AmbientCreature" with a CreatureType attribute, placed in the lobby on the server.
-- This script moves them only on this client, so nothing replicates and the server does
-- no work. Creatures far from the camera are left alone.
--
--   Hopper     hops to random spots within Radius of where it was placed, then rests.
--   Koi        swims an oval of Radius around where it was placed (Direction 1 or -1).
--   Butterfly  drifts on a looping path within Radius, flapping its WingL/WingR parts.
--   Bird       stays perched, turning and bobbing now and then.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TAG = "AmbientCreature"
local UPDATE_DISTANCE = 160

local HOP_LENGTH = 2.2 -- studs per hop
local HOP_TIME = 0.32 -- seconds per hop
local HOP_HEIGHT = 0.9
local KOI_SPEED = 2 -- studs per second
local BUTTERFLY_FLAP_SPEED = 18

type Creature = {
	model: Model,
	kind: string,
	home: CFrame,
	radius: number,
	seed: number,
	-- Hopper (positions are the pivot; lift is the pivot's height above the ground)
	lift: number,
	hopFrom: Vector3,
	hopTo: Vector3,
	hopStart: number,
	target: Vector3,
	restUntil: number,
	yaw: number,
	-- Butterfly
	wings: { { part: BasePart, offset: CFrame, side: number } },
	-- Bird
	turnFrom: number,
	turnTo: number,
	turnStart: number,
	nextTurn: number,
}

local creatures: { [Model]: Creature } = {}
local random = Random.new()

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { Workspace.Terrain }

local function groundY(position: Vector3, fallback: number): number
	local result = Workspace:Raycast(position + Vector3.new(0, 20, 0), Vector3.new(0, -60, 0), groundParams)
	return if result then result.Position.Y else fallback
end

local function yawOf(cframe: CFrame): number
	local look = cframe.LookVector
	return math.atan2(-look.X, -look.Z)
end

local function add(model: Instance)
	if not model:IsA("Model") or creatures[model] then
		return
	end
	local home = model:GetPivot()
	local now = os.clock()
	local creature: Creature = {
		model = model,
		kind = model:GetAttribute("CreatureType") or "Hopper",
		home = home,
		radius = model:GetAttribute("Radius") or 5,
		seed = random:NextNumber(0, 100),
		lift = home.Position.Y - groundY(home.Position, home.Position.Y),
		hopFrom = home.Position,
		hopTo = home.Position,
		hopStart = -math.huge,
		target = home.Position,
		restUntil = now + random:NextNumber(0.5, 3),
		yaw = yawOf(home),
		wings = {},
		turnFrom = yawOf(home),
		turnTo = yawOf(home),
		turnStart = -math.huge,
		nextTurn = now + random:NextNumber(1, 4),
	}
	for _, name in { "WingL", "WingR" } do
		local wing = model:FindFirstChild(name)
		if wing and wing:IsA("BasePart") then
			table.insert(creature.wings, {
				part = wing,
				offset = home:ToObjectSpace(wing.CFrame),
				side = if name == "WingL" then 1 else -1,
			})
		end
	end
	creatures[model] = creature
end

local function remove(model: Instance)
	creatures[model :: Model] = nil
end

local function updateHopper(c: Creature, now: number)
	local t = (now - c.hopStart) / HOP_TIME
	if t < 1 then
		local position = c.hopFrom:Lerp(c.hopTo, t) + Vector3.new(0, math.sin(t * math.pi) * HOP_HEIGHT, 0)
		c.model:PivotTo(CFrame.new(position) * CFrame.Angles(0, c.yaw, 0))
		return
	end
	-- Landed. Keep hopping toward the target, or rest and then pick a new one.
	c.model:PivotTo(CFrame.new(c.hopTo) * CFrame.Angles(0, c.yaw, 0))
	local toTarget = (c.target - c.hopTo) * Vector3.new(1, 0, 1)
	if toTarget.Magnitude > 0.5 then
		local step = toTarget.Unit * math.min(HOP_LENGTH, toTarget.Magnitude)
		local nextPoint = c.hopTo + step
		c.hopFrom = c.hopTo
		c.hopTo = Vector3.new(nextPoint.X, groundY(nextPoint, c.hopTo.Y - c.lift) + c.lift, nextPoint.Z)
		c.hopStart = now + random:NextNumber(0.05, 0.25)
		c.yaw = math.atan2(-step.X, -step.Z)
	elseif now >= c.restUntil then
		local angle = random:NextNumber(0, math.pi * 2)
		local distance = random:NextNumber(c.radius * 0.3, c.radius)
		c.target = c.home.Position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		c.restUntil = now + random:NextNumber(1.5, 4.5)
	end
end

local function updateKoi(c: Creature, now: number)
	local direction = c.model:GetAttribute("Direction") or 1
	local radiusX, radiusZ = c.radius, c.radius * 0.6
	local angle = c.seed + now * (KOI_SPEED / c.radius) * direction
	local position = c.home.Position + Vector3.new(math.cos(angle) * radiusX, math.sin(now * 0.8 + c.seed) * 0.1, math.sin(angle) * radiusZ)
	local tangent = Vector3.new(-math.sin(angle) * radiusX, 0, math.cos(angle) * radiusZ) * direction
	local wiggle = math.sin(now * 6 + c.seed) * 0.15
	c.model:PivotTo(CFrame.lookAt(position, position + tangent) * CFrame.Angles(0, wiggle, 0))
end

local function butterflyPosition(c: Creature, t: number): Vector3
	local s, r = c.seed, c.radius
	return c.home.Position
		+ Vector3.new(
			math.sin(t * 0.7 + s) * r,
			math.sin(t * 1.3 + s) * 0.8 + math.sin(t * 0.4) * 0.5,
			math.sin(t * 0.5 + s * 2) * r * 0.8
		)
end

local function updateButterfly(c: Creature, now: number)
	local position = butterflyPosition(c, now)
	local ahead = butterflyPosition(c, now + 0.15)
	local pivot = if (ahead - position).Magnitude > 1e-3 then CFrame.lookAt(position, ahead) else CFrame.new(position)
	c.model:PivotTo(pivot)
	local flap = math.sin(now * BUTTERFLY_FLAP_SPEED + c.seed) * 0.9
	for _, wing in c.wings do
		wing.part.CFrame = pivot * CFrame.Angles(0, 0, flap * wing.side) * wing.offset
	end
end

local function updateBird(c: Creature, now: number)
	if now >= c.nextTurn then
		c.turnFrom = c.turnTo
		c.turnTo = c.turnFrom + random:NextNumber(-0.8, 0.8)
		c.turnStart = now
		c.nextTurn = now + random:NextNumber(2, 5)
	end
	local t = math.clamp((now - c.turnStart) / 0.25, 0, 1)
	local yaw = c.turnFrom + (c.turnTo - c.turnFrom) * t
	local bob = math.sin(t * math.pi) * 0.15
	c.model:PivotTo(CFrame.new(c.home.Position + Vector3.new(0, bob, 0)) * CFrame.Angles(0, yaw, 0))
end

local updaters: { [string]: (Creature, number) -> () } = {
	Hopper = updateHopper,
	Koi = updateKoi,
	Butterfly = updateButterfly,
	Bird = updateBird,
}

for _, model in CollectionService:GetTagged(TAG) do
	add(model)
end
CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)

RunService.Heartbeat:Connect(function()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local cameraPosition = camera.CFrame.Position
	local now = os.clock()
	for model, creature in creatures do
		if not model.Parent then
			creatures[model] = nil
		elseif (creature.home.Position - cameraPosition).Magnitude <= UPDATE_DISTANCE then
			local update = updaters[creature.kind]
			if update then
				update(creature, now)
			end
		end
	end
end)
