--!strict
-- One list of remotes. The server creates them; the client waits for them.
local RunService = game:GetService("RunService")

local EVENTS = {
	"SetAbilities", -- client > server: { [abilityId]: value }
	"AbilityRejected", -- server > client: abilityId, reason
	"Fire", -- client > server: aimPoint, claimedPart?
	"ShotFired", -- server > all: shooter, origin, endPoint
	"HitConfirm", -- server > shooter: { model, name, damage, position, headshot, killed }
	"Dash", -- client > server: direction. server > client: approved velocity
	"Teleport", -- client > server: position
}
local FUNCTIONS = { "Configs" } -- client > server: action, name?, data?

local Net = {}
local folder: Folder

if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in EVENTS do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	for _, name in FUNCTIONS do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
	end
	folder:SetAttribute("StartedAt", workspace:GetServerTimeNow())
	folder.Parent = script.Parent
else
	folder = script.Parent:WaitForChild("Remotes") :: Folder
end

Net.folder = folder

function Net.event(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

function Net.func(name: string): RemoteFunction
	return folder:WaitForChild(name) :: RemoteFunction
end

return Net
