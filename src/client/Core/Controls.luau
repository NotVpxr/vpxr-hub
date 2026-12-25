--!nonstrict
-- Movement input that works the same for keyboard, touch and gamepad, and bindable actions
-- that also get an on-screen button on touch devices.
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
		-- Roblox also binds Right Shift to shift lock, which would fight the menu key.
		local camera = module:FindFirstChild("CameraModule")
		local lock = camera and camera:WaitForChild("MouseLockController", 5)
		local keys = lock and lock:WaitForChild("BoundKeys", 5)
		if keys and keys:IsA("StringValue") then
			keys.Value = "LeftShift"
		end
	end)
end

-- Raw stick/WASD input: X = right, Z = back.
function Controls.moveVector(): Vector3
	if controls then
		return controls:GetMoveVector()
	end
	local function axis(positive, negative)
		return (UserInputService:IsKeyDown(positive) and 1 or 0) - (UserInputService:IsKeyDown(negative) and 1 or 0)
	end
	return Vector3.new(axis(Enum.KeyCode.D, Enum.KeyCode.A), 0, axis(Enum.KeyCode.S, Enum.KeyCode.W))
end

-- Up/down from Space and Left Control (or gamepad A / B).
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

-- Camera-space movement direction including vertical, at most length 1.
function Controls.flyDirection(): Vector3
	local direction = workspace.CurrentCamera.CFrame:VectorToWorldSpace(Controls.moveVector())
		+ Vector3.yAxis * Controls.vertical()
	return if direction.Magnitude > 1 then direction.Unit else direction
end

-- Bind fn to the key stored in setting keyId for as long as the maid lives. slot (0, 1, 2...)
-- stacks the touch buttons upward, just left of the jump button.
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
