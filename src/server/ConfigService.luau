--!strict
-- Saved configuration profiles. One DataStore key per player: { active, profiles }.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Config = require(Shared.Config)
local Net = require(Shared.Net)
local RateLimiter = require(script.Parent.RateLimiter)

local ConfigService = {}

type Data = { active: string?, profiles: { [string]: { [string]: any } } }
type Session = { data: Data, loaded: boolean, dirty: boolean, saving: boolean, lastSave: number }

local sessions: { [Player]: Session } = {}
local store: DataStore? = nil

local function retry(fn: () -> any): (boolean, any)
	local ok, result
	for attempt = 1, 3 do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		if attempt < 3 then
			task.wait(attempt)
		end
	end
	return false, result
end

local function key(player: Player): string
	return "user_" .. player.UserId
end

local function cleanName(name: any): string?
	if type(name) ~= "string" then
		return nil
	end
	local allowed = string.gsub(name :: string, "[^%w _%-]", "")
	local trimmed = allowed:match("^%s*(.-)%s*$") or ""
	trimmed = trimmed:sub(1, 24)
	return if #trimmed > 0 then trimmed else nil
end

-- Profiles are flat tables of simple values. Anything else is dropped.
local function cleanProfile(raw: any): { [string]: any }?
	if type(raw) ~= "table" then
		return nil
	end
	local out, count = {}, 0
	for id, value in raw do
		local kind = type(value)
		if type(id) == "string" and #id <= 48 and id:match("^[%w_]+$") then
			local valid = kind == "boolean"
				or (kind == "number" and value == value and math.abs(value) < 1e9)
				or (kind == "string" and #value <= 64 and utf8.len(value) ~= nil)
			if valid then
				count += 1
				if count > 400 then
					break
				end
				out[id] = value
			end
		end
	end
	return out
end

local function flush(player: Player, session: Session): (boolean, string?)
	if not session.loaded or not store then
		return false, "Saving is unavailable in this server"
	end
	while session.saving do
		task.wait()
	end
	if not session.dirty then
		return true, nil
	end
	session.saving = true
	session.dirty = false
	local snapshot = HttpService:JSONEncode(session.data)
	local ok, err = retry(function()
		return (store :: DataStore):UpdateAsync(key(player), function()
			return HttpService:JSONDecode(snapshot), { player.UserId }
		end)
	end)
	session.saving = false
	if not ok then
		session.dirty = true
		warn("[VpxrHub] config save failed: " .. tostring(err))
		return false, "Roblox data stores did not respond"
	end
	return true, nil
end

local function load(player: Player)
	local session: Session =
		{ data = { profiles = {} }, loaded = false, dirty = false, saving = false, lastSave = 0 }
	if store then
		local ok, result = retry(function()
			return (store :: DataStore):GetAsync(key(player))
		end)
		-- If loading failed we refuse to save later, so a bad load can't wipe good data.
		session.loaded = ok
		if not ok then
			warn("[VpxrHub] config load failed: " .. tostring(result))
		elseif type(result) == "table" and type(result.profiles) == "table" then
			session.data.active = result.active
			for name, profile in result.profiles do
				local safeName, safe = cleanName(name), cleanProfile(profile)
				if safeName and safe then
					session.data.profiles[safeName] = safe
				end
			end
		end
	end
	if player.Parent then
		sessions[player] = session
	end
end

local function summary(session: Session): any
	local names = {}
	for name in session.data.profiles do
		table.insert(names, name)
	end
	table.sort(names)
	return { names = names, active = session.data.active, persistent = session.loaded }
end

local actions: { [string]: (Player, Session, any, any) -> any } = {}

function actions.list(_player, session)
	return { ok = true, info = summary(session) }
end

function actions.save(player, session, rawName, rawData)
	local name, profile = cleanName(rawName), cleanProfile(rawData)
	if not name or not profile then
		return { ok = false, message = "Enter a profile name using letters or numbers" }
	end
	local count = 0
	for _ in session.data.profiles do
		count += 1
	end
	if not session.data.profiles[name] and count >= Config.MaxProfiles then
		return { ok = false, message = `Limit of {Config.MaxProfiles} profiles reached. Delete one first` }
	end
	if os.clock() - session.lastSave < Config.SaveCooldown then
		return { ok = false, message = "Saving too quickly. Try again in a moment" }
	end
	session.lastSave = os.clock()
	session.data.profiles[name] = profile
	session.data.active = name
	session.dirty = true
	local ok, message = flush(player, session)
	return { ok = ok, message = message, info = summary(session), name = name }
end

function actions.load(_player, session, rawName)
	local name = cleanName(rawName)
	local profile = name and session.data.profiles[name]
	if not profile then
		return { ok = false, message = "That profile no longer exists" }
	end
	if session.data.active ~= name then
		session.data.active = name
		session.dirty = true -- written when the player leaves
	end
	return { ok = true, data = profile, info = summary(session), name = name }
end

function actions.delete(player, session, rawName)
	local name = cleanName(rawName)
	if not name or not session.data.profiles[name] then
		return { ok = false, message = "That profile no longer exists" }
	end
	session.data.profiles[name] = nil
	if session.data.active == name then
		session.data.active = nil
	end
	session.dirty = true
	local ok, message = flush(player, session)
	return { ok = ok, message = message, info = summary(session), name = name }
end

function ConfigService.start()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[VpxrHub] data stores unavailable (publish the place and enable Studio API access): " .. tostring(result))
	end

	Players.PlayerAdded:Connect(load)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		sessions[player] = nil
		if session and session.dirty then
			flush(player, session)
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for player, session in sessions do
			if session.dirty then
				pending += 1
				task.spawn(function()
					flush(player, session)
					pending -= 1
				end)
			end
		end
		while pending > 0 do
			task.wait()
		end
	end)

	local limiter = RateLimiter.new(2, 8)
	Net.func("Configs").OnServerInvoke = function(player, action, name, data)
		local handler = type(action) == "string" and actions[action]
		if not handler or not limiter:allow(player) then
			return { ok = false, message = "Too many requests. Try again in a moment" }
		end
		local deadline = os.clock() + 15
		while not sessions[player] and player.Parent and os.clock() < deadline do
			task.wait(0.1)
		end
		local session = sessions[player]
		if not session then
			return { ok = false, message = "Your profiles are still loading" }
		end
		return handler(player, session, name, data)
	end
end

return ConfigService
