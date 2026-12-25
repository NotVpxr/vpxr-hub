--!nonstrict
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Core = script.Parent.Parent.Core
local Esp = require(Core.Esp)
local Overrides = require(Core.Overrides)
local Registry = require(Core.Registry)
local Targeting = require(Core.Targeting)
local UI = script.Parent.Parent.UI
local Layer = require(UI.Layer)
local Theme = require(UI.Theme)
local Window = require(UI.Window)

local get = Registry.get

local function startCrosshair(maid)
	local holder = maid:Add(Theme.new("Frame", {
		Name = "Crosshair",
		BackgroundTransparency = 1,
		Size = UDim2.new(),
		Parent = Layer.world,
	}))
	local arms = {}
	for index, direction in { Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1) } do
		arms[index] = {
			direction = direction,
			frame = Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Parent = holder }),
		}
	end
	local dot = Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Parent = holder })
	maid:Add(Registry.observe(
		{ "crosshairSize", "crosshairGap", "crosshairThickness", "crosshairColor", "crosshairDot" },
		function()
			local length, gap, thickness = get("crosshairSize"), get("crosshairGap"), get("crosshairThickness")
			for _, arm in arms do
				local offset = arm.direction * (gap + length / 2)
				arm.frame.Position = UDim2.fromOffset(offset.X, offset.Y)
				arm.frame.Size = if arm.direction.X ~= 0
					then UDim2.fromOffset(length, thickness)
					else UDim2.fromOffset(thickness, length)
				arm.frame.BackgroundColor3 = get("crosshairColor")
			end
			dot.Size = UDim2.fromOffset(thickness + 1, thickness + 1)
			dot.BackgroundColor3 = get("crosshairColor")
			dot.Visible = get("crosshairDot")
		end
	))
	maid:Add(RunService.PreRender:Connect(function()
		local point = Targeting.aimPoint()
		holder.Position = UDim2.fromOffset(point.X, point.Y)
	end))
	-- Hide the system cursor during play, but never while the menu needs it.
	local function cursor()
		UserInputService.MouseIconEnabled = Window.isOpen()
	end
	cursor()
	maid:Add(Window.Toggled:Connect(cursor))
	maid:Add(function()
		UserInputService.MouseIconEnabled = true
	end)
end

local function startFullbright(maid)
	Overrides.apply(maid, Lighting, {
		Ambient = Color3.fromRGB(178, 178, 178),
		OutdoorAmbient = Color3.fromRGB(178, 178, 178),
		Brightness = 2,
		ClockTime = 14,
		ExposureCompensation = 0,
	})
end

local function startNoFog(maid)
	Overrides.apply(maid, Lighting, { FogStart = 1e6, FogEnd = 1e6 })
	local function clear(item)
		if item:IsA("Atmosphere") then
			Overrides.apply(maid, item, { Density = 0, Haze = 0 })
		end
	end
	for _, item in Lighting:GetChildren() do
		clear(item)
	end
	maid:Add(Lighting.ChildAdded:Connect(clear))
end

local function startNoShadows(maid)
	Overrides.apply(maid, Lighting, { GlobalShadows = false })
end

local function part(id, name, tip, default)
	return { id = id, kind = "toggle", option = true, name = name, tip = tip .. " Shown for whichever of Player ESP and NPC ESP is on.", default = default }
end

return {
	id = "visuals",
	name = "Visuals",
	icon = "visuals",
	order = 2,
	gameplay = true,
	sections = {
		{
			name = "ESP",
			items = {
				{ id = "playerEsp", kind = "toggle", name = "Player ESP", tip = "Shows other players through walls, using the elements you pick.", start = Esp.use },
				{ id = "npcEsp", kind = "toggle", name = "NPC ESP", tip = "Shows NPCs through walls, using the elements you pick.", start = Esp.use },
				{ id = "espHideTeam", kind = "toggle", option = true, name = "Hide teammates", tip = "Leaves teammates out of Player ESP." },
				{ id = "espMaxDistance", kind = "slider", name = "Maximum distance", min = 50, max = 3000, step = 50, default = 1000, suffix = " st", tip = "Characters farther than this are not drawn." },
			},
		},
		{
			name = "ESP elements",
			items = {
				part("espBox", "Box", "Outline around the character.", true),
				part("espName", "Name", "Display name above the character.", true),
				part("espHealth", "Health bar", "Vertical bar showing remaining health.", true),
				part("espDistance", "Distance", "Distance in studs.", false),
				part("espWeapon", "Weapon", "Name of the equipped tool.", false),
				part("espSkeleton", "Skeleton", "Lines along the character's limbs.", false),
				part("espTracers", "Tracers", "Line from the bottom of your screen.", false),
				part("espHeadDot", "Head dot", "Dot on the head.", false),
				part("espChams", "Chams", "Solid colored highlight visible through walls.", false),
			},
		},
		{
			name = "ESP colors",
			items = {
				{ id = "enemyColor", kind = "color", name = "Enemies", default = Color3.fromRGB(240, 92, 92), tip = "Color for enemy players." },
				{ id = "friendlyColor", kind = "color", name = "Teammates", default = Color3.fromRGB(94, 170, 240), tip = "Color for teammates." },
				{ id = "npcColor", kind = "color", name = "NPCs", default = Color3.fromRGB(240, 190, 92), tip = "Color for NPCs." },
				{ id = "espUnified", kind = "toggle", option = true, name = "One color for everything", tip = "Uses the color below for all ESP instead of the three above." },
				{ id = "espColor", kind = "color", name = "ESP color", default = Color3.fromRGB(94, 214, 160), tip = "Color wheel for all ESP. Turn on One color for everything to use it." },
				{ id = "espRainbow", kind = "toggle", option = true, name = "RGB cycle", tip = "All ESP cycles through every hue. Overrides the other colors." },
			},
		},
		{
			name = "Crosshair",
			items = {
				{ id = "crosshair", kind = "toggle", name = "Custom crosshair", tip = "Replaces the cursor with your own crosshair.", start = startCrosshair },
				{ id = "crosshairSize", kind = "slider", name = "Length", min = 1, max = 30, default = 7, suffix = " px", tip = "Length of each arm." },
				{ id = "crosshairGap", kind = "slider", name = "Gap", min = 0, max = 20, default = 4, suffix = " px", tip = "Space around the center." },
				{ id = "crosshairThickness", kind = "slider", name = "Thickness", min = 1, max = 6, default = 2, suffix = " px", tip = "Thickness of each arm." },
				{ id = "crosshairDot", kind = "toggle", option = true, name = "Center dot", default = false, tip = "Adds a dot in the middle." },
				{ id = "crosshairColor", kind = "color", name = "Color", default = Color3.fromRGB(236, 236, 239), tip = "Crosshair color." },
			},
		},
		{
			name = "World",
			items = {
				{ id = "fullbright", kind = "toggle", name = "Fullbright", tip = "Lights the whole map evenly.", start = startFullbright },
				{ id = "noFog", kind = "toggle", name = "Remove fog", tip = "Clears fog and atmospheric haze.", start = startNoFog },
				{ id = "noShadows", kind = "toggle", name = "Remove shadows", tip = "Turns off sun shadows. Can also improve performance.", start = startNoShadows },
			},
		},
	},
}
