-- DayNightCycle
-- Runs on each player's device (client), so the server doesn't have to send
-- lighting updates every frame. All players still see the same time of day
-- because the clock is based on the server's time.
--
-- Things tagged "NightLight" (with CollectionService) turn on at night.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

------------------------------------------------------------------
-- Settings
------------------------------------------------------------------

local DAY_LENGTH_MINUTES = 15 -- real minutes for one full 24-hour day
local START_HOUR = 17 -- hour of day at server time 0 (offsets the cycle)
local UPDATE_INTERVAL = 0.1 -- seconds between lighting updates
local NIGHT_START = 18.5 -- lights turn on
local NIGHT_END = 6.5 -- lights turn off

------------------------------------------------------------------
-- Look of each time of day. Values blend smoothly between these.
------------------------------------------------------------------

local KEYFRAMES = {
	{ -- midnight: deep blue, moonlit
		hour = 0,
		Brightness = 1,
		Ambient = Color3.new(0.15, 0.16, 0.3),
		OutdoorAmbient = Color3.new(0.25, 0.28, 0.48),
		ColorShift_Top = Color3.new(0.6, 0.7, 1),
		AtmosphereColor = Color3.new(0.22, 0.25, 0.45),
		AtmosphereDecay = Color3.new(0.12, 0.14, 0.32),
		Haze = 1.2,
		Tint = Color3.new(0.85, 0.9, 1),
		Saturation = 0,
	},
	{ -- sunrise: soft peach and pink
		hour = 6,
		Brightness = 1.8,
		Ambient = Color3.new(0.5, 0.4, 0.45),
		OutdoorAmbient = Color3.new(0.65, 0.52, 0.55),
		ColorShift_Top = Color3.new(1, 0.72, 0.6),
		AtmosphereColor = Color3.new(1, 0.8, 0.75),
		AtmosphereDecay = Color3.new(0.7, 0.5, 0.6),
		Haze = 2,
		Tint = Color3.new(1, 0.95, 0.92),
		Saturation = 0.15,
	},
	{ -- morning: warm golden sun
		hour = 9,
		Brightness = 2.5,
		Ambient = Color3.new(0.5, 0.48, 0.45),
		OutdoorAmbient = Color3.new(0.62, 0.6, 0.55),
		ColorShift_Top = Color3.new(1, 0.92, 0.78),
		AtmosphereColor = Color3.new(0.85, 0.85, 0.9),
		AtmosphereDecay = Color3.new(0.6, 0.7, 0.85),
		Haze = 1,
		Tint = Color3.new(1, 0.98, 0.95),
		Saturation = 0.12,
	},
	{ -- noon: bright and clear
		hour = 13,
		Brightness = 3,
		Ambient = Color3.new(0.5, 0.5, 0.5),
		OutdoorAmbient = Color3.new(0.62, 0.62, 0.62),
		ColorShift_Top = Color3.new(1, 0.97, 0.92),
		AtmosphereColor = Color3.new(0.82, 0.86, 0.95),
		AtmosphereDecay = Color3.new(0.6, 0.72, 0.9),
		Haze = 0.8,
		Tint = Color3.new(1, 1, 1),
		Saturation = 0.1,
	},
	{ -- sunset: dreamy pink
		hour = 17.4,
		Brightness = 2,
		Ambient = Color3.new(0.5, 0.42, 0.55),
		OutdoorAmbient = Color3.new(0.6, 0.5, 0.65),
		ColorShift_Top = Color3.new(1, 0.78, 0.88),
		AtmosphereColor = Color3.new(0.85, 0.78, 0.88),
		AtmosphereDecay = Color3.new(0.55, 0.45, 0.78),
		Haze = 2,
		Tint = Color3.new(1, 0.98, 1),
		Saturation = 0.1,
	},
	{ -- dusk: purple twilight
		hour = 19.5,
		Brightness = 1.2,
		Ambient = Color3.new(0.32, 0.28, 0.48),
		OutdoorAmbient = Color3.new(0.4, 0.35, 0.6),
		ColorShift_Top = Color3.new(0.8, 0.62, 1),
		AtmosphereColor = Color3.new(0.5, 0.42, 0.72),
		AtmosphereDecay = Color3.new(0.32, 0.28, 0.58),
		Haze = 1.8,
		Tint = Color3.new(0.95, 0.9, 1),
		Saturation = 0.12,
	},
}

local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
local colorCorrection = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")

