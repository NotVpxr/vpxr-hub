--!strict
--[[
	INTEGRATION POINT 2 of 3: weapons (server).

	A. Use this service directly: tag a Tool with "VpxrWeapon" and optionally set the attributes
	   Damage, HeadMultiplier, FireInterval, Range, Automatic. Hitscan firing, silent aim,
	   rapid fire, hit feedback and stats then all work with no further code.

	B. Keep your own weapon scripts and call these from your server code:
	     origin/direction = WeaponService.redirect(player, origin, direction)  -- silent aim
	     interval         = WeaponService.fireInterval(player, baseInterval)   -- rapid fire
	     WeaponService.reportShot(player)                                      -- accuracy
	     WeaponService.reportHit(player, victimHumanoid, damage, position, headshot, killed)
	   and set a fire handler on the client (see client/Core/WeaponController).
]]
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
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

-- Silent aim. Returns the direction the shot should really travel.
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

-- Raycast that passes through hats and hair so they can't eat headshots.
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

-- The shooter saw a hit the server didn't. Accept it only if it is plausible for lag.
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

	-- Fire rate, with a small allowance for network jitter that can't be banked.
	local now = os.clock()
	local due = nextShot[player] or 0
	if now < due - 0.08 then
		return
	end
	nextShot[player] = math.max(due, now) + WeaponService.fireInterval(player, stat(tool, "FireInterval"))

	-- The origin always comes from the server's copy of the character.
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
