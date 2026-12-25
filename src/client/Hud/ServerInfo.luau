--!nonstrict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Net)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudServer",
	order = 9,
	name = "Server information",
	tip = "Players, uptime, place version and server ID.",
	size = Vector2.new(200, 106),
	position = Vector2.new(0.2, 0.98),
	build = function(maid, body)
		HudElement.title(body, "Server")
		local function line(index, title)
			local position, size = UDim2.fromOffset(12, 8 + index * 18), UDim2.new(1, -24, 0, 18)
			HudElement.text(body, { Position = position, Size = size, Text = title, TextColor3 = Theme.muted })
			return HudElement.text(body, { Position = position, Size = size, TextXAlignment = Enum.TextXAlignment.Right })
		end
		local players, uptime = line(1, "Players"), line(2, "Uptime")
		line(3, "Version").Text = tostring(game.PlaceVersion)
		line(4, "Server ID").Text = if RunService:IsStudio() then "Studio" else game.JobId:sub(1, 8)
		HudElement.every(maid, 1, function()
			players.Text = `{#Players:GetPlayers()} / {Players.MaxPlayers}`
			local started = Net.folder:GetAttribute("StartedAt") or workspace:GetServerTimeNow()
			local seconds = math.max(0, math.floor(workspace:GetServerTimeNow() - started))
			uptime.Text = string.format("%d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
		end)
	end,
}
