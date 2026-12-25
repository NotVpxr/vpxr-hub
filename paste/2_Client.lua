--!nocheck
-- Vpxr's Hub, part 2 of 2. Paste into a LocalScript in StarterPlayer > StarterPlayerScripts.
local __mods, __cache = {}, {}
local __Node = {}
local function __node(name, parent)
	return setmetatable({ Name = name, Parent = parent, _kids = {}, _path = parent and parent._path .. "/" .. name or name }, __Node)
end
local __methods = {}
function __methods:FindFirstChild(name) return rawget(self, "_kids")[name] end
function __methods:WaitForChild(name) return rawget(self, "_kids")[name] end
function __methods:GetChildren()
	local list = {}
	for _, kid in rawget(self, "_kids") do table.insert(list, kid) end
	return list
end
function __methods:IsA(class) return class == "ModuleScript" and __mods[rawget(self, "_path")] ~= nil end
__Node.__index = function(self, key) return __methods[key] or rawget(self, "_kids")[key] end
local __roots = {}
local function __add(path, fn)
	local at
	for part in path:gmatch("[^/]+") do
		if not at then
			__roots[part] = __roots[part] or __node(part)
			at = __roots[part]
		else
			local kids = rawget(at, "_kids")
			kids[part] = kids[part] or __node(part, at)
			at = kids[part]
		end
	end
	__mods[path] = { fn = fn, node = at }
end
local function __require(target)
	if typeof(target) == "Instance" then return require(target) end
	local path = rawget(target, "_path")
	if __cache[path] == nil then
		__cache[path] = __mods[path].fn(__mods[path].node, __require)
	end
	return __cache[path]
end

---------- shared/Config ----------
__add("shared/Config", function(script, require)
return {
	HubName = "Vpxr's Hub",

	WeaponTag = "VpxrWeapon", -- put this on a Tool to have WeaponService drive it
	NpcTag = "VpxrNPC", -- anything with this tag shows up for NPC ESP / NPC targeting
	AutoTagNpcs = true, -- tag every non-player Humanoid model in Workspace automatically

	FriendlyFire = false,
	RapidFireMultiplier = 0.4, -- fire interval multiplier while Rapid Fire is on
	HitLeniencyStuds = 4, -- how far off a claimed hit may be, before target speed is considered
	HitLeniencySeconds = 0.25, -- extra leniency: target speed * this
	WeaponDefaults = { Damage = 20, HeadMultiplier = 2, FireInterval = 0.22, Range = 600, Automatic = false },

	DashCooldown = 1.2,
	TeleportCooldown = 0.6,
	TeleportMaxDistance = 500,

	DataStoreName = "VpxrHubConfigs_v1",
	MaxProfiles = 8,
	SaveCooldown = 2,

	Demo = { Enabled = false, Dummies = 6 },
}

end)

---------- shared/GameAdapter ----------
__add("shared/GameAdapter", function(script, require)
local GameAdapter = {}

function GameAdapter.isTeammate(a: Player?, b: Player?): boolean
	if not a or not b or a == b then
		return a ~= nil and a == b
	end
	return not a.Neutral and not b.Neutral and a.Team ~= nil and a.Team == b.Team
end

function GameAdapter.getHealth(model: Model): (number, number)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return 0, 100
	end
	return humanoid.Health, math.max(humanoid.MaxHealth, 1)
end

function GameAdapter.isProtected(model: Model): boolean
	return model:FindFirstChildOfClass("ForceField") ~= nil
end

function GameAdapter.getWeaponName(model: Model): string?
	local tool = model:FindFirstChildOfClass("Tool")
	return tool and tool.Name or nil
end

function GameAdapter.canUseAbility(_player: Player, _abilityId: string): (boolean, string?)
	return true, nil
end
local standing: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any
function GameAdapter.setCrouch(humanoid: Humanoid, crouched: boolean): boolean
	if crouched then
		if standing[humanoid] then
			return true
		end
		if humanoid.HipHeight < 0.5 then
			return false
		end
		standing[humanoid] = humanoid.HipHeight
		humanoid.HipHeight *= 0.45
	elseif standing[humanoid] then
		humanoid.HipHeight = standing[humanoid]
		standing[humanoid] = nil
	end
	return true
end

return GameAdapter

end)

---------- shared/Abilities ----------
__add("shared/Abilities", function(script, require)

export type Def = {
	kind: "boolean" | "number" | "enum",
	default: any,
	min: number?,
	max: number?,
	options: { string }?,
}

local function bool(default: boolean): Def
	return { kind = "boolean", default = default }
end
local function num(default: number, min: number, max: number): Def
	return { kind = "number", default = default, min = min, max = max }
end
local function enum(default: string, options: { string }): Def
	return { kind = "enum", default = default, options = options }
end

local Abilities = {}

Abilities.defs = {
	silentAim = bool(false),
	rapidFire = bool(false),
	aimFov = num(12, 1, 60),
	targetMode = enum("Closest to crosshair", { "Closest to crosshair", "Closest", "Lowest health" }),
	targetPart = enum("Head", { "Head", "Torso", "Random" }),
	visibilityCheck = bool(true),
	teamCheck = bool(true),
	targetNpcs = bool(true),
	walkSpeed = bool(false),
	walkSpeedValue = num(32, 16, 150),
	jumpPower = bool(false),
	jumpPowerValue = num(90, 50, 300),
	fly = bool(false),
	flySpeed = num(60, 10, 250),
	noclip = bool(false),
	infiniteJump = bool(false),
	airWalk = bool(false),
	spiderClimb = bool(false),
	dash = bool(false),
	dashPower = num(110, 40, 220),
	clickTeleport = bool(false),
	slide = bool(false),
	slideSpeed = num(60, 20, 160),
	desync = bool(false),
	desyncOffset = num(3, 1, 8),
} :: { [string]: Def }

function Abilities.sanitize(id: any, value: any): (boolean, any)
	local def = type(id) == "string" and Abilities.defs[id] or nil
	if not def then
		return false, nil
	end
	if def.kind == "boolean" then
		return type(value) == "boolean", value
	elseif def.kind == "number" then
		if type(value) ~= "number" or value ~= value then
			return false, nil
		end
		return true, math.clamp(value, def.min :: number, def.max :: number)
	end
	return table.find(def.options :: { string }, value) ~= nil, value
end

return Abilities

end)

---------- shared/Maid ----------
__add("shared/Maid", function(script, require)
local Maid = {}
Maid.__index = Maid

export type Maid = typeof(setmetatable({} :: { _tasks: { any }, _dead: boolean }, Maid))

function Maid.new(): Maid
	return setmetatable({ _tasks = {}, _dead = false }, Maid)
end

local function dispose(value: any)
	local kind, item = typeof(value) :: string, value :: any
	if kind == "function" then
		item()
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "dead" then
			pcall(task.cancel, item)
		end
	elseif kind == "table" then
		if type(item.Disconnect) == "function" then
			item:Disconnect()
		elseif type(item.Clean) == "function" then
			item:Clean()
		elseif type(item.Destroy) == "function" then
			item:Destroy()
		end
	end
end

function Maid.Add<T>(self: Maid, item: T): T
	if self._dead then
		dispose(item)
	else
		table.insert(self._tasks, item)
	end
	return item
end

function Maid.Clean(self: Maid)
	self._dead = true
	local tasks = self._tasks
	self._tasks = {}
	for i = #tasks, 1, -1 do
		local ok, err = pcall(dispose, tasks[i])
		if not ok then
			warn("[VpxrHub] cleanup error: " .. tostring(err))
		end
	end
end

return Maid

end)

---------- shared/Net ----------
__add("shared/Net", function(script, require)
local RunService = game:GetService("RunService")

local EVENTS = {
	"SetAbilities", -- client > server: { [abilityId]: value }
	"AbilityRejected", -- server > client: abilityId, reason
	"Fire", -- client > server: aimPoint, claimedPart?
	"ShotFired", -- server > all: shooter, origin, endPoint
	"HitConfirm", -- server > shooter: { model, name, damage, position, headshot, killed }
	"Dash", -- client > server: direction. server > client: approved velocity
	"Teleport", -- client > server: position
}
local FUNCTIONS = { "Configs" } -- client > server: action, name?, data?

local Net = {}
local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "VpxrHubRemotes"
	for _, name in EVENTS do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	for _, name in FUNCTIONS do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
	end
	folder:SetAttribute("StartedAt", workspace:GetServerTimeNow())
	folder.Parent = game:GetService("ReplicatedStorage")
else
	folder = game:GetService("ReplicatedStorage"):WaitForChild("VpxrHubRemotes") :: Folder
end

Net.folder = folder

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

return Net

end)

---------- shared/Signal ----------
__add("shared/Signal", function(script, require)
local Signal = {}
Signal.__index = Signal

export type Connection = { Disconnect: (any) -> () }

function Signal.new()
	return setmetatable({ _handlers = {} :: { [any]: (...any) -> () } }, Signal)
end

function Signal.Connect(self: any, fn: (...any) -> ()): Connection
	local connection = {}
	self._handlers[connection] = fn
	function connection.Disconnect()
		self._handlers[connection] = nil
	end
	return connection
end

function Signal.Fire(self: any, ...: any)
	for _, fn in table.clone(self._handlers) do
		task.spawn(fn, ...)
	end
end

return Signal

end)

---------- shared/TargetRules ----------
__add("shared/TargetRules", function(script, require)
local GameAdapter = require(script.Parent.GameAdapter)

export type Candidate = { model: Model, humanoid: Humanoid?, root: BasePart?, player: Player? }
export type Options = {
	fov: number, -- half angle in degrees
	mode: string,
	part: string,
	visible: boolean,
	team: boolean,
	npcs: boolean,
	maxDistance: number?,
}

type Scored = { candidate: any, score: number }

local TargetRules = {}
local rng = Random.new()

function TargetRules.isEligible(me: Player, candidate: Candidate, options: Options): boolean
	local humanoid, root = candidate.humanoid, candidate.root
	if not humanoid or not root or not root.Parent or candidate.player == me then
		return false
	end
	if GameAdapter.getHealth(candidate.model) <= 0 or GameAdapter.isProtected(candidate.model) then
		return false
	end
	if candidate.player then
		return not (options.team and GameAdapter.isTeammate(me, candidate.player))
	end
	return options.npcs
end

function TargetRules.getPart(model: Model, choice: string): BasePart?
	if choice == "Random" then
		choice = if rng:NextInteger(1, 2) == 1 then "Head" else "Torso"
	end
	local part: Instance?
	if choice == "Head" then
		part = model:FindFirstChild("Head")
	else
		part = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	end
	part = part or model:FindFirstChild("HumanoidRootPart")
	return if part and part:IsA("BasePart") then part else nil
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

function TargetRules.canSee(origin: Vector3, part: BasePart, target: Model, ignore: Instance?): boolean
	params.FilterDescendantsInstances = if ignore then { ignore, target } else { target }
	return workspace:Raycast(origin, part.Position - origin, params) == nil
end

function TargetRules.pick(
	me: Player,
	origin: Vector3,
	look: Vector3,
	candidates: { any },
	options: Options,
	ignore: Instance?
): any?
	local minDot = math.cos(math.rad(options.fov))
	local maxDistance = options.maxDistance or 2000
	local found: { Scored } = {}
	for _, candidate in candidates do
		if TargetRules.isEligible(me, candidate, options) then
			local offset = candidate.root.Position - origin
			local distance = offset.Magnitude
			local dot = if distance > 0.01 then offset.Unit:Dot(look) else -1
			if distance <= maxDistance and dot >= minDot then
				local score = -dot
				if options.mode == "Closest" then
					score = distance
				elseif options.mode == "Lowest health" then
					score = (GameAdapter.getHealth(candidate.model))
				end
				table.insert(found, { candidate = candidate, score = score })
			end
		end
	end
	table.sort(found, function(a: Scored, b: Scored)
		return a.score < b.score
	end)
	for _, entry in found do
		if not options.visible then
			return entry.candidate
		end
		local model = entry.candidate.model
		for _, name in { "Head", "Torso" } do
			local part = TargetRules.getPart(model, name)
			if part and TargetRules.canSee(origin, part, model, ignore) then
				return entry.candidate
			end
		end
	end
	return nil
end

return TargetRules

end)

---------- client/Core/Character ----------
__add("client/Core/Character", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(__roots.shared.Signal)

local player = Players.LocalPlayer
local Character = {}
Character.Spawned = Signal.new() -- (character, humanoid, root)
Character.Died = Signal.new()

local character: Model?, humanoid: Humanoid?, root: BasePart?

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

end)

---------- client/Core/Controls ----------
__add("client/Core/Controls", function(script, require)
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Registry = require(script.Parent.Registry)

local Controls = {}
local controls = nil

function Controls.start()
	task.spawn(function()
		local module = Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 15)
		if not module then
			return
		end
		local ok, result = pcall(function()
			return require(module):GetControls()
		end)
		if ok then
			controls = result
		end
		local camera = module:FindFirstChild("CameraModule")
		local lock = camera and camera:WaitForChild("MouseLockController", 5)
		local keys = lock and lock:WaitForChild("BoundKeys", 5)
		if keys and keys:IsA("StringValue") then
			keys.Value = "LeftShift"
		end
	end)
end

function Controls.moveVector(): Vector3
	if controls then
		return controls:GetMoveVector()
	end
	local function axis(positive, negative)
		return (UserInputService:IsKeyDown(positive) and 1 or 0) - (UserInputService:IsKeyDown(negative) and 1 or 0)
	end
	return Vector3.new(axis(Enum.KeyCode.D, Enum.KeyCode.A), 0, axis(Enum.KeyCode.S, Enum.KeyCode.W))
end

function Controls.vertical(): number
	if UserInputService:GetFocusedTextBox() then
		return 0
	end
	local up = UserInputService:IsKeyDown(Enum.KeyCode.Space)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonA)
	local down = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
		or UserInputService:IsGamepadButtonDown(Enum.UserInputType.Gamepad1, Enum.KeyCode.ButtonB)
	return (up and 1 or 0) - (down and 1 or 0)
end

function Controls.flyDirection(): Vector3
	local direction = workspace.CurrentCamera.CFrame:VectorToWorldSpace(Controls.moveVector())
		+ Vector3.yAxis * Controls.vertical()
	return if direction.Magnitude > 1 then direction.Unit else direction
end

function Controls.action(maid, name, keyId, title, slot, fn)
	local action = "VpxrHub_" .. name
	local function bind()
		ContextActionService:UnbindAction(action)
		local key = Registry.get(keyId)
		local keys = if key ~= "None" then { Enum.KeyCode[key] } else {}
		ContextActionService:BindAction(action, function(_, state)
			if state == Enum.UserInputState.Begin then
				task.spawn(fn)
			end
			return Enum.ContextActionResult.Pass
		end, true, table.unpack(keys))
		ContextActionService:SetTitle(action, title)
		local view = workspace.CurrentCamera.ViewportSize
		local clear = if math.min(view.X, view.Y) <= 500 then 155 else 235 -- jump is bigger on tablets
		ContextActionService:SetPosition(action, UDim2.new(1, -clear, 1, -70 - slot * 55))
	end
	maid:Add(Registry.observe(keyId, bind))
	maid:Add(function()
		ContextActionService:UnbindAction(action)
	end)
end

return Controls

end)

---------- client/Core/Entities ----------
__add("client/Core/Entities", function(script, require)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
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

end)

---------- client/Core/Esp ----------
__add("client/Core/Esp", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = __roots.shared
local GameAdapter = require(Shared.GameAdapter)
local Core = script.Parent
local Entities = require(Core.Entities)
local Registry = require(Core.Registry)
local UI = Core.Parent.UI
local Layer = require(UI.Layer)
local Theme = require(UI.Theme)

local Esp = {}
local get = Registry.get

local R15 = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local R6 = {
	{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
	{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}
local LOW, HIGH = Color3.fromRGB(226, 76, 76), Color3.fromRGB(94, 214, 120)

function Esp.color(entity)
	if get("espRainbow") then
		return Color3.fromHSV(os.clock() * 0.15 % 1, 0.75, 1)
	elseif get("espUnified") then
		return get("espColor")
	elseif not entity.player then
		return get("npcColor")
	elseif GameAdapter.isTeammate(Players.LocalPlayer, entity.player) then
		return get("friendlyColor")
	end
	return get("enemyColor")
end

local drawings = {}
local users, loop = 0, nil

local function makeText()
	local text = Theme.new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(200, 14),
		Font = Theme.fontMedium,
		TextSize = 14,
		TextStrokeTransparency = 0.5,
	})
	return text
end
local function makeLine()
	return Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5) })
end
local MAKERS = {
	box = function()
		local box = Theme.new("Frame", { BackgroundTransparency = 1, stroke = Color3.new(1, 1, 1) })
		box.UIStroke.Thickness = 1.5
		return box
	end,
	name = makeText,
	info = makeText,
	weapon = makeText,
	tracer = makeLine,
	health = function()
		local back = Theme.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4 })
		Theme.new("Frame", { Name = "Fill", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Parent = back })
		return back
	end,
	dot = function()
		return Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), corner = 20 })
	end,
}

local function use(drawing, key, maker)
	local object = drawing.objects[key]
	if not object then
		object = maker()
		object.Parent = Layer.world
		drawing.objects[key] = object
	end
	drawing.used[key] = true
	object.Visible = true
	return object
end

local function hideUnused(drawing)
	for key, object in drawing.objects do
		if not drawing.used[key] then
			object.Visible = false
		end
	end
	table.clear(drawing.used)
end

local function destroy(drawing)
	for _, object in drawing.objects do
		object:Destroy()
	end
	if drawing.cham then
		drawing.cham:Destroy()
	end
end

local function drawLine(line, a, b, thickness, color)
	local delta = b - a
	line.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	line.Size = UDim2.fromOffset(delta.Magnitude, thickness)
	line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	line.BackgroundColor3 = color
end

local function drawText(label, text, x, y, color)
	if label.Text ~= text then
		label.Text = text
	end
	label.Position = UDim2.fromOffset(x, y)
	label.TextColor3 = color
end

