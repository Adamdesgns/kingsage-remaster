--!strict
-- Execute the real planner with UI/input/task doubles. These tests exercise
-- callbacks and route editing; they are not Roblox rendering or phone proof.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local function signal(): any
	local event = { listeners = {} }
	function event:Connect(callback)
		local connection = { Connected = true }
		function connection:Disconnect() self.Connected = false end
		table.insert(self.listeners, { connection = connection, callback = callback })
		return connection
	end
	function event:Fire(...)
		for _, listener in table.clone(self.listeners) do
			if listener.connection.Connected then listener.callback(...) end
		end
	end
	return event
end

local function instance(class: string): any
	local props = { ClassName = class, Name = class, children = {}, signals = {},
		Activated = signal(), InputBegan = signal(), InputChanged = signal(), InputEnded = signal(),
		AbsoluteSize = roblox.Vector2.new(280, 286), AbsolutePosition = roblox.Vector2.new(0, 0),
		CanvasPosition = roblox.Vector2.new(0, 0), ScrollingEnabled = true }
	local object = {}
	function props:GetChildren() return table.clone(self.children) end
	function props:GetDescendants()
		local all = {}
		for _, child in self.children do
			table.insert(all, child)
			for _, nested in child:GetDescendants() do table.insert(all, nested) end
		end
		return all
	end
	function props:FindFirstChild(name)
		for _, child in self.children do if child.Name == name then return child end end
		return nil
	end
	function props:IsA(name) return self.ClassName == name or name == "GuiObject" end
	function props:GetPropertyChangedSignal(name)
		if not self.signals[name] then self.signals[name] = signal() end
		return self.signals[name]
	end
	function props:Destroy()
		for _, child in self:GetChildren() do child:Destroy() end
		self.Parent = nil
	end
	return setmetatable(object, {
		__index = props,
		__newindex = function(_, key, value)
			if key == "Parent" then
				if props.Parent then
					local index = table.find(props.Parent.children, object)
					if index then table.remove(props.Parent.children, index) end
				end
				if value then table.insert(value.children, object) end
			end
			props[key] = value
		end,
	})
end

local enum = setmetatable({}, { __index = function(self, key)
	local values = setmetatable({}, { __index = function(_, item) return item end })
	rawset(self, key, values)
	return values
end })
local scheduled = {}
local fakeTask = {}
function fakeTask.spawn(callback) table.insert(scheduled, coroutine.create(callback)) end
function fakeTask.defer(callback) fakeTask.spawn(callback) end
function fakeTask.wait() coroutine.yield() end
function fakeTask.delay(_, callback) fakeTask.spawn(callback) end
local function stepTasks()
	local pending = scheduled
	scheduled = {}
	for _, thread in pending do
		local ok, problem = coroutine.resume(thread)
		assert(ok, tostring(problem))
		if coroutine.status(thread) ~= "dead" then table.insert(scheduled, thread) end
	end
end
local function drainTasks()
	for _ = 1, 100 do if #scheduled == 0 then return end; stepTasks() end
	error("planner left an unbounded task")
end

local Config = luau.load(fs.readFile("roblox/src/shared/PracticeSiegeConfig.luau"))()
local inputService = { WindowFocusReleased = signal(), InputChanged = signal(), InputEnded = signal() }
local shared = { WaitForChild = function(_, name) return name end }
local storage = { WaitForChild = function() return shared end }
local art, elin = instance("ModuleScript"), instance("ModuleScript")
local omitArt = false
local arthur, brokenArthur = instance("ModuleScript"), false
function shared:FindFirstChild(name)
	if name == "ArthurVision" and not omitArt then return arthur end
	if name == "RingFortVision" and not omitArt then return art end
	if name == "ElinVision" and not omitArt then return elin end
end
local vision = luau.load(fs.readFile("roblox/src/client/RingFortVision.luau"), { environment = {
	Instance = { new = instance }, Enum = enum, UDim2 = roblox.UDim2, Color3 = roblox.Color3,
	Vector3 = roblox.Vector3, CFrame = roblox.CFrame,
	game = { GetService = function(_, name)
		assert(name == "TweenService")
		return { Create = function() return { Play = function() end } end }
	end },
	TweenInfo = { new = function() return {} end },
} })()
local defenses = luau.load(fs.readFile("roblox/src/client/ElinVision.luau"), { environment = {
	Instance = { new = instance }, Enum = enum, UDim2 = roblox.UDim2, Color3 = roblox.Color3,
	Vector3 = roblox.Vector3, CFrame = roblox.CFrame,
} })()
local trialModule = luau.load(fs.readFile("roblox/src/client/MerlinTrial.luau"), { environment = {
	game = { GetService = function() return storage end },
	require = function(name) assert(name == "PracticeSiegeConfig"); return Config end,
} })()
local planner = luau.load(fs.readFile("roblox/src/client/PracticeSiege.luau"), { environment = {
	game = { GetService = function(_, name)
		if name == "ReplicatedStorage" then return storage end
		if name == "UserInputService" then return inputService end
		error("unexpected planner service: " .. name)
	end },
	script = { Parent = shared },
	require = function(name)
		if name == arthur then return { mount = function(holder, page, width, shown)
			holder.page, holder.shown = page.bolt, shown
			assert(width >= 212)
			if brokenArthur then
				instance("Frame").Parent = holder
				error("Interrupted sculpture")
			end
			return true
		end } end
		if name == art then return vision end
		if name == elin then return defenses end
		if name == "PracticeReview" then return require("../src/client/PracticeReview") end
		if name == "KestrelRun" then return require("../src/client/KestrelRun") end
		if name == "DefenseDrill" then return require("../src/client/DefenseDrill") end
		if name == "MerlinTrial" then return trialModule end
		if name == "MerlinEffigy" then return { mount = function() end } end
		assert(name == "PracticeSiegeConfig"); return Config
	end,
	Instance = { new = instance }, Enum = enum, UDim = roblox.UDim, UDim2 = roblox.UDim2,
	Vector2 = roblox.Vector2, Color3 = roblox.Color3, task = fakeTask,
} })()

local scenarios = 0
local function pass(name) scenarios += 1; print("PASS  " .. name) end
local function find(root, name)
	for _, child in root:GetDescendants() do if child.Name == name then return child end end
	error("missing live control: " .. name)
end
local function text(root, fragment)
	for _, child in root:GetDescendants() do
		if typeof(child.Text) == "string" and string.find(child.Text, fragment, 1, true) then return child end
	end
	return nil
end
local function fingerprint(value) return serde.encode("json", value) end
local function newController()
	local sent, callbacks, refreshes = {}, {}, {}
	local controller = planner.new(function(request, callback)
		table.insert(sent, request); table.insert(callbacks, callback)
	end, function() table.insert(refreshes, true) end)
	return controller, sent, callbacks, refreshes
end
local function build(controller, width, board, returnToElin)
	local root = instance("ScrollingFrame")
	root.Parent = instance("Frame")
	root.AbsoluteSize = roblox.Vector2.new(width, 700)
	controller:build(root, function() controller:hide() end, board, returnToElin)
	return root
end
-- Slow regression sweep, run once per full offline verification. For each
-- tap plan, also draw with sparse input, dense input and a shaky finger.
if require("@lune/process").args[1] == "--touch" then
	local seed = 7051
	local function randomBelow(n: number): number
		seed = seed * 16807 % 2147483647
		return seed % n
	end
	local samples = {}
	for _, width in { 268, 292, 328, 432, 224, 256, 296 } do
		local controller = newController()
		for case = 1, 60 do
			local id = if case % 2 == 0 then "riders" else "archers"
			local squad = assert(Config.squad(id))
			local tower = assert(Config.objective(squad.defaultObjective)).position
			local path = { squad.start, tower, Config.GATE, { x = tower.x, y = 48 + 2 * randomBelow(10) }, Config.KEEP }
			local x, y = randomBelow(240) + 12, randomBelow(610) - 45
			local function pixel(u, v)
				return roblox.Vector2.new(math.round(x + u * width / 100), math.round(y + (1 - v / 100) * width))
			end
			local sparse, dense, shaky = {}, {}, {}
			local jitter = case % 5
			for i, p in path do
				local raw = pixel(p.x, p.y)
				table.insert(sparse, raw)
				if i > 1 then
					local q = path[i - 1]
					for j = 1, 11 do
						local value = pixel(q.x + (p.x - q.x) * j / 12, q.y + (p.y - q.y) * j / 12)
						table.insert(dense, value)
						local dy = if i == 3 then randomBelow(jitter * 2 + 1) - jitter else 0
						table.insert(shaky, value + roblox.Vector2.new(0, dy))
					end
				end
				table.insert(dense, raw)
				table.insert(shaky, raw)
			end
			local function trace(points, taps, other)
				controller:reset()
				local root = build(controller, width + 12)
				find(root, squad.label).Activated:Fire()
				local split = width == 224 or width == 256 or width == 296
				local board = if split then instance("Frame") else nil
				root = build(controller, width + 12, board)
				local canvas = find(board or root, "RouteCanvas")
				canvas.AbsoluteSize = roblox.Vector2.new(width, width)
				canvas.AbsolutePosition = roblox.Vector2.new(x, y)
				drainTasks()
				if taps then
					find(root, "ToggleWaypoints").Activated:Fire()
					find(root, "ClearRoute").Activated:Fire()
				end
				local finger = { UserInputType = enum.UserInputType.Touch }
				local noise = { UserInputType = enum.UserInputType.Touch, Position = canvas.AbsolutePosition + roblox.Vector2.new(10, 10) }
				for index, point in points do
					finger.Position = point
					if taps then
						if index ~= 1 and index ~= #points then
							canvas.InputBegan:Fire(finger)
							inputService.InputEnded:Fire(finger)
						end
					elseif index == 1 then
						canvas.InputBegan:Fire(finger)
						assert(controller:isDrawing())
					else
						inputService.InputChanged:Fire(finger)
						if other and index == 2 then
							canvas.InputBegan:Fire(noise)
							inputService.InputChanged:Fire(noise)
							find(root, "ClearRoute").Activated:Fire()
							find(root, "Vanguard").Activated:Fire()
							inputService.InputEnded:Fire(noise)
							assert(controller:isDrawing())
						end
					end
				end
				if not taps then inputService.InputEnded:Fire(finger) end
				assert(not controller:isDrawing() and root.ScrollingEnabled and controller.selectedSquad == id)
				for _, event in inputService do table.clear(event.listeners) end
				local request = controller:_request()
				request.kind = nil
				return request
			end
			local reference = trace(sparse, true, false)
			local simple = trace(sparse, false, true)
			local full = trace(dense, false, false)
			local noisy = trace(shaky, false, false)
			assert(fingerprint(trace(shaky, false, true)) == fingerprint(noisy), "Second finger edited the stroke")
			table.insert(samples, {width = width, squad = id, jitter = jitter, reference = reference,
				sparse = simple, dense = full, noisy = noisy})
		end
		controller:hide()
	end
	print(serde.encode("json", samples))
	return
