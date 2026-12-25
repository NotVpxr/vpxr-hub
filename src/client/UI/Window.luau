--!nonstrict
-- The main menu: top bar, sidebar, pages, search, drag, resize, minimize, floating button.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("VpxrHubShared")
local Config = require(Shared.Config)
local Signal = require(Shared.Signal)
local Core = script.Parent.Parent.Core
local Keybinds = require(Core.Keybinds)
local Profiles = require(Core.Profiles)
local Registry = require(Core.Registry)
local Components = require(script.Parent.Components)
local Icons = require(script.Parent.Icons)
local Layer = require(script.Parent.Layer)
local Notifications = require(script.Parent.Notifications)
local Popup = require(script.Parent.Popup)
local Theme = require(script.Parent.Theme)
local Tooltip = require(script.Parent.Tooltip)

local Window = {}
Window.Toggled = Signal.new() -- (isOpen)

local TOPBAR, SIDEBAR, SIDEBAR_SMALL, GAP = 48, 168, 52, 10
local MIN = Vector2.new(430, 230)

local wanted = Vector2.new(790, 520) -- what the player asked for
local size = wanted -- wanted, limited to what fits on screen
local isOpen, minimized, hinted = false, false, false
local placed = false -- stays centered until the player moves or resizes it
local pages, navButtons = {}, {}
local footerLabels = {}
local currentPage = nil
local root, scale, sidebar, content, divider, grip, resultsPage
local searchBox: any = nil

function Window.isOpen()
	return isOpen
end

local function viewport()
	return Layer.menu.AbsoluteSize
end

local function clampSize(value)
	local limit = viewport() / Layer.scale - Vector2.new(24, 24)
	return Vector2.new(
		math.clamp(value.X, math.min(MIN.X, limit.X), math.max(limit.X, 1)),
		math.clamp(value.Y, math.min(MIN.Y, limit.Y), math.max(limit.Y, 1))
	)
end

local function sidebarWidth()
	return if size.X < 620 then SIDEBAR_SMALL else SIDEBAR
end

-- Two columns when there's room, one when there isn't. Each section goes in the shorter column.
local function layoutPage(page)
	local columns = if size.X - sidebarWidth() >= 520 then 2 else 1
	if page.columns == columns then
		return
	end
	page.columns = columns
	local heights = table.create(columns, GAP)
	for _, entry in page.sections do
		local column = 1
		for i = 2, columns do
			if heights[i] < heights[column] then
				column = i
			end
		end
		entry.frame.Position =
			UDim2.new((column - 1) / columns, if column == 1 then GAP else GAP / 2, 0, heights[column])
		entry.frame.Size = UDim2.new(1 / columns, if columns == 1 then -GAP * 2 else -GAP * 1.5, 0, entry.height)
		heights[column] += entry.height + GAP
	end
	page.frame.CanvasSize = UDim2.fromOffset(0, math.max(table.unpack(heights)))
end

local function relayout()
	local width = sidebarWidth()
	sidebar.Size = UDim2.new(0, width, 1, -TOPBAR)
	divider.Position = UDim2.fromOffset(width, TOPBAR)
	content.Position = UDim2.fromOffset(width + 1, TOPBAR)
	content.Size = UDim2.new(1, -width - 1, 1, -TOPBAR)
	searchBox.Parent.Size = UDim2.fromOffset(if size.X < 560 then 140 else 210, 30)
	for _, nav in navButtons do
		nav.label.Visible = width == SIDEBAR
	end
	for _, label in footerLabels do
		label.Visible = width == SIDEBAR
	end
	if currentPage and currentPage.sections then
		layoutPage(currentPage)
	end
end

local function applySize(animated)
	size = clampSize(wanted)
	local target = UDim2.fromOffset(size.X, if minimized then TOPBAR else size.Y)
	if animated then
		Theme.tween(root, 0.28, { Size = target })
	else
		root.Size = target
	end
	relayout()
end

local function scroller()
	return Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = Theme.faint,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = content,
	})
end

local function showPage(page)
	Popup.close()
	Tooltip.hide()
	if currentPage == page then
		return
	end
	if currentPage then
		currentPage.frame.Visible = false
	end
	currentPage = page
	if page.sections then
		layoutPage(page)
	end
	page.frame.Position = UDim2.fromOffset(0, 14)
	page.frame.Visible = true
	Theme.tween(page.frame, 0.28, { Position = UDim2.new() })
	for id, nav in navButtons do
		local active = page.category ~= nil and page.category.id == id
		local color = if active then Theme.text else Theme.muted
		Theme.tween(nav.button, 0.18, { BackgroundTransparency = if active then 0 else 1 })
		Theme.tween(nav.label, 0.18, { TextColor3 = color })
		Icons.tint(nav.icon, if active then Theme.accent else Theme.muted, 0.18)
	end
