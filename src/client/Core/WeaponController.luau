--!nonstrict
--[[
	INTEGRATION POINT 3 of 3: weapons (client).

	Tools tagged "VpxrWeapon" are driven from here. If you keep your own weapon scripts, tell the
	hub how to shoot them, and Triggerbot and Rapid Fire will work with them:
	    WeaponController.setHandler({
	        canFire = function() return MyGun.isEquipped() end,
	        fire = function() MyGun.shoot() end,
	        interval = function() return 0.2 end,   -- seconds between shots before Rapid Fire
	    })
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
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

-- What is under the crosshair, ignoring anything between the camera and the character.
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

-- Fires once if the weapon is ready. Safe to call every frame.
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

	-- With a custom handler there is no Tool to hold, so Rapid Fire follows the mouse button.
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
