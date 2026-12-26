--!strict
-- A ground order is a completed tap. The native camera and movement
-- controllers still receive every event. A second touch cancels both.
local FieldTap = {}
local MOUSE = Enum.UserInputType.MouseButton1
local TOUCH = Enum.UserInputType.Touch
local MOVE = Enum.UserInputType.MouseMovement
local MAX_SLOP, MAX_SECONDS = 12, 0.6

function FieldTap.bind(input: UserInputService, begin: (Vector2) -> (() -> ())?): () -> ()
	local down: { [any]: boolean } = {}
	local connections: { RBXScriptConnection } = {}
	local origin, started, owner = Vector2.zero, 0, nil :: any
	local release: (() -> ())? = nil
	local function reset()
		table.clear(down)
		owner, release = nil, nil
	end
	local function position(event: InputObject): Vector2
		return Vector2.new(event.Position.X, event.Position.Y)
	end
	local function key(event: InputObject): any
		if event.UserInputType == MOUSE then return MOUSE end
		if event.UserInputType == TOUCH then return event end
		return nil
	end
	table.insert(connections, input.InputBegan:Connect(function(event, processed)
		local pointer = key(event)
		if not pointer then return end
		local alone = next(down) == nil
		down[pointer] = true
		release = nil
		if not alone or processed then return end
		origin, started, owner = position(event), os.clock(), pointer
		release = begin(origin)
	end))
	table.insert(connections, input.InputChanged:Connect(function(event)
		if not release then return end
		if key(event) == owner or (owner == MOUSE and event.UserInputType == MOVE) then
			if (position(event) - origin).Magnitude > MAX_SLOP then release = nil end
		end
	end))
	table.insert(connections, input.InputEnded:Connect(function(event, processed)
		local pointer = key(event)
		if not pointer or not down[pointer] then return end
		down[pointer] = nil
		if pointer ~= owner then return end
		local commit = release
		owner, release = nil, nil
		if not processed and commit and event.UserInputState == Enum.UserInputState.End
			and not next(down) and os.clock() - started <= MAX_SECONDS
			and (position(event) - origin).Magnitude <= MAX_SLOP then commit() end
	end))
	table.insert(connections, input.WindowFocusReleased:Connect(reset))
	return function()
		reset()
		for _, link in connections do link:Disconnect() end
		table.clear(connections)
	end
end

return FieldTap
