--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameAdapter = require(ReplicatedStorage:WaitForChild("VpxrHubShared").GameAdapter)
local Core = script.Parent.Parent.Core
local Character = require(Core.Character)
local Targeting = require(Core.Targeting)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudTarget",
	order = 3,
	name = "Target",
	tip = "The character your aim features would pick right now.",
	size = Vector2.new(240, 68),
	position = Vector2.new(0.5, 0.78),
	build = function(maid, body)
		local avatar = Theme.new("ImageLabel", {
			Position = UDim2.fromOffset(10, 10),
			Size = UDim2.fromOffset(48, 48),
			BackgroundColor3 = Theme.control,
			corner = 6,
			Parent = body,
		})
		-- NPCs have no avatar picture, so show their initial.
		local initial = Theme.new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			Font = Theme.fontBold,
			TextSize = 22,
			TextColor3 = Theme.muted,
			Parent = avatar,
		})
		local name = HudElement.text(body, {
			Position = UDim2.fromOffset(68, 9),
			Size = UDim2.new(1, -80, 0, 18),
			Font = Theme.fontBold,
		})
		local info = HudElement.text(body, {
			Position = UDim2.fromOffset(68, 26),
			Size = UDim2.new(1, -80, 0, 17),
			TextColor3 = Theme.muted,
		})
		local track = Theme.new("Frame", {
			Position = UDim2.fromOffset(68, 50),
			Size = UDim2.new(1, -80, 0, 5),
			BackgroundColor3 = Theme.hover,
			corner = 3,
			Parent = body,
		})
		local fill = Theme.new("Frame", {
			Size = UDim2.new(),
			accent = "BackgroundColor3",
			corner = 3,
			Parent = track,
		})
		local shown = false -- false = never drawn yet
		HudElement.every(maid, 0.1, function()
			local target = Targeting.get()
			if target ~= shown then
				shown = target
				name.Text = if target then target.name else "No target"
				local player = target and target.player
				avatar.Image = if player then `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=150&h=150` else ""
				initial.Text = if target and not player then target.name:sub(1, 1):upper() else ""
			end
			local health, max, distance = 0, 100, 0
			if target then
				health, max = GameAdapter.getHealth(target.model)
				local _, _, root = Character.get()
				if root and target.root then
					distance = (target.root.Position - root.Position).Magnitude
				end
			end
			info.Text = if target
				then `{math.ceil(health)} / {math.round(max)} hp   {math.round(distance)} st`
				else "Aim near someone"
			Theme.tween(fill, 0.12, { Size = UDim2.fromScale(math.clamp(health / max, 0, 1), 1) })
		end)
	end,
}
