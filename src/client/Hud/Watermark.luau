--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Config = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Config)
local Metrics = require(script.Parent.Parent.Core.Metrics)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudWatermark",
	order = 1,
	name = "Watermark",
	tip = "Hub name with FPS and ping.",
	default = true,
	size = Vector2.new(230, 30),
	position = Vector2.new(0.99, 0.02),
	build = function(maid, body, resize)
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(3, 12),
			accent = "BackgroundColor3",
			corner = 2,
			Parent = body,
		})
		HudElement.text(body, {
			Position = UDim2.fromOffset(20, 0),
			Size = UDim2.new(0, 90, 1, 0),
			Font = Theme.fontBold,
			Text = Config.HubName,
		})
		local offset = 28 + TextService:GetTextSize(Config.HubName, 14, Theme.fontBold, Vector2.new(400, 30)).X
		local stats = HudElement.text(body, {
			Position = UDim2.fromOffset(offset, 0),
			Size = UDim2.new(1, -offset - 10, 1, 0),
			TextColor3 = Theme.muted,
		})
		HudElement.every(maid, 0.5, function()
			stats.Text = `{Metrics.fps()} fps   {Metrics.ping()} ms`
		end)
		resize(offset + 112, 30)
	end,
}
