--!nonstrict
local Core = script.Parent.Parent.Core
local Registry = require(Core.Registry)

local get = Registry.get

return {
	id = "settings",
	name = "Settings",
	icon = "settings",
	order = 9,
	sections = {
		{
			name = "Appearance",
			items = {
				{ id = "accent", kind = "color", name = "Accent color", default = Color3.fromRGB(94, 214, 160), tip = "Used for active controls and highlights." },
				{ id = "menuTransparency", kind = "slider", name = "Menu transparency", min = 0, max = 80, default = 0, suffix = "%", tip = "See the game through the menu." },
				{ id = "uiScale", kind = "slider", name = "UI scale", min = 60, max = 150, step = 5, default = 100, suffix = "%", tip = "Size of the menu, popups and notifications." },
				{ id = "animationSpeed", kind = "slider", name = "Animation speed", min = 0, max = 3, step = 0.1, default = 1, suffix = "x", tip = "0 turns menu animation off." },
			},
		},
		{
			name = "Input",
			items = {
				{ id = "menuKey", kind = "keybind", name = "Menu key", default = "RightShift", tip = "Opens and closes this menu." },
			},
		},
		{
			name = "Notifications",
			items = {
				{ id = "notifications", kind = "toggle", option = true, name = "Feature notifications", default = true, tip = "Shows a message when a feature turns on or off." },
				{ id = "notificationSounds", kind = "toggle", option = true, name = "Notification sounds", default = true, tip = "Plays a soft tick with each message." },
				{ id = "notificationVolume", kind = "slider", name = "Volume", min = 0, max = 100, step = 5, default = 40, suffix = "%", tip = "Notification volume." },
			},
		},
		{
			name = "Reset",
			items = {
				{ id = "disableAll", kind = "button", name = "Disable all features", tip = "Turns off every gameplay feature. Your settings stay as they are.", run = function()
					local count = #Registry.active()
					Registry.disableAll()
					Registry.Notice:Fire("All features off", if count == 1 then "1 feature disabled" else count .. " features disabled")
				end },
				{ id = "resetDefaults", kind = "button", confirm = true, name = "Reset to defaults", tip = "Restores every setting. Saved profiles are not deleted.", run = function()
					Registry.reset()
					Registry.Notice:Fire("Defaults restored", "Saved profiles were not changed")
				end },
			},
		},
	},
	-- Apply appearance settings now and whenever they change.
	apply = function(Theme, Window)
		Registry.observe("accent", function()
			Theme.setAccent(get("accent"))
		end)
		Registry.observe("menuTransparency", function()
			Theme.setTransparency(get("menuTransparency") / 100)
		end)
		Registry.observe("uiScale", function()
			Window.setScale(get("uiScale") / 100)
		end)
		Registry.observe("animationSpeed", function()
			Theme.speed = get("animationSpeed")
		end)
	end,
}
