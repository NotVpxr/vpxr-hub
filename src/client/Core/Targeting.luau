--!nonstrict
-- The current target, computed at most once per frame no matter how many features ask.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TargetRules = require(ReplicatedStorage:WaitForChild("VpxrHubShared").TargetRules)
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

-- Where the player is aiming, in full-viewport pixels: the cursor, or screen center when the
-- mouse is locked or there is no mouse.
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

	-- Target Lock: stay on the same target while it is alive, eligible and still tracked.
	if Registry.get("targetLock") and current and current.model.Parent and table.find(entities, current) then
		if TargetRules.isEligible(Players.LocalPlayer, current, opts) then
			local offset = current.root.Position - ray.Origin
			local part = TargetRules.getPart(current.model, "Torso")
			-- Released only when the target leaves a cone twice the FOV or goes behind cover.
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

-- The body part to aim at. "Random" holds each choice briefly so the aim doesn't vibrate.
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

-- Radius of the aim FOV cone in pixels at screen center.
function Targeting.fovRadius(): number
	local camera = workspace.CurrentCamera
	return math.tan(math.rad(Registry.get("aimFov")))
		/ math.tan(math.rad(camera.FieldOfView / 2))
		* camera.ViewportSize.Y
		/ 2
end

return Targeting
