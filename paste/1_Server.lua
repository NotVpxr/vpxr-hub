--!nocheck
-- Vpxr's Hub, part 1 of 2. Paste into a Script in ServerScriptService.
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

---------- server/AbilityService ----------
__add("server/AbilityService", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
local Abilities = require(Shared.Abilities)
local GameAdapter = require(Shared.GameAdapter)
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)
local RateLimiter = require(script.Parent.RateLimiter)

local AbilityService = {}
AbilityService.Changed = Signal.new() -- (player, id, value)

local state: { [Player]: { [string]: any } } = {}
local limiter = RateLimiter.new(12, 30)

function AbilityService.get(player: Player, id: string): any
	local values = state[player]
	if values and values[id] ~= nil then
		return values[id]
	end
	return Abilities.defs[id].default
end

function AbilityService.reject(player: Player, id: string, reason: string)
	local values = state[player]
	if values and values[id] then
		values[id] = false
		AbilityService.Changed:Fire(player, id, false)
	end
	Net.event("AbilityRejected"):FireClient(player, id, reason)
end

local function apply(player: Player, id: any, rawValue: any)
	local ok, value = Abilities.sanitize(id, rawValue)
	if not ok then
		return
	end
	if value == true then
		local allowed, reason = GameAdapter.canUseAbility(player, id)
		if not allowed then
			AbilityService.reject(player, id, reason or "Not available right now")
			return
		end
	end
	if AbilityService.get(player, id) ~= value then
		state[player][id] = value
		AbilityService.Changed:Fire(player, id, value)
	end
end

function AbilityService.start()
	local function add(player: Player)
		state[player] = state[player] or {}
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		state[player] = nil
	end)

	local total = 0
	for _ in Abilities.defs do
		total += 1
	end
	Net.event("SetAbilities").OnServerEvent:Connect(function(player, changes)
		if type(changes) ~= "table" or not state[player] or not limiter:allow(player) then
			return
		end
		local count = 0
		for id, value in changes do
			count += 1
			if count > total then
				break
			end
			apply(player, id, value)
		end
	end)
end

return AbilityService

end)

---------- server/CharacterService ----------
__add("server/CharacterService", function(script, require)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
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

end)

