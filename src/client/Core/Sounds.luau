--!strict
-- Short UI/feedback sounds. The built-ins ship with the Roblox client, so nothing to upload.
local SoundService = game:GetService("SoundService")

local Sounds = {}

local LIBRARY: { [string]: { id: string, speed: number, volume: number } } = {
	Tick = { id = "rbxasset://sounds/volume_slider.ogg", speed = 1.6, volume = 1 },
	Thud = { id = "rbxasset://sounds/action_jump_land.mp3", speed = 1.8, volume = 1 },
	Pop = { id = "rbxasset://sounds/action_jump.mp3", speed = 2.4, volume = 0.8 },
	Splash = { id = "rbxasset://sounds/impact_water.mp3", speed = 2, volume = 0.6 },
	Boom = { id = "rbxasset://sounds/impact_explosion_03.mp3", speed = 1.8, volume = 0.5 },
	Oof = { id = "rbxasset://sounds/ouch.ogg", speed = 1.2, volume = 0.6 },
}
Sounds.names = { "Tick", "Thud", "Pop", "Splash", "Boom", "Oof", "Custom ID" }

local cache: { [string]: Sound } = {}

function Sounds.play(name: string, volume: number, customId: string?)
	local id, speed, gain = "", 1, 1
	if name == "Custom ID" then
		local digits = (customId or ""):match("%d+")
		if not digits then
			return
		end
		id = "rbxassetid://" .. digits
	else
		local entry = LIBRARY[name]
		if not entry then
			return
		end
		id, speed, gain = entry.id, entry.speed, entry.volume
	end
	local key = id .. speed
	local sound = cache[key]
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "VpxrHub"
		sound.SoundId = id
		sound.PlaybackSpeed = speed
		sound.Parent = SoundService
		cache[key] = sound
	end
	sound.Volume = volume * gain
	SoundService:PlayLocalSound(sound)
end

return Sounds