end

-- Pages are built the first time they're opened to keep join time low.
local function pageFor(category)
	local page = pages[category.id]
	if page then
		return page
	end
	page = { category = category, frame = scroller(), sections = {} }
	for _, section in category.sections do
		local frame, height = Components.section(section, page.frame)
		table.insert(page.sections, { frame = frame, height = height })
	end
	pages[category.id] = page
	return page
end

function Window.select(id)
	for _, category in Registry.categories do
		if category.id == id then
			showPage(pageFor(category))
			return
		end
	end
end

-- Open a feature's page, scroll to it and flash its row.
local function reveal(item)
	searchBox.Text = ""
	Window.select(item.category.id)
	local page = pages[item.category.id]
	local target = page.frame:FindFirstChild(item.id, true)
	if not target then
		return
	end
	local y = target.Parent.Position.Y.Offset + target.Position.Y.Offset
	page.frame.CanvasPosition = Vector2.new(0, math.max(0, (y - 80) * Layer.scale))
	target.BackgroundTransparency = 0
	Theme.tween(target, 1.2, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
end

local lastPage = nil
local function search(text: string)
	local query = text:lower():match("^%s*(.-)%s*$") or ""
	if query == "" then
		if currentPage == resultsPage then
			showPage(lastPage)
		end
		return
	end
	if currentPage ~= resultsPage then
		lastPage = currentPage
	end
	resultsPage.frame:ClearAllChildren()
	local found = {}
	for _, item in Registry.items do
		if item.category and not item.hidden then
			local name = item.name:lower()
			local at = name:find(query, 1, true)
			local related = (item.tip or ""):lower():find(query, 1, true)
				or item.section.name:lower():find(query, 1, true)
			if at or related then
				table.insert(found, { item = item, rank = if at == 1 then 0 elseif at then 1 else 2 })
			end
		end
	end
	table.sort(found, function(a, b)
		if a.rank ~= b.rank then
			return a.rank < b.rank
		end
		return a.item.name < b.item.name
	end)
	for index, entry in found do
		local item = entry.item
		local row = Theme.new("TextButton", {
			Position = UDim2.fromOffset(GAP, GAP + (index - 1) * 42),
			Size = UDim2.new(1, -GAP * 2, 0, 38),
			BackgroundColor3 = Theme.panel,
			surface = 0.8,
			corner = 6,
			Parent = resultsPage.frame,
		})
		Theme.new("TextLabel", {
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(0.5, -12, 1, 0),
			Text = item.keyName or item.name,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		Theme.new("TextLabel", {
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.new(0.5, -12, 1, 0),
			Text = item.category.name .. "  /  " .. item.section.name,
			TextSize = 14,
			TextColor3 = Theme.faint,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		row.MouseEnter:Connect(function()
			Theme.tween(row, 0.12, { BackgroundColor3 = Theme.control })
		end)
		row.MouseLeave:Connect(function()
			Theme.tween(row, 0.12, { BackgroundColor3 = Theme.panel })
		end)
		row.Activated:Connect(function()
			reveal(item)
		end)
	end
	if #found == 0 then
		Theme.new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 90),
			Text = `No feature matches "{query}"`,
			TextColor3 = Theme.faint,
			Parent = resultsPage.frame,
		})
	end
	resultsPage.frame.CanvasSize = UDim2.fromOffset(0, #found * 42 + GAP * 2)
	resultsPage.frame.CanvasPosition = Vector2.zero
	showPage(resultsPage)
end

local function keepOnScreen()
	if not placed then
		return
	end
	local bounds = viewport()
	local half = Vector2.new(size.X, if minimized then TOPBAR else size.Y) * Layer.scale / 2
	local x = root.Position.X.Scale * bounds.X + root.Position.X.Offset
	local y = root.Position.Y.Scale * bounds.Y + root.Position.Y.Offset
	x = math.clamp(x, 80 - half.X, math.max(bounds.X - 80 + half.X, 80 - half.X))
	y = math.clamp(y, half.Y, math.max(bounds.Y - TOPBAR + half.Y, half.Y))
	root.Position = UDim2.fromOffset(x, y)
end

function Window.setOpen(open)
	if open == isOpen then
		return
	end
	isOpen = open
	Popup.close()
	Tooltip.hide()
	if open then
		applySize(false)
		keepOnScreen()
		root.Visible = true
		scale.Scale = Layer.scale * 0.92
		Theme.tween(scale, 0.26, { Scale = Layer.scale })
	else
		Theme.tween(scale, 0.16, { Scale = 0 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		Theme.after(0.16, function()
			if not isOpen then
				root.Visible = false
			end
		end)
		if not hinted then
			hinted = true
			local how = if Layer.touchOnly()
				then "Tap the round button to reopen"
				else `Press {Keybinds.label(Registry.get("menuKey"))} to reopen`
			Notifications.push("Menu hidden", how, "info")
		end
	end
	Window.Toggled:Fire(open)
end

function Window.setScale(value)
	Layer.scale = value
	if root and isOpen then
		Theme.tween(scale, 0.2, { Scale = value })
		applySize(false)
	end
end

local function iconButton(name, offset, tip, action)
	local button = Theme.new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, offset, 0, TOPBAR / 2),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.control,
		BackgroundTransparency = 1,
		corner = 6,
		Parent = root,
	})
	local icon = Icons.new(name, 16, Theme.muted, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = button,
	})
	button.MouseEnter:Connect(function()
		Theme.tween(button, 0.12, { BackgroundTransparency = 0 })
		Icons.tint(icon, Theme.text, 0.12)
	end)
	button.MouseLeave:Connect(function()
		Theme.tween(button, 0.12, { BackgroundTransparency = 1 })
		Icons.tint(icon, Theme.muted, 0.12)
	end)
	button.Activated:Connect(action)
	Tooltip.attach(button, tip)
end

local function buildTopbar()
	local handle = Theme.new("Frame", {
		Active = true,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, TOPBAR),
		Parent = root,
	})
	local from = nil
	Layer.drag(handle, {
		begin = function()
			from = Layer.positionOf(root) + root.AbsoluteSize / 2
		end,
		move = function(delta)
			placed = true
			root.Position = UDim2.fromOffset(from.X + delta.X, from.Y + delta.Y)
			keepOnScreen()
		end,
	})
	Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(18, TOPBAR / 2),
		Size = UDim2.fromOffset(3, 16),
		accent = "BackgroundColor3",
		corner = 2,
		Parent = root,
	})
	Theme.new("TextLabel", {
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.fromOffset(140, TOPBAR),
		Font = Theme.fontBold,
		Text = Config.HubName,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = root,
	})
	iconButton("close", -10, "Hide the menu", function()
		Window.setOpen(false)
	end)
	iconButton("minimize", -44, "Collapse to the title bar", function()
		minimized = not minimized
		placed = true
		grip.Visible = not minimized
		Popup.close()
		-- Keep the title bar where it is while the body collapses.
		local top = Layer.positionOf(root).Y
		local height = (if minimized then TOPBAR else size.Y) * Layer.scale
		Theme.tween(root, 0.28, {
			Position = UDim2.new(root.Position.X.Scale, root.Position.X.Offset, 0, top + height / 2),
		})
		applySize(true)
	end)

	local field = Theme.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -84, 0, TOPBAR / 2),
		BackgroundColor3 = Theme.panel,
		surface = 0.8,
		corner = 6,
		stroke = Theme.border,
		Parent = root,
	})
	Icons.new("search", 14, Theme.faint, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Parent = field,
	})
	searchBox = Theme.new("TextBox", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0),
		ClearTextOnFocus = false,
		PlaceholderText = "Search features",
		PlaceholderColor3 = Theme.faint,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = field,
	})
	searchBox.Focused:Connect(function()
		Theme.tween(field.UIStroke, 0.15, { Color = Theme.accent })
	end)
	searchBox.FocusLost:Connect(function()
		Theme.tween(field.UIStroke, 0.15, { Color = Theme.border })
	end)
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		search(searchBox.Text)
	end)
