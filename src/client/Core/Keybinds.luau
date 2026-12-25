--!nonstrict
-- One input listener for every bound key, plus "press a key" capture for the menu.
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Signal = require(ReplicatedStorage:WaitForChild("VpxrHubShared").Signal)
local Registry = require(script.Parent.Registry)

local Keybinds = {}
Keybinds.MenuPressed = Signal.new()

local capture = nil
local byKey = {} -- KeyCode name > { toggle ids }

-- Friendly text for a key name.
local SHORT = {
	RightShift = "RShift", LeftShift = "LShift", RightControl = "RCtrl", LeftControl = "LCtrl",
	RightAlt = "RAlt", LeftAlt = "LAlt", Return = "Enter", Backquote = "`", CapsLock = "Caps",
	One = "1", Two = "2", Three = "3", Four = "4", Five = "5",
	Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0",
}
function Keybinds.label(name)
	return SHORT[name] or name
end

local function rebuild()
	byKey = {}
	for id, item in Registry.items do
		if item.kind == "keybind" and id:sub(1, 4) == "key_" then
			local key = Registry.get(id)
			if key ~= "None" then
				byKey[key] = byKey[key] or {}
				table.insert(byKey[key], id:sub(5))
			end
		end
	end
end

-- Bound toggles as { { name, key, on } }, for the keybind list.
function Keybinds.list()
	local list = {}
	for key, ids in byKey do
		for _, id in ids do
			table.insert(list, { name = Registry.items[id].name, key = Keybinds.label(key), on = Registry.get(id) })
		end
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list
end

-- Calls done(name) with the next key pressed. Escape cancels (nil), Backspace clears ("None").
function Keybinds.capture(done)
	if capture then
		capture(nil)
	end
	capture = done
end

function Keybinds.start()
	rebuild()
	Registry.Changed:Connect(function(_, _, item)
		if item.kind == "keybind" then
			rebuild()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.Keyboard and not input.UserInputType.Name:find("Gamepad") then
			return
		end
		local name = input.KeyCode.Name
		if capture then
			if name == "Unknown" then
				return
			end
			local done = capture
			capture = nil
			if name == "Escape" then
				done(nil)
			elseif name == "Backspace" then
				done("None")
			else
				done(name)
			end
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		if name == Registry.get("menuKey") then
			Keybinds.MenuPressed:Fire()
			return
		end
		if processed or not byKey[name] then
			return
		end
		for _, id in byKey[name] do
			Registry.toggle(id)
		end
	end)
end

return Keybinds
