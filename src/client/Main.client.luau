--!nonstrict
-- Entry point: load features, start the core systems, build the menu, restore the last profile.
if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Client = script.Parent
local Core, UI, Features = Client.Core, Client.UI, Client.Features

local Registry = require(Core.Registry)
local Sounds = require(Core.Sounds)
local Layer = require(UI.Layer)
local Notifications = require(UI.Notifications)
local Theme = require(UI.Theme)
local Window = require(UI.Window)

-- Every ModuleScript in Features is a menu category.
for _, module in Features:GetChildren() do
	if module:IsA("ModuleScript") then
		Registry.register(require(module))
	end
end

local function chime()
	if Registry.get("notificationSounds") then
		Sounds.play("Tick", Registry.get("notificationVolume") / 100)
	end
end

Registry.Notice:Connect(function(title, body)
	Notifications.push(title, body, "info")
	chime()
end)

require(Core.Entities).start()
require(Core.Controls).start()
require(Core.Hits).start()
require(Core.Character).start()
Registry.start()
require(Core.Keybinds).start()
require(Core.WeaponController).start()
Window.start()
Registry.items.accent.category.apply(Theme, Window)

Registry.Changed:Connect(function(_, value, item)
	if item.kind == "toggle" and not item.option and not Registry.isQuiet() and Registry.get("notifications") then
		local name = if item.category.id == "hud" then item.section.name else item.name
		Notifications.push(name, if value then "Enabled" else "Disabled", if value then "on" else "off")
		chime()
	end
end)

require(Core.Profiles).start()
-- On a phone the menu would cover the whole screen, so start with just the round button.
if not Layer.touchOnly() then
	Window.setOpen(true)
end
