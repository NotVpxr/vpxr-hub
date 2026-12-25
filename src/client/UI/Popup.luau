--!nonstrict
-- Popups anchored to a control: dropdown lists and the color wheel. One open at a time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Maid = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Maid)
local Icons = require(script.Parent.Icons)
local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)

local Popup = {}
local openMaid = nil

function Popup.close()
	if openMaid then
		local maid = openMaid
		openMaid = nil
		maid:Clean()
	end
end

-- Opens an empty panel next to anchor and returns (panel, maid).
function Popup.open(anchor, width, height)
	Popup.close()
	local maid = Maid.new()
	openMaid = maid
	local blocker = Theme.new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = Layer.overlay,
	})
	blocker.Activated:Connect(Popup.close)
	local scale = Layer.scale
	local at, size = Layer.positionOf(anchor), anchor.AbsoluteSize
	local screen = Layer.overlay.AbsoluteSize
	local below = at.Y + size.Y + 4 + height * scale <= screen.Y - 8
	local y = if below then at.Y + size.Y + 4 else math.max(8, at.Y - 4 - height * scale)
	local x = math.clamp(at.X + size.X - width * scale, 8, math.max(8, screen.X - width * scale - 8))
	-- A button, not a Frame: only buttons stop a click from also activating the blocker behind.
	local panel = Theme.new("TextButton", {
		ClipsDescendants = true,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 0),
		BackgroundColor3 = Theme.panel,
		ZIndex = 21,
		corner = 8,
		stroke = Theme.hover,
		Parent = Layer.overlay,
	})
	Theme.new("UIScale", { Scale = scale, Parent = panel })
	Theme.tween(panel, 0.22, { Size = UDim2.fromOffset(width, height) })
	maid:Add(function()
		blocker:Destroy()
		Theme.tween(panel, 0.14, { Size = UDim2.fromOffset(width, 0) }, Enum.EasingStyle.Quad)
		Theme.after(0.14, function()
			panel:Destroy()
		end)
	end)
	return panel, maid
end

