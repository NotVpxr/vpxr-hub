--!nonstrict
local Core = script.Parent.Parent.Core
local Profiles = require(Core.Profiles)
local Registry = require(Core.Registry)

local get, set = Registry.get, Registry.set

Profiles.Changed:Connect(function()
	local selected = get("profileSelected")
	if not table.find(Profiles.names, selected) then
		set("profileSelected", Profiles.active or Profiles.names[1] or "")
	end
end)

local function needSelection(action)
	return function()
		local name = get("profileSelected")
		if name == "" then
			Registry.Notice:Fire("No profile selected", "Save one first, or pick one from the list")
			return
		end
		action(name)
	end
end

return {
	id = "profiles",
	name = "Profiles",
	icon = "profiles",
	order = 8,
	sections = {
		{
			name = "New profile",
			items = {
				{ id = "profileName", kind = "text", name = "Name", default = "", placeholder = "e.g. Ranked", save = false, tip = "Letters, numbers, spaces, - and _. Up to 24 characters." },
				{ id = "profileSaveNew", kind = "button", name = "Save as new profile", tip = "Saves every current setting, keybind and HUD position under this name.", run = function()
					local name = get("profileName")
					Profiles.save(name)
					if table.find(Profiles.names, name) then
						set("profileSelected", name)
						set("profileName", "")
					end
				end },
			},
		},
		{
			name = "Saved profiles",
			items = {
				{ id = "profileSelected", kind = "dropdown", name = "Profile", default = "", save = false, dynamic = function()
					return Profiles.names
				end, emptyText = "You have no saved profiles yet", tip = "The last profile you saved or loaded is applied automatically when you join." },
				{ id = "profileLoad", kind = "button", name = "Load configuration", tip = "Replaces your current settings with this profile.", run = needSelection(Profiles.load) },
				{ id = "profileOverwrite", kind = "button", name = "Save configuration", confirm = true, tip = "Overwrites this profile with your current settings.", run = needSelection(Profiles.save) },
				{ id = "profileDelete", kind = "button", name = "Delete configuration", confirm = true, tip = "Permanently removes this profile.", run = needSelection(Profiles.delete) },
			},
		},
	},
}