local function drawSkeleton(drawing, camera, model, color)
	if not drawing.bones then
		local bones, complete = {}, true
		for _, pair in if model:FindFirstChild("UpperTorso") then R15 else R6 do
			local a, b = model:FindFirstChild(pair[1]), model:FindFirstChild(pair[2])
			if a and b then
				table.insert(bones, { a, b })
			else
				complete = false
			end
		end
		if complete then
			drawing.bones = bones
		else
			drawing.partial = bones
		end
	end
	for index, bone in drawing.bones or drawing.partial do
		local a = camera:WorldToViewportPoint(bone[1].Position)
		local b = camera:WorldToViewportPoint(bone[2].Position)
		if a.Z > 0 and b.Z > 0 then
			drawLine(use(drawing, "bone" .. index, makeLine), Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), 1.5, color)
		end
	end
end

local function drawCham(drawing, model, color)
	local cham = drawing.cham
	if not cham or not cham.Parent then
		cham = Instance.new("Highlight")
		cham.Name = "VpxrCham"
		cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		cham.FillTransparency = 0.6
		cham.OutlineTransparency = 0.1
		cham.Parent = model
		drawing.cham = cham
	end
	cham.Enabled = true
	cham.FillColor, cham.OutlineColor = color, color
end

local function drawEntity(entity, drawing, camera, viewport, distance)
	local model, root = entity.model, entity.root
	local color = Esp.color(entity)
	if get("espChams") then
		drawCham(drawing, model, color)
	elseif drawing.cham then
		drawing.cham.Enabled = false
	end

	local now = os.clock()
	if not drawing.height or now > drawing.measureAt then
		drawing.height = math.clamp(model:GetExtentsSize().Y, 2, 40)
		drawing.measureAt = now + 2
	end
	local center = root.Position
	local top = camera:WorldToViewportPoint(center + Vector3.yAxis * drawing.height * 0.5)
	local bottom = camera:WorldToViewportPoint(center - Vector3.yAxis * drawing.height * 0.5)
	if top.Z <= 0 or bottom.Z <= 0 then
		return
	end
	local height = math.max(math.abs(bottom.Y - top.Y), 4)
	local width = height * 0.55
	local x, y = (top.X + bottom.X) / 2, math.min(top.Y, bottom.Y)
	if x < -width or x > viewport.X + width or y > viewport.Y or y + height < 0 then
		return
	end

	if get("espBox") then
		local box = use(drawing, "box", MAKERS.box)
		box.Position = UDim2.fromOffset(x - width / 2, y)
		box.Size = UDim2.fromOffset(width, height)
		box.UIStroke.Color = color
	end
	if get("espName") then
		drawText(use(drawing, "name", MAKERS.name), entity.name, x, y - 10, color)
	end
	if get("espHealth") then
		local health, max = GameAdapter.getHealth(model)
		local ratio = math.clamp(health / max, 0, 1)
		local bar = use(drawing, "health", MAKERS.health)
		bar.Position = UDim2.fromOffset(x - width / 2 - 7, y)
		bar.Size = UDim2.fromOffset(3, height)
		bar.Fill.Size = UDim2.fromScale(1, ratio)
		bar.Fill.BackgroundColor3 = LOW:Lerp(HIGH, ratio)
	end
	local below = y + height + 10
	if get("espDistance") then
		drawText(use(drawing, "info", MAKERS.info), math.round(distance) .. " st", x, below, Theme.text)
		below += 14
	end
	if get("espWeapon") then
		local weapon = GameAdapter.getWeaponName(model)
		if weapon then
			drawText(use(drawing, "weapon", MAKERS.weapon), weapon, x, below, Theme.text)
		end
	end
	if get("espTracers") then
		local from = Vector2.new(viewport.X / 2, viewport.Y)
		drawLine(use(drawing, "tracer", MAKERS.tracer), from, Vector2.new(x, y + height), 1, color)
	end
	if get("espHeadDot") then
		local head = model:FindFirstChild("Head")
		if head then
			local point = camera:WorldToViewportPoint(head.Position)
			local dot = use(drawing, "dot", MAKERS.dot)
			local size = math.clamp(height * 0.06, 4, 12)
			dot.Position = UDim2.fromOffset(point.X, point.Y)
			dot.Size = UDim2.fromOffset(size, size)
			dot.BackgroundColor3 = color
		end
	end
	if get("espSkeleton") then
		drawSkeleton(drawing, camera, model, color)
	end
end

local function render()
	local camera = workspace.CurrentCamera
	local viewport, eye = camera.ViewportSize, camera.CFrame.Position
	local showPlayers, showNpcs, maxDistance = get("playerEsp"), get("npcEsp"), get("espMaxDistance")
	local hideTeam = get("espHideTeam")
	for _, entity in Entities.list() do
		local drawing = drawings[entity]
		local wanted = if entity.player then showPlayers else showNpcs
		if wanted and hideTeam and entity.player then
			wanted = not GameAdapter.isTeammate(Players.LocalPlayer, entity.player)
		end
		local distance = if wanted and entity.root then (entity.root.Position - eye).Magnitude else math.huge
		if distance <= maxDistance and GameAdapter.getHealth(entity.model) > 0 then
			if not drawing then
				drawing = { objects = {}, used = {} }
				drawings[entity] = drawing
			end
			drawEntity(entity, drawing, camera, viewport, distance)
			hideUnused(drawing)
		elseif drawing then
			hideUnused(drawing)
			if drawing.cham then
				drawing.cham.Enabled = false
			end
		end
	end
end

Entities.Removed:Connect(function(entity)
	if drawings[entity] then
		destroy(drawings[entity])
		drawings[entity] = nil
	end
end)

function Esp.use(maid)
	users += 1
	if users == 1 then
		loop = RunService.PreRender:Connect(render)
	end
	maid:Add(function()
		users -= 1
		if users == 0 then
			loop:Disconnect()
			for _, drawing in drawings do
				destroy(drawing)
			end
			table.clear(drawings)
		end
	end)
end

return Esp

end)

---------- client/Core/Hits ----------
__add("client/Core/Hits", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)

local Hits = {}
Hits.Confirmed = Signal.new() -- ({ model, name, damage, position, headshot, killed })

function Hits.start()
	Net.event("HitConfirm").OnClientEvent:Connect(function(hit)
		Hits.Confirmed:Fire(hit)
	end)
end

return Hits

end)

---------- client/Core/Keybinds ----------
__add("client/Core/Keybinds", function(script, require)
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(__roots.shared.Signal)
local Registry = require(script.Parent.Registry)

local Keybinds = {}
Keybinds.MenuPressed = Signal.new()

local capture = nil
local byKey = {} -- KeyCode name > { toggle ids }

local SHORT = {
	RightShift = "RShift", LeftShift = "LShift", RightControl = "RCtrl", LeftControl = "LCtrl",
	RightAlt = "RAlt", LeftAlt = "LAlt", Return = "Enter", Backquote = "`", CapsLock = "Caps",
	One = "1", Two = "2", Three = "3", Four = "4", Five = "5",
	Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0",
}
function Keybinds.label(name)
	return SHORT[name] or name
end

local function rebuild()
	byKey = {}
	for id, item in Registry.items do
		if item.kind == "keybind" and id:sub(1, 4) == "key_" then
			local key = Registry.get(id)
			if key ~= "None" then
				byKey[key] = byKey[key] or {}
				table.insert(byKey[key], id:sub(5))
			end
		end
	end
end

function Keybinds.list()
	local list = {}
	for key, ids in byKey do
		for _, id in ids do
			table.insert(list, { name = Registry.items[id].name, key = Keybinds.label(key), on = Registry.get(id) })
		end
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

function Keybinds.capture(done)
	if capture then
		capture(nil)
	end
	capture = done
end

function Keybinds.start()
	rebuild()
	Registry.Changed:Connect(function(_, _, item)
		if item.kind == "keybind" then
			rebuild()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.Keyboard and not input.UserInputType.Name:find("Gamepad") then
			return
		end
		local name = input.KeyCode.Name
		if capture then
			if name == "Unknown" then
				return
			end
			local done = capture
			capture = nil
			if name == "Escape" then
				done(nil)
			elseif name == "Backspace" then
				done("None")
			else
				done(name)
			end
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if name == Registry.get("menuKey") then
			Keybinds.MenuPressed:Fire()
			return
		end
		if processed or not byKey[name] then
			return
		end
		for _, id in byKey[name] do
			Registry.toggle(id)
		end
	end)
end

return Keybinds

end)

---------- client/Core/Metrics ----------
__add("client/Core/Metrics", function(script, require)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Metrics = {}
local frames, fps, since = 0, 60, os.clock()

RunService.PreRender:Connect(function()
	frames += 1
	local elapsed = os.clock() - since
	if elapsed >= 0.5 then
		fps = math.round(frames / elapsed)
		frames, since = 0, os.clock()
	end
end)

function Metrics.fps(): number
	return fps
end

function Metrics.ping(): number
	return math.round(Players.LocalPlayer:GetNetworkPing() * 1000)
end

return Metrics

end)

---------- client/Core/Overrides ----------
__add("client/Core/Overrides", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Maid = require(__roots.shared.Maid)

local Overrides = {}

function Overrides.apply(maid: Maid.Maid, target: any, properties: { [string]: any })
	for property, forced in properties do
		local original = target[property]
		local current = forced
		target[property] = forced
		current = target[property] -- read back: the engine may clamp or round
		local connection = target:GetPropertyChangedSignal(property):Connect(function()
			local now = target[property]
			if now ~= current then
				original = now
				target[property] = forced
			end
		end)
		maid:Add(function()
			connection:Disconnect()
			target[property] = original
		end)
	end
end

return Overrides

end)

---------- client/Core/Profiles ----------
__add("client/Core/Profiles", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)
local Registry = require(script.Parent.Registry)

local Profiles = {}
Profiles.Changed = Signal.new()
Profiles.names = {}
Profiles.active = nil

local function call(action, name, data)
	local ok, result = pcall(function()
		return Net.func("Configs"):InvokeServer(action, name, data)
	end)
	if not ok then
		return { ok = false, message = "The server did not respond" }
	end
	if result.info then
		Profiles.names = result.info.names
		Profiles.active = result.info.active
		Profiles.Changed:Fire()
	end
	return result
end

local function report(result, title)
	if result.ok then
		Registry.Notice:Fire(title, result.name)
	else
		Registry.Notice:Fire("Configuration not changed", result.message)
	end
end

function Profiles.save(name)
	report(call("save", name, Registry.export()), "Configuration saved")
end

function Profiles.load(name)
	local result = call("load", name)
	if result.ok then
		Registry.import(result.data)
	end
	report(result, "Configuration loaded")
end

function Profiles.delete(name)
	report(call("delete", name), "Configuration deleted")
end

function Profiles.start()
	task.spawn(function()
		local result = call("list")
		if result.ok and Profiles.active then
			Profiles.load(Profiles.active)
		end
	end)
end

return Profiles

end)

---------- client/Core/Registry ----------
__add("client/Core/Registry", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
local Abilities = require(Shared.Abilities)
local Maid = require(Shared.Maid)
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)
local Character = require(script.Parent.Character)

local Registry = {}
Registry.categories = {}
Registry.items = {}
Registry.Changed = Signal.new() -- (id, value, item)
Registry.Notice = Signal.new() -- (title, body): something the player should be told

local values = {}
local running = {}
local pendingSync = {}
local syncQueued = false
local quiet = false

local function queueSync(id, value)
	if not Abilities.defs[id] then
		return
	end
	pendingSync[id] = value
	if syncQueued then
		return
	end
	syncQueued = true
	task.delay(0.1, function()
		syncQueued = false
		local batch = pendingSync
		pendingSync = {}
		Net.event("SetAbilities"):FireServer(batch)
	end)
end

local function stop(item)
	local maid = running[item.id]
	running[item.id] = nil
	if maid then
		maid:Clean()
	end
end

local function start(item)
	if not item.start then
		return
	end
	stop(item)
	local character, humanoid, root
	if item.character then
		character, humanoid, root = Character.get()
		if not character then
			return -- started by Character.Spawned
		end
	end
	local maid = Maid.new()
	running[item.id] = maid
	local ok, result, reason = pcall(item.start, maid, character, humanoid, root)
	if ok and result ~= false then
		return
	end
	if not ok then
		warn(`[VpxrHub] {item.id} failed to start: {result}`)
		reason = "Something went wrong starting this feature"
	end
	stop(item)
	Registry.set(item.id, false)
	Registry.Notice:Fire(item.name .. " unavailable", reason or "Not supported here")
end

local function normalize(item, value)
	local kind = item.kind
	if kind == "toggle" then
		return type(value) == "boolean", value
	elseif kind == "slider" then
		if type(value) ~= "number" or value ~= value then
			return false
		end
		local step = item.step or 1
		value = math.clamp(math.round(value / step) * step, item.min, item.max)
		return true, math.round(value * 1000) / 1000
	elseif kind == "dropdown" then
		return type(value) == "string" and (item.dynamic or table.find(item.options, value) ~= nil), value
	elseif kind == "color" then
		return typeof(value) == "Color3", value
	elseif kind == "keybind" then
		return value == "None" or pcall(function()
			return Enum.KeyCode[value]
		end), value
	end
	return type(value) == "string", value
end

function Registry.get(id): any
	return values[id]
end

function Registry.set(id, value)
	local item = Registry.items[id]
	if not item then
		return
	end
	local ok, clean = normalize(item, value)
	if not ok or values[id] == clean then
		return
	end
	values[id] = clean
	queueSync(id, clean)
	Registry.Changed:Fire(id, clean, item)
	if item.kind == "toggle" then
		if clean then
			start(item)
		else
			stop(item)
		end
	end
end

function Registry.toggle(id)
	Registry.set(id, not values[id])
end

function Registry.observe(ids, fn)
	if type(ids) == "string" then
		ids = { ids }
	end
	fn()
	return Registry.Changed:Connect(function(id)
		if table.find(ids, id) then
			fn()
		end
	end)
end

function Registry.add(item)
	assert(not Registry.items[item.id], "duplicate feature id " .. tostring(item.id))
	Registry.items[item.id] = item
	local def = Abilities.defs[item.id]
	if def then
		item.default = if item.default ~= nil then item.default else def.default
		item.min, item.max, item.options = def.min, def.max, def.options
	end
	if item.kind == "toggle" and item.default == nil then
		item.default = false
	end
	if item.kind == "button" then
		return
	end
	values[item.id] = item.default
	queueSync(item.id, item.default)
	if item.kind == "toggle" then
		Registry.add({ id = "key_" .. item.id, kind = "keybind", name = item.keyName or item.name, default = "None", hidden = true })
	end
end

function Registry.register(category)
	table.insert(Registry.categories, category)
	for _, section in category.sections do
		for _, item in section.items do
			item.category = category
			item.section = section
			Registry.add(item)
		end
		for _, item in section.hiddenItems or {} do
			Registry.add(item)
		end
	end
end

function Registry.start()
	table.sort(Registry.categories, function(a, b)
		return a.order < b.order
	end)
	for id, item in Registry.items do
		if item.kind == "toggle" and values[id] then
			start(item)
		end
	end
	Character.Spawned:Connect(function()
		for id, item in Registry.items do
			if item.character and values[id] then
				start(item)
			end
		end
	end)
	Character.Died:Connect(function()
		for _, item in Registry.items do
			if item.character then
				stop(item)
			end
		end
	end)
	Net.event("AbilityRejected").OnClientEvent:Connect(function(id, reason)
		local item = Registry.items[id]
		if item then
			Registry.set(id, false)
			Registry.Notice:Fire(item.name .. " unavailable", reason)
		end
	end)
end

function Registry.active()
	local list = {}
	for id, item in Registry.items do
		if item.kind == "toggle" and values[id] and item.category and item.category.gameplay and not item.option then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

function Registry.isQuiet()
	return quiet
end

local function bulk(fn)
	quiet = true
	local ok, err = pcall(fn)
	quiet = false
	if not ok then
		warn("[VpxrHub] " .. tostring(err))
	end
end

function Registry.export()
	local data = {}
	for id, value in values do
		local item = Registry.items[id]
		if item.save ~= false and value ~= item.default then
			data[id] = if typeof(value) == "Color3" then "#" .. value:ToHex() else value
		end
	end
	return data
end

function Registry.import(data)
	bulk(function()
		for pass = 1, 2 do -- values first, then toggles, so features start with the right settings
			for id, item in Registry.items do
				if item.save ~= false and item.kind ~= "button" and (item.kind == "toggle") == (pass == 2) then
					local value = data[id]
					if value ~= nil and item.kind == "color" then
						local ok, color = pcall(Color3.fromHex, value)
						value = if ok then color else nil
					end
					Registry.set(id, if value == nil then item.default else value)
				end
			end
		end
	end)
end

function Registry.reset()
	Registry.import({})
end

function Registry.disableAll()
	bulk(function()
		for _, item in Registry.active() do
			Registry.set(item.id, false)
		end
	end)
end

return Registry

end)

---------- client/Core/Sounds ----------
__add("client/Core/Sounds", function(script, require)
local SoundService = game:GetService("SoundService")

local Sounds = {}

local LIBRARY: { [string]: { id: string, speed: number, volume: number } } = {
	Tick = { id = "rbxasset://sounds/volume_slider.ogg", speed = 1.6, volume = 1 },
	Thud = { id = "rbxasset://sounds/action_jump_land.mp3", speed = 1.8, volume = 1 },
	Pop = { id = "rbxasset://sounds/action_jump.mp3", speed = 2.4, volume = 0.8 },
	Splash = { id = "rbxasset://sounds/impact_water.mp3", speed = 2, volume = 0.6 },
	Boom = { id = "rbxasset://sounds/impact_explosion_03.mp3", speed = 1.8, volume = 0.5 },
	Oof = { id = "rbxasset://sounds/ouch.ogg", speed = 1.2, volume = 0.6 },
}
Sounds.names = { "Tick", "Thud", "Pop", "Splash", "Boom", "Oof", "Custom ID" }

local cache: { [string]: Sound } = {}

function Sounds.play(name: string, volume: number, customId: string?)
	local id, speed, gain = "", 1, 1
	if name == "Custom ID" then
		local digits = (customId or ""):match("%d+")
		if not digits then
			return
		end
		id = "rbxassetid://" .. digits
	else
		local entry = LIBRARY[name]
		if not entry then
			return
		end
		id, speed, gain = entry.id, entry.speed, entry.volume
	end
	local key = id .. speed
	local sound = cache[key]
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "VpxrHub"
		sound.SoundId = id
		sound.PlaybackSpeed = speed
		sound.Parent = SoundService
		cache[key] = sound
	end
	sound.Volume = volume * gain
	SoundService:PlayLocalSound(sound)
end

return Sounds

end)

