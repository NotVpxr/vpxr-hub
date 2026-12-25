--!nonstrict
-- ESP renderer. One render loop draws everything, and it runs only while Player ESP or NPC ESP
-- is on. Drawings are created on demand and reused until the character goes away.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local GameAdapter = require(Shared.GameAdapter)
local Core = script.Parent
local Entities = require(Core.Entities)
local Registry = require(Core.Registry)
local UI = Core.Parent.UI
local Layer = require(UI.Layer)
local Theme = require(UI.Theme)

local Esp = {}
local get = Registry.get

local R15 = {
	{ "Head", "UpperTorso" }, { "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" }, { "LeftUpperArm", "LeftLowerArm" }, { "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" }, { "RightUpperArm", "RightLowerArm" }, { "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" }, { "LeftUpperLeg", "LeftLowerLeg" }, { "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" }, { "RightUpperLeg", "RightLowerLeg" }, { "RightLowerLeg", "RightFoot" },
}
local R6 = {
	{ "Head", "Torso" }, { "Torso", "Left Arm" }, { "Torso", "Right Arm" },
	{ "Torso", "Left Leg" }, { "Torso", "Right Leg" },
}
local LOW, HIGH = Color3.fromRGB(226, 76, 76), Color3.fromRGB(94, 214, 120)

function Esp.color(entity)
	if get("espRainbow") then
		return Color3.fromHSV(os.clock() * 0.15 % 1, 0.75, 1)
	elseif get("espUnified") then
		return get("espColor")
	elseif not entity.player then
		return get("npcColor")
	elseif GameAdapter.isTeammate(Players.LocalPlayer, entity.player) then
		return get("friendlyColor")
	end
	return get("enemyColor")
end

local drawings = {}
local users, loop = 0, nil

local function makeText()
	local text = Theme.new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(200, 14),
		Font = Theme.fontMedium,
		TextSize = 14,
		TextStrokeTransparency = 0.5,
	})
	return text
end
local function makeLine()
	return Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5) })
end
local MAKERS = {
	box = function()
		local box = Theme.new("Frame", { BackgroundTransparency = 1, stroke = Color3.new(1, 1, 1) })
		box.UIStroke.Thickness = 1.5
		return box
	end,
	name = makeText,
	info = makeText,
	weapon = makeText,
	tracer = makeLine,
	health = function()
		local back = Theme.new("Frame", { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4 })
		Theme.new("Frame", { Name = "Fill", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Parent = back })
		return back
	end,
	dot = function()
		return Theme.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), corner = 20 })
	end,
}

-- Fetch (creating if needed) one drawing of an entity and mark it used this frame.
local function use(drawing, key, maker)
	local object = drawing.objects[key]
	if not object then
		object = maker()
		object.Parent = Layer.world
		drawing.objects[key] = object
	end
	drawing.used[key] = true
	object.Visible = true
	return object
end

local function hideUnused(drawing)
	for key, object in drawing.objects do
		if not drawing.used[key] then
			object.Visible = false
		end
	end
	table.clear(drawing.used)
end

local function destroy(drawing)
	for _, object in drawing.objects do
		object:Destroy()
	end
	if drawing.cham then
		drawing.cham:Destroy()
	end
end

local function drawLine(line, a, b, thickness, color)
	local delta = b - a
	line.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	line.Size = UDim2.fromOffset(delta.Magnitude, thickness)
	line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	line.BackgroundColor3 = color
end

local function drawText(label, text, x, y, color)
	if label.Text ~= text then
		label.Text = text
	end
	label.Position = UDim2.fromOffset(x, y)
	label.TextColor3 = color
end

local function drawSkeleton(drawing, camera, model, color)
	if not drawing.bones then
		-- Cache the parts; retried until the whole rig has streamed in.
		local bones, complete = {}, true
		for _, pair in if model:FindFirstChild("UpperTorso") then R15 else R6 do
			local a, b = model:FindFirstChild(pair[1]), model:FindFirstChild(pair[2])
			if a and b then
				table.insert(bones, { a, b })
			else
				complete = false
			end
		end
		if complete then
			drawing.bones = bones
		else
			drawing.partial = bones
		end
	end
	for index, bone in drawing.bones or drawing.partial do
		local a = camera:WorldToViewportPoint(bone[1].Position)
		local b = camera:WorldToViewportPoint(bone[2].Position)
		if a.Z > 0 and b.Z > 0 then
			drawLine(use(drawing, "bone" .. index, makeLine), Vector2.new(a.X, a.Y), Vector2.new(b.X, b.Y), 1.5, color)
		end
	end
end

local function drawCham(drawing, model, color)
	local cham = drawing.cham
	if not cham or not cham.Parent then
		cham = Instance.new("Highlight")
		cham.Name = "VpxrCham"
		cham.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		cham.FillTransparency = 0.6
		cham.OutlineTransparency = 0.1
		cham.Parent = model
		drawing.cham = cham
	end
	cham.Enabled = true
	cham.FillColor, cham.OutlineColor = color, color
