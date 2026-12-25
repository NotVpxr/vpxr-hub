--!nonstrict
--[[
	The heart of the hub. Feature modules describe their controls as data; the registry stores
	values, starts and stops features, syncs server abilities and exports configurations.

	Item fields
	  id, kind ("toggle" | "slider" | "dropdown" | "color" | "keybind" | "text" | "button"), name, tip
	  default, min, max, step, suffix, options
	  start(maid, character, humanoid, root) -> (false, reason)?   toggles only
	  character = true   start needs a living character and is restarted after every respawn
	  save = false       leave out of configurations
	An id that exists in shared/Abilities is sent to the server automatically.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Abilities = require(Shared.Abilities)
local Maid = require(Shared.Maid)
local Net = require(Shared.Net)
local Signal = require(Shared.Signal)
local Character = require(script.Parent.Character)

local Registry = {}
Registry.categories = {}
Registry.items = {}
Registry.Changed = Signal.new() -- (id, value, item)
Registry.Notice = Signal.new() -- (title, body): something the player should be told

local values = {}
local running = {}
local pendingSync = {}
local syncQueued = false
local quiet = false

local function queueSync(id, value)
	if not Abilities.defs[id] then
		return
	end
	pendingSync[id] = value
	if syncQueued then
		return
	end
	syncQueued = true
	task.delay(0.1, function()
		syncQueued = false
		local batch = pendingSync
		pendingSync = {}
		Net.event("SetAbilities"):FireServer(batch)
	end)
end

local function stop(item)
	local maid = running[item.id]
	running[item.id] = nil
	if maid then
		maid:Clean()
	end
end

local function start(item)
	if not item.start then
		return
	end
	stop(item)
	local character, humanoid, root
	if item.character then
		character, humanoid, root = Character.get()
		if not character then
			return -- started by Character.Spawned
		end
	end
	local maid = Maid.new()
	running[item.id] = maid
	local ok, result, reason = pcall(item.start, maid, character, humanoid, root)
	if ok and result ~= false then
		return
	end
	if not ok then
		warn(`[VpxrHub] {item.id} failed to start: {result}`)
		reason = "Something went wrong starting this feature"
	end
	stop(item)
	Registry.set(item.id, false)
	Registry.Notice:Fire(item.name .. " unavailable", reason or "Not supported here")
end

local function normalize(item, value)
	local kind = item.kind
	if kind == "toggle" then
		return type(value) == "boolean", value
	elseif kind == "slider" then
		if type(value) ~= "number" or value ~= value then
			return false
		end
		local step = item.step or 1
		value = math.clamp(math.round(value / step) * step, item.min, item.max)
		return true, math.round(value * 1000) / 1000
	elseif kind == "dropdown" then
		return type(value) == "string" and (item.dynamic or table.find(item.options, value) ~= nil), value
	elseif kind == "color" then
		return typeof(value) == "Color3", value
	elseif kind == "keybind" then
		return value == "None" or pcall(function()
			return Enum.KeyCode[value]
		end), value
	end
	return type(value) == "string", value
end

function Registry.get(id): any
	return values[id]
end

function Registry.set(id, value)
	local item = Registry.items[id]
	if not item then
		return
	end
	local ok, clean = normalize(item, value)
	if not ok or values[id] == clean then
		return
	end
	values[id] = clean
	queueSync(id, clean)
	Registry.Changed:Fire(id, clean, item)
	if item.kind == "toggle" then
		if clean then
			start(item)
		else
			stop(item)
		end
	end
end

function Registry.toggle(id)
	Registry.set(id, not values[id])
end

-- Runs fn now and whenever any of the ids change. Returns a connection.
function Registry.observe(ids, fn)
	if type(ids) == "string" then
		ids = { ids }
	end
	fn()
	return Registry.Changed:Connect(function(id)
		if table.find(ids, id) then
			fn()
		end
	end)
end

function Registry.add(item)
	assert(not Registry.items[item.id], "duplicate feature id " .. tostring(item.id))
	Registry.items[item.id] = item
	local def = Abilities.defs[item.id]
	if def then
		item.default = if item.default ~= nil then item.default else def.default
		item.min, item.max, item.options = def.min, def.max, def.options
	end
	if item.kind == "toggle" and item.default == nil then
		item.default = false
	end
	if item.kind == "button" then
		return
	end
	values[item.id] = item.default
	queueSync(item.id, item.default)
	-- Every toggle in a listed category can be bound to a key.
	if item.kind == "toggle" then
		Registry.add({ id = "key_" .. item.id, kind = "keybind", name = item.keyName or item.name, default = "None", hidden = true })
	end
end

function Registry.register(category)
	table.insert(Registry.categories, category)
	for _, section in category.sections do
		for _, item in section.items do
			item.category = category
			item.section = section
			Registry.add(item)
		end
		for _, item in section.hiddenItems or {} do
			Registry.add(item)
		end
	end
end

function Registry.start()
	table.sort(Registry.categories, function(a, b)
		return a.order < b.order
	end)
	for id, item in Registry.items do
		if item.kind == "toggle" and values[id] then
			start(item)
		end
	end
	Character.Spawned:Connect(function()
		for id, item in Registry.items do
			if item.character and values[id] then
				start(item)
			end
		end
	end)
	Character.Died:Connect(function()
		for _, item in Registry.items do
			if item.character then
				stop(item)
			end
		end
	end)
	Net.event("AbilityRejected").OnClientEvent:Connect(function(id, reason)
		local item = Registry.items[id]
		if item then
			Registry.set(id, false)
			Registry.Notice:Fire(item.name .. " unavailable", reason)
		end
	end)
end

-- Gameplay toggles that are currently on, sorted by name.
function Registry.active()
	local list = {}
	for id, item in Registry.items do
		if item.kind == "toggle" and values[id] and item.category and item.category.gameplay and not item.option then
			table.insert(list, item)
		end
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

-- True while a profile or bulk change is being applied, so listeners can skip notifications.
function Registry.isQuiet()
	return quiet
end

local function bulk(fn)
	quiet = true
	local ok, err = pcall(fn)
	quiet = false
	if not ok then
		warn("[VpxrHub] " .. tostring(err))
	end
end

function Registry.export()
	local data = {}
	for id, value in values do
		local item = Registry.items[id]
		if item.save ~= false and value ~= item.default then
			data[id] = if typeof(value) == "Color3" then "#" .. value:ToHex() else value
		end
	end
	return data
end

-- Settings missing from data go back to their defaults, so a profile always means the same thing.
function Registry.import(data)
	bulk(function()
		for pass = 1, 2 do -- values first, then toggles, so features start with the right settings
			for id, item in Registry.items do
				if item.save ~= false and item.kind ~= "button" and (item.kind == "toggle") == (pass == 2) then
					local value = data[id]
					if value ~= nil and item.kind == "color" then
						local ok, color = pcall(Color3.fromHex, value)
						value = if ok then color else nil
					end
					Registry.set(id, if value == nil then item.default else value)
				end
			end
		end
	end)
end

function Registry.reset()
	Registry.import({})
end

function Registry.disableAll()
	bulk(function()
		for _, item in Registry.active() do
			Registry.set(item.id, false)
		end
	end)
end

return Registry
