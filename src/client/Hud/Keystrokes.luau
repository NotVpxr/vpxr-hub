--!nonstrict
local UserInputService = game:GetService("UserInputService")
local Theme = require(script.Parent.Parent.UI.Theme)

local KEYS = { -- name, label, x, y, width
	{ "W", "W", 44, 8, 32 }, { "A", "A", 8, 44, 32 }, { "S", "S", 44, 44, 32 }, { "D", "D", 80, 44, 32 },
	{ "MouseButton1", "LMB", 8, 80, 50 }, { "MouseButton2", "RMB", 62, 80, 50 }, { "Space", "Space", 8, 116, 104 },
}

return {
	id = "hudKeystrokes",
	order = 10,
	name = "Keystrokes",
	tip = "Shows the movement keys and mouse buttons you press.",
	size = Vector2.new(120, 150),
	position = Vector2.new(0.99, 0.75),
	build = function(maid, body)
		local caps = {}
		for _, key in KEYS do
			caps[key[1]] = Theme.new("TextLabel", {
				Position = UDim2.fromOffset(key[3], key[4]),
				Size = UDim2.fromOffset(key[5], if key[1] == "Space" then 26 else 32),
				BackgroundTransparency = 0,
				BackgroundColor3 = Theme.control,
				Font = Theme.fontMedium,
				Text = key[2],
				TextSize = 14,
				TextColor3 = Theme.muted,
				corner = 5,
				Parent = body,
			})
		end
		local function set(input, down)
			local cap = caps[input.KeyCode.Name] or caps[input.UserInputType.Name]
			if cap then
				Theme.tween(cap, if down then 0.05 else 0.2, {
					BackgroundColor3 = if down then Theme.accent else Theme.control,
					TextColor3 = if down then Theme.contrast(Theme.accent) else Theme.muted,
				})
			end
		end
		maid:Add(UserInputService.InputBegan:Connect(function(input)
			set(input, true)
		end))
		maid:Add(UserInputService.InputEnded:Connect(function(input)
			set(input, false)
		end))
	end,
}
