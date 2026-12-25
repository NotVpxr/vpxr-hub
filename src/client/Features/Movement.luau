--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local GameAdapter = require(Shared.GameAdapter)
local Net = require(Shared.Net)
local Core = script.Parent.Parent.Core
local Controls = require(Core.Controls)
local Registry = require(Core.Registry)

local get = Registry.get

local function attachment(maid, root)
	return maid:Add((function()
		local item = Instance.new("Attachment")
		item.Name = "VpxrHub"
		item.Parent = root
		return item
	end)())
end

local function startFly(maid, _character, humanoid, root)
	local anchor = attachment(maid, root)
	local velocity = maid:Add(Instance.new("LinearVelocity"))
	velocity.Attachment0 = anchor
	velocity.ForceLimitsEnabled = false
	velocity.VectorVelocity = Vector3.zero
	velocity.Parent = root
	local align = maid:Add(Instance.new("AlignOrientation"))
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = anchor
	align.Responsiveness = 30
	align.MaxTorque = math.huge
	align.CFrame = root.CFrame.Rotation
	align.Parent = root
	humanoid.PlatformStand = true
	maid:Add(function()
		humanoid.PlatformStand = false
		root.AssemblyLinearVelocity = Vector3.zero
	end)
	local current = Vector3.zero
	maid:Add(RunService.PreSimulation:Connect(function(dt)
		local goal = if get("freeCamera") then Vector3.zero else Controls.flyDirection() * get("flySpeed")
		current = current:Lerp(goal, 1 - math.exp(-12 * dt))
		velocity.VectorVelocity = current
		local _, yaw = workspace.CurrentCamera.CFrame:ToOrientation()
		align.CFrame = CFrame.fromOrientation(0, yaw, 0)
	end))
end

local function startNoclip(maid, character)
	local changed = {}
	maid:Add(RunService.PreSimulation:Connect(function()
		-- Humanoids turn limb collision back on every step, so this has to run every step.
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") and part.CanCollide then
				changed[part] = true
				part.CanCollide = false
			end
		end
	end))
	maid:Add(function()
		for part in changed do
			part.CanCollide = true
		end
	end)
end

local function startInfiniteJump(maid, _character, humanoid)
	local last = 0
	maid:Add(UserInputService.JumpRequest:Connect(function()
		if os.clock() - last > 0.2 and humanoid:GetState() == Enum.HumanoidStateType.Freefall then
			last = os.clock()
			humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end))
end

local function startAirWalk(maid, _character, humanoid, root)
	local platform = maid:Add(Instance.new("Part"))
	platform.Name = "VpxrAirWalk"
	platform.Size = Vector3.new(8, 1, 8)
	platform.Anchored = true
	platform.Transparency = 1
	platform.CastShadow = false
	local function feet()
		local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0
		return root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight - legs
	end
	local height = feet()
	platform.CFrame = CFrame.new(root.Position.X, height - 0.5, root.Position.Z)
	-- Not inside the character: humanoids ignore their own parts as floor. Raycasts from the
	-- crosshair already skip the camera, so shots pass through it.
	platform.Parent = workspace.CurrentCamera
	maid:Add(RunService.PreSimulation:Connect(function(dt)
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and not UserInputService:GetFocusedTextBox() then
			height -= 25 * dt
		else
			-- Jumping or walking uphill raises the level; it never drops by itself.
			height = math.max(height, feet())
		end
		platform.CFrame = CFrame.new(root.Position.X, height - 0.5, root.Position.Z)
	end))
end

local function startSpider(maid, character, humanoid, root)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	maid:Add(RunService.PreSimulation:Connect(function()
		local direction = humanoid.MoveDirection
		if direction.Magnitude < 0.1 or get("fly") then
			return
		end
		local wall = workspace:Raycast(root.Position, direction.Unit * 2.6, params)
			or workspace:Raycast(root.Position - Vector3.yAxis * 2, direction.Unit * 2.6, params)
		if wall and math.abs(wall.Normal.Y) < 0.5 then
			local velocity = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(velocity.X, get("spiderSpeed"), velocity.Z)
		end
	end))
end

-- Returns push(vector, duration, fade): a short horizontal shove that leaves gravity alone.
local function pusher(maid, root)
	local force = maid:Add(Instance.new("LinearVelocity"))
	force.Attachment0 = attachment(maid, root)
	force.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	force.PrimaryTangentAxis = Vector3.xAxis
	force.SecondaryTangentAxis = Vector3.zAxis
	force.ForceLimitsEnabled = false
	force.Enabled = false
	force.Parent = root
	return function(vector, duration, fade)
		local flat = Vector2.new(vector.X, vector.Z)
		local began = os.clock()
		force.PlaneVelocity = flat
		force.Enabled = true
		while os.clock() - began < duration and force.Parent do
			if fade then
				force.PlaneVelocity = flat * (1 - 0.65 * (os.clock() - began) / duration)
			end
			RunService.PreSimulation:Wait()
		end
		force.Enabled = false
	end
