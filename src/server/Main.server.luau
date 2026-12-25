--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
require(ReplicatedStorage:WaitForChild("VpxrHubShared").Net) -- creates the remotes

for _, name in
	{ "AbilityService", "CharacterService", "WeaponService", "ConfigService", "NpcService", "DemoService" }
do
	(require :: any)(script.Parent:FindFirstChild(name)).start()
end