---------- client/Core/Targeting ----------
__add("client/Core/Targeting", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TargetRules = require(__roots.shared.TargetRules)
local Character = require(script.Parent.Character)
local Entities = require(script.Parent.Entities)
local Registry = require(script.Parent.Registry)

local Targeting = {}

local frame = 0
local computedAt = -1
local current = nil
local randomPart, randomUntil, randomFor = "Head", 0, nil

RunService.PreRender:Connect(function()
	frame += 1
end)

local function options()
	return {
		fov = Registry.get("aimFov"),
		mode = Registry.get("targetMode"),
		part = Registry.get("targetPart"),
		visible = Registry.get("visibilityCheck"),
		team = Registry.get("teamCheck"),
		npcs = Registry.get("targetNpcs"),
	}
end

function Targeting.aimPoint(): Vector2
	if UserInputService.MouseEnabled and UserInputService.MouseBehavior ~= Enum.MouseBehavior.LockCenter then
		return UserInputService:GetMouseLocation()
	end
	return workspace.CurrentCamera.ViewportSize / 2
end

function Targeting.aimRay(): Ray
	local point = Targeting.aimPoint()
	return workspace.CurrentCamera:ViewportPointToRay(point.X, point.Y)
end

function Targeting.isEligible(entity): boolean
	return TargetRules.isEligible(Players.LocalPlayer, entity, options())
end

function Targeting.get()
	if computedAt == frame then
		return current
	end
	computedAt = frame
	local character = Character.get()
	if not character then
		current = nil
		return nil
	end
	local opts = options()
	local ray = Targeting.aimRay()
	local entities = Entities.list()

	if Registry.get("targetLock") and current and current.model.Parent and table.find(entities, current) then
		if TargetRules.isEligible(Players.LocalPlayer, current, opts) then
			local offset = current.root.Position - ray.Origin
			local part = TargetRules.getPart(current.model, "Torso")
			local inCone = offset.Unit:Dot(ray.Direction) > math.cos(math.rad(math.min(opts.fov * 2, 90)))
			local seen = not opts.visible or (part and TargetRules.canSee(ray.Origin, part, current.model, character))
			if inCone and seen then
				return current
			end
		end
	end
	current = TargetRules.pick(Players.LocalPlayer, ray.Origin, ray.Direction, entities, opts, character)
	return current
end

function Targeting.part(entity): BasePart?
	local choice = Registry.get("targetPart")
	if choice == "Random" then
		if randomFor ~= entity or os.clock() > randomUntil then
			randomPart = if math.random() < 0.5 then "Head" else "Torso"
			randomUntil = os.clock() + 1.2
			randomFor = entity
		end
		choice = randomPart
	end
	return TargetRules.getPart(entity.model, choice)
end

function Targeting.fovRadius(): number
	local camera = workspace.CurrentCamera
	return math.tan(math.rad(Registry.get("aimFov")))
		/ math.tan(math.rad(camera.FieldOfView / 2))
		* camera.ViewportSize.Y
		/ 2
end

return Targeting

end)

---------- client/Core/WeaponController ----------
__add("client/Core/WeaponController", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = __roots.shared
local Config = require(Shared.Config)
local Maid = require(Shared.Maid)
local Net = require(Shared.Net)
local Character = require(script.Parent.Character)
local Entities = require(script.Parent.Entities)
local Registry = require(script.Parent.Registry)
local Targeting = require(script.Parent.Targeting)

local WeaponController = {}

local handler = nil
local lastFire = 0
local holding = false

function WeaponController.setHandler(new)
	handler = new
end

local function equipped(): Tool?
	local character = Character.get()
	local tool = character and character:FindFirstChildOfClass("Tool")
	return if tool and tool:HasTag(Config.WeaponTag) then tool else nil
end

local function stat(tool, name)
	local value = tool:GetAttribute(name)
	return if value ~= nil then value else Config.WeaponDefaults[name]
end

function WeaponController.look(): (Vector3, BasePart?)
	local character = Character.get()
	local ray = Targeting.aimRay()
	local origin = ray.Origin
	local head = character and character:FindFirstChild("Head")
	if head then
		origin += ray.Direction * math.max((head.Position - origin):Dot(ray.Direction), 0)
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { workspace.CurrentCamera, character }
	local result = workspace:Raycast(origin, ray.Direction * 1000, params)
	if result then
		return result.Position, result.Instance
	end
	return origin + ray.Direction * 1000, nil
end

function WeaponController.canFire(): boolean
	if handler then
		return handler.canFire()
	end
	return equipped() ~= nil
end

function WeaponController.fire()
	if not WeaponController.canFire() then
		return
	end
	local tool = if handler then nil else equipped()
	local interval = if handler then handler.interval() else stat(tool, "FireInterval")
	if Registry.get("rapidFire") then
		interval *= Config.RapidFireMultiplier
	end
	local now = os.clock()
	if now - lastFire < interval then
		return
	end
	lastFire = now
	if handler then
		handler.fire()
		return
	end
	local position, part = WeaponController.look()
	Net.event("Fire"):FireServer(position, if Entities.fromPart(part) then part else nil)
end

function WeaponController.isShooting(): boolean
	return holding
end

local function showShot(_shooter, from, to)
	local length = (to - from).Magnitude
	if length < 1 or length > 5000 then
		return
	end
	local beam = Instance.new("Part")
	beam.Anchored = true
	beam.CanCollide, beam.CanQuery, beam.CanTouch, beam.CastShadow = false, false, false, false
	beam.Material = Enum.Material.Neon
	beam.Color = Color3.fromRGB(255, 232, 190)
	beam.Size = Vector3.new(0.06, 0.06, length)
	beam.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2)
	beam.Transparency = 0.3
	beam.Parent = workspace.CurrentCamera
	local tween = TweenService:Create(beam, TweenInfo.new(0.15), { Transparency = 1 })
	tween.Completed:Once(function()
		beam:Destroy()
	end)
	tween:Play()
end

function WeaponController.start()
	Net.event("ShotFired").OnClientEvent:Connect(showShot)

	local characterMaid = nil
	local function watch(character)
		if characterMaid then
			characterMaid:Clean()
		end
		characterMaid = Maid.new()
		holding = false
		local toolMaid = nil
		characterMaid:Add(function()
			if toolMaid then
				toolMaid:Clean()
			end
		end)
		local function onTool(tool)
			if not tool:IsA("Tool") then
				return
			end
			if toolMaid then
				toolMaid:Clean()
			end
			local maid = Maid.new()
			toolMaid = maid
			maid:Add(function()
				holding = false
			end)
			if tool:GetAttribute("VpxrTeleport") then
				maid:Add(tool.Activated:Connect(function()
					Net.event("Teleport"):FireServer((WeaponController.look()))
				end))
			elseif tool:HasTag(Config.WeaponTag) then
				maid:Add(tool.Activated:Connect(function()
					holding = true
					WeaponController.fire()
				end))
				maid:Add(tool.Deactivated:Connect(function()
					holding = false
				end))
				maid:Add(RunService.Heartbeat:Connect(function()
					if holding and (stat(tool, "Automatic") or Registry.get("rapidFire")) then
						WeaponController.fire()
					end
				end))
			end
		end
		characterMaid:Add(character.ChildAdded:Connect(onTool))
		characterMaid:Add(character.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") and toolMaid then
				toolMaid:Clean()
				toolMaid = nil
			end
		end))
		for _, child in character:GetChildren() do
			onTool(child)
		end
	end
	Character.Spawned:Connect(watch)
	local character = Character.get()
	if character then
		watch(character)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if handler and not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			holding = true
			while handler and holding do
				if Registry.get("rapidFire") then
					WeaponController.fire()
				end
				RunService.Heartbeat:Wait()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if handler and input.UserInputType == Enum.UserInputType.MouseButton1 then
			holding = false
		end
	end)
end

return WeaponController

end)

---------- client/Features/Camera ----------
__add("client/Features/Camera", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Maid = require(__roots.shared.Maid)
local Core = script.Parent.Parent.Core
local Controls = require(Core.Controls)
local Overrides = require(Core.Overrides)
local Registry = require(Core.Registry)

local get = Registry.get
local player = Players.LocalPlayer

local function startFreeCamera(maid, _character, _humanoid, root)
	local camera = workspace.CurrentCamera
	local pitch, yaw = camera.CFrame:ToOrientation()
	local position = camera.CFrame.Position
	local previousType = camera.CameraType
	camera.CameraType = Enum.CameraType.Scriptable
	local wasAnchored = root.Anchored
	root.Anchored = true
	maid:Add(function()
		RunService:UnbindFromRenderStep("VpxrHubFreeCamera")
		root.Anchored = wasAnchored
		camera.CameraType = previousType
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end)

	local function look(delta)
		yaw -= delta.X * 0.005
		pitch = math.clamp(pitch - delta.Y * 0.005, -1.5, 1.5)
	end
	maid:Add(UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
				look(input.Delta)
			end
		elseif input.UserInputType == Enum.UserInputType.Touch and not processed then
			look(input.Delta)
		end
	end))
	RunService:BindToRenderStep("VpxrHubFreeCamera", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local held = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		UserInputService.MouseBehavior =
			if held then Enum.MouseBehavior.LockCurrentPosition else Enum.MouseBehavior.Default
		position += Controls.flyDirection() * get("freeCameraSpeed") * dt
		camera.CFrame = CFrame.new(position) * CFrame.fromOrientation(pitch, yaw, 0)
	end)
end

local function startThirdPerson(maid)
	local inner = nil
	maid:Add(function()
		if inner then
			inner:Clean()
		end
	end)
	maid:Add(Registry.observe("thirdPersonDistance", function()
		if inner then
			inner:Clean()
		end
		inner = Maid.new()
		local distance = get("thirdPersonDistance")
		Overrides.apply(inner, player, { CameraMode = Enum.CameraMode.Classic })
		if distance >= player.CameraMaxZoomDistance then
			Overrides.apply(inner, player, { CameraMaxZoomDistance = distance })
			Overrides.apply(inner, player, { CameraMinZoomDistance = distance })
		else
			Overrides.apply(inner, player, { CameraMinZoomDistance = distance })
			Overrides.apply(inner, player, { CameraMaxZoomDistance = distance })
		end
	end))
end

local function startZoom(maid)
	local camera = workspace.CurrentCamera
	local original = camera.FieldOfView
	local current = original
	maid:Add(RunService.PreRender:Connect(function(dt)
		current += (get("zoomFov") - current) * (1 - math.exp(-14 * dt))
		camera.FieldOfView = current
	end))
	maid:Add(function()
		camera.FieldOfView = original
	end)
end

return {
	id = "camera",
	name = "Camera",
	icon = "camera",
	order = 5,
	gameplay = true,
	sections = {
		{
			name = "Free camera",
			items = {
				{ id = "freeCamera", kind = "toggle", name = "Free camera", tip = "Detach the camera and fly it with your movement controls. Hold right mouse to look. Your character stays put.", character = true, start = startFreeCamera },
				{ id = "freeCameraSpeed", kind = "slider", name = "Camera speed", min = 5, max = 250, default = 50, suffix = " st/s", tip = "Free camera speed in studs per second." },
			},
		},
		{
			name = "View",
			items = {
				{ id = "thirdPerson", kind = "toggle", name = "Third person", tip = "Holds the camera at a fixed distance, even in first-person games.", start = startThirdPerson },
				{ id = "thirdPersonDistance", kind = "slider", name = "Distance", min = 4, max = 50, default = 14, suffix = " st", tip = "Third-person camera distance in studs." },
				{ id = "cameraZoom", kind = "toggle", name = "Camera zoom", tip = "Changes your field of view. Bind a key to use it like a scope.", start = startZoom },
				{ id = "zoomFov", kind = "slider", name = "Zoom field of view", min = 10, max = 120, default = 30, suffix = "°", tip = "Lower zooms in, higher widens the view. Normal is 70." },
			},
		},
	},
}

end)

---------- client/Features/CharacterMods ----------
__add("client/Features/CharacterMods", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameAdapter = require(__roots.shared.GameAdapter)
local Registry = require(script.Parent.Parent.Core.Registry)

local get = Registry.get
local contributors = {}
local loop, controlled = nil, nil

local function stopRotation()
	if loop then
		loop:Disconnect()
		loop = nil
	end
	if controlled and controlled.Parent then
		controlled.AutoRotate = true
	end
	controlled = nil
end

local function rotation(angle)
	return function(maid, _character, humanoid, root)
		contributors[angle] = true
		maid:Add(function()
			contributors[angle] = nil
			if next(contributors) == nil then
				stopRotation()
			end
		end)
		if loop and controlled == humanoid then
			return
		end
		stopRotation()
		controlled = humanoid
		loop = RunService.PreSimulation:Connect(function(dt)
			if humanoid.Sit then
				return
			end
			humanoid.AutoRotate = false
			local _, yaw = workspace.CurrentCamera.CFrame:ToOrientation()
			for contribute in contributors do
				yaw += contribute(dt)
			end
			root.CFrame = CFrame.new(root.Position) * CFrame.fromOrientation(0, yaw, 0)
		end)
	end
end

local spinAngle = 0
local function spin(dt)
	spinAngle = (spinAngle + math.rad(get("spinSpeed")) * dt) % (math.pi * 2)
	return spinAngle
end

local jitterSide, jitterAt = 1, 0
local function jitter()
	if os.clock() - jitterAt > 0.05 then
		jitterAt = os.clock()
		jitterSide = -jitterSide
	end
	return math.rad(get("jitterAngle")) * jitterSide
end

local randomAngle, randomAt = 0, 0
local function randomRotation()
	if os.clock() - randomAt > 0.12 then
		randomAt = os.clock()
		randomAngle = math.random() * math.pi * 2
	end
	return randomAngle
end

local function backward()
	return math.pi
end

local function custom()
	return math.rad(get("customAngle"))
end

local function runAnimation(character)
	local animate = character:FindFirstChild("Animate")
	local group = animate and (animate:FindFirstChild("run") or animate:FindFirstChild("walk"))
	return group and group:FindFirstChildWhichIsA("Animation")
end

local function startFakeMovement(maid, character, humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local animation = runAnimation(character)
	if not animator or not animation then
		return false, "Needs the standard Animate script. Set your run animation in CharacterMods"
	end
	local track = maid:Add(animator:LoadAnimation(animation))
	track.Priority = Enum.AnimationPriority.Movement
	track.Looped = true
	maid:Add(function()
		track:Stop(0.1)
	end)
	maid:Add(RunService.Heartbeat:Connect(function()
		local still = humanoid.MoveDirection.Magnitude < 0.1
		if still and not track.IsPlaying then
			track:Play(0.1)
		elseif not still and track.IsPlaying then
			track:Stop(0.1)
		end
	end))
	return true
end

local function startCrouchSpam(maid, _character, humanoid)
	if not GameAdapter.setCrouch(humanoid, true) then
		return false, "R6 needs your crouch code in GameAdapter.setCrouch"
	end
	maid:Add(function()
		GameAdapter.setCrouch(humanoid, false)
	end)
	maid:Add(task.spawn(function()
		local crouched = true
		while true do
			task.wait(1 / get("crouchRate") / 2)
			crouched = not crouched
			GameAdapter.setCrouch(humanoid, crouched)
		end
	end))
	return true
end

local function startAnimationBreaker(maid, character, humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return false, "This character has no Animator"
	end
	local animate = character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = false
		maid:Add(function()
			animate.Enabled = true
		end)
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		track:Stop(0)
	end
	maid:Add(animator.AnimationPlayed:Connect(function(track)
		track:Stop(0)
	end))
	return true
end

return {
	id = "character",
	name = "Character",
	icon = "character",
	order = 4,
	gameplay = true,
	sections = {
		{
			name = "Spin",
			items = {
				{ id = "spinbot", kind = "toggle", name = "Spinbot", tip = "Spins your character continuously. Your aim isn't affected.", character = true, start = rotation(spin) },
				{ id = "spinSpeed", kind = "slider", name = "Spin speed", min = 90, max = 3600, step = 30, default = 1080, suffix = "°/s", tip = "Degrees per second." },
			},
		},
		{
			name = "Rotation",
			items = {
				{ id = "backward", kind = "toggle", name = "Backward facing", tip = "Your character faces away from where you look.", character = true, start = rotation(backward) },
				{ id = "customRotation", kind = "toggle", name = "Custom character rotation", tip = "Turns your character by a fixed angle from where you look.", character = true, start = rotation(custom) },
				{ id = "customAngle", kind = "slider", name = "Rotation angle", min = -180, max = 180, default = 90, suffix = "°", tip = "Angle used by custom character rotation." },
				{ id = "jitter", kind = "toggle", name = "Jitter", tip = "Flicks your character left and right.", character = true, start = rotation(jitter) },
				{ id = "jitterAngle", kind = "slider", name = "Jitter angle", min = 5, max = 120, default = 45, suffix = "°", tip = "How far each jitter turns." },
				{ id = "randomRotation", kind = "toggle", name = "Random rotation", tip = "Snaps your character to random directions.", character = true, start = rotation(randomRotation) },
			},
		},
		{
			name = "Animation",
			items = {
				{ id = "fakeMovement", kind = "toggle", name = "Fake movement", tip = "Plays your run animation while you stand still.", character = true, start = startFakeMovement },
				{ id = "animationBreaker", kind = "toggle", name = "Animation breaker", tip = "Stops all of your character's animations.", character = true, start = startAnimationBreaker },
				{ id = "crouchSpam", kind = "toggle", name = "Crouch spam", tip = "Crouches and stands rapidly.", character = true, start = startCrouchSpam },
				{ id = "crouchRate", kind = "slider", name = "Crouch rate", min = 1, max = 12, default = 5, suffix = "/s", tip = "Crouches per second." },
			},
		},
		{
			name = "Desync",
			items = {
				{ id = "desync", kind = "toggle", name = "Character desync", tip = "Your visible body and hitboxes jump around your true position. Everyone sees it." },
				{ id = "desyncOffset", kind = "slider", name = "Desync distance", step = 0.5, suffix = " st", tip = "How far your body is displaced, in studs." },
			},
		},
	},
}

end)

---------- client/Features/Combat ----------
__add("client/Features/Combat", function(script, require)
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Core = script.Parent.Parent.Core
local Entities = require(Core.Entities)
local Registry = require(Core.Registry)
local Targeting = require(Core.Targeting)
local WeaponController = require(Core.WeaponController)
local UI = script.Parent.Parent.UI
local Layer = require(UI.Layer)
local Theme = require(UI.Theme)

local get = Registry.get

local function yawPitch(direction)
	return math.atan2(-direction.X, -direction.Z), math.asin(math.clamp(direction.Y, -1, 1))
end

local function wrap(angle)
	return (angle + math.pi) % (math.pi * 2) - math.pi
end

local function aimbotEngaged()
	local mode = get("aimActivation")
	if mode == "Always" or not UserInputService.MouseEnabled then
		return true
	elseif mode == "While shooting" then
		return WeaponController.isShooting()
	end
	return UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
end

local function startAimbot(maid)
	RunService:BindToRenderStep("VpxrHubAimbot", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local camera = workspace.CurrentCamera
		if get("freeCamera") or camera.CameraType == Enum.CameraType.Scriptable or not aimbotEngaged() then
			return
		end
		local target = Targeting.get()
		local part = target and Targeting.part(target)
		if not part then
			return
		end
		local goal = part.Position
		if get("prediction") then
			goal += part.AssemblyLinearVelocity * (get("predictionTime") / 1000)
		end
		local aimYaw, aimPitch = yawPitch(Targeting.aimRay().Direction)
		local goalYaw, goalPitch = yawPitch((goal - camera.CFrame.Position).Unit)
		local smoothing = get("aimSmoothing")
		local alpha = if smoothing <= 0 then 1 else 1 - math.exp(-dt * 60 / (1 + smoothing * 0.4))
		local yaw, pitch = yawPitch(camera.CFrame.LookVector)
		yaw += wrap(goalYaw - aimYaw) * alpha
		pitch = math.clamp(pitch + (goalPitch - aimPitch) * alpha, -1.35, 1.35)
		camera.CFrame = CFrame.new(camera.CFrame.Position) * CFrame.fromOrientation(pitch, yaw, 0)
	end)
	maid:Add(function()
		RunService:UnbindFromRenderStep("VpxrHubAimbot")
	end)
end

local function startTriggerbot(maid)
	local onTargetSince = nil
	maid:Add(RunService.Heartbeat:Connect(function()
		if not WeaponController.canFire() then
			onTargetSince = nil
			return
		end
		local _, part = WeaponController.look()
		local entity = Entities.fromPart(part)
		if not entity or not Targeting.isEligible(entity) then
			onTargetSince = nil
			return
		end
		onTargetSince = onTargetSince or os.clock()
		if os.clock() - onTargetSince >= get("triggerDelay") / 1000 then
			WeaponController.fire()
		end
	end))
end

local function startFovCircle(maid)
	local circle = maid:Add(Theme.new("Frame", {
		Name = "FovCircle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		stroke = get("fovColor"),
		Parent = Layer.world,
	}))
	Theme.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = circle })
	circle.UIStroke.Transparency = 0.25
	maid:Add(Registry.observe("fovColor", function()
		circle.UIStroke.Color = get("fovColor")
	end))
	maid:Add(RunService.PreRender:Connect(function()
		local point, radius = Targeting.aimPoint(), Targeting.fovRadius()
		circle.Position = UDim2.fromOffset(point.X, point.Y)
		circle.Size = UDim2.fromOffset(radius * 2, radius * 2)
	end))
end

return {
	id = "combat",
	name = "Combat",
	icon = "combat",
	order = 1,
	gameplay = true,
	sections = {
		{
			name = "Aimbot",
			items = {
				{ id = "aimbot", kind = "toggle", name = "Aimbot", tip = "Turns your camera toward the best target inside the aim FOV.", start = startAimbot },
				{ id = "aimActivation", kind = "dropdown", name = "Activation", options = { "Hold right mouse", "While shooting", "Always" }, default = "Hold right mouse", tip = "When the aimbot takes over. Touch devices always use Always." },
				{ id = "aimSmoothing", kind = "slider", name = "Aim smoothing", min = 0, max = 30, default = 8, tip = "Higher turns more gradually. 0 snaps instantly." },
				{ id = "targetLock", kind = "toggle", option = true, name = "Target lock", tip = "Stays on one target until it dies, leaves the area or breaks line of sight." },
				{ id = "prediction", kind = "toggle", option = true, name = "Target prediction", tip = "Aims ahead of moving targets." },
				{ id = "predictionTime", kind = "slider", name = "Prediction amount", min = 0, max = 500, step = 5, default = 80, suffix = " ms", tip = "How far ahead to aim. Around your ping works well for hitscan weapons." },
			},
		},
		{
			name = "Weapon assists",
			items = {
				{ id = "silentAim", kind = "toggle", name = "Silent aim", tip = "The server redirects your shots to a target inside the aim FOV. Your camera doesn't move." },
				{ id = "triggerbot", kind = "toggle", name = "Triggerbot", tip = "Fires automatically while your crosshair is on an eligible target.", start = startTriggerbot },
				{ id = "triggerDelay", kind = "slider", name = "Trigger delay", min = 0, max = 500, step = 5, default = 40, suffix = " ms", tip = "Time on target before the triggerbot fires." },
				{ id = "rapidFire", kind = "toggle", name = "Rapid fire", tip = "Raises your fire rate and lets you hold to fire. The limit is enforced by the server." },
			},
		},
		{
			name = "Targeting",
			items = {
				{ id = "targetMode", kind = "dropdown", name = "Target selection", tip = "Which target wins when several are inside the FOV." },
				{ id = "targetPart", kind = "dropdown", name = "Target body part", tip = "Where aimbot and silent aim point." },
				{ id = "visibilityCheck", kind = "toggle", option = true, name = "Visibility check", tip = "Ignores targets behind walls." },
				{ id = "teamCheck", kind = "toggle", option = true, name = "Team check", tip = "Ignores your teammates." },
				{ id = "targetNpcs", kind = "toggle", option = true, name = "Target NPCs", tip = "Lets aim features select NPCs as well as players." },
			},
		},
		{
			name = "Field of view",
			items = {
				{ id = "aimFov", kind = "slider", name = "Aim FOV", step = 0.5, suffix = "°", tip = "Size of the cone around your crosshair where targets are picked up." },
				{ id = "fovCircle", kind = "toggle", name = "Show FOV circle", tip = "Draws the aim FOV on screen.", start = startFovCircle },
				{ id = "fovColor", kind = "color", name = "Circle color", default = Color3.fromRGB(236, 236, 239), tip = "Color of the FOV circle." },
			},
		},
	},
}

end)

