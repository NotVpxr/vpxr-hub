--!nonstrict
-- Builds the HUD category from every module in the Hud folder. Drop a new module in there and
-- it gets its toggle, scale and background controls automatically.
local HudElement = require(script.Parent.Parent.UI.HudElement)

local definitions = {}
for _, module in script.Parent.Parent.Hud:GetChildren() do
	if module:IsA("ModuleScript") then
		table.insert(definitions, require(module))
	end
end
table.sort(definitions, function(a, b)
	return a.order < b.order
end)

local sections = {}
for _, definition in definitions do
	local id = definition.id
	local items = {
		{ id = id, kind = "toggle", name = "Show", keyName = definition.name, tip = definition.tip .. " Drag it while the menu is open.", default = definition.default, start = function(maid)
			HudElement.mount(definition, maid)
		end },
		{ id = id .. "Scale", kind = "slider", name = "Scale", min = 60, max = 180, step = 5, default = 100, suffix = "%", tip = "Size of this element." },
		{ id = id .. "Background", kind = "slider", name = "Background", min = 0, max = 100, step = 5, default = 85, suffix = "%", tip = "Opacity of the panel behind this element." },
	}
	for _, extra in definition.items or {} do
		table.insert(items, extra)
	end
	-- Position is saved with the profile but has no control of its own.
	table.insert(sections, { name = definition.name, items = items, hiddenItems = {
		{ id = id .. "Position", kind = "text", name = definition.name, default = "", hidden = true },
	} })
end

return { id = "hud", name = "HUD", icon = "hud", order = 7, sections = sections }
