--!nonstrict
local Metrics = require(script.Parent.Parent.Core.Metrics)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudFps",
	order = 7,
	name = "FPS counter",
	tip = "Frames per second.",
	size = Vector2.new(74, 30),
	position = Vector2.new(0.93, 0.98),
	build = function(maid, body)
		local label = HudElement.text(body, {
			Size = UDim2.fromScale(1, 1),
			Font = Theme.fontBold,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		HudElement.every(maid, 0.5, function()
			label.Text = Metrics.fps() .. " fps"
		end)
	end,
}