---------- client/Features/Feedback ----------
__add("client/Features/Feedback", function(script, require)
local Core = script.Parent.Parent.Core
local Hits = require(Core.Hits)
local Registry = require(Core.Registry)
local Sounds = require(Core.Sounds)
local Targeting = require(Core.Targeting)
local UI = script.Parent.Parent.UI
local Layer = require(UI.Layer)
local Notifications = require(UI.Notifications)
local Theme = require(UI.Theme)

local get = Registry.get

local TweenService = game:GetService("TweenService")

local function animate(instance, duration, goal, owner)
	local tween = TweenService:Create(instance, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	if owner then
		tween.Completed:Once(function()
			owner:Destroy()
		end)
	end
	tween:Play()
end

local function playHitSound()
	Sounds.play(get("hitSoundType"), get("hitSoundVolume") / 100, get("hitSoundId"))
end

local function startHitSounds(maid)
	maid:Add(Hits.Confirmed:Connect(playHitSound))
end

local function startHitMarkers(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		local point, size = Targeting.aimPoint(), get("hitMarkerSize")
		local color = if hit.killed then Theme.accent else get("hitMarkerColor")
		local holder = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(point.X, point.Y),
			Size = UDim2.new(),
			Parent = Layer.world,
		})
		task.delay(0.35, holder.Destroy, holder)
		for _, corner in { Vector2.new(1, 1), Vector2.new(-1, 1), Vector2.new(1, -1), Vector2.new(-1, -1) } do
			local near, far = corner * (4 + size / 2), corner * (8 + size / 2)
			local arm = Theme.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(near.X, near.Y),
				Size = UDim2.fromOffset(size, 2),
				Rotation = if corner.X * corner.Y > 0 then 45 else -45,
				BackgroundColor3 = color,
				Parent = holder,
			})
			animate(arm, 0.3, { Position = UDim2.fromOffset(far.X, far.Y), BackgroundTransparency = 1 })
		end
	end))
end

local function startDamage(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		local anchor = Instance.new("Attachment")
		anchor.WorldPosition = hit.position + Vector3.new(math.random() - 0.5, 0.5, math.random() - 0.5) * 2
		anchor.Parent = workspace.Terrain
		local gui = Instance.new("BillboardGui")
		gui.Adornee = anchor
		gui.AlwaysOnTop = true
		gui.Size = UDim2.fromOffset(80, 28)
		gui.ResetOnSpawn = false
		gui.Parent = anchor
		local label = Theme.new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			Font = Theme.fontBold,
			Text = tostring(math.max(1, math.round(hit.damage))),
			TextSize = if hit.headshot then 24 else 19,
			TextColor3 = if hit.headshot then Theme.accent else get("damageColor"),
			TextStrokeTransparency = 0.6,
			Parent = gui,
		})
		animate(gui, 0.8, { StudsOffset = Vector3.new(0, 2.5, 0) }, anchor)
		task.delay(0.35, function()
			animate(label, 0.45, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end)
	end))
end

local function effectPart(shape, size, cframe)
	local item = Instance.new("Part")
	item.Shape = shape
	item.Size = size
	item.CFrame = cframe
	item.Anchored = true
	item.CanCollide, item.CanTouch, item.CanQuery, item.CastShadow = false, false, false, false
	item.Material = Enum.Material.Neon
	item.Color = get("killEffectColor")
	item.Transparency = 0.2
	item.Parent = workspace.CurrentCamera
	return item
end

local EFFECTS = {}
function EFFECTS.Shatter(position)
	for _ = 1, 14 do
		local direction = Random.new():NextUnitVector()
		local size = Vector3.one * (0.25 + math.random() * 0.4)
		local shard = effectPart(Enum.PartType.Block, size, CFrame.new(position))
		animate(shard, 0.6, {
			CFrame = CFrame.new(position + direction * (4 + math.random() * 4)) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
			Size = Vector3.one * 0.05,
			Transparency = 1,
		}, shard)
	end
end
function EFFECTS.Ring(position)
	local flat = CFrame.new(position - Vector3.yAxis) * CFrame.Angles(0, 0, math.pi / 2)
	local ring = effectPart(Enum.PartType.Cylinder, Vector3.new(0.15, 1, 1), flat)
	animate(ring, 0.5, { Size = Vector3.new(0.05, 16, 16), Transparency = 1 }, ring)
end
function EFFECTS.Beam(position)
	local upright = CFrame.new(position + Vector3.yAxis * 20) * CFrame.Angles(0, 0, math.pi / 2)
	local beam = effectPart(Enum.PartType.Cylinder, Vector3.new(44, 2.5, 2.5), upright)
	animate(beam, 0.7, { Size = Vector3.new(44, 0.05, 0.05), Transparency = 1 }, beam)
end

local function startKillEffects(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		if hit.killed then
			EFFECTS[get("killEffectType")](hit.position)
		end
	end))
end

local function startKillNotifications(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		if hit.killed then
			Notifications.push("Eliminated " .. hit.name, if hit.headshot then "Headshot" else nil, "on")
		end
	end))
end

return {
	id = "feedback",
	name = "Feedback",
	icon = "feedback",
	order = 6,
	gameplay = false,
	sections = {
		{
			name = "Hit sounds",
			items = {
				{ id = "hitSounds", kind = "toggle", name = "Custom hit sounds", tip = "Plays a sound whenever you damage something.", start = startHitSounds },
				{ id = "hitSoundType", kind = "dropdown", name = "Sound", options = Sounds.names, default = "Tick", tip = "Which sound to play." },
				{ id = "hitSoundId", kind = "text", name = "Custom sound ID", default = "", placeholder = "Audio asset ID", tip = "Used when Sound is set to Custom ID. The audio must be allowed in this experience." },
				{ id = "hitSoundVolume", kind = "slider", name = "Volume", min = 0, max = 100, step = 5, default = 60, suffix = "%", tip = "Hit sound volume." },
				{ id = "hitSoundTest", kind = "button", name = "Play sound", tip = "Preview the selected sound.", run = playHitSound },
			},
		},
		{
			name = "Hit markers",
			items = {
				{ id = "hitMarkers", kind = "toggle", name = "Custom hit markers", tip = "Flashes an X at your crosshair when you hit. Kills use the accent color.", start = startHitMarkers },
				{ id = "hitMarkerSize", kind = "slider", name = "Size", min = 4, max = 24, default = 9, suffix = " px", tip = "Length of each line." },
				{ id = "hitMarkerColor", kind = "color", name = "Color", default = Color3.new(1, 1, 1), tip = "Hit marker color." },
			},
		},
		{
			name = "Damage indicators",
			items = {
				{ id = "damageIndicators", kind = "toggle", name = "Damage indicators", tip = "Floating damage numbers where you hit. Headshots use the accent color.", start = startDamage },
				{ id = "damageColor", kind = "color", name = "Color", default = Color3.new(1, 1, 1), tip = "Color for body hits." },
			},
		},
		{
			name = "Kills",
			items = {
				{ id = "killEffects", kind = "toggle", name = "Custom kill effects", tip = "Plays an effect where your target died. Only you see it.", start = startKillEffects },
				{ id = "killEffectType", kind = "dropdown", name = "Effect", options = { "Shatter", "Ring", "Beam" }, default = "Shatter", tip = "Which effect to play." },
				{ id = "killEffectColor", kind = "color", name = "Effect color", default = Color3.fromRGB(94, 214, 160), tip = "Color of the kill effect." },
				{ id = "killNotifications", kind = "toggle", name = "Kill notifications", tip = "Shows who you eliminated.", start = startKillNotifications },
			},
		},
	},
}

end)

---------- client/Features/HudPage ----------
__add("client/Features/HudPage", function(script, require)
local HudElement = require(script.Parent.Parent.UI.HudElement)

local definitions = {}
for _, module in script.Parent.Parent.Hud:GetChildren() do
	if module:IsA("ModuleScript") then
		table.insert(definitions, require(module))
	end
end
table.sort(definitions, function(a, b)
	return a.order < b.order
end)

local sections = {}
for _, definition in definitions do
	local id = definition.id
	local items = {
		{ id = id, kind = "toggle", name = "Show", keyName = definition.name, tip = definition.tip .. " Drag it while the menu is open.", default = definition.default, start = function(maid)
			HudElement.mount(definition, maid)
		end },
		{ id = id .. "Scale", kind = "slider", name = "Scale", min = 60, max = 180, step = 5, default = 100, suffix = "%", tip = "Size of this element." },
		{ id = id .. "Background", kind = "slider", name = "Background", min = 0, max = 100, step = 5, default = 85, suffix = "%", tip = "Opacity of the panel behind this element." },
	}
	for _, extra in definition.items or {} do
		table.insert(items, extra)
	end
	table.insert(sections, { name = definition.name, items = items, hiddenItems = {
		{ id = id .. "Position", kind = "text", name = definition.name, default = "", hidden = true },
	} })
end

return { id = "hud", name = "HUD", icon = "hud", order = 7, sections = sections }

end)

