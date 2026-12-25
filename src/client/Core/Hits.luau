--!strict
-- Hit confirmations from the server. One permanent listener, because RemoteEvents queue
-- messages while nobody listens and would replay them all when a feature is switched on.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)

local Hits = {}
Hits.Confirmed = Signal.new() -- ({ model, name, damage, position, headshot, killed })

function Hits.start()
	Net.event("HitConfirm").OnClientEvent:Connect(function(hit)
		Hits.Confirmed:Fire(hit)
	end)
end

return Hits
