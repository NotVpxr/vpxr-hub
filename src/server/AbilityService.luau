--!strict
-- Holds each player's approved ability state. Other server code reads it with get().
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Abilities = require(Shared.Abilities)
local GameAdapter = require(Shared.GameAdapter)
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)
local RateLimiter = require(script.Parent.RateLimiter)

local AbilityService = {}
AbilityService.Changed = Signal.new() -- (player, id, value)

local state: { [Player]: { [string]: any } } = {}
local limiter = RateLimiter.new(12, 30)

function AbilityService.get(player: Player, id: string): any
	local values = state[player]
	if values and values[id] ~= nil then
		return values[id]
	end
	return Abilities.defs[id].default
end

-- Turn an ability off from the server and tell the player why.
function AbilityService.reject(player: Player, id: string, reason: string)
	local values = state[player]
	if values and values[id] then
		values[id] = false
		AbilityService.Changed:Fire(player, id, false)
	end
	Net.event("AbilityRejected"):FireClient(player, id, reason)
end

local function apply(player: Player, id: any, rawValue: any)
	local ok, value = Abilities.sanitize(id, rawValue)
	if not ok then
		return
	end
	if value == true then
		local allowed, reason = GameAdapter.canUseAbility(player, id)
		if not allowed then
			AbilityService.reject(player, id, reason or "Not available right now")
			return
		end
	end
	if AbilityService.get(player, id) ~= value then
		state[player][id] = value
		AbilityService.Changed:Fire(player, id, value)
	end
end

function AbilityService.start()
	local function add(player: Player)
		state[player] = state[player] or {}
	end
	Players.PlayerAdded:Connect(add)
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		state[player] = nil
	end)

	local total = 0
	for _ in Abilities.defs do
		total += 1
	end
	Net.event("SetAbilities").OnServerEvent:Connect(function(player, changes)
		if type(changes) ~= "table" or not state[player] or not limiter:allow(player) then
			return
		end
		local count = 0
		for id, value in changes do
			count += 1
			if count > total then
				break
			end
			apply(player, id, value)
		end
	end)
end

return AbilityService
