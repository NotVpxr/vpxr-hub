--!strict
-- Temporarily overrides properties. If the game changes one meanwhile (day/night cycle, zone
-- lighting), that new value is remembered and restored when the feature turns off.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Maid = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Maid)

local Overrides = {}

function Overrides.apply(maid: Maid.Maid, target: any, properties: { [string]: any })
	for property, forced in properties do
		local original = target[property]
		local current = forced
		target[property] = forced
		current = target[property] -- read back: the engine may clamp or round
		local connection = target:GetPropertyChangedSignal(property):Connect(function()
			local now = target[property]
			if now ~= current then
				original = now
				target[property] = forced
			end
		end)
		maid:Add(function()
			connection:Disconnect()
			target[property] = original
		end)
	end
end

return Overrides
