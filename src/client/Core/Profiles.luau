--!nonstrict
-- Client side of saved configurations.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)
local Registry = require(script.Parent.Registry)

local Profiles = {}
Profiles.Changed = Signal.new()
Profiles.names = {}
Profiles.active = nil

local function call(action, name, data)
	local ok, result = pcall(function()
		return Net.func("Configs"):InvokeServer(action, name, data)
	end)
	if not ok then
		return { ok = false, message = "The server did not respond" }
	end
	if result.info then
		Profiles.names = result.info.names
		Profiles.active = result.info.active
		Profiles.Changed:Fire()
	end
	return result
end

local function report(result, title)
	if result.ok then
		Registry.Notice:Fire(title, result.name)
	else
		Registry.Notice:Fire("Configuration not changed", result.message)
	end
end

function Profiles.save(name)
	report(call("save", name, Registry.export()), "Configuration saved")
end

function Profiles.load(name)
	local result = call("load", name)
	if result.ok then
		Registry.import(result.data)
	end
	report(result, "Configuration loaded")
end

function Profiles.delete(name)
	report(call("delete", name), "Configuration deleted")
end

-- On join: fetch the list and re-apply whichever profile was active last.
function Profiles.start()
	task.spawn(function()
		local result = call("list")
		if result.ok and Profiles.active then
			Profiles.load(Profiles.active)
		end
	end)
end

return Profiles