---------- server/ConfigService ----------
__add("server/ConfigService", function(script, require)
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local RateLimiter = require(script.Parent.RateLimiter)

local ConfigService = {}

type Data = { active: string?, profiles: { [string]: { [string]: any } } }
type Session = { data: Data, loaded: boolean, dirty: boolean, saving: boolean, lastSave: number }

local sessions: { [Player]: Session } = {}
local store: DataStore? = nil

local function retry(fn: () -> any): (boolean, any)
	local ok, result
	for attempt = 1, 3 do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if attempt < 3 then
			task.wait(attempt)
		end
	end
	return false, result
end

local function key(player: Player): string
	return "user_" .. player.UserId
end

local function cleanName(name: any): string?
	if type(name) ~= "string" then
		return nil
	end
	local allowed = string.gsub(name :: string, "[^%w _%-]", "")
	local trimmed = allowed:match("^%s*(.-)%s*$") or ""
	trimmed = trimmed:sub(1, 24)
	return if #trimmed > 0 then trimmed else nil
end

local function cleanProfile(raw: any): { [string]: any }?
	if type(raw) ~= "table" then
		return nil
	end
	local out, count = {}, 0
	for id, value in raw do
		local kind = type(value)
		if type(id) == "string" and #id <= 48 and id:match("^[%w_]+$") then
			local valid = kind == "boolean"
				or (kind == "number" and value == value and math.abs(value) < 1e9)
				or (kind == "string" and #value <= 64 and utf8.len(value) ~= nil)
			if valid then
				count += 1
				if count > 400 then
					break
				end
				out[id] = value
			end
		end
	end
	return out
end

local function flush(player: Player, session: Session): (boolean, string?)
	if not session.loaded or not store then
		return false, "Saving is unavailable in this server"
	end
	while session.saving do
		task.wait()
	end
	if not session.dirty then
		return true, nil
	end
	session.saving = true
	session.dirty = false
	local snapshot = HttpService:JSONEncode(session.data)
	local ok, err = retry(function()
		return (store :: DataStore):UpdateAsync(key(player), function()
			return HttpService:JSONDecode(snapshot), { player.UserId }
		end)
	end)
	session.saving = false
	if not ok then
		session.dirty = true
		warn("[VpxrHub] config save failed: " .. tostring(err))
		return false, "Roblox data stores did not respond"
	end
	return true, nil
end

local function load(player: Player)
	local session: Session =
		{ data = { profiles = {} }, loaded = false, dirty = false, saving = false, lastSave = 0 }
	if store then
		local ok, result = retry(function()
			return (store :: DataStore):GetAsync(key(player))
		end)
		session.loaded = ok
		if not ok then
			warn("[VpxrHub] config load failed: " .. tostring(result))
		elseif type(result) == "table" and type(result.profiles) == "table" then
			session.data.active = result.active
			for name, profile in result.profiles do
				local safeName, safe = cleanName(name), cleanProfile(profile)
				if safeName and safe then
					session.data.profiles[safeName] = safe
				end
			end
		end
	end
	if player.Parent then
		sessions[player] = session
	end
end

local function summary(session: Session): any
	local names = {}
	for name in session.data.profiles do
		table.insert(names, name)
	end
	table.sort(names)
	return { names = names, active = session.data.active, persistent = session.loaded }
end

local actions: { [string]: (Player, Session, any, any) -> any } = {}

function actions.list(_player, session)
	return { ok = true, info = summary(session) }
end

function actions.save(player, session, rawName, rawData)
	local name, profile = cleanName(rawName), cleanProfile(rawData)
	if not name or not profile then
		return { ok = false, message = "Enter a profile name using letters or numbers" }
	end
	local count = 0
	for _ in session.data.profiles do
		count += 1
	end
	if not session.data.profiles[name] and count >= Config.MaxProfiles then
		return { ok = false, message = `Limit of {Config.MaxProfiles} profiles reached. Delete one first` }
	end
	if os.clock() - session.lastSave < Config.SaveCooldown then
		return { ok = false, message = "Saving too quickly. Try again in a moment" }
	end
	session.lastSave = os.clock()
	session.data.profiles[name] = profile
	session.data.active = name
	session.dirty = true
	local ok, message = flush(player, session)
	return { ok = ok, message = message, info = summary(session), name = name }
end

function actions.load(_player, session, rawName)
	local name = cleanName(rawName)
	local profile = name and session.data.profiles[name]
	if not profile then
		return { ok = false, message = "That profile no longer exists" }
	end
	if session.data.active ~= name then
		session.data.active = name
		session.dirty = true -- written when the player leaves
	end
	return { ok = true, data = profile, info = summary(session), name = name }
end

function actions.delete(player, session, rawName)
	local name = cleanName(rawName)
	if not name or not session.data.profiles[name] then
		return { ok = false, message = "That profile no longer exists" }
	end
	session.data.profiles[name] = nil
	if session.data.active == name then
		session.data.active = nil
	end
	session.dirty = true
	local ok, message = flush(player, session)
	return { ok = ok, message = message, info = summary(session), name = name }
end

function ConfigService.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[VpxrHub] data stores unavailable (publish the place and enable Studio API access): " .. tostring(result))
	end

	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		sessions[player] = nil
		if session and session.dirty then
			flush(player, session)
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for player, session in sessions do
			if session.dirty then
				pending += 1
				task.spawn(function()
					flush(player, session)
					pending -= 1
				end)
			end
		end
		while pending > 0 do
			task.wait()
		end
	end)

	local limiter = RateLimiter.new(2, 8)
	Net.func("Configs").OnServerInvoke = function(player, action, name, data)
		local handler = type(action) == "string" and actions[action]
		if not handler or not limiter:allow(player) then
			return { ok = false, message = "Too many requests. Try again in a moment" }
		end
		local deadline = os.clock() + 15
		while not sessions[player] and player.Parent and os.clock() < deadline do
			task.wait(0.1)
		end
		local session = sessions[player]
		if not session then
			return { ok = false, message = "Your profiles are still loading" }
		end
		return handler(player, session, name, data)
	end
end

return ConfigService

end)

---------- server/DemoService ----------
__add("server/DemoService", function(script, require)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPack = game:GetService("StarterPack")

local Config = require(__roots.shared.Config)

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

end)

---------- server/Main ----------
__add("server/Main", function(script, require)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
require(__roots.shared.Net) -- creates the remotes

for _, name in
	{ "AbilityService", "CharacterService", "WeaponService", "ConfigService", "NpcService", "DemoService" }
do
	(require :: any)(script.Parent:FindFirstChild(name)).start()
end

end)

