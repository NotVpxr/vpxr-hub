--!strict
-- Tracks the local character across respawns.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Signal)

local player = Players.LocalPlayer
local Character = {}
Character.Spawned = Signal.new() -- (character, humanoid, root)
Character.Died = Signal.new()

local character: Model?, humanoid: Humanoid?, root: BasePart?

-- Returns character, humanoid, root while alive; nil otherwise.
function Character.get(): (Model?, Humanoid?, BasePart?)
	if humanoid and humanoid.Health > 0 and root and root.Parent then
		return character, humanoid, root
	end
	return nil, nil, nil
end

local function onAdded(new: Model)
	local newHumanoid = new:WaitForChild("Humanoid", 20)
	local newRoot = new:WaitForChild("HumanoidRootPart", 20)
	if not newHumanoid or not newRoot or player.Character ~= new then
		return
	end
	if not new:IsDescendantOf(workspace) then
		new.AncestryChanged:Wait()
	end
	character, humanoid, root = new, newHumanoid :: Humanoid, newRoot :: BasePart
	local ended = false
	local function finish()
		if not ended then
			ended = true
			if character == new then
				character, humanoid, root = nil, nil, nil
				Character.Died:Fire()
			end
		end
	end
	(newHumanoid :: Humanoid).Died:Once(finish)
	new.Destroying:Once(finish)
	Character.Spawned:Fire(new, newHumanoid, newRoot)
end

function Character.start()
	player.CharacterAdded:Connect(onAdded)
	player.CharacterRemoving:Connect(function(old)
		if character == old then
			character, humanoid, root = nil, nil, nil
			Character.Died:Fire()
		end
	end)
	if player.Character then
		task.spawn(onAdded, player.Character)
	end
end

return Character