---------- client/Features/Movement ----------
__add("client/Features/Movement", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = __roots.shared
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
	platform.Parent = workspace.CurrentCamera
	maid:Add(RunService.PreSimulation:Connect(function(dt)
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and not UserInputService:GetFocusedTextBox() then
			height -= 25 * dt
		else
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

end)

---------- client/Features/ProfilesPage ----------
__add("client/Features/ProfilesPage", function(script, require)
local Core = script.Parent.Parent.Core
local Profiles = require(Core.Profiles)
local Registry = require(Core.Registry)

local get, set = Registry.get, Registry.set

Profiles.Changed:Connect(function()
	local selected = get("profileSelected")
	if not table.find(Profiles.names, selected) then
		set("profileSelected", Profiles.active or Profiles.names[1] or "")
	end
end)

local function needSelection(action)
	return function()
		local name = get("profileSelected")
		if name == "" then
			Registry.Notice:Fire("No profile selected", "Save one first, or pick one from the list")
			return
		end
		action(name)
	end
end

return {
	id = "profiles",
	name = "Profiles",
	icon = "profiles",
	order = 8,
	sections = {
		{
			name = "New profile",
			items = {
				{ id = "profileName", kind = "text", name = "Name", default = "", placeholder = "e.g. Ranked", save = false, tip = "Letters, numbers, spaces, - and _. Up to 24 characters." },
				{ id = "profileSaveNew", kind = "button", name = "Save as new profile", tip = "Saves every current setting, keybind and HUD position under this name.", run = function()
					local name = get("profileName")
					Profiles.save(name)
					if table.find(Profiles.names, name) then
						set("profileSelected", name)
						set("profileName", "")
					end
				end },
			},
		},
		{
			name = "Saved profiles",
			items = {
				{ id = "profileSelected", kind = "dropdown", name = "Profile", default = "", save = false, dynamic = function()
					return Profiles.names
				end, emptyText = "You have no saved profiles yet", tip = "The last profile you saved or loaded is applied automatically when you join." },
				{ id = "profileLoad", kind = "button", name = "Load configuration", tip = "Replaces your current settings with this profile.", run = needSelection(Profiles.load) },
				{ id = "profileOverwrite", kind = "button", name = "Save configuration", confirm = true, tip = "Overwrites this profile with your current settings.", run = needSelection(Profiles.save) },
				{ id = "profileDelete", kind = "button", name = "Delete configuration", confirm = true, tip = "Permanently removes this profile.", run = needSelection(Profiles.delete) },
			},
		},
	},
}

end)

---------- client/Features/Settings ----------
__add("client/Features/Settings", function(script, require)
local Core = script.Parent.Parent.Core
local Registry = require(Core.Registry)

local get = Registry.get

return {
	id = "settings",
	name = "Settings",
	icon = "settings",
	order = 9,
	sections = {
		{
			name = "Appearance",
			items = {
				{ id = "accent", kind = "color", name = "Accent color", default = Color3.fromRGB(94, 214, 160), tip = "Used for active controls and highlights." },
				{ id = "menuTransparency", kind = "slider", name = "Menu transparency", min = 0, max = 80, default = 0, suffix = "%", tip = "See the game through the menu." },
				{ id = "uiScale", kind = "slider", name = "UI scale", min = 60, max = 150, step = 5, default = 100, suffix = "%", tip = "Size of the menu, popups and notifications." },
				{ id = "animationSpeed", kind = "slider", name = "Animation speed", min = 0, max = 3, step = 0.1, default = 1, suffix = "x", tip = "0 turns menu animation off." },
			},
		},
		{
			name = "Input",
			items = {
				{ id = "menuKey", kind = "keybind", name = "Menu key", default = "RightShift", tip = "Opens and closes this menu." },
			},
		},
		{
			name = "Notifications",
			items = {
				{ id = "notifications", kind = "toggle", option = true, name = "Feature notifications", default = true, tip = "Shows a message when a feature turns on or off." },
				{ id = "notificationSounds", kind = "toggle", option = true, name = "Notification sounds", default = true, tip = "Plays a soft tick with each message." },
				{ id = "notificationVolume", kind = "slider", name = "Volume", min = 0, max = 100, step = 5, default = 40, suffix = "%", tip = "Notification volume." },
			},
		},
		{
			name = "Reset",
			items = {
				{ id = "disableAll", kind = "button", name = "Disable all features", tip = "Turns off every gameplay feature. Your settings stay as they are.", run = function()
					local count = #Registry.active()
					Registry.disableAll()
					Registry.Notice:Fire("All features off", if count == 1 then "1 feature disabled" else count .. " features disabled")
				end },
				{ id = "resetDefaults", kind = "button", confirm = true, name = "Reset to defaults", tip = "Restores every setting. Saved profiles are not deleted.", run = function()
					Registry.reset()
					Registry.Notice:Fire("Defaults restored", "Saved profiles were not changed")
				end },
			},
		},
	},
	apply = function(Theme, Window)
		Registry.observe("accent", function()
			Theme.setAccent(get("accent"))
		end)
		Registry.observe("menuTransparency", function()
			Theme.setTransparency(get("menuTransparency") / 100)
		end)
		Registry.observe("uiScale", function()
			Window.setScale(get("uiScale") / 100)
		end)
		Registry.observe("animationSpeed", function()
			Theme.speed = get("animationSpeed")
		end)
	end,
}

end)

---------- client/Features/Visuals ----------
__add("client/Features/Visuals", function(script, require)
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Core = script.Parent.Parent.Core
local Esp = require(Core.Esp)
local Overrides = require(Core.Overrides)
local Registry = require(Core.Registry)
local Targeting = require(Core.Targeting)
local UI = script.Parent.Parent.UI
local Layer = require(UI.Layer)
local Theme = require(UI.Theme)
local Window = require(UI.Window)

local get = Registry.get

local function startCrosshair(maid)
	local holder = maid:Add(Theme.new("Frame", {
		Name = "Crosshair",
		BackgroundTransparency = 1,
		Size = UDim2.new(),
		Parent = Layer.world,
	}))
	local arms = {}
	for index, direction in { Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1) } do
		arms[index] = {
			direction = direction,
			frame = Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Parent = holder }),
		}
	end
	local dot = Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Parent = holder })
	maid:Add(Registry.observe(
		{ "crosshairSize", "crosshairGap", "crosshairThickness", "crosshairColor", "crosshairDot" },
		function()
			local length, gap, thickness = get("crosshairSize"), get("crosshairGap"), get("crosshairThickness")
			for _, arm in arms do
				local offset = arm.direction * (gap + length / 2)
				arm.frame.Position = UDim2.fromOffset(offset.X, offset.Y)
				arm.frame.Size = if arm.direction.X ~= 0
					then UDim2.fromOffset(length, thickness)
					else UDim2.fromOffset(thickness, length)
				arm.frame.BackgroundColor3 = get("crosshairColor")
			end
			dot.Size = UDim2.fromOffset(thickness + 1, thickness + 1)
			dot.BackgroundColor3 = get("crosshairColor")
			dot.Visible = get("crosshairDot")
		end
	))
	maid:Add(RunService.PreRender:Connect(function()
		local point = Targeting.aimPoint()
		holder.Position = UDim2.fromOffset(point.X, point.Y)
	end))
	local function cursor()
		UserInputService.MouseIconEnabled = Window.isOpen()
	end
	cursor()
	maid:Add(Window.Toggled:Connect(cursor))
	maid:Add(function()
		UserInputService.MouseIconEnabled = true
	end)
end

local function startFullbright(maid)
	Overrides.apply(maid, Lighting, {
		Ambient = Color3.fromRGB(178, 178, 178),
		OutdoorAmbient = Color3.fromRGB(178, 178, 178),
		Brightness = 2,
		ClockTime = 14,
		ExposureCompensation = 0,
	})
end

local function startNoFog(maid)
	Overrides.apply(maid, Lighting, { FogStart = 1e6, FogEnd = 1e6 })
	local function clear(item)
		if item:IsA("Atmosphere") then
			Overrides.apply(maid, item, { Density = 0, Haze = 0 })
		end
	end
	for _, item in Lighting:GetChildren() do
		clear(item)
	end
	maid:Add(Lighting.ChildAdded:Connect(clear))
end

local function startNoShadows(maid)
	Overrides.apply(maid, Lighting, { GlobalShadows = false })
end

local function part(id, name, tip, default)
	return { id = id, kind = "toggle", option = true, name = name, tip = tip .. " Shown for whichever of Player ESP and NPC ESP is on.", default = default }
end

return {
	id = "visuals",
	name = "Visuals",
	icon = "visuals",
	order = 2,
	gameplay = true,
	sections = {
		{
			name = "ESP",
			items = {
				{ id = "playerEsp", kind = "toggle", name = "Player ESP", tip = "Shows other players through walls, using the elements you pick.", start = Esp.use },
				{ id = "npcEsp", kind = "toggle", name = "NPC ESP", tip = "Shows NPCs through walls, using the elements you pick.", start = Esp.use },
				{ id = "espHideTeam", kind = "toggle", option = true, name = "Hide teammates", tip = "Leaves teammates out of Player ESP." },
				{ id = "espMaxDistance", kind = "slider", name = "Maximum distance", min = 50, max = 3000, step = 50, default = 1000, suffix = " st", tip = "Characters farther than this are not drawn." },
			},
		},
		{
			name = "ESP elements",
			items = {
				part("espBox", "Box", "Outline around the character.", true),
				part("espName", "Name", "Display name above the character.", true),
				part("espHealth", "Health bar", "Vertical bar showing remaining health.", true),
				part("espDistance", "Distance", "Distance in studs.", false),
				part("espWeapon", "Weapon", "Name of the equipped tool.", false),
				part("espSkeleton", "Skeleton", "Lines along the character's limbs.", false),
				part("espTracers", "Tracers", "Line from the bottom of your screen.", false),
				part("espHeadDot", "Head dot", "Dot on the head.", false),
				part("espChams", "Chams", "Solid colored highlight visible through walls.", false),
			},
		},
		{
			name = "ESP colors",
			items = {
				{ id = "enemyColor", kind = "color", name = "Enemies", default = Color3.fromRGB(240, 92, 92), tip = "Color for enemy players." },
				{ id = "friendlyColor", kind = "color", name = "Teammates", default = Color3.fromRGB(94, 170, 240), tip = "Color for teammates." },
				{ id = "npcColor", kind = "color", name = "NPCs", default = Color3.fromRGB(240, 190, 92), tip = "Color for NPCs." },
				{ id = "espUnified", kind = "toggle", option = true, name = "One color for everything", tip = "Uses the color below for all ESP instead of the three above." },
				{ id = "espColor", kind = "color", name = "ESP color", default = Color3.fromRGB(94, 214, 160), tip = "Color wheel for all ESP. Turn on One color for everything to use it." },
				{ id = "espRainbow", kind = "toggle", option = true, name = "RGB cycle", tip = "All ESP cycles through every hue. Overrides the other colors." },
			},
		},
		{
			name = "Crosshair",
			items = {
				{ id = "crosshair", kind = "toggle", name = "Custom crosshair", tip = "Replaces the cursor with your own crosshair.", start = startCrosshair },
				{ id = "crosshairSize", kind = "slider", name = "Length", min = 1, max = 30, default = 7, suffix = " px", tip = "Length of each arm." },
				{ id = "crosshairGap", kind = "slider", name = "Gap", min = 0, max = 20, default = 4, suffix = " px", tip = "Space around the center." },
				{ id = "crosshairThickness", kind = "slider", name = "Thickness", min = 1, max = 6, default = 2, suffix = " px", tip = "Thickness of each arm." },
				{ id = "crosshairDot", kind = "toggle", option = true, name = "Center dot", default = false, tip = "Adds a dot in the middle." },
				{ id = "crosshairColor", kind = "color", name = "Color", default = Color3.fromRGB(236, 236, 239), tip = "Crosshair color." },
			},
		},
		{
			name = "World",
			items = {
				{ id = "fullbright", kind = "toggle", name = "Fullbright", tip = "Lights the whole map evenly.", start = startFullbright },
				{ id = "noFog", kind = "toggle", name = "Remove fog", tip = "Clears fog and atmospheric haze.", start = startNoFog },
				{ id = "noShadows", kind = "toggle", name = "Remove shadows", tip = "Turns off sun shadows. Can also improve performance.", start = startNoShadows },
			},
		},
	},
}

end)

---------- client/Hud/ActiveFeatures ----------
__add("client/Hud/ActiveFeatures", function(script, require)
local Registry = require(script.Parent.Parent.Core.Registry)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudActive",
	order = 2,
	name = "Active features",
	tip = "Lists every gameplay feature that is on.",
	size = Vector2.new(180, 50),
	position = Vector2.new(0.99, 0.12),
	build = function(maid, body, resize)
		HudElement.title(body, "Active features")
		local rows = {}
		local function update()
			local active = Registry.active()
			for index = 1, math.max(#active, #rows, 1) do
				local row = rows[index]
				if not row then
					row = HudElement.text(body, {
						Position = UDim2.fromOffset(12, 8 + index * 18),
						Size = UDim2.new(1, -24, 0, 18),
						TextColor3 = Theme.muted,
					})
					rows[index] = row
				end
				local item = active[index]
				row.Visible = item ~= nil or (index == 1 and #active == 0)
				row.Text = if item then item.name else "Nothing enabled"
			end
			resize(180, 34 + math.max(#active, 1) * 18)
		end
		update()
		maid:Add(Registry.Changed:Connect(function(_, _, item)
			if item.kind == "toggle" then
				update()
			end
		end))
	end,
}

end)

---------- client/Hud/CombatStats ----------
__add("client/Hud/CombatStats", function(script, require)
local player = game:GetService("Players").LocalPlayer
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

local function stat(name)
	return player:GetAttribute(name) or 0
end

return {
	id = "hudStats",
	order = 6,
	name = "Combat stats",
	tip = "Kills, deaths, accuracy and kill streak for this session.",
	size = Vector2.new(264, 52),
	position = Vector2.new(0.5, 0.02),
	build = function(maid, body)
		local values = {}
		for index, title in { "Kills", "Deaths", "Accuracy", "Streak" } do
			local x = UDim2.new((index - 1) / 4, 0, 0, 0)
			values[title] = HudElement.text(body, {
				Position = x + UDim2.fromOffset(0, 7),
				Size = UDim2.new(0.25, 0, 0, 20),
				Font = Theme.fontBold,
				TextSize = 18,
				TextXAlignment = Enum.TextXAlignment.Center,
			})
			HudElement.text(body, {
				Position = x + UDim2.fromOffset(0, 27),
				Size = UDim2.new(0.25, 0, 0, 16),
				Text = title,
				TextSize = 13,
				TextColor3 = Theme.muted,
				TextXAlignment = Enum.TextXAlignment.Center,
			})
		end
		local function update()
			local shots, hits = stat("VpxrShots"), stat("VpxrHits")
			values.Kills.Text = tostring(stat("VpxrKills"))
			values.Deaths.Text = tostring(stat("VpxrDeaths"))
			values.Accuracy.Text = if shots > 0 then math.min(100, math.round(hits / shots * 100)) .. "%" else "0%"
			values.Streak.Text = tostring(stat("VpxrStreak"))
		end
		update()
		maid:Add(player.AttributeChanged:Connect(function(name)
			if name:sub(1, 4) == "Vpxr" then
				update()
			end
		end))
	end,
}

end)

---------- client/Hud/FpsCounter ----------
__add("client/Hud/FpsCounter", function(script, require)
local Metrics = require(script.Parent.Parent.Core.Metrics)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudFps",
	order = 7,
	name = "FPS counter",
	tip = "Frames per second.",
	size = Vector2.new(74, 30),
	position = Vector2.new(0.93, 0.98),
	build = function(maid, body)
		local label = HudElement.text(body, {
			Size = UDim2.fromScale(1, 1),
			Font = Theme.fontBold,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		HudElement.every(maid, 0.5, function()
			label.Text = Metrics.fps() .. " fps"
		end)
	end,
}

end)

---------- client/Hud/KeybindList ----------
__add("client/Hud/KeybindList", function(script, require)
local Core = script.Parent.Parent.Core
local Keybinds = require(Core.Keybinds)
local Registry = require(Core.Registry)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudKeybinds",
	order = 4,
	name = "Keybinds",
	tip = "Every feature you've bound to a key. Brighter means it's on.",
	size = Vector2.new(190, 52),
	position = Vector2.new(0.01, 0.6),
	build = function(maid, body, resize)
		HudElement.title(body, "Keybinds")
		local rows = {}
		local function update()
			local list = Keybinds.list()
			if #list == 0 then
				list = { { name = "None set", key = "", on = false } }
			end
			for index = 1, math.max(#list, #rows) do
				local row = rows[index]
				if not row then
					local position = UDim2.fromOffset(12, 8 + index * 18)
					local size = UDim2.new(1, -24, 0, 18)
					row = {
						name = HudElement.text(body, { Position = position, Size = size - UDim2.fromOffset(56, 0) }),
						key = HudElement.text(body, { Position = position, Size = size, TextXAlignment = Enum.TextXAlignment.Right }),
					}
					rows[index] = row
				end
				local entry = list[index]
				row.name.Text = if entry then entry.name else ""
				row.key.Text = if entry then entry.key else ""
				local on = entry and entry.on
				row.name.TextColor3 = if on then Theme.text else Theme.faint
				row.key.TextColor3 = if on then Theme.accent else Theme.faint
			end
			resize(190, 34 + #list * 18)
		end
		local queued = false
		update()
		maid:Add(Registry.Changed:Connect(function(_, _, item)
			if (item.kind == "keybind" or item.kind == "toggle") and not queued then
				queued = true
				task.defer(function()
					queued = false
					if body.Parent then
						update()
					end
				end)
			end
		end))
	end,
}

end)

---------- client/Hud/Keystrokes ----------
__add("client/Hud/Keystrokes", function(script, require)
local UserInputService = game:GetService("UserInputService")
local Theme = require(script.Parent.Parent.UI.Theme)

local KEYS = { -- name, label, x, y, width
	{ "W", "W", 44, 8, 32 }, { "A", "A", 8, 44, 32 }, { "S", "S", 44, 44, 32 }, { "D", "D", 80, 44, 32 },
	{ "MouseButton1", "LMB", 8, 80, 50 }, { "MouseButton2", "RMB", 62, 80, 50 }, { "Space", "Space", 8, 116, 104 },
}

return {
	id = "hudKeystrokes",
	order = 10,
	name = "Keystrokes",
	tip = "Shows the movement keys and mouse buttons you press.",
	size = Vector2.new(120, 150),
	position = Vector2.new(0.99, 0.75),
	build = function(maid, body)
		local caps = {}
		for _, key in KEYS do
			caps[key[1]] = Theme.new("TextLabel", {
				Position = UDim2.fromOffset(key[3], key[4]),
				Size = UDim2.fromOffset(key[5], if key[1] == "Space" then 26 else 32),
				BackgroundTransparency = 0,
				BackgroundColor3 = Theme.control,
				Font = Theme.fontMedium,
				Text = key[2],
				TextSize = 14,
				TextColor3 = Theme.muted,
				corner = 5,
				Parent = body,
			})
		end
		local function set(input, down)
			local cap = caps[input.KeyCode.Name] or caps[input.UserInputType.Name]
			if cap then
				Theme.tween(cap, if down then 0.05 else 0.2, {
					BackgroundColor3 = if down then Theme.accent else Theme.control,
					TextColor3 = if down then Theme.contrast(Theme.accent) else Theme.muted,
				})
			end
		end
		maid:Add(UserInputService.InputBegan:Connect(function(input)
			set(input, true)
		end))
		maid:Add(UserInputService.InputEnded:Connect(function(input)
			set(input, false)
		end))
	end,
}

end)

---------- client/Hud/PingCounter ----------
__add("client/Hud/PingCounter", function(script, require)
local Metrics = require(script.Parent.Parent.Core.Metrics)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudPing",
	order = 8,
	name = "Ping counter",
	tip = "Network latency to the server.",
	size = Vector2.new(74, 30),
	position = Vector2.new(0.99, 0.98),
	build = function(maid, body)
		local label = HudElement.text(body, {
			Size = UDim2.fromScale(1, 1),
			Font = Theme.fontBold,
			TextSize = 16,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		HudElement.every(maid, 0.5, function()
			label.Text = Metrics.ping() .. " ms"
		end)
	end,
}

end)

---------- client/Hud/Radar ----------
__add("client/Hud/Radar", function(script, require)
local Core = script.Parent.Parent.Core
local Character = require(Core.Character)
local Entities = require(Core.Entities)
local Esp = require(Core.Esp)
local Registry = require(Core.Registry)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)
local GameAdapter = require(__roots.shared.GameAdapter)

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

end)

---------- client/Hud/ServerInfo ----------
__add("client/Hud/ServerInfo", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(__roots.shared.Net)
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

end)

---------- client/Hud/TargetHud ----------
__add("client/Hud/TargetHud", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameAdapter = require(__roots.shared.GameAdapter)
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

end)

---------- client/Hud/Watermark ----------
__add("client/Hud/Watermark", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Config = require(__roots.shared.Config)
local Metrics = require(script.Parent.Parent.Core.Metrics)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudWatermark",
	order = 1,
	name = "Watermark",
	tip = "Hub name with FPS and ping.",
	default = true,
	size = Vector2.new(230, 30),
	position = Vector2.new(0.99, 0.02),
	build = function(maid, body, resize)
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			Size = UDim2.fromOffset(3, 12),
			accent = "BackgroundColor3",
			corner = 2,
			Parent = body,
		})
		HudElement.text(body, {
			Position = UDim2.fromOffset(20, 0),
			Size = UDim2.new(0, 90, 1, 0),
			Font = Theme.fontBold,
			Text = Config.HubName,
		})
		local offset = 28 + TextService:GetTextSize(Config.HubName, 14, Theme.fontBold, Vector2.new(400, 30)).X
		local stats = HudElement.text(body, {
			Position = UDim2.fromOffset(offset, 0),
			Size = UDim2.new(1, -offset - 10, 1, 0),
			TextColor3 = Theme.muted,
		})
		HudElement.every(maid, 0.5, function()
			stats.Text = `{Metrics.fps()} fps   {Metrics.ping()} ms`
		end)
		resize(offset + 112, 30)
	end,
}

end)

---------- client/Main ----------
__add("client/Main", function(script, require)
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Client = script.Parent
local Core, UI, Features = Client.Core, Client.UI, Client.Features

local Registry = require(Core.Registry)
local Sounds = require(Core.Sounds)
local Layer = require(UI.Layer)
local Notifications = require(UI.Notifications)
local Theme = require(UI.Theme)
local Window = require(UI.Window)

for _, module in Features:GetChildren() do
	if module:IsA("ModuleScript") then
		Registry.register(require(module))
	end
end

local function chime()
	if Registry.get("notificationSounds") then
		Sounds.play("Tick", Registry.get("notificationVolume") / 100)
	end
end

Registry.Notice:Connect(function(title, body)
	Notifications.push(title, body, "info")
	chime()
end)

require(Core.Entities).start()
require(Core.Controls).start()
require(Core.Hits).start()
require(Core.Character).start()
Registry.start()
require(Core.Keybinds).start()
require(Core.WeaponController).start()
Window.start()
Registry.items.accent.category.apply(Theme, Window)

Registry.Changed:Connect(function(_, value, item)
	if item.kind == "toggle" and not item.option and not Registry.isQuiet() and Registry.get("notifications") then
		local name = if item.category.id == "hud" then item.section.name else item.name
		Notifications.push(name, if value then "Enabled" else "Disabled", if value then "on" else "off")
		chime()
	end
end)

require(Core.Profiles).start()
if not Layer.touchOnly() then
	Window.setOpen(true)
end

end)

---------- client/UI/Components ----------
__add("client/UI/Components", function(script, require)
local Core = script.Parent.Parent.Core
local Keybinds = require(Core.Keybinds)
local Registry = require(Core.Registry)
local Icons = require(script.Parent.Icons)
local Layer = require(script.Parent.Layer)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local Tooltip = require(script.Parent.Tooltip)

local Components = {}
local builders = {}
local ROW, PAD = 34, 12

local function row(item, parent, height)
	local frame = Theme.new("TextButton", {
		Name = item.id,
		BackgroundColor3 = Theme.hover,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		Selectable = item.kind == "toggle",
		corner = 6,
		Parent = parent,
	})
	Tooltip.attach(frame, item.tip)
	return frame
end

local function label(item, parent, rightSpace)
	return Theme.new("TextLabel", {
		Position = UDim2.fromOffset(PAD, 0),
		Size = UDim2.new(1, -PAD - rightSpace, 0, ROW),
		Text = item.name,
		TextColor3 = Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = parent,
	})
end

local function box(class, parent, width, offset)
	local item = Theme.new(class, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -(offset or PAD), 0, ROW / 2),
		Size = UDim2.fromOffset(width, 24),
		BackgroundColor3 = Theme.control,
		TextSize = 14,
		corner = 5,
		Parent = parent,
	})
	item.MouseEnter:Connect(function()
		Theme.tween(item, 0.12, { BackgroundColor3 = Theme.hover })
	end)
	item.MouseLeave:Connect(function()
		Theme.tween(item, 0.12, { BackgroundColor3 = Theme.control })
	end)
	return item
end

local function follow(id, fn)
	Registry.observe(id, fn)
end

local function keyChip(keyId, parent, width, offset, emptyText)
	local chip = box("TextButton", parent, width, offset)
	chip.TextTruncate = Enum.TextTruncate.AtEnd
	local function show()
		local key = Registry.get(keyId)
		chip.Text = if key == "None" then emptyText else Keybinds.label(key)
		chip.TextColor3 = if key == "None" then Theme.faint else Theme.text
	end
	follow(keyId, show)
	chip.Activated:Connect(function()
		chip.Text = "..."
		chip.TextColor3 = Theme.accent
		Keybinds.capture(function(key)
			if key and not (key == "None" and keyId == "menuKey") then
				Registry.set(keyId, key)
			end
			show()
		end)
	end)
	return chip
end

function builders.toggle(item, parent)
	local frame = row(item, parent, ROW)
	local hasKey = not Layer.touchOnly() and not item.option
	local text = label(item, frame, if hasKey then 104 else 56)
	local track = Theme.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -PAD, 0.5, 0),
		Size = UDim2.fromOffset(32, 18),
		corner = 9,
		Parent = frame,
	})
	local knob = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(12, 12),
		corner = 6,
		Parent = track,
	})
	if hasKey then
		local chip = keyChip("key_" .. item.id, frame, 42, PAD + 40, "Bind")
		Tooltip.attach(chip, "Click, then press a key. Backspace clears it, Escape cancels.")
	end
	local first = true
	local function show()
		local on = Registry.get(item.id)
		local time = if first then 0 else 0.2
		first = false
		Theme.tween(track, time, { BackgroundColor3 = if on then Theme.accent else Theme.hover })
		Theme.tween(knob, time, {
			Position = UDim2.new(0, if on then 23 else 9, 0.5, 0),
			BackgroundColor3 = if on then Theme.contrast(Theme.accent) else Theme.muted,
		})
		Theme.tween(text, time, { TextColor3 = if on then Theme.text else Theme.muted })
	end
	follow(item.id, show)
	Theme.AccentChanged:Connect(show)
	frame.MouseEnter:Connect(function()
		Theme.tween(frame, 0.12, { BackgroundTransparency = 0.6 })
	end)
	frame.MouseLeave:Connect(function()
		Theme.tween(frame, 0.2, { BackgroundTransparency = 1 })
	end)
	frame.Activated:Connect(function()
		Registry.toggle(item.id)
	end)
	return ROW
