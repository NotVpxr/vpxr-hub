--!strict
--[[
	Applies approved abilities to characters: walk speed, jump power, dash, teleport, desync.
	Everything is re-applied after a respawn.

	Fly, noclip, air walk, spider climb and slide are simulated by the client, because Roblox
	gives each player physics ownership of their own character. The server approves the toggle;
	it does not simulate those movements.
]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local AbilityService = require(script.Parent.AbilityService)
local RateLimiter = require(script.Parent.RateLimiter)

local CharacterService = {}

type Record = {
	character: Model?,
	baseWalk: number?,
	baseJump: number?,
	baseUseJumpPower: boolean?,
	desync: thread?,
	desyncUndo: (() -> ())?,
	lastDash: number,
	lastTeleport: number,
}
local records: { [Player]: Record } = {}

local function live(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and root and root:IsA("BasePart") and humanoid.Health > 0 then
		return character, humanoid, root
	end
	return nil, nil, nil
end

local function isVector(value: any): boolean
	return typeof(value) == "Vector3" and value == value and value.Magnitude < 1e6
end

local function updateWalk(player: Player)
	local record = records[player]
	local _, humanoid = live(player)
	if not record or not humanoid then
		return
	end
	if AbilityService.get(player, "walkSpeed") then
		record.baseWalk = record.baseWalk or humanoid.WalkSpeed
		humanoid.WalkSpeed = AbilityService.get(player, "walkSpeedValue")
	elseif record.baseWalk then
		humanoid.WalkSpeed = record.baseWalk
		record.baseWalk = nil
	end
end

local function updateJump(player: Player)
	local record = records[player]
	local _, humanoid = live(player)
	if not record or not humanoid then
		return
	end
	if AbilityService.get(player, "jumpPower") then
		if not record.baseJump then
			record.baseJump = humanoid.JumpPower
			record.baseUseJumpPower = humanoid.UseJumpPower
		end
		humanoid.UseJumpPower = true
		humanoid.JumpPower = AbilityService.get(player, "jumpPowerValue")
	elseif record.baseJump then
		humanoid.JumpPower = record.baseJump
		humanoid.UseJumpPower = record.baseUseJumpPower == true
		record.baseJump = nil
	end
end

-- The joint between HumanoidRootPart and the visible body. Supports R6, R15 and rigs that
-- use AnimationConstraint joints. Returns the object and property holding the root-side offset.
local function findRootJoint(character: Model, root: BasePart): (any, string?)
	for _, item in character:GetDescendants() do
		if item:IsA("Motor6D") and item.Part0 == root then
			return item, "C0"
		elseif item:IsA("AnimationConstraint") and item.Attachment0 and item.Attachment0.Parent == root then
			return item.Attachment0, "CFrame"
		end
	end
	return nil, nil
end

local function stopDesync(record: Record)
	if record.desync then
		task.cancel(record.desync)
		record.desync = nil
	end
	if record.desyncUndo then
		record.desyncUndo()
		record.desyncUndo = nil
	end
end

-- Desync: the visible body (and therefore its hitboxes) keeps snapping to random offsets
-- around the true root position. Set on the server so every player sees the same thing.
local function updateDesync(player: Player)
	local record = records[player]
	if not record then
		return
	end
	stopDesync(record)
	if not AbilityService.get(player, "desync") then
		return
	end
	local character, _, root = live(player)
	if not character or not root then
		return -- applied on next spawn
	end
	local joint, property = findRootJoint(character, root)
	if not joint or not property then
		AbilityService.reject(player, "desync", "Needs a root joint on this rig")
		return
	end
	local base: CFrame = joint[property]
	record.desyncUndo = function()
		joint[property] = base
	end
	record.desync = task.spawn(function()
		while true do
			local angle = math.random() * math.pi * 2
			local distance = AbilityService.get(player, "desyncOffset")
			joint[property] = CFrame.new(math.cos(angle) * distance, 0, math.sin(angle) * distance) * base
			task.wait(0.25)
		end
	end)
end

local function updateTeleportTool(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local function existing(): Instance?
		return (backpack and backpack:FindFirstChild("Click Teleport"))
			or (player.Character and player.Character:FindFirstChild("Click Teleport"))
	end
	local tool = existing()
	if AbilityService.get(player, "clickTeleport") then
		if not tool and backpack then
			local new = Instance.new("Tool")
			new.Name = "Click Teleport"
			new.ToolTip = "Click anywhere to teleport there"
			new.RequiresHandle = false
			new.CanBeDropped = false
			new:SetAttribute("VpxrTeleport", true)
			new.Parent = backpack
		end
	elseif tool then
		tool:Destroy()
	end
end

local updaters: { [string]: (Player) -> () } = {
	walkSpeed = updateWalk,
	walkSpeedValue = updateWalk,
	jumpPower = updateJump,
	jumpPowerValue = updateJump,
	desync = updateDesync,
	clickTeleport = updateTeleportTool,
}

local function onDash(player: Player, direction: any)
	local record = records[player]
	local _, humanoid, root = live(player)
	if not record or not humanoid or not root or not isVector(direction) then
		return
	end
	local now = os.clock()
	if not AbilityService.get(player, "dash") or now - record.lastDash < Config.DashCooldown then
		return
	end
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	if flat.Magnitude < 0.01 then
		return
	end
	record.lastDash = now
	Net.event("Dash"):FireClient(player, flat.Unit * AbilityService.get(player, "dashPower"))
end

local function onTeleport(player: Player, position: any)
	local record = records[player]
	local character, humanoid, root = live(player)
	if not record or not character or not humanoid or not root or not isVector(position) then
		return
	end
	local tool = character:FindFirstChildOfClass("Tool")
	local now = os.clock()
	if
		not AbilityService.get(player, "clickTeleport")
		or not tool
		or not tool:GetAttribute("VpxrTeleport")
		or now - record.lastTeleport < Config.TeleportCooldown
		or (position - root.Position).Magnitude > Config.TeleportMaxDistance
	then
		return
	end
	-- Land on the surface under the requested point, and only where a body fits.
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	local ground = workspace:Raycast(position + Vector3.yAxis * 2, Vector3.yAxis * -12, params)
	local feet = if ground then ground.Position else position
	local height = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		height += 2 -- R6 HipHeight ignores the legs
	end
	local target = feet + Vector3.yAxis * (height + 0.1)
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = { character }
	overlap.RespectCanCollide = true
	if #workspace:GetPartBoundsInBox(CFrame.new(target + Vector3.yAxis * 0.5), Vector3.new(1.8, 3, 1), overlap) > 0 then
		return
	end
	record.lastTeleport = now
	local rootTarget = CFrame.new(target) * root.CFrame.Rotation
	character:PivotTo(rootTarget * root.CFrame:ToObjectSpace(character:GetPivot()))
	root.AssemblyLinearVelocity = Vector3.zero
end

local function onCharacter(player: Player, character: Model)
	local record = records[player]
	if not record then
		return
	end
	stopDesync(record)
	record.baseWalk, record.baseJump = nil, nil
	character:WaitForChild("Humanoid", 10)
	character:WaitForChild("HumanoidRootPart", 10)
	if not character:IsDescendantOf(workspace) then
		character.AncestryChanged:Wait()
	end
	if player.Character ~= character or not records[player] then
		return
	end
	task.wait() -- let the rig and the player's Backpack finish loading
	updateWalk(player)
	updateJump(player)
	updateDesync(player)
	updateTeleportTool(player)
end

function CharacterService.start()
	local function add(player: Player)
		if records[player] then
			return
		end
		records[player] = { lastDash = 0, lastTeleport = 0 } :: any
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if records[player] then
			stopDesync(records[player])
			records[player] = nil
		end
	end)

	AbilityService.Changed:Connect(function(player, id)
		local update = updaters[id]
		if update then
			update(player)
		end
	end)

	local dashLimit = RateLimiter.new(5, 5)
	Net.event("Dash").OnServerEvent:Connect(function(player, direction)
		if dashLimit:allow(player) then
			onDash(player, direction)
		end
	end)
	local teleportLimit = RateLimiter.new(5, 5)
	Net.event("Teleport").OnServerEvent:Connect(function(player, position)
		if teleportLimit:allow(player) then
			onTeleport(player, position)
		end
	end)
end

return CharacterService