function Popup.list(anchor, options, selected, choose)
	local rowHeight, visible = 30, math.min(#options, 7)
	local panel = Popup.open(anchor, math.max(anchor.AbsoluteSize.X / Layer.scale, 170), visible * rowHeight + 8)
	local scroller = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 0, visible * rowHeight),
		CanvasSize = UDim2.fromOffset(0, #options * rowHeight),
		ScrollBarThickness = if #options > visible then 3 else 0,
		ScrollBarImageColor3 = Theme.faint,
		Parent = panel,
	})
	for index, option in options do
		local isSelected = option == selected
		local row = Theme.new("TextButton", {
			Position = UDim2.fromOffset(0, (index - 1) * rowHeight),
			Size = UDim2.new(1, 0, 0, rowHeight),
			BackgroundColor3 = Theme.hover,
			BackgroundTransparency = 1,
			corner = 5,
			Parent = scroller,
		})
		Theme.new("TextLabel", {
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.new(1, -32, 1, 0),
			Text = option,
			TextColor3 = if isSelected then Theme.text else Theme.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		if isSelected then
			Icons.new("check", 14, Theme.accent, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Parent = row,
			})
		end
		row.MouseEnter:Connect(function()
			Theme.tween(row, 0.1, { BackgroundTransparency = 0 })
		end)
		row.MouseLeave:Connect(function()
			Theme.tween(row, 0.1, { BackgroundTransparency = 1 })
		end)
		row.Activated:Connect(function()
			Popup.close()
			choose(option)
		end)
	end
end

-- Hue ring around a saturation/value square, plus a hex field.
function Popup.colorWheel(anchor, initial, changed)
	local DIAMETER, RING, SQUARE, PAD, SEGMENTS = 200, 18, 108, 14, 96
	local panel, maid = Popup.open(anchor, DIAMETER + PAD * 2, DIAMETER + PAD * 3 + 30)
	local hue, saturation, value = initial:ToHSV()

	local wheel = Theme.new("TextButton", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(PAD, PAD),
		Size = UDim2.fromOffset(DIAMETER, DIAMETER),
		Parent = panel,
	})
	local middle = DIAMETER / 2
	local radius = middle - RING / 2
	local segmentLength = math.ceil(math.pi * DIAMETER / SEGMENTS) + 1
	for i = 0, SEGMENTS - 1 do
		local angle = i / SEGMENTS * math.pi * 2
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(middle + math.cos(angle) * radius, middle + math.sin(angle) * radius),
			Size = UDim2.fromOffset(RING, segmentLength),
			Rotation = math.deg(angle),
			BackgroundColor3 = Color3.fromHSV(i / SEGMENTS, 1, 1),
			Parent = wheel,
		})
	end
	local square = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SQUARE, SQUARE),
		corner = 4,
		Parent = wheel,
	})
	local function shade(color, rotation)
		local overlay = Theme.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, corner = 4, Parent = square })
		Theme.new("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new(0, 1), Parent = overlay })
	end
	shade(Color3.new(1, 1, 1), 0) -- white on the left
	shade(Color3.new(0, 0, 0), -90) -- black at the bottom
	local function knob(parent)
		local dot = Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(14, 14),
			ZIndex = 5,
			corner = 7,
			stroke = Color3.new(1, 1, 1),
			Parent = parent,
		})
		dot.UIStroke.Thickness = 2
		return dot
	end
	local hueKnob, shadeKnob = knob(wheel), knob(square)
	local swatch = Theme.new("Frame", {
		Position = UDim2.fromOffset(PAD, DIAMETER + PAD * 2),
		Size = UDim2.fromOffset(46, 30),
		corner = 6,
		Parent = panel,
	})
	local hex = Theme.new("TextBox", {
		Position = UDim2.fromOffset(PAD + 54, DIAMETER + PAD * 2),
		Size = UDim2.fromOffset(DIAMETER - 54, 30),
		BackgroundColor3 = Theme.control,
		ClearTextOnFocus = false,
		corner = 6,
		Parent = panel,
	})

	local function render()
		local color = Color3.fromHSV(hue, saturation, value)
		local angle = hue * math.pi * 2
		square.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		hueKnob.Position = UDim2.fromOffset(middle + math.cos(angle) * radius, middle + math.sin(angle) * radius)
		hueKnob.BackgroundColor3 = square.BackgroundColor3
		shadeKnob.Position = UDim2.fromScale(saturation, 1 - value)
		shadeKnob.BackgroundColor3 = color
		swatch.BackgroundColor3 = color
		hex.Text = "#" .. color:ToHex():upper()
		return color
	end
	render()

	local mode = nil
	local function update(point)
		local center = Layer.positionOf(wheel) + wheel.AbsoluteSize / 2
		local offset = (point - center) / Layer.scale
		if mode == "hue" then
			hue = (math.atan2(offset.Y, offset.X) / (math.pi * 2)) % 1
		else
			saturation = math.clamp(offset.X / SQUARE + 0.5, 0, 1)
			value = 1 - math.clamp(offset.Y / SQUARE + 0.5, 0, 1)
		end
		changed(render())
	end
	maid:Add(Layer.drag(wheel, {
		begin = function(point)
			local center = Layer.positionOf(wheel) + wheel.AbsoluteSize / 2
			local offset = (point - center) / Layer.scale
			if offset.Magnitude >= middle - RING - 4 and offset.Magnitude <= middle + 4 then
				mode = "hue"
			elseif math.max(math.abs(offset.X), math.abs(offset.Y)) <= SQUARE / 2 + 4 then
				mode = "shade"
			else
				return false
			end
			update(point)
			return true
		end,
		move = function(_, point)
			update(point)
		end,
	}))
	hex.FocusLost:Connect(function()
		local ok, color = pcall(Color3.fromHex, hex.Text)
		if ok then
			hue, saturation, value = color:ToHSV()
			changed(color)
		end
		render()
	end)
end

return Popup
