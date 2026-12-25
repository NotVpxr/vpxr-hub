--!nonstrict
--[[
	Reusable controls. Each builder takes (item, parent) and returns the height it used.
	All of them read and write through the Registry, so a control always shows the true value
	whether it was changed by click, keybind, profile load or the server.
	To add a control type: add a builder here and a matching case in Registry.normalize.
]]
local Core = script.Parent.Parent.Core
local Keybinds = require(Core.Keybinds)
local Registry = require(Core.Registry)
local Icons = require(script.Parent.Icons)
local Layer = require(script.Parent.Layer)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local Tooltip = require(script.Parent.Tooltip)

local Components = {}
local builders = {}
local ROW, PAD = 34, 12

local function row(item, parent, height)
	local frame = Theme.new("TextButton", {
		Name = item.id,
		BackgroundColor3 = Theme.hover,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		Selectable = item.kind == "toggle",
		corner = 6,
		Parent = parent,
	})
	Tooltip.attach(frame, item.tip)
	return frame
end

local function label(item, parent, rightSpace)
	return Theme.new("TextLabel", {
		Position = UDim2.fromOffset(PAD, 0),
		Size = UDim2.new(1, -PAD - rightSpace, 0, ROW),
		Text = item.name,
		TextColor3 = Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = parent,
	})
end

-- A small box on the right of a row that brightens on hover.
local function box(class, parent, width, offset)
	local item = Theme.new(class, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -(offset or PAD), 0, ROW / 2),
		Size = UDim2.fromOffset(width, 24),
		BackgroundColor3 = Theme.control,
		TextSize = 14,
		corner = 5,
		Parent = parent,
	})
	item.MouseEnter:Connect(function()
		Theme.tween(item, 0.12, { BackgroundColor3 = Theme.hover })
	end)
	item.MouseLeave:Connect(function()
		Theme.tween(item, 0.12, { BackgroundColor3 = Theme.control })
	end)
	return item
end

local function follow(id, fn)
	Registry.observe(id, fn)
end

local function keyChip(keyId, parent, width, offset, emptyText)
	local chip = box("TextButton", parent, width, offset)
	chip.TextTruncate = Enum.TextTruncate.AtEnd
	local function show()
		local key = Registry.get(keyId)
		chip.Text = if key == "None" then emptyText else Keybinds.label(key)
		chip.TextColor3 = if key == "None" then Theme.faint else Theme.text
	end
	follow(keyId, show)
	chip.Activated:Connect(function()
		chip.Text = "..."
		chip.TextColor3 = Theme.accent
		Keybinds.capture(function(key)
			if key and not (key == "None" and keyId == "menuKey") then
				Registry.set(keyId, key)
			end
			show()
		end)
	end)
	return chip
end

function builders.toggle(item, parent)
	local frame = row(item, parent, ROW)
	local hasKey = not Layer.touchOnly() and not item.option
	local text = label(item, frame, if hasKey then 104 else 56)
	local track = Theme.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -PAD, 0.5, 0),
		Size = UDim2.fromOffset(32, 18),
		corner = 9,
		Parent = frame,
	})
	local knob = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(12, 12),
		corner = 6,
		Parent = track,
	})
	if hasKey then
		local chip = keyChip("key_" .. item.id, frame, 42, PAD + 40, "Bind")
		Tooltip.attach(chip, "Click, then press a key. Backspace clears it, Escape cancels.")
	end
	local first = true
	local function show()
		local on = Registry.get(item.id)
		local time = if first then 0 else 0.2
		first = false
		Theme.tween(track, time, { BackgroundColor3 = if on then Theme.accent else Theme.hover })
		Theme.tween(knob, time, {
			Position = UDim2.new(0, if on then 23 else 9, 0.5, 0),
			BackgroundColor3 = if on then Theme.contrast(Theme.accent) else Theme.muted,
		})
		Theme.tween(text, time, { TextColor3 = if on then Theme.text else Theme.muted })
	end
	follow(item.id, show)
	Theme.AccentChanged:Connect(show)
	frame.MouseEnter:Connect(function()
		Theme.tween(frame, 0.12, { BackgroundTransparency = 0.6 })
	end)
	frame.MouseLeave:Connect(function()
		Theme.tween(frame, 0.2, { BackgroundTransparency = 1 })
	end)
	frame.Activated:Connect(function()
		Registry.toggle(item.id)
	end)
	return ROW
end