end

local function dimension(object, axis, fallback)
	if not object.Size then return fallback end
	local part = object.Size[axis]
	local parent = if object.Parent then dimension(object.Parent, axis, fallback) else fallback
	return part.Scale * parent + part.Offset
end

for _, width in { 320, 390 } do
	local controller = newController()
	local root = build(controller, width)
	local count = 0
	for _, child in root:GetDescendants() do
		if child.ClassName == "TextButton" then
			assert(dimension(child, "X", width) >= 44, child.Name .. " narrow at " .. width)
			assert(dimension(child, "Y", 700) >= 44, child.Name .. " short at " .. width)
			count += 1
		end
	end
	assert(count >= 9, "planner controls disappeared")
	assert(find(root, "RouteCanvas").ClipsDescendants)
	assert(find(root, "PracticeStatus").TextWrapped)
	controller:hide()
end
drainTasks()
pass("320/390 planner callbacks build with all action targets at least 44px")

do
	local c, sent = newController()
	local root = build(c, 320)
	assert(text(root, "You attack") and text(root, "Only the open gate") and not text(root, "Guard the gate."))
	assert(find(root, "AssignedTarget").Parent.Name == "gate")
	for _, child in root:GetDescendants() do
		if child.ClassName == "TextButton" and child.Text == "Archers" then child.Activated:Fire() end
	end
	root = build(c, 320)
	assert(find(root, "AssignedTarget").Parent.Name == "westTower")
	find(root, "ObjectiveButton").Activated:Fire()
	root = build(c, 320)
	assert(find(root, "AssignedTarget").Parent.Name == "eastTower")
	local backup = fingerprint(c:_request())
	local canvas = find(root, "RouteCanvas")
	local touch = { UserInputType = enum.UserInputType.Touch, Position = roblox.Vector2.new(40, 273) }
	canvas.InputBegan:Fire(touch)
	assert(c:isDrawing())
	touch.Position = roblox.Vector2.new(205, 183)
	inputService.InputChanged:Fire(touch)
	c:cancelDrawing()
	assert(not c:isDrawing() and root.ScrollingEnabled and fingerprint(c:_request()) == backup)
	local board = instance("Frame")
	board.AbsoluteSize = roblox.Vector2.new(256, 256)
	c:build(root, function() c:hide() end, board)
	assert(find(board, "RouteCanvas").Parent == board and find(board, "AssignedTarget").Parent.Name == "eastTower")
	inputService.InputEnded:Fire(touch)
	assert(not c:isDrawing() and fingerprint(c:_request()) == backup and #sent == 0)
	c:hide()
	drainTasks()
end
pass("assigned target follows squad and objective, rotation cancels an unfinished drag without changing the plan")

do
	local c, sent = newController()
	local root = build(c, 320)
	local block = find(root, "barricade")
	local caption = find(root, "BarricadeState")
	assert(caption.Parent == block and caption.Text == "BLOCK" and caption.Size.X.Offset >= 52)
	assert(caption.TextColor3.R > 0.9 and caption.BackgroundColor3.R < 0.25)
	local bounds = Config.BARRICADE
	for _, width in { 224, 256, 292, 328 } do
		for _, axis in { "X", "Y" } do
			local key = string.lower(axis)
			local edge = if axis == "X" then bounds.minimum.x else 100 - bounds.maximum.y
			local span = bounds.maximum[key] - bounds.minimum[key]
			local pixels = block.Size[axis].Scale * width + block.Size[axis].Offset
			local first = block.Position[axis].Scale * width + block.Position[axis].Offset - pixels * block.AnchorPoint[axis]
			assert(math.abs(first - edge * width / 100) < 0.01, "wrong barricade edge")
			assert(math.abs(pixels - span * width / 100) < 0.01, "incorrect obstacle size")
		end
	end
	local initial = block.BackgroundColor3
	c.result = { phaseEvents = {
		{ feature = "barricade", code = "objectiveHeld" },
		{ feature = "barricade", code = "objectiveWon" },
	} }
	for _, step in { 1, 2, 1, 0 } do
		c.revealedEvents = step
		c:_drawRoutes()
		assert(caption.Text == (if step == 2 then "CLEAR" else "BLOCK"))
		assert((block.BackgroundColor3 == initial) == (step ~= 2))
	end
	assert(#sent == 0)
	c:hide()
	drainTasks()
end
pass("the barricade uses the exact resolver bounds and clears and returns on replay")

do
	local controller = newController()
	local root = build(controller, 390)
	drainTasks()
	local canvas = find(root, "RouteCanvas")
	assert(canvas.ClassName == "CanvasGroup" and canvas.ClipsDescendants,
		"rotated routes need a composited board so scrolling clips them")
	local segments = {}
	for _, child in find(root, "Routes"):GetChildren() do
		if child.Name == "RouteSegment" then table.insert(segments, child) end
	end
	local expected, diagonal = 0, false
	for _, squad in Config.SQUADS do
		local route = controller.routes[squad.id]
		for index = 2, #route do
			expected += 1
			local segment = assert(segments[expected], "a route segment disappeared")
			local first = roblox.Vector2.new(route[index - 1].x / 100 * canvas.AbsoluteSize.X,
				(1 - route[index - 1].y / 100) * canvas.AbsoluteSize.Y)
			local last = roblox.Vector2.new(route[index].x / 100 * canvas.AbsoluteSize.X,
				(1 - route[index].y / 100) * canvas.AbsoluteSize.Y)
			local delta = last - first
			-- UDim pixel offsets store whole pixels, so allow only that rounding.
			assert(math.abs(segment.Size.X.Offset - delta.Magnitude) <= 1, "clipping fix changed the drawn route length")
			assert(math.abs(segment.Position.X.Offset - (first.X + last.X) / 2) <= 1
				and math.abs(segment.Position.Y.Offset - (first.Y + last.Y) / 2) <= 1, "clipping fix moved the drawn route")
			assert(math.abs(segment.Rotation - math.deg(math.atan2(delta.Y, delta.X))) < 0.001, "clipping fix changed the route direction")
			diagonal = diagonal or (math.abs(delta.X) > 0 and math.abs(delta.Y) > 0)
		end
	end
	assert(#segments == expected and diagonal, "the clipped board must retain all exact straight route segments")
	local function renderedNames(parent)
		local layout, children = nil, {}
		for _, child in parent:GetChildren() do
			if child.ClassName == "UIListLayout" then layout = child end
			if child.ClassName == "TextButton" then table.insert(children, child) end
		end
		assert(layout, "horizontal row has no layout")
		table.sort(children, function(left, right)
			if layout.SortOrder == enum.SortOrder.LayoutOrder and (left.LayoutOrder or 0) ~= (right.LayoutOrder or 0) then
				return (left.LayoutOrder or 0) < (right.LayoutOrder or 0)
			end
			return left.Name < right.Name
		end)
		local names = {}; for _, child in children do table.insert(names, child.Name) end
		return table.concat(names, ",")
	end
	assert(renderedNames(find(root, "Vanguard").Parent) == "Vanguard,Archers,Riders", "squads must read Vanguard, Archers, Riders")
	assert(renderedNames(find(root, "UndoRoute").Parent) == "UndoRoute,ClearRoute", "Undo must precede Clear")
	assert(renderedNames(find(root, "ResetPracticeSiege").Parent) == "ResetPracticeSiege,BackToWar", "Reset must precede Back")
	controller:hide()
end
drainTasks()
pass("composited board retains exact route segments; horizontal controls keep their intended order")

do
	local controller = newController()
	for _, squad in Config.SQUADS do
		controller.selectedSquad = squad.id
		local root = build(controller, 390)
		local canvas = find(root, "RouteCanvas")
		local points = Config.defaultRoute(squad.id, squad.defaultObjective)
		local touch = { UserInputType = enum.UserInputType.Touch }
		local function position(point)
			touch.Position = roblox.Vector2.new(point.x / 100 * canvas.AbsoluteSize.X,
				(1 - point.y / 100) * canvas.AbsoluteSize.Y)
		end
		position(points[1]); canvas.InputBegan:Fire(touch)
		assert(controller:isDrawing(), "touch did not start drawing")
		for index = 2, #points do position(points[index]); inputService.InputChanged:Fire(touch) end
		inputService.InputEnded:Fire(touch)
		assert(not controller:isDrawing(), "touch release left drawing active")
	end
	local request = controller:_request()
	assert(request.kind == "practiceSiege")
	request.kind = nil
	local valid, problem = Config.validateRequest(request)
	assert(valid, tostring(problem))
	for _, squad in Config.SQUADS do
		assert(#controller.routes[squad.id] <= 6)
		for _, point in controller.routes[squad.id] do assert(point.x % 1 == 0 and point.y % 1 == 0) end
	end
	controller:hide()
end
drainTasks()
pass("touch events draw three legal integer routes through assigned objectives")

-- At y=5 a flag's lower half extends past the clipped board on phones.
-- Probe both inside edges of the usable touch rectangle with a panel inset.
for _, width in { 224, 256, 268, 292, 296, 328, 432 } do
	for _, squad in Config.SQUADS do
		local c, sent = newController()
		c.selectedSquad = squad.id
		local draft = fingerprint(c:_request())
		local function grab(x, y)
			local root = build(c, width + 28)
			local canvas = find(root, "RouteCanvas")
			local origin = roblox.Vector2.new(16, 91)
			canvas.AbsolutePosition = origin
			canvas.AbsoluteSize = roblox.Vector2.new(width, width)
			local finger = { UserInputType = enum.UserInputType.Touch, Position = origin + roblox.Vector2.new(x, y) }
			canvas.InputBegan:Fire(finger)
			return root, finger, origin
		end
		local middle = width * squad.start.x / 100
		for _, x in {middle - 21.99, middle + 21.99} do
			for _, y in {width - 43.99, width - 0.01} do
				local root, finger = grab(x, y)
				assert(c:isDrawing() and not root.ScrollingEnabled, squad.id .. " handle is cropped at " .. width)
				inputService.InputEnded:Fire(finger)
				assert(not c:isDrawing() and root.ScrollingEnabled and draft == fingerprint(c:_request()), "a still tap erased the plan")
			end
		end
		local outside = grab(middle, width - 45)
		assert(not c:isDrawing() and outside.ScrollingEnabled, "drawing swallowed scrolling outside the handle")
		local root, finger, origin = grab(middle, width - 43)
		finger.Position = origin + roblox.Vector2.new(0.5 * width, 0.66 * width)
		inputService.InputChanged:Fire(finger)
		inputService.InputEnded:Fire(finger)
		assert(#c.routes[squad.id] == 3 and c.routes[squad.id][2].x == 50, "handle invented an extra turn")
		assert(#sent == 0 and root.ScrollingEnabled)
		c:hide()
		drainTasks()
	end
end
pass("the entire 44px handle works inside the phone board and stationary taps preserve the plan")

-- A three-pixel rise while sliding along the wall once left the next
-- explicit gate touch two units inside the fort and blocked the squad.
for _, variant in { "left", "right", "large", "noGate", "click" } do
	local c, sent = newController()
	local mirrored = variant == "right"
	c.selectedSquad = if mirrored then "riders" else "archers"
	local root = build(c, 356)
	local canvas = find(root, "RouteCanvas")
	canvas.AbsoluteSize = roblox.Vector2.new(328, 328)
	canvas.AbsolutePosition = roblox.Vector2.new(16, 112)
	local input = { UserInputType = enum.UserInputType.Touch }
	local function at(x, y)
		input.Position = roblox.Vector2.new(if mirrored then 360 - x else x, y)
		return input
	end
	if variant == "click" then
		local saved = fingerprint(c:_request())
		input.UserInputType = enum.UserInputType.MouseButton1
		canvas.InputBegan:Fire(at(180, 274))
		inputService.InputEnded:Fire(input)
		assert(saved == fingerprint(c:_request()), "plain mouse click erased a squad's order")
	else
		canvas.InputBegan:Fire(at(49, 424))
		inputService.InputChanged:Fire(at(108, 328))
		inputService.InputChanged:Fire(at(141, if variant == "large" then 318 else 325))
		if variant ~= "noGate" then inputService.InputChanged:Fire(at(180, 328)) end
		inputService.InputChanged:Fire(at(108, 283))
		inputService.InputEnded:Fire(at(180, 151))
		local route = c.routes[c.selectedSquad]
		local gate = false
		for _, turn in route do if turn.x == Config.GATE.x and turn.y == Config.GATE.y then gate = true end end
		assert(gate == (variant == "left" or variant == "right"), "unexpected wall snap for " .. variant)
	end
	assert(#sent == 0 and root.ScrollingEnabled)
	c:hide()
	drainTasks()
end
pass("a one-step wobble still reaches GATE from either tower without inventing a crossing")

do
	local controller, sent, _, refreshes = newController()
	local root = build(controller, 390)
	local canvas = find(root, "RouteCanvas")
	local touch = { UserInputType = enum.UserInputType.Touch, Position = roblox.Vector2.new(140, 272) }
	canvas.InputBegan:Fire(touch)
	assert(not root.ScrollingEnabled, "touch drawing competed with panel scrolling")
	local before = fingerprint({ controller.routes, controller.objectives, controller.selectedSquad })
	for _, child in root:GetDescendants() do
		if child.ClassName == "TextButton" and (child.Text == "Archers" or child.Name == "ObjectiveButton"
			or child.Name == "UndoRoute" or child.Name == "ClearRoute" or child.Name == "SubmitPracticeSiege") then
			child.Activated:Fire()
		end
	end
	assert(#sent == 0 and before == fingerprint({ controller.routes, controller.objectives, controller.selectedSquad }),
		"a second finger changed the active route/target/squad")
	local foreignTouch = { UserInputType = enum.UserInputType.Touch, Position = roblox.Vector2.new(20, 20) }
	inputService.InputChanged:Fire(foreignTouch); inputService.InputEnded:Fire(foreignTouch)
	assert(controller:isDrawing(), "another finger ended the stroke")
	local refreshedBeforeRelease = #refreshes
	inputService.InputEnded:Fire(touch)
	assert(root.ScrollingEnabled and #refreshes > refreshedBeforeRelease, "release did not restore scroll and refresh stale result cards")
	controller:hide()
end
drainTasks()
pass("second-finger controls cannot mutate an active stroke; release refreshes and restores scrolling")

do
	local controller = newController()
	controller.selectedSquad = "archers"
	local root = build(controller, 390)
	local canvas = find(root, "RouteCanvas")
	local function at(point, kind)
		return { UserInputType = kind, Position = roblox.Vector2.new(point.x / 100 * canvas.AbsoluteSize.X,
			(1 - point.y / 100) * canvas.AbsoluteSize.Y) }
	end
	canvas.InputBegan:Fire(at({ x = 10, y = 5 }, enum.UserInputType.MouseButton1))
	for y = 14, 34, 2 do
		inputService.InputChanged:Fire(at({ x = 28, y = y }, enum.UserInputType.MouseMovement))
	end
	for y = 36, 86, 2 do
		inputService.InputChanged:Fire(at({ x = 28 + (y - 34) * 22 / 54, y = y }, enum.UserInputType.MouseMovement))
	end
	inputService.InputEnded:Fire(at(Config.KEEP, enum.UserInputType.MouseButton1))
	local request = controller:_request(); request.kind = nil
	local valid, problem = Config.validateRequest(request)
	assert(valid, tostring(problem))
	assert(#controller.routes.archers <= 6)
	assert(table.find((function()
		local hits = {}; for _, point in controller.routes.archers do table.insert(hits, point.x == 28 and point.y == 34) end
		return hits
	end)(), true), "dense mouse samples erased the selected tower")
	controller:hide()
end
drainTasks()
pass("dense mouse stroke stays bounded and preserves its tower target")

-- Drawing right up to KEEP must be equivalent to letting the last segment
-- join it automatically. The gate after WEST is a distinct, essential turn.
do
	local function draw(points)
		local controller, sent = newController()
		local root = build(controller, 320)
		find(root, "Archers").Activated:Fire()
		root = build(controller, 320)
		local canvas = find(root, "RouteCanvas")
		local touch = { UserInputType = enum.UserInputType.Touch }
		for index, point in points do
			touch.Position = roblox.Vector2.new(point[1] / 100 * canvas.AbsoluteSize.X, (1 - point[2] / 100) * canvas.AbsoluteSize.Y)
			if index == 1 then canvas.InputBegan:Fire(touch) else inputService.InputChanged:Fire(touch) end
		end
		inputService.InputEnded:Fire(touch)
		find(build(controller, 320), "SubmitPracticeSiege").Activated:Fire()
		assert(#sent == 1, controller.status)
		local route = sent[1].routes.archers
		controller:hide()
		drainTasks()
		local coordinates = {}
		for index, point in route do
			coordinates[index] = { point.x, point.y }
		end
		assert(#route <= Config.MAX_ROUTE_POINTS)
		return coordinates
	end
	local six = { { 10, 5 }, { 28, 34 }, { 50, 34 }, { 72, 48 }, { 72, 64 }, { 50, 88 } }
	assert(fingerprint(draw(six)) == fingerprint(six), "landing on KEEP dropped a legal sixth point")
	local auto = table.clone(six)
	table.remove(auto)
	assert(fingerprint(draw(auto)) == fingerprint(six), "auto-joining KEEP changed a turn")
	local corrected = { { 10, 5 }, { 28, 34 }, { 36, 34 }, { 28, 34 }, { 50, 34 }, { 66, 64 }, { 50, 88 } }
	assert(fingerprint(draw(corrected)) == fingerprint({ { 10, 5 }, { 28, 34 }, { 50, 34 }, { 66, 64 }, { 50, 88 } }),
		"a correction at WEST left duplicates or erased GATE")
	-- Enough samples to exercise the intermediate 24-point stroke as well.
	local dense = { { 10, 5 }, { 28, 34 }, { 50, 34 } }
	for y = 36, 86, 2 do table.insert(dense, { if y % 4 == 0 then 86 else 64, y }) end
	table.insert(dense, { 50, 88 })
	local sampled = draw(dense)
	assert(sampled[1][1] == 10 and sampled[1][2] == 5 and sampled[#sampled][1] == 50 and sampled[#sampled][2] == 88)
	assert(sampled[2][1] == 28 and sampled[2][2] == 34 and sampled[3][1] == 50 and sampled[3][2] == 34,
		"dense input erased the selected tower or its subsequent gate turn")
end
pass("touch corrections and direct KEEP finishes preserve WEST, GATE and the six-point budget")

do
	local controller, sent = newController()
	local root = build(controller, 390)
	local before = controller.objectives.vanguard
	find(root, "ObjectiveButton").Activated:Fire()
	assert(controller.objectives.vanguard ~= before, "target control did nothing")
	assert(#controller.routes.vanguard > 2)
	root = build(controller, 390)
	local count = #controller.routes.vanguard
	find(root, "UndoRoute").Activated:Fire()
	assert(#controller.routes.vanguard < count, "undo control did nothing")
	find(root, "ClearRoute").Activated:Fire()
	assert(controller.result == nil)
	controller.routes.vanguard[1].x = 10.5
	find(root, "SubmitPracticeSiege").Activated:Fire()
	assert(#sent == 0 and controller.busy == false, "invalid route reached the server")
	assert(string.find(controller.status, "route point 1", 1, true), controller.status)
	find(root, "ResetPracticeSiege").Activated:Fire()
	assert(controller.objectives.vanguard == before and controller.result == nil)
	assert(controller.routes.vanguard[1].x % 1 == 0)
	controller:hide()
end
drainTasks()
pass("target, undo, clear, invalid feedback and reset execute the real controls")

local function accepted(controller)
	local request = controller:_request(); request.kind = nil
	return { ok = true, practiceSiege = {
		mode = "practice", validated = request, outcome = "attackerWin",
		attackerCasualties = { vanguard = 3, archers = 2, riders = 1, total = 6 },
		phaseEvents = {
			{ phase = "approach", text = "FIRST tower fire", casualties = 3, position = { x = 28, y = 34 } },
			{ phase = "wall", text = "SECOND gate opened", casualties = 2 },
			{ phase = "courtyard", text = "THIRD barricade crossed", casualties = 1 },
			{ phase = "keep", text = "FOURTH keep doors fell", casualties = 0 },
		},
		reasons = { "FIRST tower fire", "SECOND gate opened", "THIRD barricade crossed", "FOURTH keep doors fell" },
	} }
end

-- The carving is optional. The report alone must support inspection,
-- a reversible edit and an exit without sending a second request.
do
	local c,sent,replies = newController()
	omitArt = true
	find(build(c,320), "SubmitPracticeSiege").Activated:Fire()
	local reply = accepted(c)
	local events = reply.practiceSiege.phaseEvents
	events[2].feature,events[2].code = "gate","objectiveWon"
	table.insert(events,3,{phase="wall",code="blockedAtWall",squad="riders",text="Stopped here.",
		position={x=72,y=34},casualties=1})
	replies[1](reply)
	drainTasks()
	find(build(c,320), "WalkWall").Activated:Fire()
	local view = build(c,320)
	assert(find(view,"WallAccount").Text=="Stopped here." and not text(view,"Try this plan"))
	local stale = find(view,"AddGateTurn")
	find(view,"WallReport").Activated:Fire()
	stale.Activated:Fire()
	assert(not c.walk and c.result and #sent==1 and #c.routes.riders==4)
	c:hide()
	omitArt = false
	drainTasks()
end
pass("free practice retains the wall report and retires old turns without optional art")

-- Real narrow-panel widths after the HUD's 8px margins. The planning
-- hint sits on the approach side, where a held tower cannot look breached.
do
	local cases = {
		{ screen = "320x568", panel = 304, board = 292 },
		{ screen = "568x320", panel = 276, board = 268, split = true },
		{ screen = "568x320 inset", panel = 232, board = 224, split = true },
	}
	for _, size in cases do
		local c, sent, replies = newController()
		assert(c:beginTrial(nil))
		local function show()
			local board = if size.split then instance("Frame") else nil
			local root = build(c, size.panel, board)
			local canvas = find(board or root, "RouteCanvas")
			canvas.AbsoluteSize = roblox.Vector2.new(size.board, size.board)
			drainTasks()
			return root, canvas
		end
		find(show(), "SubmitPracticeSiege").Activated:Fire()
		local reply = accepted(c)
		reply.practiceSiege.phaseEvents = {
			{ phase = "wall", code = "objectiveWon", feature = "gate", position = Config.GATE, text = "Gate opened" },
			{ phase = "wall", code = "objectiveWon", feature = "eastTower", position = Config.EAST_TOWER, text = "East quiet" },
			{ phase = "wall", code = "blockedAtWall", squad = "riders", position = Config.EAST_TOWER, text = "Riders stopped" },
			{ phase = "keep", code = "siegeLost", feature = "keep", text = "Held" },
		}
		replies[1](reply)
		local replay = show()
		for _, id in { "eastTower", "gate", "westTower" } do
			find(show(), "Land_" .. id).Activated:Fire()
			local screen, canvas = show()
			local endX = Config.objective(id).position.x * size.board / 100
			local startX = Config.EAST_TOWER.x * size.board / 100
			local dots, minX, maxX = 0, math.huge, -math.huge
			for _, cue in find(canvas, "Routes"):GetChildren() do
				if not cue.Name:match("^Waylight") then continue end
				dots += 1
				local x = cue.Position.X.Scale * size.board + cue.Position.X.Offset
				local y = cue.Position.Y.Scale * size.board + cue.Position.Y.Offset
				local radius = cue.Size.X.Offset / math.sqrt(2)
				local wall = (1 - Config.FRONT_WALL_Y / 100) * size.board
				-- Leave the 54px decision ring, 3px rim and 22px flag clear.
				assert(y - radius > wall + 30 and y + radius < size.board * 0.95 - 11,
					string.format("%s %s Waylight center %.1fpx from the wall, crosses the replay or squads", size.screen, id, y - wall))
				minX, maxX = math.min(x, minX), math.max(x, maxX)
			end
			assert(dots <= 13 and (if id == "eastTower" then dots == 1 else dots > 1), "False or missing turn")
			assert(math.abs(minX - endX) < 0.01 and math.abs(maxX - startX) < 0.01)
			local action = find(screen, "Land_" .. id)
			assert(action.Text == (if id == "eastTower" then "Hold at\nEAST" else "Ride to\n" .. Config.objective(id).short))
		end
		assert(#sent == 1, "A route hint sent a siege")
		for _, key in { "gate", "eastTower", "riders", "end" } do
			local echo = find(replay, "Echo_" .. key)
			assert(echo.Text:find("Echo") and dimension(echo, "X", size.panel) >= 50 and dimension(echo, "Y", 700) >= 44)
		end
		assert(find(replay, "RideCaption").Text == "Riders stopped at EAST")
		c:hide()
	end
end
pass("Ring Fort 320x568 and split landscape separate Echo from route choices and keep Waylight outside the wall")

do
	local controller, sent, callbacks = newController()
	local root = build(controller, 390)
	find(root, "SubmitPracticeSiege").Activated:Fire()
	find(root, "SubmitPracticeSiege").Activated:Fire()
	assert(#sent == 1 and controller.busy, "duplicate submit was not suppressed")
	local payload = sent[1]; assert(payload.kind == "practiceSiege" and payload.version == 1)
	callbacks[1]({ ok = false, message = "routes.archers: the gate is not a legal crossing" })
	assert(controller.status == "routes.archers: the gate is not a legal crossing")
	assert(not controller.busy and controller.result == nil)
	controller:_submit(); assert(#sent == 2, "retry did not send")
	callbacks[2](accepted(controller))
	assert(controller.result ~= nil and controller.revealedEvents == 0)
	local last = 0
	for _ = 1, 20 do
		stepTasks()
		assert(controller.revealedEvents >= last and controller.revealedEvents <= last + 1, "replay skipped/reordered events")
		last = controller.revealedEvents
		root = build(controller, 390)
		if last > 0 then assert(text(root, "FIRST tower fire"), "server reason not rendered") end
		if last < 4 then
			assert(not text(root, "FOURTH keep doors fell"), "future reason shown early")
			assert(not text(root, "FORT TAKEN") and not text(root, "Attackers lost"), "the replay leaked its result")
		end
		if #scheduled == 0 then break end
	end
	assert(last == 4 and text(root, "FOURTH keep doors fell"), "replay never completed")
	assert(text(root, "FORT TAKEN"), "accepted outcome absent")
	controller:hide()
end
drainTasks()
pass("submit suppression, exact rejected copy, retry and ordered server phase reveal")

do
	for _, close in { "reset", "hide" } do
		local controller, _, callbacks = newController()
		build(controller, 390)
		controller:_submit()
		local reply = accepted(controller)
		controller[close](controller)
		local status = controller.status
		callbacks[1](reply)
		drainTasks()
		assert(controller.result == nil and not controller.busy and controller.status == status,
			close .. " allowed a late result to resurrect the replay")
	end
end
pass("reset and closing invalidate pending responses and replay work")

do
	local c, sent, replies = newController()
	local root = build(c, 320)
	assert(text(root, "18 Vanguard") and text(root, "Your city troops are safe"))
	assert(find(root, "EastWall") and find(root, "WestWall") and find(root, "GatePost"))
	find(root, "SubmitPracticeSiege").Activated:Fire()
	local reply = accepted(c)
	local tower = reply.practiceSiege.phaseEvents[2]
	tower.feature, tower.code = "eastTower", "objectiveWon"
	replies[1](reply)
	stepTasks()
	stepTasks()
	root = build(c, 320)
	find(root, "Pause").Activated:Fire()
	drainTasks()
	assert(c.revealedEvents == 1 and c.manual and c.status:find("FIRST"))
	root = build(c, 320)
	find(root, "Pause").Activated:Fire()
	root = build(c, 320)
	drainTasks()
	assert(c.revealedEvents == 2 and find(root, "eastTowerRange").Visible == false)
	find(root, "Previous").Activated:Fire()
	root = build(c, 320)
	drainTasks()
	assert(c.revealedEvents == 1 and find(root, "eastTowerRange").Visible == true)
	find(root, "ShowAll").Activated:Fire()
	assert(c.revealedEvents == 4 and #sent == 1)
	c:hide()
end
pass("pause, step, reverse tower state and show all replay the original response without resubmission")

for _, code in { "objectiveWon", "objectiveHeld", "objectiveSkipped" } do
	local c, sent, replies = newController()
	local root = build(c, 320)
	find(root, "SubmitPracticeSiege").Activated:Fire()
	local reply = accepted(c)
	local gate = reply.practiceSiege.phaseEvents[2]
	gate.feature, gate.code = "gate", code
	replies[1](reply)
	c:_seek(1)
	root = build(c, 320)
	drainTasks()
	assert(find(root, "GateState").Text == "GATE")
	find(root, "Archers").Activated:Fire()
	root = build(c, 320)
	assert(find(root, "PracticeStatus").Text == reply.practiceSiege.phaseEvents[1].text)
	find(root, "ToggleWaypoints").Activated:Fire()
	root = build(c, 320)
	assert(find(root, "PracticeStatus").Text == reply.practiceSiege.phaseEvents[1].text)
	find(root, "Pause").Activated:Fire()
	root = build(c, 320)
	drainTasks()
	assert(find(root, "GateState").Text == (if code == "objectiveWon" then "OPEN" else "SHUT"))
	find(root, "ShowAll").Activated:Fire()
	root = build(c, 320)
	assert(text(root, "FORT TAKEN"))
	find(root, "Previous").Activated:Fire()
	root = build(c, 320)
	assert(not text(root, "FORT TAKEN"))
	c:_seek(1)
	root = build(c, 320)
	drainTasks()
	assert(find(root, "GateState").Text == "GATE" and #sent == 1)
	c:hide()
end
pass("the gate follows its own event and the paused report survives selection and input changes")

local function tap(canvas, x, y)
	local touch = { UserInputType = enum.UserInputType.Touch,
		Position = roblox.Vector2.new(x * canvas.AbsoluteSize.X / 100, (1 - y / 100) * canvas.AbsoluteSize.Y) }
	canvas.InputBegan:Fire(touch)
	inputService.InputEnded:Fire(touch)
end

do
	local c = newController()
	local root = build(c, 320)
	local canvas = find(root, "RouteCanvas")
	local original = fingerprint(c:_request())
	tap(canvas, 28, 34)
	assert(not c:isDrawing() and root.ScrollingEnabled and fingerprint(c:_request()) == original)
	local touch = { UserInputType = enum.UserInputType.Touch, Position = roblox.Vector2.new(140, 272) }
	for _, cause in { "focus", "cancel", "hide" } do
		root = build(c, 320)
		canvas = find(root, "RouteCanvas")
		touch.UserInputState = nil
		canvas.InputBegan:Fire(touch)
		assert(c:isDrawing() and not root.ScrollingEnabled)
		if cause == "focus" then inputService.WindowFocusReleased:Fire()
		elseif cause == "cancel" then
			touch.UserInputState = enum.UserInputState.Cancel
			inputService.InputEnded:Fire(touch)
		else c:hide() end
		assert(not c:isDrawing() and root.ScrollingEnabled and fingerprint(c:_request()) == original)
	end
	root = build(c, 320)
	find(root, "ToggleWaypoints").Activated:Fire()
	touch.UserInputState = nil
	local before = fingerprint(c:_request())
	canvas.InputBegan:Fire(touch)
	assert(not c:isDrawing(), "a stale canvas captured a finger")
	canvas = find(root, "RouteCanvas")
	canvas.InputBegan:Fire(touch)
	assert(c:isDrawing() and root.ScrollingEnabled)
	touch.Position = roblox.Vector2.new(126, 150)
	inputService.InputChanged:Fire(touch)
	inputService.InputEnded:Fire(touch)
	assert(fingerprint(c:_request()) == before, "scroll became a turn")
	tap(canvas, 28, 34)
	assert(#c.routes.vanguard == 4)
	c:hide()
end
drainTasks()
pass("scroll, focus loss, cancelled input and leaving mid-stroke preserve the completed route")

-- Pausing is local. Cancelling an edit or stepping away must not give the
-- untouched board the final frame while the first event is still displayed.
for _, cause in { "tap", "cancel", "focus", "hide", "trial", "defense", "playing" } do
	local c, sent, callbacks = newController()
	local root = build(c, 320)
	find(root, "SubmitPracticeSiege").Activated:Fire()
	local reply = accepted(c)
	local tower = reply.practiceSiege.phaseEvents[2]
	tower.feature, tower.code = "eastTower", "objectiveWon"
	callbacks[1](reply)
	stepTasks()
	stepTasks()
	if cause ~= "playing" then find(build(c, 320), "Pause").Activated:Fire() end
	assert(c.revealedEvents == 1)
	local original = fingerprint(c:_request())
	root = build(c, 320)
	if cause == "tap" or cause == "cancel" or cause == "focus" then
		local canvas = find(root, "RouteCanvas")
		local input = {UserInputType = enum.UserInputType.Touch, Position = roblox.Vector2.new(140, 272)}
		canvas.InputBegan:Fire(input)
		assert(c:isDrawing())
		if cause ~= "tap" then
			input.Position = roblox.Vector2.new(140, 188)
			inputService.InputChanged:Fire(input)
		end
		if cause == "cancel" then input.UserInputState = enum.UserInputState.Cancel end
		if cause == "focus" then inputService.WindowFocusReleased:Fire() else inputService.InputEnded:Fire(input) end
	else
		c:hide()
		if cause == "trial" or cause == "defense" then
			if cause == "trial" then assert(c:beginTrial(nil)) else assert(c:beginDefense()) end
			build(c, 320)
			c:hide()
		end
	end
	drainTasks()
	root = build(c, 320)
	drainTasks()
	assert(c.manual and c.revealedEvents == 1 and c.status:find("FIRST"), cause .. " moved the replay")
	assert(find(root, "eastTowerRange").Visible and not text(root, "FOURTH keep doors fell"))
	assert(#sent == 1 and original == fingerprint(c:_request()))
	find(root, "Pause").Activated:Fire()
	assert(c.revealedEvents == 2 and c.status:find("SECOND"))
	c:hide()
	drainTasks()
end
pass("cancel, simple tap, focus loss, interrupted autoplay and both lessons keep the exact paused frame")

-- Use real button callbacks to compose a plan. The server test gets its
-- fixtures from this same script and feeds the actual resolver answers back.
local args = require("@lune/process").args
local collecting = args[1] == "--plans"
local results = if args[1] == "--replies" then serde.decode("json", require("@lune/stdio").readToEnd()) else nil
local plans = {}
for _, width in { 320, 390 } do
	local c, sent, replies = newController()
	local function press(name) find(build(c, width), name).Activated:Fire() end
	press("SubmitPracticeSiege")
	local first = if results then results.first else accepted(c).practiceSiege
	assert(fingerprint(first.validated.routes) == fingerprint(sent[1].routes))
	replies[1]({ok = true, practiceSiege = first})
	drainTasks()
	assert(not c.comparison)
	press("Riders")
	press("ToggleWaypoints")
	press("UndoRoute")
	tap(find(build(c, width), "RouteCanvas"), 50, 34)
	tap(find(build(c, width), "RouteCanvas"), 72, 48)
	press("SubmitPracticeSiege")
	assert(#sent == 2)
	replies[2]({ok = false, message = "Try again."})
	press("SubmitPracticeSiege")
	local second = if results then results.tapPlan else accepted(c).practiceSiege
	assert(fingerprint(second.validated.routes) == fingerprint(sent[3].routes))
	if not results then second.phaseEvents[2].text = "Different gate" end
	replies[3]({ok = true, practiceSiege = second})
	local change = c.comparison
	assert(change.title:find("Riders") and not change.title:find("Vanguard"))
	assert(change.jump and text(build(c, width), "First change"))
	press("FirstChange")
	drainTasks()
	assert(c.manual and c.revealedEvents == change.jump and c.status == second.phaseEvents[change.jump].text)
	assert(text(build(c, width), first.phaseEvents[change.jump].text))
	assert(#sent == 3)
	if results then
		local compared = build(c, width)
		drainTasks()
		local previous, current = find(compared, "EarlierEvent"), find(compared, "ServerEvent")
		assert(previous.Rotation == 45 and previous.Position.X.Scale > current.Position.X.Scale)
		assert(math.abs(current.Position.X.Scale - 0.5) < 0.001 and text(compared, "Diamond = before"))
		press("Previous")
		local earlier = build(c, width)
		drainTasks()
		assert(not text(earlier, "Diamond = before"))
		for _, node in earlier:GetDescendants() do assert(node.Name ~= "EarlierEvent") end
		assert(change.score:find("Held, 23 lost") and change.score:find("Taken, 15 lost"))
		assert(first.phaseEvents[change.jump].code == "blockedAtWall" and second.phaseEvents[change.jump].code == "enteredFort")
		local gateStep = 0
		for i, event in second.phaseEvents do
			if event.feature == "gate" and event.code == "objectiveWon" then gateStep = i end
		end
		assert(gateStep > 1 and gateStep < change.jump)
		c:_seek(gateStep - 1)
		local beforeGate = build(c, width)
		drainTasks()
		assert(find(beforeGate, "GateState").Text == "GATE")
		c:_seek(gateStep)
		local afterGate = build(c, width)
		drainTasks()
		assert(find(afterGate, "GateState").Text == "OPEN")
		assert(not text(afterGate, "Taken, 15 lost") and not text(afterGate, "FORT TAKEN"))
		press("FirstChange")
		local changed = build(c, width)
		drainTasks()
		assert(find(changed, "GateState").Text == "OPEN" and text(changed, "Taken, 15 lost"))
	end
	press("SubmitPracticeSiege")
	replies[4]({ok = true, practiceSiege = second})
	drainTasks()
	assert(c.comparison.title == "Same orders" and not c.comparison.jump)
	assert(text(build(c, width), "same events"))
	c:hide()
	assert(not c.lastAccepted and not c.comparison)
	drainTasks()
end
pass("two accepted practice runs compare the first changed event, skip failed replies and clear between sessions")

for _, width in { 320, 390 } do
	local c, sent, callbacks = newController()
	local function screen() return build(c, width) end
	local function press(name) find(screen(), name).Activated:Fire() end
	press("ToggleWaypoints")
	for _, squad in Config.SQUADS do
		press(squad.label)
		press("ClearRoute")
		local route = Config.defaultRoute(squad.id, squad.defaultObjective)
		for i = 2, #route - 1 do tap(find(screen(), "RouteCanvas"), route[i].x, route[i].y) end
		assert(fingerprint(c.routes[squad.id]) == fingerprint(route))
	end
	assert(c.tapMode and not c:isDrawing() and #sent == 0)
	local saved = fingerprint(c:_request())
	tap(find(screen(), "RouteCanvas"), 50, 34)
	assert(c.status:find("backwards") and fingerprint(c:_request()) == saved)
	press("UndoRoute")
	tap(find(screen(), "RouteCanvas"), 50, 34)
	tap(find(screen(), "RouteCanvas"), 72, 48)
	press("SubmitPracticeSiege")
	assert(sent[1].routes.riders[3].x == 50 and sent[1].routes.riders[3].y == 34)
	if width == 320 then plans.tapPlan = sent[1] end
	drainTasks()
	assert(not c.busy and c.status:find("too long"))
	callbacks[1](accepted(c))
	assert(not c.result, "a late timeout reply replaced the draft")
	local freeDraft = fingerprint(c:_request())
	c:hide()
	assert(c:beginTrial(nil))
	assert(not c:beginTrial(nil), "second trial overwrote the free draft")
	local origin = { Name = "MeetMerlin" }
	c.originPrompt = origin
	local first = screen()
	assert(text(first, "Cast Second Sight") and text(first, "No real troops spent"))
	assert(not text(first, "Try this plan") and not text(first, "Waylight"))
	tap(find(first, "RouteCanvas"), 50, 34)
	assert(not c.trial.anchor and #sent == 1)
	press("SubmitPracticeSiege")
	assert(#sent == 2 and c.busy)
	callbacks[2]({ok = false, message = "Realm asleep."})
	assert(not c.trial.first and c.status == "Realm asleep.")
	press("SubmitPracticeSiege")
	assert(fingerprint(sent[2]) == fingerprint(sent[3]))
	if width == 320 then plans.first = sent[3] end
	local function answer(index, key)
		if results then
			callbacks[index]({ ok = true, practiceSiege = results[key] })
		else
			-- Only the input collection pass uses a stand-in receipt.
			local stub = accepted(c)
			stub.practiceSiege.outcome = "defenderWin"
			callbacks[index](stub)
		end
	end
	answer(3, "first")
	local memory = c.trial.first
	assert(memory and #sent == 3)
	local function competingLanding(view)
		-- Keep both touches on this exact UI revision. A fresh build here
		-- would disconnect the swipe and miss the conflicting second tap.
		local canvas = find(view, "RouteCanvas")
		local finger = { UserInputType = enum.UserInputType.Touch,
			Position = canvas.AbsolutePosition + canvas.AbsoluteSize * 0.5 }
		local result, cursor, status = c.result, c.revealedEvents, c.status
		local anchor, echo, prediction = c.trial.anchor, c.trial.echo, c.trial.prediction
		local route, submissions = fingerprint(c:_request()), #sent
		canvas.InputBegan:Fire(finger)
		finger.Position += roblox.Vector2.new(0, 36)
		inputService.InputChanged:Fire(finger)
		assert(c:isDrawing(), "Swipe did not capture the first touch")
		find(view, if anchor == "gate" then "Land_westTower" else "Land_gate").Activated:Fire()
		find(view, "Rewind").Activated:Fire()
		for _, item in view:GetDescendants() do
			if item.Name == "RideFirst" or item.Name == "RideNow" then item.Activated:Fire() end
		end
		inputService.InputEnded:Fire(finger)
		assert(not c:isDrawing() and view.ScrollingEnabled)
		assert(c.result == result and c.revealedEvents == cursor and c.status == status,
			"A competing landing discarded the visible report at width " .. width)
		assert(c.trial.anchor == anchor and c.trial.echo == echo and c.trial.prediction == prediction)
		assert(fingerprint(c:_request()) == route and #sent == submissions)
	end
	local function showArthur(second)
		local count, report, status = #sent, c.result, c.status
		local receipts, plan = fingerprint({ memory, c.result }), fingerprint(c:_request())
		local ask = find(second, "ArthurBolt")
		local savedGate = find(second, "Land_gate")
		second.CanvasPosition = roblox.Vector2.new(0, 390)
		ask.Activated:Fire()
		assert(second.CanvasPosition.Y == 0 and c.trial.page.bolt == "offer")
		savedGate.Activated:Fire()
		local offer = screen()
		assert(not text(offer,"Cast Waylight") and not text(offer, "Try this plan"))
		assert(text(offer, "No orders") and text(offer, "first change"))
		local portrait = find(offer, "ArthurBoard")
		assert(portrait.Size.Y.Offset == 132 and portrait.shown())
		portrait.AbsolutePosition = roblox.Vector2.new(0, 702)
		assert(not portrait.shown(), "the offer animated below the scroll")
		local later = find(offer, "Bolt_riders")
		find(offer, "Bolt_gate").Activated:Fire()
		later.Activated:Fire()
		assert(c.trial.page.bolt == "offer" and c.trial.page.line:find("Step 4") and not portrait.shown())
		press("Bolt_eastTower")
		assert(c.trial.page.line:find("Step 6") and c.trial.page.line:find("both times"))
		press("Bolt_riders")
		assert(c.trial.page.bolt == "proof" and c.trial.page.line:find("Step 9"))
		for _, pixels in {224, 256, 292, 328} do
			local board = instance("Frame")
			board.Size, board.Parent = roblox.UDim2.fromOffset(pixels, pixels), instance("Frame")
			local body = build(c, pixels + 12, board)
			local artboard = find(board, "ArthurBoard")
			assert(artboard.page == "proof" and artboard.shown())
			board.Parent = nil
			assert(not artboard.shown())
			local right = 0
			for i, key in trialModule.anchors do
				local target = find(body, "Bolt_" .. key)
				assert(target.LayoutOrder == i and target.Text == Config.objective(key).short)
				local w = dimension(target, "X", pixels)
				assert(w >= 44 and dimension(target, "Y", 70) >= 44)
				right += w + (if i == 1 then 0 else 6)
			end
			assert(right <= pixels + 0.01, "a bolt target fell outside the reading area")
		end
		omitArt = true
		press("Bolt_eastTower")
		assert(c.trial.page.line:find("first ride") and text(screen(), "Place the bolt"))
		omitArt = false
		brokenArthur = true
		press("Bolt_westTower")
		assert(c.trial.page.line:find("Too far"))
		local plain = screen()
		assert(not find(plain,"PracticeSiege"):FindFirstChild("ArthurBoard"))
		brokenArthur = false
		find(plain, "Bolt_gate").Activated:Fire()
		local gift = screen()
		assert(find(gift, "ArthurBoard").page == "gift")
		assert(text(gift, "gate twice") and text(gift, "Held, 23 lost") and text(gift, "Taken, 15 lost"))
		press("RepeatBolt")
		assert(c.trial.page.bolt == "offer")
		press("LeaveBolt")
		assert(c.trial.page == nil and c.status == status and c.result == report and c.originPrompt == origin)
		assert(fingerprint({ memory, c.result }) == receipts and fingerprint(c:_request()) == plan)
		assert(#sent == count, "a reading submitted a new plan")
		assert(find(screen(), "TrainDefense") and find(screen(), "Rewind"))
	end
	local function checkEcho(result, expected, view)
		local count = #sent
		local moved = result ~= memory and result ~= results.eastTower
		local function checkRideChoices(page, enabled)
			local seen = 0
			for _, item in page:GetDescendants() do
				if item.Name == "RideFirst" or item.Name == "RideNow" then
					seen += 1
					assert(dimension(item, "Y", 700) >= 44)
				end
			end
			assert(seen == (if enabled then 2 else 0), "Offer both rides only after the wall decision changes")
		end
		-- The table keeps CanvasPosition when a step changes. Do not
		-- insert/remove fixed-height controls ahead of an active timeline.
		-- Compare authored offsets only, without assuming text metrics.
		local function beforeEcho(page)
			local root = find(page, "PracticeSiege")
			local row = find(page, "Echo_gate").Parent
			local children = root:GetChildren()
			local target = assert(table.find(children, row))
			local padding, count, extent = 0, 0, 0
			for i, child in children do
				if child.ClassName == "UIListLayout" then padding = child.Padding.Offset
				elseif child.Visible ~= false and child.Size then
					local delta = (child.LayoutOrder or 0) - (row.LayoutOrder or 0)
					if delta < 0 or (delta == 0 and i < target) then
						count += 1
						if child.Name ~= "RouteCanvas" then extent += child.Size.Y.Offset end
					end
				end
			end
			return extent + count * padding
		end
		local initialY = beforeEcho(view)
		local oldGate = find(view, "Echo_gate")
		assert(dimension(oldGate, "Y", 700) >= 44)
		local model = find(view, "RingFortVision")
		assert(not model.Active and model:FindFirstChild("Echo"), "Cast should ripple once")
		assert(not find(screen(), "RingFortVision"):FindFirstChild("Echo"), "A repaint recast the spell")
		omitArt = true
		local flat = screen()
		assert(find(flat, "Echo_gate") and find(flat, "RouteCanvas") and find(flat, "Rewind"))
		assert(not find(flat, "PracticeSiege"):FindFirstChild("RingFortVision"), "Missing art left a blank row")
		local prefix = if moved then "Waylight · " else "Riders "
		local destination = if expected == "enteredFort" then "inside via GATE"
			elseif result == results.westTower then "stopped at WEST" else "stopped at EAST"
		assert(find(flat, "RideCaption").Text == prefix .. destination, "Missing art lost the recorded crossing")
		omitArt = false
		local route = fingerprint(c:_request())
		for _, key in { "gate", "eastTower", "riders" } do
			local step = if key == "gate" then 4 elseif key == "eastTower" then 6 else 9
			press("Echo_" .. key)
			local echo = screen()
			drainTasks()
			assert(c.revealedEvents == step and c.result == result)
			assert(text(echo, result.phaseEvents[step].text))
			assert(find(echo, "GateState").Text == "OPEN")
			assert(find(echo, "eastTowerRange").Visible == (key == "gate"))
			checkRideChoices(echo, moved and key == "riders")
			assert(beforeEcho(echo) == initialY, ("Echo %s shifts the timeline by %d fixed pixels at width %d"):format(
				key, beforeEcho(echo) - initialY, width))
			local miniature = find(echo, "RingFortVision")
			assert(miniature:FindFirstChild("GateBolt").CFrame.X < -2 and miniature:FindFirstChild("Echo"))
			assert((miniature:FindFirstChild("EastFire") ~= nil) == (key == "gate"))
			local caption = find(echo, "PracticeSiege"):FindFirstChild("RideCaption")
			assert((caption ~= nil) == (key == "riders"), "Echo disclosed the decision before the riders arrived")
			if caption then assert(caption.Text == prefix .. destination) end
			local signet = miniature:FindFirstChild("Riders")
			assert((signet ~= nil) == (key == "riders"), "Echo showed the Riders at the wrong step")
			if signet then
				assert((signet.CFrame.Z < 0) == (expected == "enteredFort"))
				assert(math.abs(signet.CFrame.X - (result.phaseEvents[step].position.x - Config.GATE.x) * 0.32) < 0.01)
				competingLanding(echo)
			end
			assert(not text(echo, "FORT TAKEN") and not text(echo, "FORT HELD"))
			assert(not text(echo, "gate bolt") and not text(echo, "different landing"), "Echo revealed the final dialogue")
			assert(not text(echo, "You foresaw"), "Echo revealed the prediction result too early")
			assert(not text(echo, "Defend the fort with Elin"), "Echo revealed the victory shortcut")
			assert(not text(echo, "Arthur’s Bolt"), "an early echo revealed the ending")
			assert(not text(echo, "moving to the next stage"), "Echo must stay paused")
			assert(text(echo, "Choose End"), "Echo needs a clear way back to the whole vision")
			if key == "riders" and result ~= memory and result ~= results.eastTower then
				local earlier = find(echo, "EarlierEvent")
				assert(math.abs(earlier.Position.X.Scale - 0.72) < 0.001)
				assert(math.abs(earlier.Position.Y.Scale - 0.66) < 0.001)
				assert(text(echo, "Diamond = before. Circle = now."))
				assert(text(echo, memory.phaseEvents[9].text))
			else
				assert(not text(echo, "Diamond = before. Circle = now."))
			end
			local marker = find(echo, "ServerEvent")
			local point = result.phaseEvents[step].position
			assert(math.abs(marker.Position.X.Scale - point.x / 100) < 0.001)
			assert(math.abs(marker.Position.Y.Scale - (1 - point.y / 100)) < 0.001)
		end
		assert(result.phaseEvents[9].code == expected)
		oldGate.Activated:Fire()
		assert(c.revealedEvents == 9, "a stale echo moved the vision")
		press("Echo_end")
		assert(c.revealedEvents == #result.phaseEvents)
		local ending = screen()
		drainTasks()
		assert(text(ending, if expected == "enteredFort" then "FORT TAKEN" else "FORT HELD"))
		assert(text(ending, result.phaseEvents[#result.phaseEvents].text))
		assert(not text(ending, "Choose End"))
		if result ~= memory then
			assert(text(ending, "Held, 23 lost"), "End did not restore the first vision's score")
			assert(text(ending, "You foresaw"), "End lost the original prediction")
			assert(text(ending, if expected == "enteredFort" then "Taken, 15 lost" else "Held"))
		end
		assert((text(ending, "Defend the fort with Elin") ~= nil) == (expected == "enteredFort"))
		assert((text(ending, "gate bolt") ~= nil) == (expected == "enteredFort"))
		assert(math.abs(find(ending, "ServerEvent").Position.Y.Scale - 0.12) < 0.001)
		checkRideChoices(ending, moved)
		assert(beforeEcho(ending) == initialY, "End moved the replay controls")
		if moved then
			local first, now = find(ending, "RideFirst"), find(ending, "RideNow")
			assert(find(first, "Stopped") and find(now, if expected == "enteredFort" then "Entered" else "Stopped"))
			first.Activated:Fire()
			local earlier = screen()
			now.Activated:Fire()
			assert(find(earlier, "RideCaption").Text == "First ride · stopped at EAST", "The draft mislabeled the first ride")
			local fort = find(earlier, "RingFortVision")
			assert(fort:FindFirstChild("Riders").CFrame.X > 6 and fort:FindFirstChild("WallStop"))
			assert(fort:FindFirstChild("Echo") and not find(screen(), "RingFortVision"):FindFirstChild("Echo"))
			assert(c.status:find(memory.phaseEvents[9].text, 1, true) and c.result == result and c.revealedEvents == 9)
			assert(not text(earlier, "FORT TAKEN") and not text(earlier, "You foresaw"))
			assert(fingerprint(c:_request()) == route and #sent == count)
			omitArt = true
			local flatRide = screen()
			checkRideChoices(flatRide, true)
			find(flatRide, "RideNow").Activated:Fire()
			omitArt = false
			local active = screen()
			assert(find(active, "RideCaption").Text == prefix .. destination)
			local current = find(active, "RingFortVision")
			local x = (result.phaseEvents[9].position.x - Config.GATE.x) * 0.32
			assert(math.abs(current:FindFirstChild("Riders").CFrame.X - x) < 0.01 and c.result == result)
			assert(c.status:find(result.phaseEvents[9].text, 1, true))
			press("RideFirst")
			press("Echo_gate")
			local gate = screen()
			checkRideChoices(gate, false)
			assert(not find(gate, "RingFortVision"):FindFirstChild("Riders"))
			press("Echo_end")
			assert(c.status == c.trial.account and math.abs(find(screen(), "RingFortVision"):FindFirstChild("Riders").CFrame.X - x) < 0.01)
		end
		assert(#sent == count and fingerprint(c:_request()) == route)
	end
	local firstVision = screen()
	competingLanding(firstVision)
	if results then checkEcho(memory, "blockedAtWall", firstVision) end
	local old = find(screen(), "Land_gate")
	for _, id in { "westTower", "eastTower", "gate" } do
		local before = #sent
		if id == "gate" then tap(find(screen(), "RouteCanvas"), 50, 34)
		else press("Land_" .. id) end
		assert(c.trial.anchor == id and #sent == before and not c.result)
		local nextView = screen()
		assert(not find(nextView, "PracticeSiege"):FindFirstChild("RingFortVision"), "A draft kept the last vision")
		local plan = fingerprint(c:_request())
		local guess = if width == 320 then "enteredFort" else "blockedAtWall"
		local chosen = find(nextView, "Predict_" .. guess)
		assert(dimension(chosen, "Y", 700) >= 44 and not c.trial.prediction)
		chosen.Activated:Fire()
		nextView = screen()
		chosen.Activated:Fire()
		assert(c.trial.prediction == guess and #sent == before, "a stale prediction toggled the choice")
		assert(fingerprint(c:_request()) == plan and c:_request().prediction == nil)
		assert(find(nextView, "Predict_" .. guess).Text:find("✓"))
		assert(text(nextView, "Cast Waylight"))
		find(nextView, "SubmitPracticeSiege").Activated:Fire()
		assert(#sent == before + 1)
		if width == 320 then plans[id] = sent[#sent] end
		answer(#sent, id)
		assert(c.trial.last and c.trial.first == memory)
		if results then
			local observed = trialModule.wall(results[id])
			assert(c.status:find(observed.text, 1, true))
			assert(c.status:find(if guess == observed.code then "You saw it coming" else "Look again at the wall"))
			local second = screen()
			assert(not text(second, "Will the Riders get inside?"))
			if id == "gate" then
				assert(c.status:find("Held, 23 lost") and c.status:find("Taken, 15 lost"))
				assert(text(second, "gate bolt"))
				checkEcho(c.result, "enteredFort", second)
				showArthur(screen())
				press("Echo_gate")
				assert(c.revealedEvents == 4)
			else
				assert(text(second, "different landing") and not text(second, "Arthur’s Bolt"))
				checkEcho(c.result, "blockedAtWall", second)
			end
		end
		press("Rewind")
		assert(c.result == memory and not c.trial.last and not c.trial.anchor and #sent == before + 1)
		assert(not c.trial.prediction and not text(screen(), "You foresaw"))
		assert(c.revealedEvents == #memory.phaseEvents)
		if results then
			local rewound = screen()
			assert(text(rewound, "FORT HELD"))
			local fort = find(rewound, "RingFortVision")
			assert(fort:FindFirstChild("Riders").CFrame.X > 6 and fort:FindFirstChild("WallStop"))
		end
	end
	old.Activated:Fire()
	assert(not c.trial.anchor)
	press("Land_gate")
	press("Predict_enteredFort")
	press("Land_westTower")
	assert(not c.trial.prediction, "changing the landing kept the old guess")
	press("Land_gate")
	press("Predict_blockedAtWall")
	press("Predict_blockedAtWall")
	assert(not c.trial.prediction, "a prediction could not be cleared")
	press("SubmitPracticeSiege")
	local pending = #sent
	press("Rewind")
	callbacks[pending](accepted(c))
	assert(not c.busy and c.result == memory)
	press("ResetPracticeSiege")
	assert(not c.trial.first and not c.result and c.originPrompt == origin)
	press("SubmitPracticeSiege")
	local last = #sent
	press("BackToWar")
	callbacks[last](accepted(c))
	drainTasks()
	assert(not c.trial and not c.visible and not c.busy and c.tapMode and not c.originPrompt)
	assert(fingerprint(c:_request()) == freeDraft, "trial overwrote the ordinary plan")
	for _, request in sent do assert(request.kind == "practiceSiege") end
end
pass("tap-by-tap routes, timeout, spell targeting, rewind, lost reply, retry, stale controls and preserved free draft")
for _, width in { 320, 390 } do
	local c, sent, callbacks = newController()
	local function press(name)
		local button = find(build(c, width), name)
		assert(dimension(button, "Y", 700) >= 44)
		button.Activated:Fire()
	end
	local original = fingerprint(c:_request())
	if width == 390 and results then
		assert(c:beginTrial(nil))
		press("SubmitPracticeSiege")
		callbacks[#sent]({ok = true, practiceSiege = results.first})
		press("Land_gate")
		press("SubmitPracticeSiege")
		callbacks[#sent]({ok = true, practiceSiege = results.gate})
		press("TrainDefense")
	else
		assert(c:beginDefense())
	end
	for wave = 1, 2 do
		assert(c.trial.drill.wave == wave and not c.result)
		local root = build(c, width)
		assert(text(root, "CAPTAIN ELIN") and text(root, "Your city troops are safe"))
		local before = #sent
		local fixed = fingerprint(c.routes)
		tap(find(root, "RouteCanvas"), 10, 22)
		assert(not c:isDrawing() and #sent == before and fingerprint(c.routes) == fixed)
		local first = if width == 320 then "guardGate" else "holdKeep"
		local second = if first == "guardGate" then "holdKeep" else "guardGate"
		press(first)
		press(second)
		assert(#sent == before + 1 and c.busy and sent[#sent].defensePlan == first)
		callbacks[#sent]({ok = false, message = "Try the post again"})
		assert(not c.result and not c.busy and c.status == "Try the post again")
		for _, post in { first, second } do
			press(post)
			local submitted = sent[#sent]
			local key = post .. wave
			assert(submitted.kind == "practiceSiege" and submitted.defensePlan == post)
			assert(fingerprint(submitted.routes) == fixed)
			if width == 320 then plans[key] = submitted end
			local draft = build(c, width)
			assert(not find(draft, "PracticeSiege"):FindFirstChild("ElinVision"), "Comparison visible before both replies")
			if results then callbacks[#sent]({ok = true, practiceSiege = results[key]})
			else callbacks[#sent](accepted(c)) end
		end
		assert(#sent == before + 3)
		press(first)
		assert(#sent == before + 3 and c.result == c.trial.drill.records[first])
		if results then
			assert(c.status:find("Gate 17") and c.status:find("Keep 16"))
			assert(c.status:find(if wave == 1 then "KEEP, step 12" else "WALL, step 5"), c.status)
			local replay = build(c, width)
			assert(not text(replay, "The practice fort is yours.") and not text(replay, "Break the gate first.")
				and not text(replay, "Turn along the wall"), "An attacker instruction reached Elin's defending player")
			assert(text(replay, "Guard gate   /   " .. (if wave == 1 then "Fell" else "Held")))
			assert(text(replay, "Hold keep   /   " .. (if wave == 1 then "Held" else "Fell")))
			local sculpture = find(replay, "ElinVision")
			assert(not sculpture.Active and text(replay, "Shield = held. Bent hinge = breached."))
			assert(find(replay, "guardGate").Parent.LayoutOrder < sculpture.LayoutOrder
				and sculpture.LayoutOrder < find(replay, "PracticeStatus").Parent.LayoutOrder
				and find(replay, "DefenseChange").LayoutOrder < 0, "Elin's comparison got separated from its two posts")
			local hinge, shield = find(sculpture, "BentHinge"), find(sculpture, "ShieldFace")
			assert((hinge.CFrame.X < 0) == (wave == 1) and hinge.CFrame.X * shield.CFrame.X < 0)
			omitArt = true
			local plain = build(c, width)
			assert(not text(plain, "Shield = held") and find(plain, "DefenseChange") and text(plain, "Gate 17"))
			omitArt = false
			replay = build(c, width)
			local previous = find(replay, "DefenseChange")
			assert(text(replay, "Show first change") and dimension(previous, "Y", 700) >= 44)
			previous.Activated:Fire()
			local step = if wave == 1 then 12 else 5
			for _, post in { first, second, first } do
				press(post)
				local view = build(c, width)
				drainTasks()
				local event = results[post .. wave].phaseEvents[step]
				assert(c.revealedEvents == step and c.result == c.trial.drill.records[post])
				local observed = if event.code == "siegeWon" then "Enough attackers reached the keep doors." else event.text
				assert(text(view, "Full report") and text(view, observed) and not text(view, "The practice fort is yours."))
				assert(find(find(view, "ElinVision"), "BentHinge").CFrame.X == hinge.CFrame.X)
				assert(not text(view, "moving to the next stage") and not text(view, "Face the second army"))
				assert(not text(view, "FORT TAKEN") and not text(view, "FORT HELD"))
				assert(not text(view, "Gate 17") and not text(view, "Keep 16"))
				local marker = find(view, "ServerEvent")
				assert(math.abs(marker.Position.X.Scale - event.position.x / 100) < 0.001)
				assert(math.abs(marker.Position.Y.Scale - (1 - event.position.y / 100)) < 0.001)
				if wave == 2 then
					assert(find(view, "GateState").Text == (if post == "guardGate" then "SHUT" else "OPEN"))
					assert(not text(view, results[post .. wave].phaseEvents[step + 1].text))
				end
			end
			previous.Activated:Fire()
			assert(c.revealedEvents == step and c.trial.drill.focus, "stale view replaced the comparison")
			press("DefenseChange")
			assert(not c.trial.drill.focus and c.revealedEvents == #c.result.phaseEvents)
			assert(text(build(c, width), "Keep 16") and #sent == before + 3)
		end
		if wave == 1 then
			assert(not text(build(c, width), "Take the night watch"))
			press("NextWave")
		end
	end
	if results then
		local count = #sent
		local oldReports = fingerprint(c.trial.waves)
		local firstScout = if width == 320 then 1 else 2
		local captain, visits = { Name = "TrainDefense" }, 0
		if width == 320 then c.originPrompt = captain end
		local function returnToElin(prompt)
			assert(prompt == captain)
			visits += 1
			c:hide()
		end
		local watch = find(build(c, width), "NightWatch")
		watch.Activated:Fire()
		for call = 1, 2 do
			local wave = if call == 1 then firstScout else 3 - firstScout
			local function scout()
				local view = build(c, width)
				assert(c.trial.drill.watch == call and c.trial.drill.wave == wave)
				assert(not c.result and c.revealedEvents == 0)
				assert(text(view, "Practice only") and text(view, "NIGHT WATCH"))
				assert(text(view, if wave == 1 then "Vanguard boots" else "Bows and horses"))
				assert(not text(view, "Held") and not text(view, "Fell") and not text(view, "Gate 17"))
				assert(not text(view, "First change") and not text(view, "DAWN AT RING FORT"))
				assert(not find(view, "PracticeSiege"):FindFirstChild("ElinVision"))
				assert(find(view, "guardGate").Parent.LayoutOrder < 0 and find(view, "PracticeStatus").Parent.LayoutOrder < 0)
				assert(not text(view, "Hear the second scout") and find(view, "GateState").Text == "GATE")
				return view
			end
			local view = scout()
			watch.Activated:Fire() -- Prior call or wave cannot restart the watch.
			local win = if wave == 1 then "holdKeep" else "guardGate"
			local lose = if wave == 1 then "guardGate" else "holdKeep"
			local old = find(view, lose)
			c:_submit()
			assert(not c.busy and #sent == count)
			if width == 320 then
				old.Activated:Fire()
				local retry = build(c, width, nil, returnToElin)
				assert(not text(retry, "Return to Elin"))
				assert(text(retry, "Try the other post") and text(retry, "FORT TAKEN"))
				assert(not text(retry, "The practice fort is yours.") and not text(retry, "Hear the second scout"))
				assert(c.result == results[lose .. wave] and not text(retry, "DAWN AT RING FORT"))
				assert(not text(retry, "Pause") and #sent == count)
			end
			local rejoin = build(c, 232)
			rejoin.CanvasPosition = roblox.Vector2.new(0, 164)
			find(rejoin, win).Activated:Fire()
			assert(rejoin.CanvasPosition.Y == 0, "the old report scroll hid the scout's verdict")
			omitArt = width == 390
			local review = build(c, 232, nil, returnToElin)
			assert((text(review, "Return to Elin") ~= nil) == (call == 2 and width == 320))
			old.Activated:Fire()
			assert(c.result == results[win .. wave] and text(review, "FORT HELD"))
			assert(text(review, if wave == 1 then "last line" else "No one got through"))
			assert(text(review, "attackers lost") and not text(review, "followed the other squads"))
			assert((text(review, "DAWN AT RING FORT") ~= nil) == (call == 2))
			assert(not text(review, "Try the other post") and not text(review, "Take the night watch"))
			assert(#sent == count and oldReports == fingerprint(c.trial.waves))
			omitArt = false
			if call == 1 then press("NextScout") end
		end
		if width == 390 then
			press("ResetPracticeSiege")
			assert(c.trial.drill.wave == 1 and not c.result and not c.trial.waves[2] and not c.trial.drill.watch)
			press("BackToWar")
			assert(visits == 0)
		else
			local old = find(build(c, width, nil, returnToElin), "ReturnToElin")
			local fresh = find(build(c, width, nil, returnToElin), "ReturnToElin")
			assert(dimension(fresh, "Y", 700) >= 44)
			old.Activated:Fire()
			assert(visits == 0)
			fresh.Activated:Fire()
			fresh.Activated:Fire()
			assert(visits == 1)
		end
		assert(#sent == count and not c.trial and not c.result and not c.originPrompt and fingerprint(c:_request()) == original)
		assert(c:beginDefense())
		pass("Elin's night watch, " .. width .. "px, two scouts from the original reports, no extra dispatch")
	else
		assert(not text(build(c, width), "Take the night watch"), "inconclusive reports opened the watch")
	end
	press("ResetPracticeSiege")
	assert(c.trial.drill.wave == 1 and not c.result and not c.trial.waves[2] and not c.trial.drill.watch)
	if results then
		for _, wrong in {results.guardGate2, results.holdKeep1, {}, {phaseEvents = {}}} do
			press("guardGate")
			callbacks[#sent]({ok = true, practiceSiege = wrong})
			assert(not c.result and not c.busy and not next(c.trial.drill.records))
		end
	end
	press("guardGate")
	local reply = accepted(c)
	press("BackToWar")
	callbacks[#sent](reply)
	assert(not c.trial and not c.busy and not c.result and fingerprint(c:_request()) == original)
	drainTasks()
end
pass("Elin's two defense drills, both post orders, interruption, cached comparison and preserved free practice")

do
	if results then
		-- A changed wall event, not a victory flag or a predicted path,
		-- supplies the testimony. No time index is fixed by the artwork.
		local first, gate = results.first, results.gate
		local review = require("../src/client/PracticeReview")
		local function report(a, b)
			return trialModule.testimony(a, b, review.compare(a, b, Config.SQUADS))
		end
		local proof = assert(report(first, gate))
		assert(proof.step == 9 and proof.eastTower == 6 and proof.gate == 4)
		assert(not report(first, results.westTower) and not report(first, first) and not report(gate, first))
		local function copy(t) return serde.decode("json", fingerprint(t)) end
		for _, breakIt in {
			function(t) t.validated.routes.riders = first.validated.routes.riders end,
			function(t) t.phaseEvents[6].code = "objectiveHeld" end,
			function(t) t.phaseEvents[9].position.x += 1 end,
			function(t) t.phaseEvents[9].squad = "archers" end,
			function(t) t.phaseEvents[9].code = "blockedAtWall" end,
			function(t) t.phaseEvents[1].text = "Earlier change" end,
			function(t) t.phaseEvents[10] = t.phaseEvents[9] end,
			function(t) t.phaseEvents[10] = t.phaseEvents[4] end,
			function(t) t.phaseEvents[4].feature = "westTower" end,
			function(t) t.mode = "another" end,
			function(t) t.outcome = "defenderWin" end,
		} do
			local damaged = copy(gate)
			breakIt(damaged)
			assert(not report(first, damaged), "unrelated evidence opened Arthur’s Bolt")
		end
		local a, b = copy(first), copy(gate)
		table.insert(a.phaseEvents, 1, copy(a.phaseEvents[1]))
		table.insert(b.phaseEvents, 1, copy(b.phaseEvents[1]))
		local shifted = assert(report(a, b))
		assert(shifted.step == proof.step+1 and shifted.gate == proof.gate+1 and shifted.eastTower == proof.eastTower+1)
	end
end

if collecting then print("PLANS " .. serde.encode("json", plans)) end
if results then print("ACTUAL REPLIES VERIFIED") end

print("---- " .. scenarios .. " practice client scenarios passed (runtime stubs, not Studio or phone proof) ----")