end

local function buildSidebar()
	sidebar = Theme.new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TOPBAR),
		Parent = root,
	})
	local list = Theme.new("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -48),
		CanvasSize = UDim2.fromOffset(0, #Registry.categories * 38 + GAP),
		ScrollBarThickness = 0,
		Parent = sidebar,
	})
	for index, category in Registry.categories do
		local button = Theme.new("TextButton", {
			Position = UDim2.fromOffset(8, GAP + (index - 1) * 38),
			Size = UDim2.new(1, -16, 0, 34),
			BackgroundColor3 = Theme.control,
			BackgroundTransparency = 1,
			corner = 6,
			Parent = list,
		})
		local icon = Icons.new(category.icon, 18, Theme.muted, {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 9, 0.5, 0),
			Parent = button,
		})
		local label = Theme.new("TextLabel", {
			Position = UDim2.fromOffset(38, 0),
			Size = UDim2.new(1, -42, 1, 0),
			Font = Theme.fontMedium,
			Text = category.name,
			TextColor3 = Theme.muted,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = button,
		})
		navButtons[category.id] = { button = button, icon = icon, label = label }
		button.MouseEnter:Connect(function()
			Theme.tween(label, 0.12, { TextColor3 = Theme.text })
		end)
		button.MouseLeave:Connect(function()
			if not (currentPage and currentPage.category == category) then
				Theme.tween(label, 0.12, { TextColor3 = Theme.muted })
			end
		end)
		button.Activated:Connect(function()
			if searchBox.Text ~= "" then
				searchBox.Text = ""
			end
			Window.select(category.id)
		end)
	end

	-- Player and active profile, pinned to the bottom.
	local player = Players.LocalPlayer
	local footer = Theme.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Parent = sidebar,
	})
	Theme.new("ImageLabel", {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.fromOffset(28, 28),
		BackgroundColor3 = Theme.control,
		Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=150&h=150`,
		corner = 14,
		Parent = footer,
	})
	footerLabels[1] = Theme.new("TextLabel", {
		Position = UDim2.fromOffset(50, 7),
		Size = UDim2.fromOffset(SIDEBAR - 58, 16),
		Text = player.DisplayName,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = footer,
	})
	local profile = Theme.new("TextLabel", {
		Position = UDim2.fromOffset(50, 22),
		Size = UDim2.fromOffset(SIDEBAR - 58, 15),
		TextSize = 13,
		TextColor3 = Theme.faint,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = footer,
	})
	footerLabels[2] = profile
	local function showProfile()
		profile.Text = Profiles.active or "No profile loaded"
	end
	showProfile()
	Profiles.Changed:Connect(showProfile)
end

local function buildGrip()
	grip = Theme.new("TextButton", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(22, 22),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = root,
	})
	for i = 1, 2 do
		Theme.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(16 - i * 2, 16 - i * 2),
			Size = UDim2.fromOffset(14 - i * 4, 1.5),
			Rotation = -45,
			BackgroundColor3 = Theme.faint,
			Parent = grip,
		})
	end
	local fromSize, corner = nil, nil
	Layer.drag(grip, {
		begin = function()
			fromSize = size
			corner = Layer.positionOf(root)
		end,
		move = function(delta)
			placed = true
			wanted = clampSize(fromSize + delta / Layer.scale)
			size = wanted
			root.Position = UDim2.fromOffset(
				corner.X + size.X * Layer.scale / 2,
				corner.Y + size.Y * Layer.scale / 2
			)
			applySize(false)
		end,
	})
end

-- Round button for touch screens, shown while the menu is hidden. Tap opens, drag moves.
local function buildFloatingButton()
	local floating = Layer.touchOnly()
	local button = Theme.new("TextButton", {
		Name = "MenuButton",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 40, 0.4, 0),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = Theme.window,
		Visible = floating,
		corner = 23,
		stroke = Theme.hover,
		Parent = Layer.menu,
	})
	local icon = Icons.new("menu", 20, Theme.accent, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = button,
	})
	Theme.AccentChanged:Connect(function()
		Icons.tint(icon, Theme.accent, 0)
	end)
	Window.Toggled:Connect(function(open)
		button.Visible = not open and floating
	end)
	local from = nil
	Layer.drag(button, {
		begin = function()
			from = Layer.positionOf(button) + button.AbsoluteSize / 2
		end,
		move = function(delta)
			local bounds = viewport()
			button.Position = UDim2.fromOffset(
				math.clamp(from.X + delta.X, 28, bounds.X - 28),
				math.clamp(from.Y + delta.Y, 28, bounds.Y - 28)
			)
		end,
		finish = function(moved)
			if not moved then
				Window.setOpen(true)
			end
		end,
	})
end

function Window.start()
	root = Theme.new("Frame", {
		Name = "Window",
		Active = true,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = Theme.window,
		ClipsDescendants = true,
		Visible = false,
		surface = 1,
		corner = 10,
		stroke = Theme.border,
		Parent = Layer.menu,
	})
	scale = Theme.new("UIScale", { Scale = 0, Parent = root })
	-- An invisible Modal button frees the cursor in first person while the menu is open.
	Theme.new("TextButton", { Modal = true, BackgroundTransparency = 1, Size = UDim2.new(), Parent = root })
	Theme.new("Frame", {
		Position = UDim2.fromOffset(0, TOPBAR),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.border,
		Parent = root,
	})
	divider = Theme.new("Frame", {
		Size = UDim2.new(0, 1, 1, -TOPBAR),
		BackgroundColor3 = Theme.border,
		Parent = root,
	})
	content = Theme.new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Parent = root })
	resultsPage = { frame = scroller() }
	buildTopbar()
	buildSidebar()
	buildGrip()
	buildFloatingButton()

	Theme.AccentChanged:Connect(function()
		local category = currentPage and currentPage.category
		if category then
			Icons.tint(navButtons[category.id].icon, Theme.accent, 0)
		end
	end)
	Layer.menu:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if isOpen then
			applySize(false)
			keepOnScreen()
		end
	end)
	Keybinds.MenuPressed:Connect(function()
		Window.setOpen(not isOpen)
	end)
	relayout()
	Window.select(Registry.categories[1].id)
end

return Window
