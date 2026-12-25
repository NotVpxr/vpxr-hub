--!strict
--[[
	INTEGRATION POINT 1 of 3: how the hub understands YOUR characters, teams and weapons.

	The defaults work with standard Roblox characters, Teams and Tools. If your game stores
	any of this differently (custom health, custom teams, viewmodel guns), change it here and
	every feature follows. Used by both client and server.
]]
local GameAdapter = {}

-- Are these two on the same side? Used by Team Check, ESP colors and friendly fire.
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

-- Extra "can't be shot right now" rules, e.g. spawn protection.
function GameAdapter.isProtected(model: Model): boolean
	return model:FindFirstChildOfClass("ForceField") ~= nil
end

-- Text for Weapon ESP and the target HUD.
function GameAdapter.getWeaponName(model: Model): string?
	local tool = model:FindFirstChildOfClass("Tool")
	return tool and tool.Name or nil
end

-- Gate abilities by round state, map, etc. Runs on the server. It applies to everyone alike:
-- return false plus a reason and the player sees the reason as a notification.
function GameAdapter.canUseAbility(_player: Player, _abilityId: string): (boolean, string?)
	return true, nil
end

--[[
	Crouch pose, used by Crouch Spam and Slide. Returns false if this rig can't do it.
	The default lowers HipHeight, which works on R15. R6 rigs have HipHeight 0, so for R6
	(or if you have a real crouch system) call your own crouch code here and return true.
]]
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
