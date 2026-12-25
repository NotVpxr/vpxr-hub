--!nonstrict
-- Reads the attributes WeaponService keeps on the player.
local player = game:GetService("Players").LocalPlayer
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

local function stat(name)
	return player:GetAttribute(name) or 0
end

return {
	id = "hudStats",
	order = 6,
	name = "Combat stats",
	tip = "Kills, deaths, accuracy and kill streak for this session.",
	size = Vector2.new(264, 52),
	position = Vector2.new(0.5, 0.02),
	build = function(maid, body)
		local values = {}
		for index, title in { "Kills", "Deaths", "Accuracy", "Streak" } do
			local x = UDim2.new((index - 1) / 4, 0, 0, 0)
			values[title] = HudElement.text(body, {
				Position = x + UDim2.fromOffset(0, 7),
				Size = UDim2.new(0.25, 0, 0, 20),
				Font = Theme.fontBold,
				TextSize = 18,
				TextXAlignment = Enum.TextXAlignment.Center,
			})
			HudElement.text(body, {
				Position = x + UDim2.fromOffset(0, 27),
				Size = UDim2.new(0.25, 0, 0, 16),
				Text = title,
				TextSize = 13,
				TextColor3 = Theme.muted,
				TextXAlignment = Enum.TextXAlignment.Center,
			})
		end
		local function update()
			local shots, hits = stat("VpxrShots"), stat("VpxrHits")
			values.Kills.Text = tostring(stat("VpxrKills"))
			values.Deaths.Text = tostring(stat("VpxrDeaths"))
			values.Accuracy.Text = if shots > 0 then math.min(100, math.round(hits / shots * 100)) .. "%" else "0%"
			values.Streak.Text = tostring(stat("VpxrStreak"))
		end
		update()
		maid:Add(player.AttributeChanged:Connect(function(name)
			if name:sub(1, 4) == "Vpxr" then
				update()
			end
		end))
	end,
}
