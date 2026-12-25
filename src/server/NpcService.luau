--!strict
-- Tags NPC characters so ESP, targeting and the radar can find them without scanning Workspace.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Config)

local NpcService = {}

local function consider(item: Instance)
	if not item:IsA("Humanoid") then
		return
	end
	-- Wait a step so player characters are linked to their Player before we check.
	task.defer(function()
		local model = item.Parent
		if
			model
			and model:IsA("Model")
			and model:IsDescendantOf(workspace)
			and not Players:GetPlayerFromCharacter(model)
		then
			CollectionService:AddTag(model, Config.NpcTag)
		end
	end)
end

function NpcService.start()
	if not Config.AutoTagNpcs then
		return
	end
	workspace.DescendantAdded:Connect(consider)
	for _, item in workspace:GetDescendants() do
		consider(item)
	end
end

return NpcService
