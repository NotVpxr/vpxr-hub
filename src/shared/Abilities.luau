--!strict
-- Every setting the SERVER needs to know about. The client sends only these ids, and the
-- server accepts only values that pass sanitize(). Sliders and dropdowns in the menu read
-- their limits from here, so client and server can never disagree.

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
	-- combat
	silentAim = bool(false),
	rapidFire = bool(false),
	aimFov = num(12, 1, 60),
	targetMode = enum("Closest to crosshair", { "Closest to crosshair", "Closest", "Lowest health" }),
	targetPart = enum("Head", { "Head", "Torso", "Random" }),
	visibilityCheck = bool(true),
	teamCheck = bool(true),
	targetNpcs = bool(true),
	-- movement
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
	-- character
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
