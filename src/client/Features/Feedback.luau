--!nonstrict
local Core = script.Parent.Parent.Core
local Hits = require(Core.Hits)
local Registry = require(Core.Registry)
local Sounds = require(Core.Sounds)
local Targeting = require(Core.Targeting)
local UI = script.Parent.Parent.UI
local Layer = require(UI.Layer)
local Notifications = require(UI.Notifications)
local Theme = require(UI.Theme)

local get = Registry.get

local TweenService = game:GetService("TweenService")

-- World effects use their own tween so the menu's animation speed setting doesn't touch them.
local function animate(instance, duration, goal, owner)
	local tween = TweenService:Create(instance, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
	if owner then
		tween.Completed:Once(function()
			owner:Destroy()
		end)
	end
	tween:Play()
end

local function playHitSound()
	Sounds.play(get("hitSoundType"), get("hitSoundVolume") / 100, get("hitSoundId"))
end

local function startHitSounds(maid)
	maid:Add(Hits.Confirmed:Connect(playHitSound))
end

local function startHitMarkers(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		local point, size = Targeting.aimPoint(), get("hitMarkerSize")
		local color = if hit.killed then Theme.accent else get("hitMarkerColor")
		local holder = Theme.new("Frame", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(point.X, point.Y),
			Size = UDim2.new(),
			Parent = Layer.world,
		})
		task.delay(0.35, holder.Destroy, holder)
		for _, corner in { Vector2.new(1, 1), Vector2.new(-1, 1), Vector2.new(1, -1), Vector2.new(-1, -1) } do
			local near, far = corner * (4 + size / 2), corner * (8 + size / 2)
			local arm = Theme.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(near.X, near.Y),
				Size = UDim2.fromOffset(size, 2),
				Rotation = if corner.X * corner.Y > 0 then 45 else -45,
				BackgroundColor3 = color,
				Parent = holder,
			})
			animate(arm, 0.3, { Position = UDim2.fromOffset(far.X, far.Y), BackgroundTransparency = 1 })
		end
	end))
end

local function startDamage(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		local anchor = Instance.new("Attachment")
		anchor.WorldPosition = hit.position + Vector3.new(math.random() - 0.5, 0.5, math.random() - 0.5) * 2
		anchor.Parent = workspace.Terrain
		local gui = Instance.new("BillboardGui")
		gui.Adornee = anchor
		gui.AlwaysOnTop = true
		gui.Size = UDim2.fromOffset(80, 28)
		gui.ResetOnSpawn = false
		gui.Parent = anchor
		local label = Theme.new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			Font = Theme.fontBold,
			Text = tostring(math.max(1, math.round(hit.damage))),
			TextSize = if hit.headshot then 24 else 19,
			TextColor3 = if hit.headshot then Theme.accent else get("damageColor"),
			TextStrokeTransparency = 0.6,
			Parent = gui,
		})
		animate(gui, 0.8, { StudsOffset = Vector3.new(0, 2.5, 0) }, anchor)
		task.delay(0.35, function()
			animate(label, 0.45, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end)
	end))
end

local function effectPart(shape, size, cframe)
	local item = Instance.new("Part")
	item.Shape = shape
	item.Size = size
	item.CFrame = cframe
	item.Anchored = true
	item.CanCollide, item.CanTouch, item.CanQuery, item.CastShadow = false, false, false, false
	item.Material = Enum.Material.Neon
	item.Color = get("killEffectColor")
	item.Transparency = 0.2
	item.Parent = workspace.CurrentCamera
	return item
end

local EFFECTS = {}
function EFFECTS.Shatter(position)
	for _ = 1, 14 do
		local direction = Random.new():NextUnitVector()
		local size = Vector3.one * (0.25 + math.random() * 0.4)
		local shard = effectPart(Enum.PartType.Block, size, CFrame.new(position))
		animate(shard, 0.6, {
			CFrame = CFrame.new(position + direction * (4 + math.random() * 4)) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
			Size = Vector3.one * 0.05,
			Transparency = 1,
		}, shard)
	end
