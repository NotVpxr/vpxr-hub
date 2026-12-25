--!nonstrict
-- Collects everything a feature creates so it can all be undone with one Clean().
local Maid = {}
Maid.__index = Maid

export type Maid = typeof(setmetatable({} :: { _tasks: { any }, _dead: boolean }, Maid))

function Maid.new(): Maid
	return setmetatable({ _tasks = {}, _dead = false }, Maid)
end

local function dispose(value: any)
	local kind, item = typeof(value) :: string, value :: any
	if kind == "function" then
		item()
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "thread" then
		if coroutine.status(item) ~= "dead" then
			pcall(task.cancel, item)
		end
	elseif kind == "table" then
		if type(item.Disconnect) == "function" then
			item:Disconnect()
		elseif type(item.Clean) == "function" then
			item:Clean()
		elseif type(item.Destroy) == "function" then
			item:Destroy()
		end
	end
end

-- Accepts functions, connections, instances, threads and tables with Disconnect/Clean/Destroy.
function Maid.Add<T>(self: Maid, item: T): T
	if self._dead then
		dispose(item)
	else
		table.insert(self._tasks, item)
	end
	return item
end

function Maid.Clean(self: Maid)
	self._dead = true
	local tasks = self._tasks
	self._tasks = {}
	for i = #tasks, 1, -1 do
		local ok, err = pcall(dispose, tasks[i])
		if not ok then
			warn("[VpxrHub] cleanup error: " .. tostring(err))
		end
	end
end

return Maid
