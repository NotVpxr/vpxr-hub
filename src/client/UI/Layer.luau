--!nonstrict
-- The ScreenGuis everything draws into, plus shared pointer helpers.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Layer = {}

local function gui(name, order)
	local screen = Instance.new("ScreenGui")
	screen.Name = name
	screen.DisplayOrder = order
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	-- Clear of notches, and the same space Camera:WorldToViewportPoint uses.
	screen.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return screen
end

Layer.world = gui("VpxrHubWorld", 5) -- ESP, FOV circle, crosshair
Layer.hud = gui("VpxrHubHud", 20)
Layer.menu = gui("VpxrHubMenu", 100)
Layer.overlay = gui("VpxrHubOverlay", 110) -- popups, tooltips, notifications

Layer.scale = 1 -- UI Scale setting

function Layer.isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function Layer.touchOnly()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

-- Position of a pointer in Layer coordinates (AbsolutePosition space excludes the top bar).
function Layer.point(input)
	local origin = Layer.overlay.AbsolutePosition
	return Vector2.new(input.Position.X - origin.X, input.Position.Y - origin.Y)
end

-- Position of a GuiObject in Layer coordinates.
function Layer.positionOf(object)
	return object.AbsolutePosition - Layer.overlay.AbsolutePosition
end

--[[
	Pointer dragging. begin(point) runs on press and may return false to ignore it;
	move(delta, point) runs while dragging; finish(moved) on release.
	Listeners exist only during a drag.
]]
function Layer.drag(handle, callbacks)
	return handle.InputBegan:Connect(function(input)
		if not Layer.isPress(input) then
			return
		end
		local start = Layer.point(input)
		if callbacks.begin and callbacks.begin(start) == false then
			return
		end
		local moved = false
		local changed, ended
		local function finish()
			changed:Disconnect()
			ended:Disconnect()
			if callbacks.finish then
				callbacks.finish(moved)
			end
		end
		changed = UserInputService.InputChanged:Connect(function(other)
			local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1
				and other.UserInputType == Enum.UserInputType.MouseMovement
			if isMouse or other == input then
				local point = Layer.point(other)
				if (point - start).Magnitude > 4 then
					moved = true
				end
				callbacks.move(point - start, point)
			end
		end)
		ended = UserInputService.InputEnded:Connect(function(other)
			if other == input or (Layer.isPress(other) and other.UserInputType == input.UserInputType
				and input.UserInputType == Enum.UserInputType.MouseButton1) then
				finish()
			end
		end)
	end)
end

return Layer