end
function EFFECTS.Ring(position)
	local flat = CFrame.new(position - Vector3.yAxis) * CFrame.Angles(0, 0, math.pi / 2)
	local ring = effectPart(Enum.PartType.Cylinder, Vector3.new(0.15, 1, 1), flat)
	animate(ring, 0.5, { Size = Vector3.new(0.05, 16, 16), Transparency = 1 }, ring)
end
function EFFECTS.Beam(position)
	local upright = CFrame.new(position + Vector3.yAxis * 20) * CFrame.Angles(0, 0, math.pi / 2)
	local beam = effectPart(Enum.PartType.Cylinder, Vector3.new(44, 2.5, 2.5), upright)
	animate(beam, 0.7, { Size = Vector3.new(44, 0.05, 0.05), Transparency = 1 }, beam)
end

local function startKillEffects(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		if hit.killed then
			EFFECTS[get("killEffectType")](hit.position)
		end
	end))
end

local function startKillNotifications(maid)
	maid:Add(Hits.Confirmed:Connect(function(hit)
		if hit.killed then
			Notifications.push("Eliminated " .. hit.name, if hit.headshot then "Headshot" else nil, "on")
		end
	end))
end

return {
	id = "feedback",
	name = "Feedback",
	icon = "feedback",
	order = 6,
	gameplay = false,
	sections = {
		{
			name = "Hit sounds",
			items = {
				{ id = "hitSounds", kind = "toggle", name = "Custom hit sounds", tip = "Plays a sound whenever you damage something.", start = startHitSounds },
				{ id = "hitSoundType", kind = "dropdown", name = "Sound", options = Sounds.names, default = "Tick", tip = "Which sound to play." },
				{ id = "hitSoundId", kind = "text", name = "Custom sound ID", default = "", placeholder = "Audio asset ID", tip = "Used when Sound is set to Custom ID. The audio must be allowed in this experience." },
				{ id = "hitSoundVolume", kind = "slider", name = "Volume", min = 0, max = 100, step = 5, default = 60, suffix = "%", tip = "Hit sound volume." },
				{ id = "hitSoundTest", kind = "button", name = "Play sound", tip = "Preview the selected sound.", run = playHitSound },
			},
		},
		{
			name = "Hit markers",
			items = {
				{ id = "hitMarkers", kind = "toggle", name = "Custom hit markers", tip = "Flashes an X at your crosshair when you hit. Kills use the accent color.", start = startHitMarkers },
				{ id = "hitMarkerSize", kind = "slider", name = "Size", min = 4, max = 24, default = 9, suffix = " px", tip = "Length of each line." },
				{ id = "hitMarkerColor", kind = "color", name = "Color", default = Color3.new(1, 1, 1), tip = "Hit marker color." },
			},
		},
		{
			name = "Damage indicators",
			items = {
				{ id = "damageIndicators", kind = "toggle", name = "Damage indicators", tip = "Floating damage numbers where you hit. Headshots use the accent color.", start = startDamage },
				{ id = "damageColor", kind = "color", name = "Color", default = Color3.new(1, 1, 1), tip = "Color for body hits." },
			},
		},
		{
			name = "Kills",
			items = {
				{ id = "killEffects", kind = "toggle", name = "Custom kill effects", tip = "Plays an effect where your target died. Only you see it.", start = startKillEffects },
				{ id = "killEffectType", kind = "dropdown", name = "Effect", options = { "Shatter", "Ring", "Beam" }, default = "Shatter", tip = "Which effect to play." },
				{ id = "killEffectColor", kind = "color", name = "Effect color", default = Color3.fromRGB(94, 214, 160), tip = "Color of the kill effect." },
				{ id = "killNotifications", kind = "toggle", name = "Kill notifications", tip = "Shows who you eliminated.", start = startKillNotifications },
			},
		},
	},
}
