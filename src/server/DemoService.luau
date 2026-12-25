--!strict
-- Sample arena so every feature can be tried immediately. Config.Demo.Enabled = false removes it.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local Config = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Config)

local DemoService = {}

local function buildBlaster(): Tool
	local tool = Instance.new("Tool")
	tool.Name = "Blaster"
	tool.CanBeDropped = false
	tool.GripPos = Vector3.new(0, -0.15, 0.35)
	for name, value in Config.WeaponDefaults :: { [string]: any } do
		tool:SetAttribute(name, value)
	end
	local function part(name: string, size: Vector3, offset: Vector3, color: Color3): Part
		local new = Instance.new("Part")
		new.Name = name
		new.Size = size
		new.Color = color
		new.Material = Enum.Material.SmoothPlastic
		new.CanCollide = false
		new.Massless = true
		new.CFrame = CFrame.new(offset)
		new.Parent = tool
		return new
	end
	local handle = part("Handle", Vector3.new(0.25, 0.7, 0.35), Vector3.zero, Color3.fromRGB(32, 33, 36))
	for _, piece in
		{
			part("Body", Vector3.new(0.3, 0.38, 1.5), Vector3.new(0, 0.5, -0.45), Color3.fromRGB(46, 48, 52)),
			part("Barrel", Vector3.new(0.16, 0.16, 0.7), Vector3.new(0, 0.56, -1.5), Color3.fromRGB(24, 25, 27)),
			part("Sight", Vector3.new(0.08, 0.12, 0.3), Vector3.new(0, 0.75, -0.7), Color3.fromRGB(94, 214, 160)),
		}
	do
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = handle, piece
		weld.Parent = piece
	end
	CollectionService:AddTag(tool, Config.WeaponTag)
	return tool
end

local function buildCover(parent: Instance)
	for i, spot in
		{
			Vector3.new(-30, 4, -10),
			Vector3.new(28, 4, -25),
			Vector3.new(0, 4, -45),
			Vector3.new(-55, 4, -60),
			Vector3.new(55, 4, -65),
		}
	do
		local wall = Instance.new("Part")
		wall.Name = "Cover" .. i
		wall.Size = Vector3.new(16, 8, 2)
		wall.Position = spot
		wall.Anchored = true
		wall.Color = Color3.fromRGB(98, 101, 107)
		wall.Material = Enum.Material.Concrete
		wall.Parent = parent
	end
	-- Something tall for spider climb, fly and noclip.
	local tower = Instance.new("Part")
	tower.Name = "Tower"
	tower.Size = Vector3.new(20, 45, 20)
	tower.Position = Vector3.new(80, 22.5, 10)
	tower.Anchored = true
	tower.Color = Color3.fromRGB(84, 87, 94)
	tower.Material = Enum.Material.Concrete
	tower.Parent = parent
end

local function dummyLook(): HumanoidDescription
	local look = Instance.new("HumanoidDescription")
	for _, limb in { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" } do
		(look :: any)[limb .. "Color"] =
			if limb == "Torso" then Color3.fromRGB(120, 126, 138) else Color3.fromRGB(196, 200, 208)
	end
	return look
end

local function runDummy(folder: Folder, index: number)
	local home = Vector3.new((index - (Config.Demo.Dummies + 1) / 2) * 16, 4, -20 - (index % 3) * 20)
	while true do
		local ok, model = pcall(function()
			return Players:CreateHumanoidModelFromDescriptionAsync(
				dummyLook(),
				Enum.HumanoidRigType.R15
			)
		end)
		if not ok then
			warn("[VpxrHub] demo dummy failed: " .. tostring(model))
			return
		end
		model.Name = "Dummy " .. index
		model:PivotTo(CFrame.new(home))
		model.Parent = folder
		local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
		local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
		root:SetNetworkOwner(nil)
		local step = 0
		while humanoid.Health > 0 and model.Parent do
			if index % 2 == 0 then
				step += 1
				humanoid:MoveTo(home + Vector3.new(if step % 2 == 0 then 10 else -10, 0, 0))
			end
			task.wait(1.5)
		end
		task.wait(2)
		model:Destroy()
	end
end

function DemoService.start()
	if not Config.Demo.Enabled then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "VpxrHubDemo"
	folder.Parent = workspace
	buildCover(folder)
	local blaster = buildBlaster()
	blaster.Parent = StarterPack
	for _, player in Players:GetPlayers() do
		local backpack = player:FindFirstChildOfClass("Backpack")
		if backpack then
			blaster:Clone().Parent = backpack
		end
	end
	for index = 1, Config.Demo.Dummies do
		task.spawn(runDummy, folder, index)
	end
end

return DemoService