local sky = Lighting:FindFirstChildOfClass("Sky")
if not sky then
	sky = Instance.new("Sky")
	sky.Parent = Lighting
end
sky.MoonAngularSize = 18
sky.SunAngularSize = 16
sky.StarCount = 3000
sky.CelestialBodiesShown = true

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function getBlend(hour: number)
	local count = #KEYFRAMES
	for i = 1, count do
		local current = KEYFRAMES[i]
		local nextFrame = KEYFRAMES[i % count + 1]
		local startHour = current.hour
		local endHour = nextFrame.hour
		if endHour <= startHour then
			endHour += 24
		end
		local h = hour
		if h < startHour then
			h += 24
		end
		if h >= startHour and h < endHour then
			return current, nextFrame, (h - startHour) / (endHour - startHour)
		end
	end
	return KEYFRAMES[1], KEYFRAMES[1], 0
end

local function currentHour(): number
	local dayLengthSeconds = DAY_LENGTH_MINUTES * 60
	local progress = (workspace:GetServerTimeNow() / dayLengthSeconds) % 1
	return (progress * 24 + START_HOUR) % 24
end

local function isNight(hour: number): boolean
	return hour >= NIGHT_START or hour < NIGHT_END
end

-- Night lights: tagged Lights fade on/off; tagged window parts glow warm.
local WINDOW_NIGHT_COLOR = Color3.new(1, 0.72, 0.38)
local lightsOn: boolean? = nil
local originalBrightness = {}
local originalLook = {}

local function getLights(tagged: Instance): { Light }
	if tagged:IsA("Light") then
		return { tagged :: Light }
	end
	local found = {}
	for _, d in tagged:GetDescendants() do
		if d:IsA("Light") then
			table.insert(found, d)
		end
	end
	return found
end

local function setLight(light: Light, on: boolean)
	if originalBrightness[light] == nil then
		originalBrightness[light] = light.Brightness
	end
	local target = if on then originalBrightness[light] else 0
	TweenService:Create(light, TweenInfo.new(2), { Brightness = target }):Play()
end

local function setWindow(part: BasePart, on: boolean)
	if originalLook[part] == nil then
		originalLook[part] = { Material = part.Material, Color = part.Color }
	end
	local original = originalLook[part]
	part.Material = if on then Enum.Material.Neon else original.Material
	TweenService:Create(part, TweenInfo.new(2), {
		Color = if on then WINDOW_NIGHT_COLOR else original.Color,
	}):Play()
end

local function applyTo(tagged: Instance, on: boolean)
	local lights = getLights(tagged)
	if #lights > 0 then
		for _, light in lights do
			setLight(light, on)
		end
	elseif tagged:IsA("BasePart") then
		setWindow(tagged, on)
	end
end

local function setAllLights(on: boolean)
	for _, tagged in CollectionService:GetTagged("NightLight") do
		applyTo(tagged, on)
	end
end

CollectionService:GetInstanceAddedSignal("NightLight"):Connect(function(tagged)
	if lightsOn ~= nil then
		applyTo(tagged, lightsOn)
	end
end)

local function update()
	local hour = currentHour()
	local a, b, t = getBlend(hour)

	Lighting.ClockTime = hour
	Lighting.Brightness = lerp(a.Brightness, b.Brightness, t)
	Lighting.Ambient = a.Ambient:Lerp(b.Ambient, t)
	Lighting.OutdoorAmbient = a.OutdoorAmbient:Lerp(b.OutdoorAmbient, t)
	Lighting.ColorShift_Top = a.ColorShift_Top:Lerp(b.ColorShift_Top, t)

	if atmosphere then
		atmosphere.Color = a.AtmosphereColor:Lerp(b.AtmosphereColor, t)
		atmosphere.Decay = a.AtmosphereDecay:Lerp(b.AtmosphereDecay, t)
		atmosphere.Haze = lerp(a.Haze, b.Haze, t)
	end

	if colorCorrection then
		colorCorrection.TintColor = a.Tint:Lerp(b.Tint, t)
		colorCorrection.Saturation = lerp(a.Saturation, b.Saturation, t)
	end

	local night = isNight(hour)
	if night ~= lightsOn then
		lightsOn = night
		setAllLights(night)
	end
end

update()

local elapsed = 0
RunService.Heartbeat:Connect(function(dt)
	elapsed += dt
	if elapsed >= UPDATE_INTERVAL then
		elapsed = 0
		update()
	end
end)