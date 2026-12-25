--!nonstrict
--[[
	A draggable HUD panel. Definitions live in the Hud folder:
	{ id, order, name, tip, default?, size = Vector2, position = Vector2 (0..1 of the screen),
	  items = extra settings?, build(maid, body, resize) }
	resize(width, height) changes the panel's size, e.g. for lists.
]]
local Registry = require(script.Parent.Parent.Core.Registry)
local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)
local Window = require(script.Parent.Window)

local HudElement = {}
local get = Registry.get

function HudElement.mount(definition, maid)
	local id = definition.id
	local size = definition.size
	local frame = maid:Add(Theme.new("Frame", {
		Name = id,
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = Theme.window,
		corner = 8,
		stroke = Theme.border,
		Parent = Layer.hud,
	}))
	local scale = Theme.new("UIScale", { Parent = frame })

	-- Position is stored as a fraction of the free screen space, so it survives resolution
	-- changes, different devices and changes to the element's own size.
	local function place()
		local x, y = get(id .. "Position"):match("^([%d%.]+),([%d%.]+)$")
		x, y = tonumber(x) or definition.position.X, tonumber(y) or definition.position.Y
		x, y = math.clamp(x, 0, 1), math.clamp(y, 0, 1)
		local free = Layer.hud.AbsoluteSize - size * scale.Scale
		frame.Position = UDim2.fromOffset(math.max(free.X * x, 0), math.max(free.Y * y, 0))
	end
	local function resize(width, height)
		if width ~= size.X or height ~= size.Y then
			size = Vector2.new(width, height)
			frame.Size = UDim2.fromOffset(width, height)
			place()
		end
	end
	maid:Add(Registry.observe({ id .. "Position", id .. "Scale", id .. "Background" }, function()
		scale.Scale = get(id .. "Scale") / 100
		local opacity = get(id .. "Background") / 100
		frame.BackgroundTransparency = 1 - opacity
		frame.UIStroke.Transparency = 1 - opacity
		place()
	end))
	maid:Add(Layer.hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))

	-- Panels ignore the mouse during play and become draggable while the menu is open.
	local function editable()
		frame.Active = Window.isOpen()
		frame.UIStroke.Color = if Window.isOpen() then Theme.faint else Theme.border
	end
	editable()
	maid:Add(Window.Toggled:Connect(editable))
	local from = nil
	maid:Add(Layer.drag(frame, {
		begin = function()
			if not Window.isOpen() then
				return false
			end
			from = frame.Position
			return true
		end,
		move = function(delta)
			local free = Layer.hud.AbsoluteSize - size * scale.Scale
			local x = math.clamp((from.X.Offset + delta.X) / math.max(free.X, 1), 0, 1)
			local y = math.clamp((from.Y.Offset + delta.Y) / math.max(free.Y, 1), 0, 1)
			Registry.set(id .. "Position", string.format("%.4f,%.4f", x, y))
		end,
	}))

	definition.build(maid, frame, resize)
end

-- Run fn now and then every interval seconds until the maid is cleaned.
function HudElement.every(maid, interval, fn)
	fn()
	maid:Add(task.spawn(function()
		while true do
			task.wait(interval)
			fn()
		end
	end))
end

function HudElement.text(parent, props)
	local all = {
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = parent,
	}
	for key, value in props do
		all[key] = value
	end
	return Theme.new("TextLabel", all)
end

function HudElement.title(parent, text)
	return HudElement.text(parent, {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 18),
		Font = Theme.fontBold,
		Text = text,
	})
end

return HudElement
