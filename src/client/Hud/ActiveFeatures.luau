--!nonstrict
local Registry = require(script.Parent.Parent.Core.Registry)
local HudElement = require(script.Parent.Parent.UI.HudElement)
local Theme = require(script.Parent.Parent.UI.Theme)

return {
	id = "hudActive",
	order = 2,
	name = "Active features",
	tip = "Lists every gameplay feature that is on.",
	size = Vector2.new(180, 50),
	position = Vector2.new(0.99, 0.12),
	build = function(maid, body, resize)
		HudElement.title(body, "Active features")
		local rows = {}
		local function update()
			local active = Registry.active()
			for index = 1, math.max(#active, #rows, 1) do
				local row = rows[index]
				if not row then
					row = HudElement.text(body, {
						Position = UDim2.fromOffset(12, 8 + index * 18),
						Size = UDim2.new(1, -24, 0, 18),
						TextColor3 = Theme.muted,
					})
					rows[index] = row
				end
				local item = active[index]
				row.Visible = item ~= nil or (index == 1 and #active == 0)
				row.Text = if item then item.name else "Nothing enabled"
			end
			resize(180, 34 + math.max(#active, 1) * 18)
		end
		update()
		maid:Add(Registry.Changed:Connect(function(_, _, item)
			if item.kind == "toggle" then
				update()
			end
		end))
	end,
}
