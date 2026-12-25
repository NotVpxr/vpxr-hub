--!nonstrict
-- Colors, fonts, instance creation and tweening. Every visual module goes through here, so
-- accent color, menu transparency and animation speed apply everywhere at once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Signal = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Signal)

local Theme = {}

local rgb = Color3.fromRGB
Theme.window = rgb(13, 13, 15)
Theme.panel = rgb(20, 20, 23)
Theme.control = rgb(31, 31, 35)
Theme.hover = rgb(41, 41, 46)
Theme.border = rgb(38, 38, 43)
Theme.text = rgb(236, 236, 239)
Theme.muted = rgb(150, 150, 159)
Theme.faint = rgb(104, 104, 113)
Theme.accent = rgb(94, 214, 160)

Theme.font = Enum.Font.BuilderSans
Theme.fontMedium = Enum.Font.BuilderSansMedium
Theme.fontBold = Enum.Font.BuilderSansBold

Theme.AccentChanged = Signal.new()
Theme.speed = 1 -- 0 turns animation off

local accented = setmetatable({}, { __mode = "k" }) -- instance > property
local surfaces = setmetatable({}, { __mode = "k" }) -- instance > strength
local surfaceAlpha = 0

-- Create an instance. Extra keys: corner = px, stroke = Color3, accent = "Property",
-- surface = 0..1 (how strongly it follows the Menu Transparency setting).
function Theme.new(class, props, children)
	local inst = Instance.new(class)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		inst.Font = Theme.font
		inst.TextSize = 15
		inst.TextColor3 = Theme.text
		inst.Text = ""
		if inst:IsA("TextLabel") then
			inst.BackgroundTransparency = 1
		end
	end
	if inst:IsA("GuiButton") then
		inst.AutoButtonColor = false
	end
	local parent, corner, stroke, accent, surface
	for key, value in props do
		if key == "Parent" then
			parent = value
		elseif key == "corner" then
			corner = value
		elseif key == "stroke" then
			stroke = value
		elseif key == "accent" then
			accent = value
		elseif key == "surface" then
			surface = value
		else
			inst[key] = value
		end
	end
	if corner then
		local item = Instance.new("UICorner")
		item.CornerRadius = UDim.new(0, corner)
		item.Parent = inst
	end
	if stroke then
		local item = Instance.new("UIStroke")
		item.Color = stroke
		item.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		item.Parent = inst
	end
	if accent then
		accented[inst] = accent
		inst[accent] = Theme.accent
	end
	if surface then
		surfaces[inst] = surface
		inst.BackgroundTransparency = surfaceAlpha * surface
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	inst.Parent = parent
	return inst
end

function Theme.tween(inst, duration, props, style, direction)
	if Theme.speed <= 0 then
		for key, value in props do
			inst[key] = value
		end
		return nil
	end
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(
			duration / Theme.speed,
			style or Enum.EasingStyle.Quint,
			direction or Enum.EasingDirection.Out
		),
		props
	)
	tween:Play()
	return tween
end

-- Run fn after a tween of this duration would have finished.
function Theme.after(duration, fn)
	return task.delay(if Theme.speed <= 0 then 0 else duration / Theme.speed, fn)
end

function Theme.setAccent(color)
	Theme.accent = color
	for inst, property in accented do
		inst[property] = color
	end
	Theme.AccentChanged:Fire()
end

function Theme.setTransparency(alpha)
	surfaceAlpha = alpha
	for inst, strength in surfaces do
		inst.BackgroundTransparency = alpha * strength
	end
end

-- Black or white, whichever reads better on the given color.
function Theme.contrast(color)
	local luminance = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
	return if luminance > 0.55 then Theme.window else Color3.new(1, 1, 1)
end

return Theme
