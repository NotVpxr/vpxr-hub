--!nonstrict
local Core = script.Parent.Parent.Core
local Character = require(Core.Character)
local Entities = require(Core.Entities)
local Esp = require(Core.Esp)
local Registry = require(Core.Registry)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)
local GameAdapter = require(game:GetService("ReplicatedStorage"):WaitForChild("VpxrHubShared").GameAdapter)

local SIZE = 160

return {
	id = "hudRadar",
	order = 5,
	name = "Radar",
	tip = "Nearby characters from above. Up is where your camera looks. Uses your ESP colors.",
	size = Vector2.new(SIZE, SIZE),
	position = Vector2.new(0.01, 0.98),
	items = {
		{ id = "hudRadarRange", kind = "slider", name = "Range", min = 50, max = 1000, step = 25, default = 200, suffix = " st", tip = "Distance from the center to the edge, in studs." },
		{ id = "hudRadarNpcs", kind = "toggle", option = true, name = "Show NPCs", default = true, tip = "Include NPCs as well as players." },
	},
	build = function(maid, body)
		for _, vertical in { true, false } do
			Theme.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = if vertical then UDim2.new(0, 1, 1, -16) else UDim2.new(1, -16, 0, 1),
				BackgroundColor3 = Theme.border,
				Parent = body,
			})
		end
		local function blip(size)
			return Theme.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(size, size),
				BackgroundColor3 = Theme.text,
				corner = 4,
				Parent = body,
			})
		end
		blip(5) -- you
		local blips = {}
		HudElement.every(maid, 0.05, function()
			local used = 0
			local _, _, root = Character.get()
			if root then
				local _, yaw = workspace.CurrentCamera.CFrame:ToOrientation()
				local facing = CFrame.new(root.Position) * CFrame.fromOrientation(0, yaw, 0)
				local range, npcs, edge = Registry.get("hudRadarRange"), Registry.get("hudRadarNpcs"), SIZE / 2 - 8
				for _, entity in Entities.list() do
					if entity.root and (entity.player or npcs) and GameAdapter.getHealth(entity.model) > 0 then
						local relative = facing:PointToObjectSpace(entity.root.Position)
						local flat = Vector2.new(relative.X, relative.Z) / range
						if math.max(math.abs(flat.X), math.abs(flat.Y)) <= 1 then
							used += 1
							blips[used] = blips[used] or blip(6)
							blips[used].Visible = true
							blips[used].Position = UDim2.new(0.5, flat.X * edge, 0.5, flat.Y * edge)
							blips[used].BackgroundColor3 = Esp.color(entity)
						end
					end
				end
			end
			for index = used + 1, #blips do
				blips[index].Visible = false
			end
		end)
	end,
}
