--!nonstrict
-- Toast stack in the bottom-right corner.
local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)

local Notifications = {}
local WIDTH, HEIGHT, GAP, MAX = 250, 50, 8, 5

local holder = Theme.new("Frame", {
	Name = "Notifications",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -16, 1, -16),
	Size = UDim2.fromOffset(WIDTH, 400),
	Parent = Layer.overlay,
})
local scale = Theme.new("UIScale", { Parent = holder })
local toasts = {}

local function layout()
	for index, toast in toasts do
		Theme.tween(toast.frame, 0.3, { Position = UDim2.new(0, 0, 1, -(HEIGHT + GAP) * (#toasts - index)) })
	end
end

local function dismiss(toast)
	local index = table.find(toasts, toast)
	if not index then
		return
	end
	table.remove(toasts, index)
	local y = toast.frame.Position.Y
	Theme.tween(toast.frame, 0.25, { Position = UDim2.new(1, 40, y.Scale, y.Offset) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Theme.after(0.25, function()
		toast.frame:Destroy()
	end)
	layout()
end

-- tone: "on" (accent), "off" (grey) or "info"
function Notifications.push(title, body, tone)
	scale.Scale = Layer.scale
	-- Phones: fewer toasts, at the top, clear of the jump and action buttons.
	local phone = Layer.overlay.AbsoluteSize.Y < 500
	local bottom = ((HEIGHT + GAP) * 2 + 4) * Layer.scale
	holder.Position = if phone then UDim2.new(0.5, WIDTH * Layer.scale / 2, 0, bottom) else UDim2.new(1, -16, 1, -16)
	local frame = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(1, 40, 1, 0),
		Size = UDim2.new(1, 0, 0, HEIGHT),
		BackgroundColor3 = Theme.panel,
		corner = 8,
		stroke = Theme.border,
		Parent = holder,
	})
	Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = if tone == "off" then Theme.faint else Theme.accent,
		corner = 3,
		Parent = frame,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(30, 8),
		Size = UDim2.new(1, -42, 0, 17),
		Font = Theme.fontMedium,
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(30, 25),
		Size = UDim2.new(1, -42, 0, 16),
		Text = body or "",
		TextSize = 14,
		TextColor3 = Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	local toast = { frame = frame }
	table.insert(toasts, toast)
	while #toasts > (if phone then 2 else MAX) do
		dismiss(toasts[1])
	end
	layout()
	task.delay(3, dismiss, toast)
end

return Notifications
