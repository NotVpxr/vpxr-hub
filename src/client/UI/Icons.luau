--!nonstrict
-- Line icons drawn from frames on a 24x24 grid: no image uploads, sharp at any size, tintable.
-- Shapes: { "path", x1, y1, x2, y2, ... }, { "circle", cx, cy, r }, { "dot", cx, cy, r },
--         { "rect", x, y, w, h, corner }
local Theme = require(script.Parent.Theme)

local Icons = {}

local SHAPES = {
	combat = {
		{ "circle", 12, 12, 7 }, { "path", 12, 2, 12, 8 }, { "path", 12, 16, 12, 22 },
		{ "path", 2, 12, 8, 12 }, { "path", 16, 12, 22, 12 },
	},
	visuals = { { "path", 2, 12, 7, 7, 17, 7, 22, 12, 17, 17, 7, 17, 2, 12 }, { "circle", 12, 12, 2.5 } },
	movement = { { "path", 5, 5, 12, 12, 5, 19 }, { "path", 12, 5, 19, 12, 12, 19 } },
	character = { { "circle", 12, 7, 4 }, { "path", 4, 21, 5, 17, 9, 15, 15, 15, 19, 17, 20, 21 } },
	camera = { { "rect", 2, 7, 20, 13, 3 }, { "circle", 12, 13.5, 3.5 }, { "path", 7, 7, 9, 4, 15, 4, 17, 7 } },
	feedback = { { "path", 13, 2, 5, 13, 12, 13, 11, 22, 19, 10, 12, 10, 13, 2 } },
	hud = {
		{ "rect", 3, 3, 7, 10, 1 }, { "rect", 14, 3, 7, 5, 1 },
		{ "rect", 14, 12, 7, 9, 1 }, { "rect", 3, 17, 7, 4, 1 },
	},
	profiles = { { "path", 3, 19, 3, 5, 9, 5, 11, 8, 21, 8, 21, 19, 3, 19 } },
	settings = {
		{ "path", 3, 6, 21, 6 }, { "path", 3, 12, 21, 12 }, { "path", 3, 18, 21, 18 },
		{ "dot", 8, 6, 3 }, { "dot", 16, 12, 3 }, { "dot", 10, 18, 3 },
	},
	search = { { "circle", 10.5, 10.5, 6.5 }, { "path", 15.5, 15.5, 21, 21 } },
	close = { { "path", 6, 6, 18, 18 }, { "path", 18, 6, 6, 18 } },
	minimize = { { "path", 5, 12, 19, 12 } },
	chevron = { { "path", 6, 9, 12, 15, 18, 9 } },
	check = { { "path", 5, 12, 10, 17, 19, 7 } },
	menu = { { "path", 4, 6, 20, 6 }, { "path", 4, 12, 20, 12 }, { "path", 4, 18, 20, 18 } },
}

function Icons.new(name, size, color, props)
	local unit = size / 24
	local weight = math.max(1.4, 2 * unit)
	local icon = Theme.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size) })
	local function fill(x, y, w, h, rotation, corner)
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			Rotation = rotation,
			BackgroundColor3 = color,
			corner = corner,
			Parent = icon,
		})
	end
	local function outline(x, y, w, h, corner)
		local frame = Theme.new("Frame", {
			Position = UDim2.fromOffset(x * unit, y * unit),
			Size = UDim2.fromOffset(w * unit, h * unit),
			BackgroundTransparency = 1,
			corner = corner * unit,
			stroke = color,
			Parent = icon,
		})
		frame.UIStroke.Thickness = weight
	end
	for _, shape in SHAPES[name] do
		local kind = shape[1]
		if kind == "path" then
			for i = 2, #shape - 3, 2 do
				local a = Vector2.new(shape[i], shape[i + 1]) * unit
				local b = Vector2.new(shape[i + 2], shape[i + 3]) * unit
				local delta, middle = b - a, (a + b) / 2
				local angle = math.deg(math.atan2(delta.Y, delta.X))
				fill(middle.X, middle.Y, delta.Magnitude + weight, weight, angle, weight / 2)
			end
		elseif kind == "circle" then
			outline(shape[2] - shape[4], shape[3] - shape[4], shape[4] * 2, shape[4] * 2, shape[4])
		elseif kind == "dot" then
			local d = shape[4] * 2 * unit
			fill(shape[2] * unit, shape[3] * unit, d, d, 0, d / 2)
		elseif kind == "rect" then
			outline(shape[2], shape[3], shape[4], shape[5], shape[6])
		end
	end
	for key, value in props or {} do
		icon[key] = value
	end
	return icon
end

function Icons.tint(icon, color, duration)
	for _, item in icon:GetDescendants() do
		if item:IsA("UIStroke") then
			Theme.tween(item, duration or 0.2, { Color = color })
		elseif item:IsA("Frame") and item.BackgroundTransparency < 1 then
			Theme.tween(item, duration or 0.2, { BackgroundColor3 = color })
		end
	end
end

return Icons
