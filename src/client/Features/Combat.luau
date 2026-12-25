--!nonstrict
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
	-- After the default camera scripts, so our rotation is what gets rendered and what they
	-- continue from on the next frame.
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
		-- Turn the camera by the angle between the crosshair ray and the target, so the target
		-- lands under the crosshair even when the cursor isn't at screen center.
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