function builders.slider(item, parent)
	local HEIGHT = 46
	local frame = row(item, parent, HEIGHT)
	label(item, frame, 80).Size = UDim2.new(1, -PAD - 80, 0, 28)
	local valueBox = Theme.new("TextBox", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, 0),
		Size = UDim2.fromOffset(72, 28),
		BackgroundTransparency = 1,
		ClearTextOnFocus = true,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})
	local track = Theme.new("Frame", {
		Position = UDim2.fromOffset(PAD, 32),
		Size = UDim2.new(1, -PAD * 2, 0, 4),
		BackgroundColor3 = Theme.hover,
		corner = 2,
		Parent = frame,
	})
	local fill = Theme.new("Frame", { accent = "BackgroundColor3", corner = 2, Parent = track })
	local knob = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Theme.text,
		corner = 6,
		Parent = track,
	})
	local function show()
		local value = Registry.get(item.id)
		local alpha = (value - item.min) / (item.max - item.min)
		valueBox.Text = string.format("%g", value) .. (item.suffix or "")
		Theme.tween(fill, 0.12, { Size = UDim2.fromScale(alpha, 1) })
		Theme.tween(knob, 0.12, { Position = UDim2.fromScale(alpha, 0.5) })
	end
	follow(item.id, show)
	valueBox.FocusLost:Connect(function()
		local number = tonumber((valueBox.Text:match("%-?[%d%.]+")))
		if number then
			Registry.set(item.id, number)
		end
		show()
	end)
	local function update(point)
		local alpha = (point.X - Layer.positionOf(track).X) / math.max(track.AbsoluteSize.X, 1)
		Registry.set(item.id, item.min + math.clamp(alpha, 0, 1) * (item.max - item.min))
	end
	local scroller = nil
	Layer.drag(frame, {
		begin = function(point)
			if point.Y < Layer.positionOf(track).Y - 9 * Layer.scale then
				return false -- pressed the label, not the track
			end
			scroller = frame:FindFirstAncestorOfClass("ScrollingFrame")
			if scroller then
				scroller.ScrollingEnabled = false
			end
			Tooltip.hide()
			Theme.tween(knob, 0.12, { Size = UDim2.fromOffset(15, 15) })
			update(point)
			return true
		end,
		move = function(_, point)
			update(point)
		end,
		finish = function()
			if scroller then
				scroller.ScrollingEnabled = true
			end
			Theme.tween(knob, 0.15, { Size = UDim2.fromOffset(12, 12) })
		end,
	})
	return HEIGHT
end

function builders.dropdown(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 160)
	local button = box("TextButton", frame, 144)
	local text = Theme.new("TextLabel", {
		Position = UDim2.fromOffset(9, 0),
		Size = UDim2.new(1, -30, 1, 0),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = button,
	})
	Icons.new("chevron", 12, Theme.muted, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Parent = button,
	})
	follow(item.id, function()
		local value = Registry.get(item.id)
		text.Text = if value == "" then "None" else value
	end)
	button.Activated:Connect(function()
		local options = if item.dynamic then item.dynamic() else item.options
		if #options == 0 then
			Registry.Notice:Fire(item.name, item.emptyText or "Nothing to choose yet")
			return
		end
		Popup.list(button, options, Registry.get(item.id), function(choice)
			Registry.set(item.id, choice)
		end)
	end)
	return ROW
end

function builders.color(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 60)
	local swatch = Theme.new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -PAD, 0.5, 0),
		Size = UDim2.fromOffset(32, 18),
		corner = 5,
		stroke = Theme.border,
		Parent = frame,
	})
	follow(item.id, function()
		swatch.BackgroundColor3 = Registry.get(item.id)
	end)
	local function open()
		Popup.colorWheel(swatch, Registry.get(item.id), function(color)
			Registry.set(item.id, color)
		end)
	end
	swatch.Activated:Connect(open)
	frame.Activated:Connect(open)
	return ROW
end

function builders.keybind(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 100)
	keyChip(item.id, frame, 84, PAD, "None")
	return ROW
end

function builders.text(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 160)
	local input = box("TextBox", frame, 144)
	input.ClearTextOnFocus = false
	input.PlaceholderText = item.placeholder or ""
	input.PlaceholderColor3 = Theme.faint
	input.TextTruncate = Enum.TextTruncate.AtEnd
	follow(item.id, function()
		input.Text = Registry.get(item.id)
	end)
	input.FocusLost:Connect(function()
		Registry.set(item.id, input.Text:sub(1, 48))
		input.Text = Registry.get(item.id)
	end)
	return ROW
end

function builders.button(item, parent)
	local frame = row(item, parent, ROW + 4)
	local button = Theme.new("TextButton", {
		Position = UDim2.fromOffset(PAD, 4),
		Size = UDim2.new(1, -PAD * 2, 0, 30),
		BackgroundColor3 = Theme.control,
		Font = Theme.fontMedium,
		Text = item.name,
		corner = 6,
		Parent = frame,
	})
	button.MouseEnter:Connect(function()
		Theme.tween(button, 0.12, { BackgroundColor3 = Theme.hover })
	end)
	button.MouseLeave:Connect(function()
		Theme.tween(button, 0.12, { BackgroundColor3 = Theme.control })
	end)
	local busy, armedUntil = false, 0
	button.Activated:Connect(function()
		if busy then
			return
		end
		if item.confirm and os.clock() > armedUntil then
			armedUntil = os.clock() + 3
			button.Text = "Press again to confirm"
			button.TextColor3 = Theme.accent
			task.delay(3, function()
				button.Text = item.name
				button.TextColor3 = Theme.text
			end)
			return
		end
		armedUntil = 0
		busy = true
		button.Text = item.name
		button.TextColor3 = Theme.text
		item.run()
		busy = false
	end)
	return ROW + 4
end

function Components.build(item, parent)
	return builders[item.kind](item, parent)
end

-- A titled panel of controls. Returns (frame, height).
function Components.section(section, parent)
	local HEADER, BOTTOM = 34, 8
	local frame = Theme.new("Frame", {
		Name = section.name,
		BackgroundColor3 = Theme.panel,
		surface = 0.8,
		corner = 8,
		stroke = Theme.border,
		Parent = parent,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(PAD, 2),
		Size = UDim2.new(1, -PAD * 2, 0, HEADER - 2),
		Font = Theme.fontBold,
		Text = section.name,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	})
	local y = HEADER
	for _, item in section.items do
		local height = Components.build(item, frame)
		frame:FindFirstChild(item.id).Position = UDim2.fromOffset(0, y)
		y += height
	end
	return frame, y + BOTTOM
end

return Components
