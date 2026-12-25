--!strict
-- Target selection shared by the client (aimbot, triggerbot, target HUD) and the server
-- (silent aim), so both always pick by the same rules.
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

-- True when nothing solid sits between origin and the part.
function TargetRules.canSee(origin: Vector3, part: BasePart, target: Model, ignore: Instance?): boolean
	params.FilterDescendantsInstances = if ignore then { ignore, target } else { target }
	return workspace:Raycast(origin, part.Position - origin, params) == nil
end

-- Best target inside the FOV cone, or nil.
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
	-- Raycasts are the expensive step, so they run last, best candidate first.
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
