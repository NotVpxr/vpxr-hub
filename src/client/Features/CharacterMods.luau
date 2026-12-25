--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameAdapter = require(ReplicatedStorage:WaitForChild("VpxrHubShared").GameAdapter)
local Registry = require(script.Parent.Parent.Core.Registry)

local get = Registry.get

--[[
	Rotation. Each toggle contributes an angle and one shared loop applies the sum, so Backward
	plus Jitter plus Spin all work together. The loop runs only while something contributes.
]]
local contributors = {}
local loop, controlled = nil, nil

local function stopRotation()
	if loop then
		loop:Disconnect()
		loop = nil
	end
	if controlled and controlled.Parent then
		controlled.AutoRotate = true
	end
	controlled = nil
end

local function rotation(angle)
	return function(maid, _character, humanoid, root)
		contributors[angle] = true
		maid:Add(function()
			contributors[angle] = nil
			if next(contributors) == nil then
				stopRotation()
			end
		end)
		if loop and controlled == humanoid then
			return
		end
		stopRotation()
		controlled = humanoid
		loop = RunService.PreSimulation:Connect(function(dt)
			if humanoid.Sit then
				return
			end
			humanoid.AutoRotate = false
			local _, yaw = workspace.CurrentCamera.CFrame:ToOrientation()
			for contribute in contributors do
				yaw += contribute(dt)
			end
			root.CFrame = CFrame.new(root.Position) * CFrame.fromOrientation(0, yaw, 0)
		end)
	end
end

local spinAngle = 0
local function spin(dt)
	spinAngle = (spinAngle + math.rad(get("spinSpeed")) * dt) % (math.pi * 2)
	return spinAngle
end

local jitterSide, jitterAt = 1, 0
local function jitter()
	if os.clock() - jitterAt > 0.05 then
		jitterAt = os.clock()
		jitterSide = -jitterSide
	end
	return math.rad(get("jitterAngle")) * jitterSide
end

local randomAngle, randomAt = 0, 0
local function randomRotation()
	if os.clock() - randomAt > 0.12 then
		randomAt = os.clock()
		randomAngle = math.random() * math.pi * 2
	end
	return randomAngle
end

local function backward()
	return math.pi
end

local function custom()
	return math.rad(get("customAngle"))
end

local function runAnimation(character)
	local animate = character:FindFirstChild("Animate")
	local group = animate and (animate:FindFirstChild("run") or animate:FindFirstChild("walk"))
	return group and group:FindFirstChildWhichIsA("Animation")
end

local function startFakeMovement(maid, character, humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	local animation = runAnimation(character)
	if not animator or not animation then
		return false, "Needs the standard Animate script. Set your run animation in CharacterMods"
	end
	local track = maid:Add(animator:LoadAnimation(animation))
	track.Priority = Enum.AnimationPriority.Movement
	track.Looped = true
	maid:Add(function()
		track:Stop(0.1)
	end)
	maid:Add(RunService.Heartbeat:Connect(function()
		local still = humanoid.MoveDirection.Magnitude < 0.1
		if still and not track.IsPlaying then
			track:Play(0.1)
		elseif not still and track.IsPlaying then
			track:Stop(0.1)
		end
	end))
	return true
end

local function startCrouchSpam(maid, _character, humanoid)
	if not GameAdapter.setCrouch(humanoid, true) then
		return false, "R6 needs your crouch code in GameAdapter.setCrouch"
	end
	maid:Add(function()
		GameAdapter.setCrouch(humanoid, false)
	end)
	maid:Add(task.spawn(function()
		local crouched = true
		while true do
			task.wait(1 / get("crouchRate") / 2)
			crouched = not crouched
			GameAdapter.setCrouch(humanoid, crouched)
		end
	end))
	return true
end

local function startAnimationBreaker(maid, character, humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return false, "This character has no Animator"
	end
	local animate = character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = false
		maid:Add(function()
			animate.Enabled = true
		end)
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		track:Stop(0)
	end
	maid:Add(animator.AnimationPlayed:Connect(function(track)
		track:Stop(0)
	end))
	return true
end

return {
	id = "character",
	name = "Character",
	icon = "character",
	order = 4,
	gameplay = true,
	sections = {
		{
			name = "Spin",
			items = {
				{ id = "spinbot", kind = "toggle", name = "Spinbot", tip = "Spins your character continuously. Your aim isn't affected.", character = true, start = rotation(spin) },
				{ id = "spinSpeed", kind = "slider", name = "Spin speed", min = 90, max = 3600, step = 30, default = 1080, suffix = "°/s", tip = "Degrees per second." },
			},
		},
		{
			name = "Rotation",
			items = {
				{ id = "backward", kind = "toggle", name = "Backward facing", tip = "Your character faces away from where you look.", character = true, start = rotation(backward) },
				{ id = "customRotation", kind = "toggle", name = "Custom character rotation", tip = "Turns your character by a fixed angle from where you look.", character = true, start = rotation(custom) },
				{ id = "customAngle", kind = "slider", name = "Rotation angle", min = -180, max = 180, default = 90, suffix = "°", tip = "Angle used by custom character rotation." },
				{ id = "jitter", kind = "toggle", name = "Jitter", tip = "Flicks your character left and right.", character = true, start = rotation(jitter) },
				{ id = "jitterAngle", kind = "slider", name = "Jitter angle", min = 5, max = 120, default = 45, suffix = "°", tip = "How far each jitter turns." },
				{ id = "randomRotation", kind = "toggle", name = "Random rotation", tip = "Snaps your character to random directions.", character = true, start = rotation(randomRotation) },
			},
		},
		{
			name = "Animation",
			items = {
				{ id = "fakeMovement", kind = "toggle", name = "Fake movement", tip = "Plays your run animation while you stand still.", character = true, start = startFakeMovement },
				{ id = "animationBreaker", kind = "toggle", name = "Animation breaker", tip = "Stops all of your character's animations.", character = true, start = startAnimationBreaker },
				{ id = "crouchSpam", kind = "toggle", name = "Crouch spam", tip = "Crouches and stands rapidly.", character = true, start = startCrouchSpam },
				{ id = "crouchRate", kind = "slider", name = "Crouch rate", min = 1, max = 12, default = 5, suffix = "/s", tip = "Crouches per second." },
			},
		},
		{
			name = "Desync",
			items = {
				{ id = "desync", kind = "toggle", name = "Character desync", tip = "Your visible body and hitboxes jump around your true position. Everyone sees it." },
				{ id = "desyncOffset", kind = "slider", name = "Desync distance", step = 0.5, suffix = " st", tip = "How far your body is displaced, in studs." },
			},
		},
	},
}
