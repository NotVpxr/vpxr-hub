--!strict
-- Live list of every other character: players plus tagged NPCs.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Config = require(Shared.Config)
local Signal = require(Shared.Signal)

export type Entity = {
	model: Model,
	player: Player?,
	name: string,
	humanoid: Humanoid?,
	root: BasePart?,
}

local Entities = {}
Entities.Removed = Signal.new() -- (entity)

local byModel: { [Instance]: Entity } = {}
local list: { Entity } = {}

local function add(model: Instance, player: Player?)
	if byModel[model] or not model:IsA("Model") then
		return
	end
	local entity: Entity = { model = model, player = player, name = if player then player.DisplayName else model.Name }
	byModel[model] = entity
	table.insert(list, entity)
end

local function remove(model: Instance)
	local entity = byModel[model]
	if not entity then
		return
	end
	byModel[model] = nil
	local index = table.find(list, entity)
	if index then
		table.remove(list, index)
	end
	Entities.Removed:Fire(entity)
end

-- Parts are resolved lazily because StreamingEnabled can remove and re-add them.
function Entities.list(): { Entity }
	for _, entity in list do
		if not entity.root or not entity.root.Parent then
			local root = entity.model:FindFirstChild("HumanoidRootPart")
			entity.root = if root and root:IsA("BasePart") then root else nil
		end
		if not entity.humanoid or not entity.humanoid.Parent then
			entity.humanoid = entity.model:FindFirstChildOfClass("Humanoid")
		end
	end
	return list
end

-- The entity a part belongs to, if any.
function Entities.fromPart(part: Instance?): Entity?
	local current = part
	while current and current ~= workspace do
		if byModel[current] then
			return byModel[current]
		end
		current = current.Parent
	end
	return nil
end

function Entities.start()
	local function addPlayer(player: Player)
		if player == Players.LocalPlayer then
			return
		end
		player.CharacterAdded:Connect(function(character)
			remove(character)
			add(character, player)
		end)
		player.CharacterRemoving:Connect(remove)
		if player.Character then
			add(player.Character, player)
		end
	end
	Players.PlayerAdded:Connect(addPlayer)
	for _, player in Players:GetPlayers() do
		addPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			remove(player.Character)
		end
	end)

	local function addNpc(model: Instance)
		if model:IsA("Model") and not Players:GetPlayerFromCharacter(model) then
			add(model, nil)
		end
	end
	CollectionService:GetInstanceAddedSignal(Config.NpcTag):Connect(addNpc)
	CollectionService:GetInstanceRemovedSignal(Config.NpcTag):Connect(remove)
	for _, model in CollectionService:GetTagged(Config.NpcTag) do
		addNpc(model)
	end
end

return Entities