---------- server/NpcService ----------
__add("server/NpcService", function(script, require)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(__roots.shared.Config)

local NpcService = {}

local function consider(item: Instance)
	if not item:IsA("Humanoid") then
		return
	end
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

end)

---------- server/RateLimiter ----------
__add("server/RateLimiter", function(script, require)
local Players = game:GetService("Players")

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(perSecond: number, burst: number)
	local self = setmetatable({ rate = perSecond, burst = burst, buckets = {} :: { [Player]: any } }, RateLimiter)
	Players.PlayerRemoving:Connect(function(player)
		self.buckets[player] = nil
	end)
	return self
end

function RateLimiter.allow(self: any, player: Player): boolean
	local now = os.clock()
	local bucket = self.buckets[player]
	if not bucket then
		bucket = { tokens = self.burst, at = now }
		self.buckets[player] = bucket
	end
	bucket.tokens = math.min(self.burst, bucket.tokens + (now - bucket.at) * self.rate)
	bucket.at = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

return RateLimiter

end)

---------- server/WeaponService ----------
__add("server/WeaponService", function(script, require)
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = __roots.shared
local Config = require(Shared.Config)
local GameAdapter = require(Shared.GameAdapter)
local Net = require(Shared.Net)
local TargetRules = require(Shared.TargetRules)
local AbilityService = require(script.Parent.AbilityService)
local RateLimiter = require(script.Parent.RateLimiter)

local WeaponService = {}

local nextShot: { [Player]: number } = {}

local function candidate(model: Model, player: Player?): any
	local root = model:FindFirstChild("HumanoidRootPart")
	return {
		model = model,
		player = player,
		humanoid = model:FindFirstChildOfClass("Humanoid"),
		root = if root and root:IsA("BasePart") then root else nil,
	}
end

local function candidates(): { any }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, candidate(player.Character, player))
		end
	end
	for _, model in CollectionService:GetTagged(Config.NpcTag) do
		if model:IsA("Model") and model:IsDescendantOf(workspace) then
			table.insert(list, candidate(model, nil))
		end
	end
	return list
end

function WeaponService.redirect(player: Player, origin: Vector3, direction: Vector3): Vector3
	if not AbilityService.get(player, "silentAim") then
		return direction
	end
	local target = TargetRules.pick(player, origin, direction, candidates(), {
		fov = AbilityService.get(player, "aimFov"),
		mode = AbilityService.get(player, "targetMode"),
		part = AbilityService.get(player, "targetPart"),
		visible = AbilityService.get(player, "visibilityCheck"),
		team = AbilityService.get(player, "teamCheck"),
		npcs = AbilityService.get(player, "targetNpcs"),
	}, player.Character)
	local part = target and TargetRules.getPart(target.model, AbilityService.get(player, "targetPart"))
	return if part then (part.Position - origin).Unit else direction
end

function WeaponService.fireInterval(player: Player, base: number): number
	return if AbilityService.get(player, "rapidFire") then base * Config.RapidFireMultiplier else base
end

local function bump(player: Player, name: string, amount: number)
	player:SetAttribute(name, ((player:GetAttribute(name) :: any) or 0) + amount)
end

function WeaponService.reportShot(player: Player)
	bump(player, "VpxrShots", 1)
end

function WeaponService.reportHit(
	player: Player,
	victim: Humanoid,
	damage: number,
	position: Vector3,
	headshot: boolean,
	killed: boolean
)
	bump(player, "VpxrHits", 1)
	if killed then
		bump(player, "VpxrKills", 1)
		bump(player, "VpxrStreak", 1)
	end
	local model = victim.Parent
	local owner = model and Players:GetPlayerFromCharacter(model :: Model)
	Net.event("HitConfirm"):FireClient(player, {
		model = model,
		name = if owner then owner.DisplayName else (model and model.Name or "Target"),
		damage = damage,
		position = position,
		headshot = headshot,
		killed = killed,
	})
end

local function stat(tool: Tool, name: string): any
	local value = tool:GetAttribute(name)
	return if value ~= nil then value else (Config.WeaponDefaults :: any)[name]
end

local function humanoidOf(part: Instance): (Model?, Humanoid?)
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			return model, humanoid
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil, nil
end

local function cast(origin: Vector3, ray: Vector3, ignore: { Instance }): RaycastResult?
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	for _ = 1, 8 do
		local result = workspace:Raycast(origin, ray, params)
		local accessory = result and result.Instance:FindFirstAncestorWhichIsA("Accoutrement")
		if not accessory then
			return result
		end
		params:AddToFilter(accessory)
	end
	return nil
