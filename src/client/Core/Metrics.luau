--!strict
-- FPS and ping, shared by every HUD element that shows them.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Metrics = {}
local frames, fps, since = 0, 60, os.clock()

RunService.PreRender:Connect(function()
	frames += 1
	local elapsed = os.clock() - since
	if elapsed >= 0.5 then
		fps = math.round(frames / elapsed)
		frames, since = 0, os.clock()
	end
end)

function Metrics.fps(): number
	return fps
end

function Metrics.ping(): number
	return math.round(Players.LocalPlayer:GetNetworkPing() * 1000)
end

return Metrics