end

local function drawEntity(entity, drawing, camera, viewport, distance)
	local model, root = entity.model, entity.root
	local color = Esp.color(entity)
	if get("espChams") then
		drawCham(drawing, model, color)
	elseif drawing.cham then
		drawing.cham.Enabled = false
	end

	local now = os.clock()
	if not drawing.height or now > drawing.measureAt then
		drawing.height = math.clamp(model:GetExtentsSize().Y, 2, 40)
		drawing.measureAt = now + 2
	end
	local center = root.Position
	local top = camera:WorldToViewportPoint(center + Vector3.yAxis * drawing.height * 0.5)
	local bottom = camera:WorldToViewportPoint(center - Vector3.yAxis * drawing.height * 0.5)
	if top.Z <= 0 or bottom.Z <= 0 then
		return
	end
	local height = math.max(math.abs(bottom.Y - top.Y), 4)
	local width = height * 0.55
	local x, y = (top.X + bottom.X) / 2, math.min(top.Y, bottom.Y)
	if x < -width or x > viewport.X + width or y > viewport.Y or y + height < 0 then
		return
	end

	if get("espBox") then
		local box = use(drawing, "box", MAKERS.box)
		box.Position = UDim2.fromOffset(x - width / 2, y)
		box.Size = UDim2.fromOffset(width, height)
		box.UIStroke.Color = color
	end
	if get("espName") then
		drawText(use(drawing, "name", MAKERS.name), entity.name, x, y - 10, color)
	end
	if get("espHealth") then
		local health, max = GameAdapter.getHealth(model)
		local ratio = math.clamp(health / max, 0, 1)
		local bar = use(drawing, "health", MAKERS.health)
		bar.Position = UDim2.fromOffset(x - width / 2 - 7, y)
		bar.Size = UDim2.fromOffset(3, height)
		bar.Fill.Size = UDim2.fromScale(1, ratio)
		bar.Fill.BackgroundColor3 = LOW:Lerp(HIGH, ratio)
	end
	local below = y + height + 10
	if get("espDistance") then
		drawText(use(drawing, "info", MAKERS.info), math.round(distance) .. " st", x, below, Theme.text)
		below += 14
	end
	if get("espWeapon") then
		local weapon = GameAdapter.getWeaponName(model)
		if weapon then
			drawText(use(drawing, "weapon", MAKERS.weapon), weapon, x, below, Theme.text)
		end
	end
	if get("espTracers") then
		local from = Vector2.new(viewport.X / 2, viewport.Y)
		drawLine(use(drawing, "tracer", MAKERS.tracer), from, Vector2.new(x, y + height), 1, color)
	end
	if get("espHeadDot") then
		local head = model:FindFirstChild("Head")
		if head then
			local point = camera:WorldToViewportPoint(head.Position)
			local dot = use(drawing, "dot", MAKERS.dot)
			local size = math.clamp(height * 0.06, 4, 12)
			dot.Position = UDim2.fromOffset(point.X, point.Y)
			dot.Size = UDim2.fromOffset(size, size)
			dot.BackgroundColor3 = color
		end
	end
	if get("espSkeleton") then
		drawSkeleton(drawing, camera, model, color)
	end
end

local function render()
	local camera = workspace.CurrentCamera
	local viewport, eye = camera.ViewportSize, camera.CFrame.Position
	local showPlayers, showNpcs, maxDistance = get("playerEsp"), get("npcEsp"), get("espMaxDistance")
	local hideTeam = get("espHideTeam")
	for _, entity in Entities.list() do
		local drawing = drawings[entity]
		local wanted = if entity.player then showPlayers else showNpcs
		if wanted and hideTeam and entity.player then
			wanted = not GameAdapter.isTeammate(Players.LocalPlayer, entity.player)
		end
		local distance = if wanted and entity.root then (entity.root.Position - eye).Magnitude else math.huge
		if distance <= maxDistance and GameAdapter.getHealth(entity.model) > 0 then
			if not drawing then
				drawing = { objects = {}, used = {} }
				drawings[entity] = drawing
			end
			drawEntity(entity, drawing, camera, viewport, distance)
			hideUnused(drawing)
		elseif drawing then
			hideUnused(drawing)
			if drawing.cham then
				drawing.cham.Enabled = false
			end
		end
	end
end

Entities.Removed:Connect(function(entity)
	if drawings[entity] then
		destroy(drawings[entity])
		drawings[entity] = nil
	end
end)

-- Keep the renderer running for as long as the maid lives.
function Esp.use(maid)
	users += 1
	if users == 1 then
		loop = RunService.PreRender:Connect(render)
	end
	maid:Add(function()
		users -= 1
		if users == 0 then
			loop:Disconnect()
			for _, drawing in drawings do
				destroy(drawing)
			end
			table.clear(drawings)
		end
	end)
end

return Esp
