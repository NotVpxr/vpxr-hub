--!nonstrict
local Core = script.Parent.Parent.Core
local Keybinds = require(Core.Keybinds)
local Registry = require(Core.Registry)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudKeybinds",
	order = 4,
	name = "Keybinds",
	tip = "Every feature you've bound to a key. Brighter means it's on.",
	size = Vector2.new(190, 52),
	position = Vector2.new(0.01, 0.6),
	build = function(maid, body, resize)
		HudElement.title(body, "Keybinds")
		local rows = {}
		local function update()
			local list = Keybinds.list()
			if #list == 0 then
				list = { { name = "None set", key = "", on = false } }
			end
			for index = 1, math.max(#list, #rows) do
				local row = rows[index]
				if not row then
					local position = UDim2.fromOffset(12, 8 + index * 18)
					local size = UDim2.new(1, -24, 0, 18)
					row = {
						name = HudElement.text(body, { Position = position, Size = size - UDim2.fromOffset(56, 0) }),
						key = HudElement.text(body, { Position = position, Size = size, TextXAlignment = Enum.TextXAlignment.Right }),
					}
					rows[index] = row
				end
				local entry = list[index]
				row.name.Text = if entry then entry.name else ""
				row.key.Text = if entry then entry.key else ""
				local on = entry and entry.on
				row.name.TextColor3 = if on then Theme.text else Theme.faint
				row.key.TextColor3 = if on then Theme.accent else Theme.faint
			end
			resize(190, 34 + #list * 18)
		end
		-- Deferred so the keybind table has been rebuilt before we read it.
		local queued = false
		update()
		maid:Add(Registry.Changed:Connect(function(_, _, item)
			if (item.kind == "keybind" or item.kind == "toggle") and not queued then
				queued = true
				task.defer(function()
					queued = false
					if body.Parent then
						update()
					end
				end)
			end
		end))
	end,
}