end

function builders.slider(item, parent)
	local HEIGHT = 46
	local frame = row(item, parent, HEIGHT)
	label(item, frame, 80).Size = UDim2.new(1, -PAD - 80, 0, 28)
	local valueBox = Theme.new("TextBox", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, 0),
		Size = UDim2.fromOffset(72, 28),
		BackgroundTransparency = 1,
		ClearTextOnFocus = true,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = frame,
	})
	local track = Theme.new("Frame", {
		Position = UDim2.fromOffset(PAD, 32),
		Size = UDim2.new(1, -PAD * 2, 0, 4),
		BackgroundColor3 = Theme.hover,
		corner = 2,
		Parent = frame,
	})
	local fill = Theme.new("Frame", { accent = "BackgroundColor3", corner = 2, Parent = track })
	local knob = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Theme.text,
		corner = 6,
		Parent = track,
	})
	local function show()
		local value = Registry.get(item.id)
		local alpha = (value - item.min) / (item.max - item.min)
		valueBox.Text = string.format("%g", value) .. (item.suffix or "")
		Theme.tween(fill, 0.12, { Size = UDim2.fromScale(alpha, 1) })
		Theme.tween(knob, 0.12, { Position = UDim2.fromScale(alpha, 0.5) })
	end
	follow(item.id, show)
	valueBox.FocusLost:Connect(function()
		local number = tonumber((valueBox.Text:match("%-?[%d%.]+")))
		if number then
			Registry.set(item.id, number)
		end
		show()
	end)
	local function update(point)
		local alpha = (point.X - Layer.positionOf(track).X) / math.max(track.AbsoluteSize.X, 1)
		Registry.set(item.id, item.min + math.clamp(alpha, 0, 1) * (item.max - item.min))
	end
	local scroller = nil
	Layer.drag(frame, {
		begin = function(point)
			if point.Y < Layer.positionOf(track).Y - 9 * Layer.scale then
				return false -- pressed the label, not the track
			end
			scroller = frame:FindFirstAncestorOfClass("ScrollingFrame")
			if scroller then
				scroller.ScrollingEnabled = false
			end
			Tooltip.hide()
			Theme.tween(knob, 0.12, { Size = UDim2.fromOffset(15, 15) })
			update(point)
			return true
		end,
		move = function(_, point)
			update(point)
		end,
		finish = function()
			if scroller then
				scroller.ScrollingEnabled = true
			end
			Theme.tween(knob, 0.15, { Size = UDim2.fromOffset(12, 12) })
		end,
	})
	return HEIGHT
end

function builders.dropdown(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 160)
	local button = box("TextButton", frame, 144)
	local text = Theme.new("TextLabel", {
		Position = UDim2.fromOffset(9, 0),
		Size = UDim2.new(1, -30, 1, 0),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = button,
	})
	Icons.new("chevron", 12, Theme.muted, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Parent = button,
	})
	follow(item.id, function()
		local value = Registry.get(item.id)
		text.Text = if value == "" then "None" else value
	end)
	button.Activated:Connect(function()
		local options = if item.dynamic then item.dynamic() else item.options
		if #options == 0 then
			Registry.Notice:Fire(item.name, item.emptyText or "Nothing to choose yet")
			return
		end
		Popup.list(button, options, Registry.get(item.id), function(choice)
			Registry.set(item.id, choice)
		end)
	end)
	return ROW
end

function builders.color(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 60)
	local swatch = Theme.new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -PAD, 0.5, 0),
		Size = UDim2.fromOffset(32, 18),
		corner = 5,
		stroke = Theme.border,
		Parent = frame,
	})
	follow(item.id, function()
		swatch.BackgroundColor3 = Registry.get(item.id)
	end)
	local function open()
		Popup.colorWheel(swatch, Registry.get(item.id), function(color)
			Registry.set(item.id, color)
		end)
	end
	swatch.Activated:Connect(open)
	frame.Activated:Connect(open)
	return ROW
end

function builders.keybind(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 100)
	keyChip(item.id, frame, 84, PAD, "None")
	return ROW
end

function builders.text(item, parent)
	local frame = row(item, parent, ROW)
	label(item, frame, 160)
	local input = box("TextBox", frame, 144)
	input.ClearTextOnFocus = false
	input.PlaceholderText = item.placeholder or ""
	input.PlaceholderColor3 = Theme.faint
	input.TextTruncate = Enum.TextTruncate.AtEnd
	follow(item.id, function()
		input.Text = Registry.get(item.id)
	end)
	input.FocusLost:Connect(function()
		Registry.set(item.id, input.Text:sub(1, 48))
		input.Text = Registry.get(item.id)
	end)
	return ROW
end

function builders.button(item, parent)
	local frame = row(item, parent, ROW + 4)
	local button = Theme.new("TextButton", {
		Position = UDim2.fromOffset(PAD, 4),
		Size = UDim2.new(1, -PAD * 2, 0, 30),
		BackgroundColor3 = Theme.control,
		Font = Theme.fontMedium,
		Text = item.name,
		corner = 6,
		Parent = frame,
	})
	button.MouseEnter:Connect(function()
		Theme.tween(button, 0.12, { BackgroundColor3 = Theme.hover })
	end)
	button.MouseLeave:Connect(function()
		Theme.tween(button, 0.12, { BackgroundColor3 = Theme.control })
	end)
	local busy, armedUntil = false, 0
	button.Activated:Connect(function()
		if busy then
			return
		end
		if item.confirm and os.clock() > armedUntil then
			armedUntil = os.clock() + 3
			button.Text = "Press again to confirm"
			button.TextColor3 = Theme.accent
			task.delay(3, function()
				button.Text = item.name
				button.TextColor3 = Theme.text
			end)
			return
		end
		armedUntil = 0
		busy = true
		button.Text = item.name
		button.TextColor3 = Theme.text
		item.run()
		busy = false
	end)
	return ROW + 4
end

function Components.build(item, parent)
	return builders[item.kind](item, parent)
end

function Components.section(section, parent)
	local HEADER, BOTTOM = 34, 8
	local frame = Theme.new("Frame", {
		Name = section.name,
		BackgroundColor3 = Theme.panel,
		surface = 0.8,
		corner = 8,
		stroke = Theme.border,
		Parent = parent,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(PAD, 2),
		Size = UDim2.new(1, -PAD * 2, 0, HEADER - 2),
		Font = Theme.fontBold,
		Text = section.name,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = frame,
	})
	local y = HEADER
	for _, item in section.items do
		local height = Components.build(item, frame)
		frame:FindFirstChild(item.id).Position = UDim2.fromOffset(0, y)
		y += height
	end
	return frame, y + BOTTOM
end

return Components

end)

---------- client/UI/HudElement ----------
__add("client/UI/HudElement", function(script, require)
local Registry = require(script.Parent.Parent.Core.Registry)
local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)
local Window = require(script.Parent.Window)

local HudElement = {}
local get = Registry.get

function HudElement.mount(definition, maid)
	local id = definition.id
	local size = definition.size
	local frame = maid:Add(Theme.new("Frame", {
		Name = id,
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = Theme.window,
		corner = 8,
		stroke = Theme.border,
		Parent = Layer.hud,
	}))
	local scale = Theme.new("UIScale", { Parent = frame })

	local function place()
		local x, y = get(id .. "Position"):match("^([%d%.]+),([%d%.]+)$")
		x, y = tonumber(x) or definition.position.X, tonumber(y) or definition.position.Y
		x, y = math.clamp(x, 0, 1), math.clamp(y, 0, 1)
		local free = Layer.hud.AbsoluteSize - size * scale.Scale
		frame.Position = UDim2.fromOffset(math.max(free.X * x, 0), math.max(free.Y * y, 0))
	end
	local function resize(width, height)
		if width ~= size.X or height ~= size.Y then
			size = Vector2.new(width, height)
			frame.Size = UDim2.fromOffset(width, height)
			place()
		end
	end
	maid:Add(Registry.observe({ id .. "Position", id .. "Scale", id .. "Background" }, function()
		scale.Scale = get(id .. "Scale") / 100
		local opacity = get(id .. "Background") / 100
		frame.BackgroundTransparency = 1 - opacity
		frame.UIStroke.Transparency = 1 - opacity
		place()
	end))
	maid:Add(Layer.hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))

	local function editable()
		frame.Active = Window.isOpen()
		frame.UIStroke.Color = if Window.isOpen() then Theme.faint else Theme.border
	end
	editable()
	maid:Add(Window.Toggled:Connect(editable))
	local from = nil
	maid:Add(Layer.drag(frame, {
		begin = function()
			if not Window.isOpen() then
				return false
			end
			from = frame.Position
			return true
		end,
		move = function(delta)
			local free = Layer.hud.AbsoluteSize - size * scale.Scale
			local x = math.clamp((from.X.Offset + delta.X) / math.max(free.X, 1), 0, 1)
			local y = math.clamp((from.Y.Offset + delta.Y) / math.max(free.Y, 1), 0, 1)
			Registry.set(id .. "Position", string.format("%.4f,%.4f", x, y))
		end,
	}))

	definition.build(maid, frame, resize)
end

function HudElement.every(maid, interval, fn)
	fn()
	maid:Add(task.spawn(function()
		while true do
			task.wait(interval)
			fn()
		end
	end))
end

function HudElement.text(parent, props)
	local all = {
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = parent,
	}
	for key, value in props do
		all[key] = value
	end
	return Theme.new("TextLabel", all)
end

function HudElement.title(parent, text)
	return HudElement.text(parent, {
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 18),
		Font = Theme.fontBold,
		Text = text,
	})
end

return HudElement

end)

---------- client/UI/Icons ----------
__add("client/UI/Icons", function(script, require)
local Theme = require(script.Parent.Theme)

local Icons = {}

local SHAPES = {
	combat = {
		{ "circle", 12, 12, 7 }, { "path", 12, 2, 12, 8 }, { "path", 12, 16, 12, 22 },
		{ "path", 2, 12, 8, 12 }, { "path", 16, 12, 22, 12 },
	},
	visuals = { { "path", 2, 12, 7, 7, 17, 7, 22, 12, 17, 17, 7, 17, 2, 12 }, { "circle", 12, 12, 2.5 } },
	movement = { { "path", 5, 5, 12, 12, 5, 19 }, { "path", 12, 5, 19, 12, 12, 19 } },
	character = { { "circle", 12, 7, 4 }, { "path", 4, 21, 5, 17, 9, 15, 15, 15, 19, 17, 20, 21 } },
	camera = { { "rect", 2, 7, 20, 13, 3 }, { "circle", 12, 13.5, 3.5 }, { "path", 7, 7, 9, 4, 15, 4, 17, 7 } },
	feedback = { { "path", 13, 2, 5, 13, 12, 13, 11, 22, 19, 10, 12, 10, 13, 2 } },
	hud = {
		{ "rect", 3, 3, 7, 10, 1 }, { "rect", 14, 3, 7, 5, 1 },
		{ "rect", 14, 12, 7, 9, 1 }, { "rect", 3, 17, 7, 4, 1 },
	},
	profiles = { { "path", 3, 19, 3, 5, 9, 5, 11, 8, 21, 8, 21, 19, 3, 19 } },
	settings = {
		{ "path", 3, 6, 21, 6 }, { "path", 3, 12, 21, 12 }, { "path", 3, 18, 21, 18 },
		{ "dot", 8, 6, 3 }, { "dot", 16, 12, 3 }, { "dot", 10, 18, 3 },
	},
	search = { { "circle", 10.5, 10.5, 6.5 }, { "path", 15.5, 15.5, 21, 21 } },
	close = { { "path", 6, 6, 18, 18 }, { "path", 18, 6, 6, 18 } },
	minimize = { { "path", 5, 12, 19, 12 } },
	chevron = { { "path", 6, 9, 12, 15, 18, 9 } },
	check = { { "path", 5, 12, 10, 17, 19, 7 } },
	menu = { { "path", 4, 6, 20, 6 }, { "path", 4, 12, 20, 12 }, { "path", 4, 18, 20, 18 } },
}

function Icons.new(name, size, color, props)
	local unit = size / 24
	local weight = math.max(1.4, 2 * unit)
	local icon = Theme.new("Frame", { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size) })
	local function fill(x, y, w, h, rotation, corner)
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			Rotation = rotation,
			BackgroundColor3 = color,
			corner = corner,
			Parent = icon,
		})
	end
	local function outline(x, y, w, h, corner)
		local frame = Theme.new("Frame", {
			Position = UDim2.fromOffset(x * unit, y * unit),
			Size = UDim2.fromOffset(w * unit, h * unit),
			BackgroundTransparency = 1,
			corner = corner * unit,
			stroke = color,
			Parent = icon,
		})
		frame.UIStroke.Thickness = weight
	end
	for _, shape in SHAPES[name] do
		local kind = shape[1]
		if kind == "path" then
			for i = 2, #shape - 3, 2 do
				local a = Vector2.new(shape[i], shape[i + 1]) * unit
				local b = Vector2.new(shape[i + 2], shape[i + 3]) * unit
				local delta, middle = b - a, (a + b) / 2
				local angle = math.deg(math.atan2(delta.Y, delta.X))
				fill(middle.X, middle.Y, delta.Magnitude + weight, weight, angle, weight / 2)
			end
		elseif kind == "circle" then
			outline(shape[2] - shape[4], shape[3] - shape[4], shape[4] * 2, shape[4] * 2, shape[4])
		elseif kind == "dot" then
			local d = shape[4] * 2 * unit
			fill(shape[2] * unit, shape[3] * unit, d, d, 0, d / 2)
		elseif kind == "rect" then
			outline(shape[2], shape[3], shape[4], shape[5], shape[6])
		end
	end
	for key, value in props or {} do
		icon[key] = value
	end
	return icon
