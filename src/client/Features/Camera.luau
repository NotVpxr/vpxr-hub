--!nonstrict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Maid = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Maid)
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
	-- Hold the character in place locally so WASD and the thumbstick move only the camera.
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
		-- Max first when growing, so the engine never sees min > max.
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