end

local function validateClaim(value: any, origin: Vector3, direction: Vector3, range: number, me: Model): BasePart?
	if typeof(value) ~= "Instance" then
		return nil
	end
	local claimed = value :: BasePart
	if not claimed:IsA("BasePart") or not claimed:IsDescendantOf(workspace) then
		return nil
	end
	local model, humanoid = humanoidOf(claimed)
	if not model or not humanoid or model == me then
		return nil
	end
	local offset = claimed.Position - origin
	local along = offset:Dot(direction)
	if along <= 0 or along > range then
		return nil
	end
	local miss = (offset - direction * along).Magnitude
	local allowed = Config.HitLeniencyStuds + claimed.AssemblyLinearVelocity.Magnitude * Config.HitLeniencySeconds
	if miss > math.min(allowed, 20) or not TargetRules.canSee(origin, claimed, model, me) then
		return nil
	end
	return claimed
end

local function onFire(player: Player, aimPoint: any, claimed: any)
	if typeof(aimPoint) ~= "Vector3" or aimPoint ~= aimPoint or aimPoint.Magnitude > 1e6 then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local head = character and character:FindFirstChild("Head")
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not character or not humanoid or humanoid.Health <= 0 or not head or not head:IsA("BasePart") then
		return
	end
	if not tool or not tool:HasTag(Config.WeaponTag) then
		return
	end

	local now = os.clock()
	local due = nextShot[player] or 0
	if now < due - 0.08 then
		return
	end
	nextShot[player] = math.max(due, now) + WeaponService.fireInterval(player, stat(tool, "FireInterval"))

	local origin = head.Position
	local offset = aimPoint - origin
	if offset.Magnitude < 0.1 then
		return
	end
	local range = stat(tool, "Range")
	local aimed = offset.Unit
	local direction = WeaponService.redirect(player, origin, aimed)
	WeaponService.reportShot(player)

	local result = cast(origin, direction * range, { character })
	local hitPart: BasePart? = result and result.Instance :: any
	local hitPosition = if result then result.Position else origin + direction * range
	local model, victim = nil :: Model?, nil :: Humanoid?
	if hitPart then
		model, victim = humanoidOf(hitPart)
	end
	if not victim and direction == aimed then
		local accepted = validateClaim(claimed, origin, direction, range, character)
		if accepted then
			hitPart = accepted
			hitPosition = accepted.Position
			model, victim = humanoidOf(accepted)
		end
	end

	local handle = tool:FindFirstChild("Handle")
	local muzzle = if handle and handle:IsA("BasePart") then handle.Position else origin
	Net.event("ShotFired"):FireAllClients(player, muzzle, hitPosition)

	if not victim or not model or not hitPart or victim.Health <= 0 or GameAdapter.isProtected(model) then
		return
	end
	local owner = Players:GetPlayerFromCharacter(model :: Model)
	if owner and not Config.FriendlyFire and GameAdapter.isTeammate(player, owner) then
		return
	end
	local headshot = (hitPart :: BasePart).Name == "Head"
	local damage = stat(tool, "Damage") * (if headshot then stat(tool, "HeadMultiplier") else 1)
	local before = victim.Health
	victim:TakeDamage(damage)
	local dealt = before - math.max(victim.Health, 0)
	if dealt > 0 then
		WeaponService.reportHit(player, victim, dealt, hitPosition, headshot, victim.Health <= 0)
	end
end

function WeaponService.start()
	local function add(player: Player)
		for _, name in { "VpxrKills", "VpxrDeaths", "VpxrShots", "VpxrHits", "VpxrStreak" } do
			if player:GetAttribute(name) == nil then
				player:SetAttribute(name, 0)
			end
		end
		local function onCharacter(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if humanoid then
				humanoid.Died:Once(function()
					bump(player, "VpxrDeaths", 1)
					player:SetAttribute("VpxrStreak", 0)
				end)
			end
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		nextShot[player] = nil
	end)

	local limiter = RateLimiter.new(40, 40)
	Net.event("Fire").OnServerEvent:Connect(function(player, aimPoint, claimed)
		if limiter:allow(player) then
			onFire(player, aimPoint, claimed)
		end
	end)
end

return WeaponService

end)

-- For your own weapon scripts: _G.VpxrHub.WeaponService, _G.VpxrHub.AbilityService
_G.VpxrHub = { WeaponService = __require(__roots.server.WeaponService), AbilityService = __require(__roots.server.AbilityService) }
__require(__roots.server.Main)