end

function Icons.tint(icon, color, duration)
	for _, item in icon:GetDescendants() do
		if item:IsA("UIStroke") then
			Theme.tween(item, duration or 0.2, { Color = color })
		elseif item:IsA("Frame") and item.BackgroundTransparency < 1 then
			Theme.tween(item, duration or 0.2, { BackgroundColor3 = color })
		end
	end
end

return Icons

end)

---------- client/UI/Layer ----------
__add("client/UI/Layer", function(script, require)
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Layer = {}

local function gui(name, order)
	local screen = Instance.new("ScreenGui")
	screen.Name = name
	screen.DisplayOrder = order
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return screen
end

Layer.world = gui("VpxrHubWorld", 5) -- ESP, FOV circle, crosshair
Layer.hud = gui("VpxrHubHud", 20)
Layer.menu = gui("VpxrHubMenu", 100)
Layer.overlay = gui("VpxrHubOverlay", 110) -- popups, tooltips, notifications

Layer.scale = 1 -- UI Scale setting

function Layer.isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Layer.touchOnly()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

function Layer.point(input)
	local origin = Layer.overlay.AbsolutePosition
	return Vector2.new(input.Position.X - origin.X, input.Position.Y - origin.Y)
end

function Layer.positionOf(object)
	return object.AbsolutePosition - Layer.overlay.AbsolutePosition
end
function Layer.drag(handle, callbacks)
	return handle.InputBegan:Connect(function(input)
		if not Layer.isPress(input) then
			return
		end
		local start = Layer.point(input)
		if callbacks.begin and callbacks.begin(start) == false then
			return
		end
		local moved = false
		local changed, ended
		local function finish()
			changed:Disconnect()
			ended:Disconnect()
			if callbacks.finish then
				callbacks.finish(moved)
			end
		end
		changed = UserInputService.InputChanged:Connect(function(other)
			local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
				and other.UserInputType == Enum.UserInputType.MouseMovement
			if isMouse or other == input then
				local point = Layer.point(other)
				if (point - start).Magnitude > 4 then
					moved = true
				end
				callbacks.move(point - start, point)
			end
		end)
		ended = UserInputService.InputEnded:Connect(function(other)
			if other == input or (Layer.isPress(other) and other.UserInputType == input.UserInputType
				and input.UserInputType == Enum.UserInputType.MouseButton1) then
				finish()
			end
		end)
	end)
end

return Layer

end)

---------- client/UI/Notifications ----------
__add("client/UI/Notifications", function(script, require)
local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)

local Notifications = {}
local WIDTH, HEIGHT, GAP, MAX = 250, 50, 8, 5

local holder = Theme.new("Frame", {
	Name = "Notifications",
	BackgroundTransparency = 1,
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -16, 1, -16),
	Size = UDim2.fromOffset(WIDTH, 400),
	Parent = Layer.overlay,
})
local scale = Theme.new("UIScale", { Parent = holder })
local toasts = {}

local function layout()
	for index, toast in toasts do
		Theme.tween(toast.frame, 0.3, { Position = UDim2.new(0, 0, 1, -(HEIGHT + GAP) * (#toasts - index)) })
	end
end

local function dismiss(toast)
	local index = table.find(toasts, toast)
	if not index then
		return
	end
	table.remove(toasts, index)
	local y = toast.frame.Position.Y
	Theme.tween(toast.frame, 0.25, { Position = UDim2.new(1, 40, y.Scale, y.Offset) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Theme.after(0.25, function()
		toast.frame:Destroy()
	end)
	layout()
end

function Notifications.push(title, body, tone)
	scale.Scale = Layer.scale
	local phone = Layer.overlay.AbsoluteSize.Y < 500
	local bottom = ((HEIGHT + GAP) * 2 + 4) * Layer.scale
	holder.Position = if phone then UDim2.new(0.5, WIDTH * Layer.scale / 2, 0, bottom) else UDim2.new(1, -16, 1, -16)
	local frame = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(1, 40, 1, 0),
		Size = UDim2.new(1, 0, 0, HEIGHT),
		BackgroundColor3 = Theme.panel,
		corner = 8,
		stroke = Theme.border,
		Parent = holder,
	})
	Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(6, 6),
		BackgroundColor3 = if tone == "off" then Theme.faint else Theme.accent,
		corner = 3,
		Parent = frame,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(30, 8),
		Size = UDim2.new(1, -42, 0, 17),
		Font = Theme.fontMedium,
		Text = title,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(30, 25),
		Size = UDim2.new(1, -42, 0, 16),
		Text = body or "",
		TextSize = 14,
		TextColor3 = Theme.muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = frame,
	})
	local toast = { frame = frame }
	table.insert(toasts, toast)
	while #toasts > (if phone then 2 else MAX) do
		dismiss(toasts[1])
	end
	layout()
	task.delay(3, dismiss, toast)
end

return Notifications

end)

---------- client/UI/Popup ----------
__add("client/UI/Popup", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Maid = require(__roots.shared.Maid)
local Icons = require(script.Parent.Icons)
local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)

local Popup = {}
local openMaid = nil

function Popup.close()
	if openMaid then
		local maid = openMaid
		openMaid = nil
		maid:Clean()
	end
end

function Popup.open(anchor, width, height)
	Popup.close()
	local maid = Maid.new()
	openMaid = maid
	local blocker = Theme.new("TextButton", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = Layer.overlay,
	})
	blocker.Activated:Connect(Popup.close)
	local scale = Layer.scale
	local at, size = Layer.positionOf(anchor), anchor.AbsoluteSize
	local screen = Layer.overlay.AbsoluteSize
	local below = at.Y + size.Y + 4 + height * scale <= screen.Y - 8
	local y = if below then at.Y + size.Y + 4 else math.max(8, at.Y - 4 - height * scale)
	local x = math.clamp(at.X + size.X - width * scale, 8, math.max(8, screen.X - width * scale - 8))
	local panel = Theme.new("TextButton", {
		ClipsDescendants = true,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, 0),
		BackgroundColor3 = Theme.panel,
		ZIndex = 21,
		corner = 8,
		stroke = Theme.hover,
		Parent = Layer.overlay,
	})
	Theme.new("UIScale", { Scale = scale, Parent = panel })
	Theme.tween(panel, 0.22, { Size = UDim2.fromOffset(width, height) })
	maid:Add(function()
		blocker:Destroy()
		Theme.tween(panel, 0.14, { Size = UDim2.fromOffset(width, 0) }, Enum.EasingStyle.Quad)
		Theme.after(0.14, function()
			panel:Destroy()
		end)
	end)
	return panel, maid
end

function Popup.list(anchor, options, selected, choose)
	local rowHeight, visible = 30, math.min(#options, 7)
	local panel = Popup.open(anchor, math.max(anchor.AbsoluteSize.X / Layer.scale, 170), visible * rowHeight + 8)
	local scroller = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 0, visible * rowHeight),
		CanvasSize = UDim2.fromOffset(0, #options * rowHeight),
		ScrollBarThickness = if #options > visible then 3 else 0,
		ScrollBarImageColor3 = Theme.faint,
		Parent = panel,
	})
	for index, option in options do
		local isSelected = option == selected
		local row = Theme.new("TextButton", {
			Position = UDim2.fromOffset(0, (index - 1) * rowHeight),
			Size = UDim2.new(1, 0, 0, rowHeight),
			BackgroundColor3 = Theme.hover,
			BackgroundTransparency = 1,
			corner = 5,
			Parent = scroller,
		})
		Theme.new("TextLabel", {
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.new(1, -32, 1, 0),
			Text = option,
			TextColor3 = if isSelected then Theme.text else Theme.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		if isSelected then
			Icons.new("check", 14, Theme.accent, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Parent = row,
			})
		end
		row.MouseEnter:Connect(function()
			Theme.tween(row, 0.1, { BackgroundTransparency = 0 })
		end)
		row.MouseLeave:Connect(function()
			Theme.tween(row, 0.1, { BackgroundTransparency = 1 })
		end)
		row.Activated:Connect(function()
			Popup.close()
			choose(option)
		end)
	end
end

function Popup.colorWheel(anchor, initial, changed)
	local DIAMETER, RING, SQUARE, PAD, SEGMENTS = 200, 18, 108, 14, 96
	local panel, maid = Popup.open(anchor, DIAMETER + PAD * 2, DIAMETER + PAD * 3 + 30)
	local hue, saturation, value = initial:ToHSV()

	local wheel = Theme.new("TextButton", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(PAD, PAD),
		Size = UDim2.fromOffset(DIAMETER, DIAMETER),
		Parent = panel,
	})
	local middle = DIAMETER / 2
	local radius = middle - RING / 2
	local segmentLength = math.ceil(math.pi * DIAMETER / SEGMENTS) + 1
	for i = 0, SEGMENTS - 1 do
		local angle = i / SEGMENTS * math.pi * 2
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(middle + math.cos(angle) * radius, middle + math.sin(angle) * radius),
			Size = UDim2.fromOffset(RING, segmentLength),
			Rotation = math.deg(angle),
			BackgroundColor3 = Color3.fromHSV(i / SEGMENTS, 1, 1),
			Parent = wheel,
		})
	end
	local square = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SQUARE, SQUARE),
		corner = 4,
		Parent = wheel,
	})
	local function shade(color, rotation)
		local overlay = Theme.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, corner = 4, Parent = square })
		Theme.new("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new(0, 1), Parent = overlay })
	end
	shade(Color3.new(1, 1, 1), 0) -- white on the left
	shade(Color3.new(0, 0, 0), -90) -- black at the bottom
	local function knob(parent)
		local dot = Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(14, 14),
			ZIndex = 5,
			corner = 7,
			stroke = Color3.new(1, 1, 1),
			Parent = parent,
		})
		dot.UIStroke.Thickness = 2
		return dot
	end
	local hueKnob, shadeKnob = knob(wheel), knob(square)
	local swatch = Theme.new("Frame", {
		Position = UDim2.fromOffset(PAD, DIAMETER + PAD * 2),
		Size = UDim2.fromOffset(46, 30),
		corner = 6,
		Parent = panel,
	})
	local hex = Theme.new("TextBox", {
		Position = UDim2.fromOffset(PAD + 54, DIAMETER + PAD * 2),
		Size = UDim2.fromOffset(DIAMETER - 54, 30),
		BackgroundColor3 = Theme.control,
		ClearTextOnFocus = false,
		corner = 6,
		Parent = panel,
	})

	local function render()
		local color = Color3.fromHSV(hue, saturation, value)
		local angle = hue * math.pi * 2
		square.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		hueKnob.Position = UDim2.fromOffset(middle + math.cos(angle) * radius, middle + math.sin(angle) * radius)
		hueKnob.BackgroundColor3 = square.BackgroundColor3
		shadeKnob.Position = UDim2.fromScale(saturation, 1 - value)
		shadeKnob.BackgroundColor3 = color
		swatch.BackgroundColor3 = color
		hex.Text = "#" .. color:ToHex():upper()
		return color
	end
	render()

	local mode = nil
	local function update(point)
		local center = Layer.positionOf(wheel) + wheel.AbsoluteSize / 2
		local offset = (point - center) / Layer.scale
		if mode == "hue" then
			hue = (math.atan2(offset.Y, offset.X) / (math.pi * 2)) % 1
		else
			saturation = math.clamp(offset.X / SQUARE + 0.5, 0, 1)
			value = 1 - math.clamp(offset.Y / SQUARE + 0.5, 0, 1)
		end
		changed(render())
	end
	maid:Add(Layer.drag(wheel, {
		begin = function(point)
			local center = Layer.positionOf(wheel) + wheel.AbsoluteSize / 2
			local offset = (point - center) / Layer.scale
			if offset.Magnitude >= middle - RING - 4 and offset.Magnitude <= middle + 4 then
				mode = "hue"
			elseif math.max(math.abs(offset.X), math.abs(offset.Y)) <= SQUARE / 2 + 4 then
				mode = "shade"
			else
				return false
			end
			update(point)
			return true
		end,
		move = function(_, point)
			update(point)
		end,
	}))
	hex.FocusLost:Connect(function()
		local ok, color = pcall(Color3.fromHex, hex.Text)
		if ok then
			hue, saturation, value = color:ToHSV()
			changed(color)
		end
		render()
	end)
end

return Popup

end)

---------- client/UI/Theme ----------
__add("client/UI/Theme", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Signal = require(__roots.shared.Signal)

local Theme = {}

local rgb = Color3.fromRGB
Theme.window = rgb(13, 13, 15)
Theme.panel = rgb(20, 20, 23)
Theme.control = rgb(31, 31, 35)
Theme.hover = rgb(41, 41, 46)
Theme.border = rgb(38, 38, 43)
Theme.text = rgb(236, 236, 239)
Theme.muted = rgb(150, 150, 159)
Theme.faint = rgb(104, 104, 113)
Theme.accent = rgb(94, 214, 160)

Theme.font = Enum.Font.BuilderSans
Theme.fontMedium = Enum.Font.BuilderSansMedium
Theme.fontBold = Enum.Font.BuilderSansBold

Theme.AccentChanged = Signal.new()
Theme.speed = 1 -- 0 turns animation off

local accented = setmetatable({}, { __mode = "k" }) -- instance > property
local surfaces = setmetatable({}, { __mode = "k" }) -- instance > strength
local surfaceAlpha = 0

function Theme.new(class, props, children)
	local inst = Instance.new(class)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
	end
	if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
		inst.Font = Theme.font
		inst.TextSize = 15
		inst.TextColor3 = Theme.text
		inst.Text = ""
		if inst:IsA("TextLabel") then
			inst.BackgroundTransparency = 1
		end
	end
	if inst:IsA("GuiButton") then
		inst.AutoButtonColor = false
	end
	local parent, corner, stroke, accent, surface
	for key, value in props do
		if key == "Parent" then
			parent = value
		elseif key == "corner" then
			corner = value
		elseif key == "stroke" then
			stroke = value
		elseif key == "accent" then
			accent = value
		elseif key == "surface" then
			surface = value
		else
			inst[key] = value
		end
	end
	if corner then
		local item = Instance.new("UICorner")
		item.CornerRadius = UDim.new(0, corner)
		item.Parent = inst
	end
	if stroke then
		local item = Instance.new("UIStroke")
		item.Color = stroke
		item.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		item.Parent = inst
	end
	if accent then
		accented[inst] = accent
		inst[accent] = Theme.accent
	end
	if surface then
		surfaces[inst] = surface
		inst.BackgroundTransparency = surfaceAlpha * surface
	end
	for _, child in children or {} do
		child.Parent = inst
	end
	inst.Parent = parent
	return inst
end

function Theme.tween(inst, duration, props, style, direction)
	if Theme.speed <= 0 then
		for key, value in props do
			inst[key] = value
		end
		return nil
	end
	local tween = TweenService:Create(
		inst,
		TweenInfo.new(
			duration / Theme.speed,
			style or Enum.EasingStyle.Quint,
			direction or Enum.EasingDirection.Out
		),
		props
	)
	tween:Play()
	return tween
end

function Theme.after(duration, fn)
	return task.delay(if Theme.speed <= 0 then 0 else duration / Theme.speed, fn)
end

function Theme.setAccent(color)
	Theme.accent = color
	for inst, property in accented do
		inst[property] = color
	end
	Theme.AccentChanged:Fire()
end

function Theme.setTransparency(alpha)
	surfaceAlpha = alpha
	for inst, strength in surfaces do
		inst.BackgroundTransparency = alpha * strength
	end
end

function Theme.contrast(color)
	local luminance = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
	return if luminance > 0.55 then Theme.window else Color3.new(1, 1, 1)
end

return Theme

end)

---------- client/UI/Tooltip ----------
__add("client/UI/Tooltip", function(script, require)
local TextService = game:GetService("TextService")

local Layer = require(script.Parent.Layer)
local Theme = require(script.Parent.Theme)

local Tooltip = {}
local WIDTH = 230

local frame = Theme.new("Frame", {
	Name = "Tooltip",
	BackgroundColor3 = Theme.control,
	Visible = false,
	ZIndex = 50,
	corner = 6,
	stroke = Theme.hover,
	Parent = Layer.overlay,
})
local label = Theme.new("TextLabel", {
	Position = UDim2.fromOffset(10, 7),
	Size = UDim2.new(1, -20, 1, -14),
	TextSize = 14,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
	Parent = frame,
})
local scale = Theme.new("UIScale", { Parent = frame })
local token = 0

function Tooltip.hide()
	token += 1
	frame.Visible = false
end

local function show(target, text)
	local bounds = TextService:GetTextSize(text, 14, Theme.font, Vector2.new(WIDTH - 20, 400))
	local size = Vector2.new(bounds.X + 22, bounds.Y + 16)
	label.Text = text
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	scale.Scale = Layer.scale
	local at = Layer.positionOf(target)
	local screen = Layer.overlay.AbsoluteSize
	local real = size * Layer.scale
	local y = at.Y + target.AbsoluteSize.Y + 4
	if y + real.Y > screen.Y - 8 then
		y = at.Y - real.Y - 4
	end
	local x = math.clamp(at.X + 8, 8, math.max(8, screen.X - real.X - 8))
	frame.Position = UDim2.fromOffset(x, y - 4)
	frame.Visible = true
	Theme.tween(frame, 0.15, { Position = UDim2.fromOffset(x, y) })
end

function Tooltip.attach(target, text)
	if not text then
		return
	end
	local function schedule(delay)
		token += 1
		local mine = token
		task.delay(delay, function()
			if token == mine and target:IsDescendantOf(game) then
				show(target, text)
			end
		end)
	end
	target.MouseEnter:Connect(function()
		if not Layer.touchOnly() then
			schedule(0.45)
		end
	end)
	target.MouseLeave:Connect(Tooltip.hide)
	target.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			schedule(0.5)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			Tooltip.hide()
		end
	end)
	target.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			Tooltip.hide()
		end
	end)
