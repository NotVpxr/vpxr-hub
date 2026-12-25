--!nonstrict
-- One shared tooltip. Hover with a mouse, or hold on touch.
local TextService = game:GetService("TextService")

local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)

local Tooltip = {}
local WIDTH = 230

local frame = Theme.new("Frame", {
	Name = "Tooltip",
	BackgroundColor3 = Theme.control,
	Visible = false,
	ZIndex = 50,
	corner = 6,
	stroke = Theme.hover,
	Parent = Layer.overlay,
})
local label = Theme.new("TextLabel", {
	Position = UDim2.fromOffset(10, 7),
	Size = UDim2.new(1, -20, 1, -14),
	TextSize = 14,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	Parent = frame,
})
local scale = Theme.new("UIScale", { Parent = frame })
local token = 0

function Tooltip.hide()
	token += 1
	frame.Visible = false
end

local function show(target, text)
	local bounds = TextService:GetTextSize(text, 14, Theme.font, Vector2.new(WIDTH - 20, 400))
	local size = Vector2.new(bounds.X + 22, bounds.Y + 16)
	label.Text = text
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	scale.Scale = Layer.scale
	local at = Layer.positionOf(target)
	local screen = Layer.overlay.AbsoluteSize
	local real = size * Layer.scale
	local y = at.Y + target.AbsoluteSize.Y + 4
	if y + real.Y > screen.Y - 8 then
		y = at.Y - real.Y - 4
	end
	local x = math.clamp(at.X + 8, 8, math.max(8, screen.X - real.X - 8))
	frame.Position = UDim2.fromOffset(x, y - 4)
	frame.Visible = true
	Theme.tween(frame, 0.15, { Position = UDim2.fromOffset(x, y) })
end

function Tooltip.attach(target, text)
	if not text then
		return
	end
	local function schedule(delay)
		token += 1
		local mine = token
		task.delay(delay, function()
			if token == mine and target:IsDescendantOf(game) then
				show(target, text)
			end
		end)
	end
	target.MouseEnter:Connect(function()
		if not Layer.touchOnly() then
			schedule(0.45)
		end
	end)
	target.MouseLeave:Connect(Tooltip.hide)
	target.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			schedule(0.5)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			Tooltip.hide()
		end
	end)
	target.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			Tooltip.hide()
		end
	end)
end

return Tooltip