end

local function startDash(maid, _character, humanoid, root)
	local push = pusher(maid, root)
	Controls.action(maid, "Dash", "dashKey", "Dash", 0, function()
		Net.event("Dash"):FireServer(humanoid.MoveDirection)
	end)
	-- The server checks the cooldown and answers with the approved velocity.
	maid:Add(Net.event("Dash").OnClientEvent:Connect(function(velocity)
		push(velocity, 0.18, false)
	end))
end

local function startSlide(maid, _character, humanoid, root)
	local push = pusher(maid, root)
	local sliding, last = false, 0
	local function crouch(down)
		if not get("crouchSpam") then -- crouch spam owns the pose while it is on
			GameAdapter.setCrouch(humanoid, down)
		end
	end
	maid:Add(function()
		crouch(false)
	end)
	Controls.action(maid, "Slide", "slideKey", "Slide", 1, function()
		local direction = humanoid.MoveDirection
		if
			sliding
			or os.clock() - last < 0.9
			or direction.Magnitude < 0.1
			or humanoid.FloorMaterial == Enum.Material.Air
		then
			return
		end
		sliding, last = true, os.clock()
		crouch(true)
		push(direction.Unit * get("slideSpeed"), 0.7, true)
		crouch(false)
		sliding = false
	end)
end

-- Walk speed, jump power and the teleport tool are applied by CharacterService on the server.
return {
	id = "movement",
	name = "Movement",
	icon = "movement",
	order = 3,
	gameplay = true,
	sections = {
		{
			name = "Speed and jump",
			items = {
				{ id = "walkSpeed", kind = "toggle", name = "Walk speed", tip = "Replaces your normal walking speed." },
				{ id = "walkSpeedValue", kind = "slider", name = "Speed", suffix = " st/s", tip = "Walking speed in studs per second. Normal is 16." },
				{ id = "jumpPower", kind = "toggle", name = "Jump power", tip = "Replaces your normal jump strength." },
				{ id = "jumpPowerValue", kind = "slider", name = "Power", tip = "Jump strength. Normal is 50." },
				{ id = "infiniteJump", kind = "toggle", name = "Infinite jump", tip = "Jump again while in the air.", character = true, start = startInfiniteJump },
			},
		},
		{
			name = "Flight",
			items = {
				{ id = "fly", kind = "toggle", name = "Fly", tip = "Move freely in the direction you look. Space rises, Left Ctrl descends.", character = true, start = startFly },
				{ id = "flySpeed", kind = "slider", name = "Fly speed", suffix = " st/s", tip = "Flying speed in studs per second." },
				{ id = "noclip", kind = "toggle", name = "Noclip", tip = "Pass through walls. Use Fly with it so you don't fall through the floor.", character = true, start = startNoclip },
			},
		},
		{
			name = "Traversal",
			items = {
				{ id = "airWalk", kind = "toggle", name = "Air walk", tip = "Walk on air at your current height. Jump to go up, hold Left Ctrl to go down.", character = true, start = startAirWalk },
				{ id = "spiderClimb", kind = "toggle", name = "Spider climb", tip = "Walk into a wall to climb it.", character = true, start = startSpider },
				{ id = "spiderSpeed", kind = "slider", name = "Climb speed", min = 5, max = 80, default = 25, suffix = " st/s", tip = "Climbing speed in studs per second." },
				{ id = "clickTeleport", kind = "toggle", name = "Click teleport tool", tip = "Adds a tool to your backpack. Equip it and click a spot to teleport there." },
			},
		},
		{
			name = "Dash and slide",
			items = {
				{ id = "dash", kind = "toggle", name = "Dash", tip = "Burst forward with the dash key. Has a short cooldown.", character = true, start = startDash },
				{ id = "dashKey", kind = "keybind", name = "Dash key", default = "Q", tip = "Key that triggers the dash." },
				{ id = "dashPower", kind = "slider", name = "Dash power", suffix = " st/s", tip = "Dash speed in studs per second." },
				{ id = "slide", kind = "toggle", name = "Slide", tip = "Slide along the ground while moving with the slide key.", character = true, start = startSlide },
				{ id = "slideKey", kind = "keybind", name = "Slide key", default = "C", tip = "Key that triggers the slide." },
				{ id = "slideSpeed", kind = "slider", name = "Slide speed", suffix = " st/s", tip = "Starting speed of a slide in studs per second." },
			},
		},
	},
}