end

return Tooltip

end)

---------- client/UI/Window ----------
__add("client/UI/Window", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
local Config = require(Shared.Config)
local Signal = require(Shared.Signal)
local Core = script.Parent.Parent.Core
local Keybinds = require(Core.Keybinds)
local Profiles = require(Core.Profiles)
local Registry = require(Core.Registry)
local Components = require(script.Parent.Components)
local Icons = require(script.Parent.Icons)
local Layer = require(script.Parent.Layer)
local Notifications = require(script.Parent.Notifications)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local Tooltip = require(script.Parent.Tooltip)

local Window = {}
Window.Toggled = Signal.new() -- (isOpen)

local TOPBAR, SIDEBAR, SIDEBAR_SMALL, GAP = 48, 168, 52, 10
local MIN = Vector2.new(430, 230)

local wanted = Vector2.new(790, 520) -- what the player asked for
local size = wanted -- wanted, limited to what fits on screen
local isOpen, minimized, hinted = false, false, false
local placed = false -- stays centered until the player moves or resizes it
local pages, navButtons = {}, {}
local footerLabels = {}
local currentPage = nil
local root, scale, sidebar, content, divider, grip, resultsPage
local searchBox: any = nil

function Window.isOpen()
	return isOpen
end

local function viewport()
	return Layer.menu.AbsoluteSize
end

local function clampSize(value)
	local limit = viewport() / Layer.scale - Vector2.new(24, 24)
	return Vector2.new(
		math.clamp(value.X, math.min(MIN.X, limit.X), math.max(limit.X, 1)),
		math.clamp(value.Y, math.min(MIN.Y, limit.Y), math.max(limit.Y, 1))
	)
end

local function sidebarWidth()
	return if size.X < 620 then SIDEBAR_SMALL else SIDEBAR
end

local function layoutPage(page)
	local columns = if size.X - sidebarWidth() >= 520 then 2 else 1
	if page.columns == columns then
		return
	end
	page.columns = columns
	local heights = table.create(columns, GAP)
	for _, entry in page.sections do
		local column = 1
		for i = 2, columns do
			if heights[i] < heights[column] then
				column = i
			end
		end
		entry.frame.Position =
			UDim2.new((column - 1) / columns, if column == 1 then GAP else GAP / 2, 0, heights[column])
		entry.frame.Size = UDim2.new(1 / columns, if columns == 1 then -GAP * 2 else -GAP * 1.5, 0, entry.height)
		heights[column] += entry.height + GAP
	end
	page.frame.CanvasSize = UDim2.fromOffset(0, math.max(table.unpack(heights)))
end

local function relayout()
	local width = sidebarWidth()
	sidebar.Size = UDim2.new(0, width, 1, -TOPBAR)
	divider.Position = UDim2.fromOffset(width, TOPBAR)
	content.Position = UDim2.fromOffset(width + 1, TOPBAR)
	content.Size = UDim2.new(1, -width - 1, 1, -TOPBAR)
	searchBox.Parent.Size = UDim2.fromOffset(if size.X < 560 then 140 else 210, 30)
	for _, nav in navButtons do
		nav.label.Visible = width == SIDEBAR
	end
	for _, label in footerLabels do
		label.Visible = width == SIDEBAR
	end
	if currentPage and currentPage.sections then
		layoutPage(currentPage)
	end
end

local function applySize(animated)
	size = clampSize(wanted)
	local target = UDim2.fromOffset(size.X, if minimized then TOPBAR else size.Y)
	if animated then
		Theme.tween(root, 0.28, { Size = target })
	else
		root.Size = target
	end
	relayout()
end

local function scroller()
	return Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.faint,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = content,
	})
end

local function showPage(page)
	Popup.close()
	Tooltip.hide()
	if currentPage == page then
		return
	end
	if currentPage then
		currentPage.frame.Visible = false
	end
	currentPage = page
	if page.sections then
		layoutPage(page)
	end
	page.frame.Position = UDim2.fromOffset(0, 14)
	page.frame.Visible = true
	Theme.tween(page.frame, 0.28, { Position = UDim2.new() })
	for id, nav in navButtons do
		local active = page.category ~= nil and page.category.id == id
		local color = if active then Theme.text else Theme.muted
		Theme.tween(nav.button, 0.18, { BackgroundTransparency = if active then 0 else 1 })
		Theme.tween(nav.label, 0.18, { TextColor3 = color })
		Icons.tint(nav.icon, if active then Theme.accent else Theme.muted, 0.18)
	end
end

local function pageFor(category)
	local page = pages[category.id]
	if page then
		return page
	end
	page = { category = category, frame = scroller(), sections = {} }
	for _, section in category.sections do
		local frame, height = Components.section(section, page.frame)
		table.insert(page.sections, { frame = frame, height = height })
	end
	pages[category.id] = page
	return page
end

function Window.select(id)
	for _, category in Registry.categories do
		if category.id == id then
			showPage(pageFor(category))
			return
		end
	end
end

local function reveal(item)
	searchBox.Text = ""
	Window.select(item.category.id)
	local page = pages[item.category.id]
	local target = page.frame:FindFirstChild(item.id, true)
	if not target then
		return
	end
	local y = target.Parent.Position.Y.Offset + target.Position.Y.Offset
	page.frame.CanvasPosition = Vector2.new(0, math.max(0, (y - 80) * Layer.scale))
	target.BackgroundTransparency = 0
	Theme.tween(target, 1.2, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
end

local lastPage = nil
local function search(text: string)
	local query = text:lower():match("^%s*(.-)%s*$") or ""
	if query == "" then
		if currentPage == resultsPage then
			showPage(lastPage)
		end
		return
	end
	if currentPage ~= resultsPage then
		lastPage = currentPage
	end
	resultsPage.frame:ClearAllChildren()
	local found = {}
	for _, item in Registry.items do
		if item.category and not item.hidden then
			local name = item.name:lower()
			local at = name:find(query, 1, true)
			local related = (item.tip or ""):lower():find(query, 1, true)
				or item.section.name:lower():find(query, 1, true)
			if at or related then
				table.insert(found, { item = item, rank = if at == 1 then 0 elseif at then 1 else 2 })
			end
		end
	end
	table.sort(found, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.item.name < b.item.name
	end)
	for index, entry in found do
		local item = entry.item
		local row = Theme.new("TextButton", {
			Position = UDim2.fromOffset(GAP, GAP + (index - 1) * 42),
			Size = UDim2.new(1, -GAP * 2, 0, 38),
			BackgroundColor3 = Theme.panel,
			surface = 0.8,
			corner = 6,
			Parent = resultsPage.frame,
		})
		Theme.new("TextLabel", {
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(0.5, -12, 1, 0),
			Text = item.keyName or item.name,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		Theme.new("TextLabel", {
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.new(0.5, -12, 1, 0),
			Text = item.category.name .. "  /  " .. item.section.name,
			TextSize = 14,
			TextColor3 = Theme.faint,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		row.MouseEnter:Connect(function()
			Theme.tween(row, 0.12, { BackgroundColor3 = Theme.control })
		end)
		row.MouseLeave:Connect(function()
			Theme.tween(row, 0.12, { BackgroundColor3 = Theme.panel })
		end)
		row.Activated:Connect(function()
			reveal(item)
		end)
	end
	if #found == 0 then
		Theme.new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 90),
			Text = `No feature matches "{query}"`,
			TextColor3 = Theme.faint,
			Parent = resultsPage.frame,
		})
	end
	resultsPage.frame.CanvasSize = UDim2.fromOffset(0, #found * 42 + GAP * 2)
	resultsPage.frame.CanvasPosition = Vector2.zero
	showPage(resultsPage)
end

local function keepOnScreen()
	if not placed then
		return
	end
	local bounds = viewport()
	local half = Vector2.new(size.X, if minimized then TOPBAR else size.Y) * Layer.scale / 2
	local x = root.Position.X.Scale * bounds.X + root.Position.X.Offset
	local y = root.Position.Y.Scale * bounds.Y + root.Position.Y.Offset
	x = math.clamp(x, 80 - half.X, math.max(bounds.X - 80 + half.X, 80 - half.X))
	y = math.clamp(y, half.Y, math.max(bounds.Y - TOPBAR + half.Y, half.Y))
	root.Position = UDim2.fromOffset(x, y)
end

function Window.setOpen(open)
	if open == isOpen then
		return
	end
	isOpen = open
	Popup.close()
	Tooltip.hide()
	if open then
		applySize(false)
		keepOnScreen()
		root.Visible = true
		scale.Scale = Layer.scale * 0.92
		Theme.tween(scale, 0.26, { Scale = Layer.scale })
	else
		Theme.tween(scale, 0.16, { Scale = 0 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		Theme.after(0.16, function()
			if not isOpen then
				root.Visible = false
			end
		end)
		if not hinted then
			hinted = true
			local how = if Layer.touchOnly()
				then "Tap the round button to reopen"
				else `Press {Keybinds.label(Registry.get("menuKey"))} to reopen`
			Notifications.push("Menu hidden", how, "info")
		end
	end
	Window.Toggled:Fire(open)
end

function Window.setScale(value)
	Layer.scale = value
	if root and isOpen then
		Theme.tween(scale, 0.2, { Scale = value })
		applySize(false)
	end
end

local function iconButton(name, offset, tip, action)
	local button = Theme.new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, offset, 0, TOPBAR / 2),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.control,
		BackgroundTransparency = 1,
		corner = 6,
		Parent = root,
	})
	local icon = Icons.new(name, 16, Theme.muted, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = button,
	})
	button.MouseEnter:Connect(function()
		Theme.tween(button, 0.12, { BackgroundTransparency = 0 })
		Icons.tint(icon, Theme.text, 0.12)
	end)
	button.MouseLeave:Connect(function()
		Theme.tween(button, 0.12, { BackgroundTransparency = 1 })
		Icons.tint(icon, Theme.muted, 0.12)
	end)
	button.Activated:Connect(action)
	Tooltip.attach(button, tip)
end

local function buildTopbar()
	local handle = Theme.new("Frame", {
		Active = true,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, TOPBAR),
		Parent = root,
	})
	local from = nil
	Layer.drag(handle, {
		begin = function()
			from = Layer.positionOf(root) + root.AbsoluteSize / 2
		end,
		move = function(delta)
			placed = true
			root.Position = UDim2.fromOffset(from.X + delta.X, from.Y + delta.Y)
			keepOnScreen()
		end,
	})
	Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(18, TOPBAR / 2),
		Size = UDim2.fromOffset(3, 16),
		accent = "BackgroundColor3",
		corner = 2,
		Parent = root,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.fromOffset(140, TOPBAR),
		Font = Theme.fontBold,
		Text = Config.HubName,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = root,
	})
	iconButton("close", -10, "Hide the menu", function()
		Window.setOpen(false)
	end)
	iconButton("minimize", -44, "Collapse to the title bar", function()
		minimized = not minimized
		placed = true
		grip.Visible = not minimized
		Popup.close()
		local top = Layer.positionOf(root).Y
		local height = (if minimized then TOPBAR else size.Y) * Layer.scale
		Theme.tween(root, 0.28, {
			Position = UDim2.new(root.Position.X.Scale, root.Position.X.Offset, 0, top + height / 2),
		})
		applySize(true)
	end)

	local field = Theme.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -84, 0, TOPBAR / 2),
		BackgroundColor3 = Theme.panel,
		surface = 0.8,
		corner = 6,
		stroke = Theme.border,
		Parent = root,
	})
	Icons.new("search", 14, Theme.faint, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Parent = field,
	})
	searchBox = Theme.new("TextBox", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0),
		ClearTextOnFocus = false,
		PlaceholderText = "Search features",
		PlaceholderColor3 = Theme.faint,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = field,
	})
	searchBox.Focused:Connect(function()
		Theme.tween(field.UIStroke, 0.15, { Color = Theme.accent })
	end)
	searchBox.FocusLost:Connect(function()
		Theme.tween(field.UIStroke, 0.15, { Color = Theme.border })
	end)
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		search(searchBox.Text)
	end)
end

local function buildSidebar()
	sidebar = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TOPBAR),
		Parent = root,
	})
	local list = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -48),
		CanvasSize = UDim2.fromOffset(0, #Registry.categories * 38 + GAP),
		ScrollBarThickness = 0,
		Parent = sidebar,
	})
	for index, category in Registry.categories do
		local button = Theme.new("TextButton", {
			Position = UDim2.fromOffset(8, GAP + (index - 1) * 38),
			Size = UDim2.new(1, -16, 0, 34),
			BackgroundColor3 = Theme.control,
			BackgroundTransparency = 1,
			corner = 6,
			Parent = list,
		})
		local icon = Icons.new(category.icon, 18, Theme.muted, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 9, 0.5, 0),
			Parent = button,
		})
		local label = Theme.new("TextLabel", {
			Position = UDim2.fromOffset(38, 0),
			Size = UDim2.new(1, -42, 1, 0),
			Font = Theme.fontMedium,
			Text = category.name,
			TextColor3 = Theme.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = button,
		})
		navButtons[category.id] = { button = button, icon = icon, label = label }
		button.MouseEnter:Connect(function()
			Theme.tween(label, 0.12, { TextColor3 = Theme.text })
		end)
		button.MouseLeave:Connect(function()
			if not (currentPage and currentPage.category == category) then
				Theme.tween(label, 0.12, { TextColor3 = Theme.muted })
			end
		end)
		button.Activated:Connect(function()
			if searchBox.Text ~= "" then
				searchBox.Text = ""
			end
			Window.select(category.id)
		end)
	end

	local player = Players.LocalPlayer
	local footer = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = sidebar,
	})
	Theme.new("ImageLabel", {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Theme.control,
		Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=150&h=150`,
		corner = 14,
		Parent = footer,
	})
	footerLabels[1] = Theme.new("TextLabel", {
		Position = UDim2.fromOffset(50, 7),
		Size = UDim2.fromOffset(SIDEBAR - 58, 16),
		Text = player.DisplayName,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = footer,
	})
	local profile = Theme.new("TextLabel", {
		Position = UDim2.fromOffset(50, 22),
		Size = UDim2.fromOffset(SIDEBAR - 58, 15),
		TextSize = 13,
		TextColor3 = Theme.faint,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = footer,
	})
	footerLabels[2] = profile
	local function showProfile()
		profile.Text = Profiles.active or "No profile loaded"
	end
	showProfile()
	Profiles.Changed:Connect(showProfile)
end

local function buildGrip()
	grip = Theme.new("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = root,
	})
	for i = 1, 2 do
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(16 - i * 2, 16 - i * 2),
			Size = UDim2.fromOffset(14 - i * 4, 1.5),
			Rotation = -45,
			BackgroundColor3 = Theme.faint,
			Parent = grip,
		})
	end
	local fromSize, corner = nil, nil
	Layer.drag(grip, {
		begin = function()
			fromSize = size
			corner = Layer.positionOf(root)
		end,
		move = function(delta)
			placed = true
			wanted = clampSize(fromSize + delta / Layer.scale)
			size = wanted
			root.Position = UDim2.fromOffset(
				corner.X + size.X * Layer.scale / 2,
				corner.Y + size.Y * Layer.scale / 2
			)
			applySize(false)
		end,
	})
end

local function buildFloatingButton()
	local floating = Layer.touchOnly()
	local button = Theme.new("TextButton", {
		Name = "MenuButton",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 40, 0.4, 0),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = Theme.window,
		Visible = floating,
		corner = 23,
		stroke = Theme.hover,
		Parent = Layer.menu,
	})
	local icon = Icons.new("menu", 20, Theme.accent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = button,
	})
	Theme.AccentChanged:Connect(function()
		Icons.tint(icon, Theme.accent, 0)
	end)
	Window.Toggled:Connect(function(open)
		button.Visible = not open and floating
	end)
	local from = nil
	Layer.drag(button, {
		begin = function()
			from = Layer.positionOf(button) + button.AbsoluteSize / 2
		end,
		move = function(delta)
			local bounds = viewport()
			button.Position = UDim2.fromOffset(
				math.clamp(from.X + delta.X, 28, bounds.X - 28),
				math.clamp(from.Y + delta.Y, 28, bounds.Y - 28)
			)
		end,
		finish = function(moved)
			if not moved then
				Window.setOpen(true)
			end
		end,
	})
end

function Window.start()
	root = Theme.new("Frame", {
		Name = "Window",
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Theme.window,
		ClipsDescendants = true,
		Visible = false,
		surface = 1,
		corner = 10,
		stroke = Theme.border,
		Parent = Layer.menu,
	})
	scale = Theme.new("UIScale", { Scale = 0, Parent = root })
	Theme.new("TextButton", { Modal = true, BackgroundTransparency = 1, Size = UDim2.new(), Parent = root })
	Theme.new("Frame", {
		Position = UDim2.fromOffset(0, TOPBAR),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.border,
		Parent = root,
	})
	divider = Theme.new("Frame", {
		Size = UDim2.new(0, 1, 1, -TOPBAR),
		BackgroundColor3 = Theme.border,
		Parent = root,
	})
	content = Theme.new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Parent = root })
	resultsPage = { frame = scroller() }
	buildTopbar()
	buildSidebar()
	buildGrip()
	buildFloatingButton()

	Theme.AccentChanged:Connect(function()
		local category = currentPage and currentPage.category
		if category then
			Icons.tint(navButtons[category.id].icon, Theme.accent, 0)
		end
	end)
	Layer.menu:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if isOpen then
			applySize(false)
			keepOnScreen()
		end
	end)
	Keybinds.MenuPressed:Connect(function()
		Window.setOpen(not isOpen)
	end)
	relayout()
	Window.select(Registry.categories[1].id)
end

return Window

end)

-- For your own weapon scripts: _G.VpxrHub.WeaponController
_G.VpxrHub = { WeaponController = __require(__roots.client.Core.WeaponController) }
__require(__roots.client.Main)
