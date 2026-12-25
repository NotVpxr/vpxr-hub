--!strict
-- Small synchronous signal. Handlers run in their own thread, so one error can't stop the rest.
local Signal = {}
Signal.__index = Signal

export type Connection = { Disconnect: (any) -> () }

function Signal.new()
	return setmetatable({ _handlers = {} :: { [any]: (...any) -> () } }, Signal)
end

function Signal.Connect(self: any, fn: (...any) -> ()): Connection
	local connection = {}
	self._handlers[connection] = fn
	function connection.Disconnect()
		self._handlers[connection] = nil
	end
	return connection
end

function Signal.Fire(self: any, ...: any)
	for _, fn in table.clone(self._handlers) do
		task.spawn(fn, ...)
	end
end

return Signal
