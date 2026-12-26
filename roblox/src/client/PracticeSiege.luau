--!strict
-- Touch-first route planner for the stateless practice siege. This draws the
-- board and collects intent; only the external world server can validate and
-- resolve an attempt. It never calls or changes the production BattleScene.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local shared = ReplicatedStorage:WaitForChild("WorldShared")
local Config = require(shared:WaitForChild("PracticeSiegeConfig"))

local Review = require(script.Parent:WaitForChild("PracticeReview"))
local Drill = require(script.Parent:WaitForChild("DefenseDrill"))
local Trial = require(script.Parent:WaitForChild("MerlinTrial"))
local Flight = require(script.Parent:WaitForChild("KestrelRun"))
local Effigy = require(script.Parent:WaitForChild("MerlinEffigy"))

local PracticeSiege = {}
local Controller = {}
Controller.__index = Controller

type Point = { x: number, y: number }
type Route = { Point }
type Submit = (request: { [string]: any }, finished: (result: any) -> (), current: () -> boolean) -> ()

local function copyPoint(point: Point): Point
	return { x = point.x, y = point.y }
end

local function copyRoutes(routes: any): { [string]: Route }
	local copied: { [string]: Route } = {}
	for _, squad in Config.SQUADS do
		copied[squad.id] = {}
		for _, point in ((routes and routes[squad.id]) or {}) do
			table.insert(copied[squad.id], copyPoint(point))
		end
	end
	return copied
end

local function copyObjectives(objectives: any): { [string]: string }
	local copied: { [string]: string } = {}
	for _, squad in Config.SQUADS do
		copied[squad.id] = tostring((objectives and objectives[squad.id]) or squad.defaultObjective)
	end
	return copied
end

local function colorFrom(triple: { number }): Color3
	return Color3.fromRGB(triple[1], triple[2], triple[3])
end

-- Optional artwork must never prevent loading the planner, showing the
-- report or casting Echo. Do not wait on it during ordinary practice.
local function mountVision(root: Frame, events: any, shown: number, width: number, pulse: boolean)
	local module = script.Parent:FindFirstChild("RingFortVision")
	if module and module:IsA("ModuleScript") then
		require(module).mount(root, Config, events, shown, width, pulse)
	end
end

local function pointDistance(left: Point, right: Point): number
	local dx = left.x - right.x
	local dy = left.y - right.y
	return math.sqrt(dx * dx + dy * dy)
end

-- Display geometry only. These helpers never calculate a siege outcome.
function PracticeSiege.layout(viewportWidth: number): { [string]: number }
	local panelWidth = math.max(1, math.min(340, math.floor(viewportWidth) - 16))
	local contentWidth = math.max(1, panelWidth - 12)
	return {
		panelWidth = panelWidth,
		contentWidth = contentWidth,
		squadButtonWidth = (contentWidth - 12) / 3,
		halfButtonWidth = (contentWidth - 6) / 2,
		canvasHeight = contentWidth,
		controlHeight = 44,
	}
end

local function segmentDistance(point: Point, first: Point, last: Point): number
	local dx, dy = last.x - first.x, last.y - first.y
	local length = dx * dx + dy * dy
	local along = if length == 0 then 0 else math.clamp(((point.x - first.x) * dx + (point.y - first.y) * dy) / length, 0, 1)
	return pointDistance(point, { x = first.x + along * dx, y = first.y + along * dy })
end

function PracticeSiege.simplifyRoute(points: Route, maximum: number, protectedPoint: Point?): Route
	local function same(a: Point, b: Point): boolean
		return a.x == b.x and a.y == b.y
	end
	local route: Route = {}
	for _, point in points do
		local previous = route[#route]
		if not previous or not same(point, previous) then
			table.insert(route, copyPoint(point))
		end
	end
	local limit = math.max(3, maximum)
	while #route > limit do
		-- Retain one visit to the assigned target and the last touch of
		-- GATE. The latter is how a squad gets off the wall after a tower.
		local target: number? = nil
		local gate: number? = nil
		for index, point in route do
			if protectedPoint and not target and same(point, protectedPoint) then target = index end
			if limit >= 4 and same(point, Config.GATE) then gate = index end
		end
		local removeIndex, smallest = 2, math.huge
		for index = 2, #route - 1 do
			if index == target or index == gate then continue end
			local before, after = route[index - 1], route[index + 1]
			if same(before, after) then
				-- A short correction out and back costs two slots.
				removeIndex = index
				break
			end
			local errorSize = segmentDistance(route[index], before, after)
			if errorSize < smallest then
				removeIndex, smallest = index, errorSize
			end
		end
		table.remove(route, removeIndex)
		if same(route[removeIndex - 1], route[removeIndex]) then
			-- Joining equal neighbours creates an invalid zero-length leg.
			table.remove(route, removeIndex)
		end
	end
	return route
end

local function label(parent: Instance, text: string, size: number, bold: boolean?): TextLabel
	local item = Instance.new("TextLabel")
	item.Size = UDim2.new(1, 0, 0, 0)
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.BackgroundTransparency = 1
	item.Font = if bold then Enum.Font.GothamBold else Enum.Font.Gotham
	item.TextColor3 = Color3.fromRGB(240, 235, 220)
	item.TextSize = size
	item.TextWrapped = true
	item.TextXAlignment = Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Top
	item.Text = text
	item.Parent = parent
	return item
end

local function button(parent: Instance, text: string, color: Color3, activated: () -> ()): TextButton
	local item = Instance.new("TextButton")
	item.Name = text
	item.Size = UDim2.new(1, 0, 0, 44)
	item.BackgroundColor3 = color
	item.TextColor3 = Color3.new(1, 1, 1)
	item.Font = Enum.Font.GothamBold
	item.TextSize = 14
	item.TextWrapped = true
	item.Text = text
	item.Parent = parent
	item.Activated:Connect(activated)
	return item
end

local function row(parent: Instance, height: number): Frame
	local item = Instance.new("Frame")
	item.Size = UDim2.new(1, 0, 0, height)
	item.BackgroundTransparency = 1
	item.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = item
	return item
end

-- Caption the ride on the carving, which may differ from the draft on
-- the map. Use the recorded wall decision, never the selected landing.
local function rideCaption(event: any, prefix: string): string
	if event.code == "enteredFort" then return prefix .. "inside via GATE" end
	local point = event.position
	if typeof(point) == "table" then
		for _, id in Trial.anchors do
			local mark = assert(Config.objective(id))
			if mark.position.x == point.x and mark.position.y == point.y then
				return prefix .. "stopped at " .. mark.short
			end
		end
	end
	return prefix .. "stopped at wall"
end

-- Miniature route strips share a scale and the same open space at the
-- gate. End each trace at its recorded decision, never at the planned keep.
local function drawRide(item: TextButton, event: any, before: boolean)
	local color = if before then Color3.fromRGB(163, 220, 242) else Color3.fromRGB(255, 224, 130)
	local entered = event.code == "enteredFort"
	local x = 0.5 + (event.position.x - Config.GATE.x) * 0.30 / (Config.EAST_TOWER.x - Config.GATE.x)
	local function mark(name: string, left: number, top: number, span: number, width: number, height: number, tint: Color3)
		local bar = Instance.new("Frame")
		bar.Name, bar.BackgroundColor3, bar.BorderSizePixel = name, tint, 0
		bar.Position, bar.Size = UDim2.new(left, -width / 2, 0, top), UDim2.new(span, width, 0, height)
		bar.Active, bar.Parent = false, item
	end
	local stone = Color3.fromRGB(182, 171, 153)
	mark("Wall", 0.1, 30, 0.31, 0, 5, stone)
	mark("Wall", 0.59, 30, 0.31, 0, 5, stone)
	mark("Approach", 0.8, 43, 0, 3, 10, color)
	if x < 0.8 then mark("Turn", x, 42, 0.8 - x, 3, 3, color) end
	if entered then
		mark("Through", x, 24, 0, 3, 20, color)
		mark("Entered", x, 21, 0, 8, 7, color)
	else
		mark("Stopped", x, 39, 0, 9, 8, color)
	end
	local caption = Instance.new("TextLabel")
	caption.Size, caption.Position = UDim2.new(1, 0, 0, 19), UDim2.fromOffset(0, 54)
	caption.BackgroundTransparency, caption.TextColor3 = 1, color
	caption.Font, caption.TextSize = Enum.Font.GothamBold, 13
	caption.Text = if entered then "Inside" else "Stopped"
	caption.Parent = item
end

local function card(parent: Instance, color: Color3?): Frame
	local item = Instance.new("Frame")
	item.Size = UDim2.new(1, 0, 0, 0)
	item.AutomaticSize = Enum.AutomaticSize.Y
	item.BackgroundColor3 = color or Color3.fromRGB(34, 34, 44)
	item.BackgroundTransparency = 0.06
	item.Parent = parent
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = item
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = item
	return item
end

local function boardPosition(point: Point): UDim2
	return UDim2.fromScale(point.x / Config.GRID_SIZE, 1 - point.y / Config.GRID_SIZE)
end

local function feature(parent: Instance, name: string, point: Point, color: Color3, width: number, height: number): Frame
	local item = Instance.new("Frame")
	item.Name = name
	item.AnchorPoint = Vector2.new(0.5, 0.5)
	item.Position = boardPosition(point)
	item.Size = UDim2.fromOffset(width, height)
	item.BackgroundColor3 = color
	item.BorderSizePixel = 0
	item.Parent = parent
	return item
end

local function routePointToPixels(canvas: GuiObject, point: Point): Vector2
	return Vector2.new(
		point.x / Config.GRID_SIZE * canvas.AbsoluteSize.X,
		(1 - point.y / Config.GRID_SIZE) * canvas.AbsoluteSize.Y
	)
end

local function line(parent: Instance, first: Vector2, second: Vector2, color: Color3, thickness: number)
	local delta = second - first
	local segment = Instance.new("Frame")
	segment.Name = "RouteSegment"
	segment.AnchorPoint = Vector2.new(0.5, 0.5)
	segment.Position = UDim2.fromOffset((first.X + second.X) / 2, (first.Y + second.Y) / 2)
	segment.Size = UDim2.fromOffset(math.max(delta.Magnitude, 1), thickness)
	segment.Rotation = math.deg(math.atan2(delta.Y, delta.X))
	segment.BackgroundColor3 = color
	segment.BorderSizePixel = 0
	segment.ZIndex = 4
	segment.Parent = parent
end

function PracticeSiege.new(submit: Submit, refresh: () -> ()): any
	local routes, objectives = Config.defaults()
	return setmetatable({
		submit = submit,
		refresh = refresh,
		routes = routes,
		objectives = objectives,
		selectedSquad = Config.SQUADS[1].id,
		trial = nil,
		bends = {},
		originPrompt = nil :: ProximityPrompt?,
		saved = nil,
		tapMode = false,
		uiRevision = 0,
		status = "Choose a squad, then draw from its flag through its target to the keep.",
		busy = false,
		visible = false,
		requestToken = 0,
		result = nil,
		revealedEvents = 0,
		replayToken = 0,
		canvas = nil,
		routeLayer = nil,
		drawing = false,
		activeInput = nil,
		moveConnection = nil,
		endConnection = nil,
		scroll = nil,
		statusLabel = nil,
		stroke = nil,
	}, Controller)
end

function Controller:_disconnectDrawing()
	if self.dragBackup then
		local previous = self.dragBackup
		self.routes[previous.id] = previous.route
		self.status, self.result = previous.status, previous.result
		self.revealedEvents = previous.revealedEvents
		if self.result then self.manual = true end
		self.dragBackup = nil
	end
	self.stroke = nil
	if self.focusConnection then self.focusConnection:Disconnect(); self.focusConnection = nil end
	self.drawing = false
	self.activeInput = nil
	if self.scroll and self.scroll.Parent then
		self.scroll.ScrollingEnabled = true
	end
	if self.moveConnection then
		self.moveConnection:Disconnect()
		self.moveConnection = nil
	end
	if self.endConnection then
		self.endConnection:Disconnect()
		self.endConnection = nil
	end
end

function Controller:cancelDrawing()
	self:_disconnectDrawing()
end

function Controller:isDrawing(): boolean
	return self.drawing
end

function Controller:beginTrial(source: Model?)
	-- Keep the player's ordinary draft and results completely independent.
	if self.trial or self.drawing or self.busy then return false end
	self.saved = {
		routes = self.routes, objectives = self.objectives, selectedSquad = self.selectedSquad,
		status = self.status, result = self.result, tapMode = self.tapMode, revealedEvents = self.revealedEvents, bends = self.bends,
	}
	self:reset()
	self.trial = Trial.new()
	self.trial.source = source
	self.status = "A memory of Ring Fort. No city troops or rewards."
	self.selectedSquad = "riders"
	return true
end

function Controller:_setTurn(site: Point)
	local flight = self.trial.flight
	local turn = Flight.point(site)
	if not turn then return end
	local current = self.routes.vanguard[2]
	if flight.started and turn.x == current.x and turn.y == current.y then return end
	flight.started = true
	if flight.reading then flight.previous = flight.reading end
	flight.reading = nil
	self.routes, self.objectives = Flight.plan(turn, Trial)
	self.result, self.revealedEvents = nil, 0
	self.status = if flight.previous then "The dots trace your last line. Fly the new one to compare."
		else "The gold rings show bow range. Can you give the Riders time to silence EAST?"
end

function Controller:beginFlight(): boolean
	if not self:beginTrial(nil) then return false end
	self.trial.flight = {}
	self.selectedSquad = "vanguard"
	self:_setTurn(Flight.turns[1])
	return true
end

function Controller:_defend(wave: number)
	if self.busy or self.drawing or not self.trial then return end
	if wave == 1 then self.trial.waves = {} end
	self.trial.page, self.trial.proof = nil, nil
	self.trial.drill = Drill.new()
	self.trial.waves[wave] = self.trial.drill.records
	self.trial.drill.wave = wave
	self.trial.anchor, self.trial.review, self.trial.account = nil, nil, nil
	self.trial.prediction, self.trial.showFirst = nil, nil
	self.routes, self.objectives = Drill.orders(wave, Config, Trial)
	self.result = nil
	self.status = "Choose a post, then try the other one."
	self.revealedEvents = 0
	if self.scroll then self.scroll.CanvasPosition = Vector2.zero end
	self.replayToken += 1
	self.requestToken += 1
end

-- No submission here. The scout brings back one of the two attacks
-- already resolved during this visit. Leave and Elin takes her keys back.
function Controller:_watch(wave: number, call: number)
	local drill = Drill.new()
	drill.wave, drill.records = wave, self.trial.waves[wave]
	self.trial.drill = drill
	self.trial.drill.watch = call
	self.routes, self.objectives = Drill.orders(wave, Config, Trial)
	self.result, self.revealedEvents = nil, 0
	self.status = Drill.call(wave)
	self.requestToken += 1
	self.replayToken += 1
	if self.scroll then self.scroll.CanvasPosition = Vector2.zero end
	self.refresh()
end

function Controller:beginDefense()
	if not self:beginTrial(nil) then return false end
	self:_defend(1)
	return true
end

function Controller:hide()
	-- A reset or a switch to Elin keeps the same physical lesson. Leaving
	-- it must not bind a later War Table visit to the old prompt.
	self.originPrompt = nil
	self.walk, self.reportOffset = nil, nil
	self.uiRevision += 1
	if self.trial then
		local saved = self.saved
		self.routes, self.objectives = saved.routes, saved.objectives
		self.selectedSquad, self.status = saved.selectedSquad, saved.status
		self.result, self.tapMode = saved.result, saved.tapMode
		self.revealedEvents, self.bends = saved.revealedEvents, saved.bends
		self.trial, self.saved = nil, nil
		self.busy = false
	end
	self:_disconnectDrawing()
	self.visible = false
	self.requestToken += 1
	self.replayToken += 1
	if self.busy then
		self.status = "Practice closed. Try this plan again when you return."
	end
	self.busy = false
	-- A closed replay cannot advance. Keep the exact cursor for Next.
	self.manual = self.result ~= nil
	self.lastAccepted, self.comparison = nil, nil
	self.canvas, self.routeLayer, self.statusLabel, self.scroll = nil, nil, nil, nil
end

function Controller:_showStatus()
	if self.statusLabel and self.statusLabel.Parent then
		self.statusLabel.Text = self.status
	end
end

function Controller:_aim(id: string)
	local trial = self.trial
	-- A board tap releases its gesture before aiming. A shortcut from a
	-- second finger must not replace the report under an active swipe.
	if not trial or trial.drill or not trial.first or self.busy or self.drawing or not self.visible then return end
	trial.page, trial.proof = nil, nil
	trial.anchor, trial.last, trial.echo = id, nil, nil
	trial.pulse = false
	trial.prediction, trial.showFirst = nil, nil
	trial.review, trial.account = nil, nil
	self.routes, self.objectives = Trial.plan(id)
	self.result = nil
	self.replayToken += 1
	self.status = if id == "eastTower" then "Hold at EAST. The riders keep their first route."
		else "One new turn. All other orders stay the same."
	self.refresh()
end

function Controller:_rewind()
	local trial = self.trial
	if not trial or trial.drill or self.drawing or not trial.first or not self.visible then return end
	self.requestToken += 1
	self.replayToken += 1
	self.busy = false
	trial.page, trial.proof = nil, nil
	trial.anchor, trial.last, trial.echo = nil, nil, nil
	trial.pulse = true
	trial.prediction, trial.showFirst = nil, nil
	trial.review = nil
	self.routes, self.objectives = Trial.plan(nil)
	self.result, self.revealedEvents = trial.first, #trial.first.phaseEvents
	local event = Trial.wall(trial.first)
	self.status = "Time unwinds. " .. (if event then event.text else "The first vision returns.")
	trial.account = self.status
	self.refresh()
end

-- The map shows only the selected approach up to the reported stop.
-- Keep attempted lines inside the courtyard out of a failed crossing.
local function approach(route: Route, crossing: Point): Route
	local trace: Route = {}
	for _, point in route do
		if point.y > Config.FRONT_WALL_Y then break end
		table.insert(trace, point)
	end
	local last = trace[#trace]
	if not last or last.x ~= crossing.x or last.y ~= crossing.y then table.insert(trace, crossing) end
	return trace
end

local function mountWall(root: Frame, events: any, step: number, width: number)
	local module = script.Parent:FindFirstChild("WallWitness")
	if module and module:IsA("ModuleScript") then
		require(module).mount(root, Config, events, step, width, false)
	end
end

function Controller:_wallPage(root: Frame, current: () -> boolean)
	local walk, report = self.walk, self.result
	local id, events = walk.id, report.phaseEvents
	local squad = assert(Config.squad(id))
	local step = walk.steps[id]
	local event = events[step]
	local choices = row(root, 44)
	for index, unit in Config.SQUADS do
		local at = walk.steps[unit.id]
		if not at then continue end
		local word = if events[at].code == "enteredFort" then "Inside" else "Stopped"
		local item = button(choices, unit.label .. "\n" .. word,
			if unit.id == id then colorFrom(unit.color) else Color3.fromRGB(40, 51, 65), function()
				if unit.id == id or not current() then return end
				walk.id = unit.id
				self.uiRevision += 1
				self.refresh()
			end)
		item.Name, item.LayoutOrder = "Wall_" .. unit.id, index
		item.Size, item.TextSize = UDim2.new(1 / #Config.SQUADS, -4, 1, 0), 12
	end
	local ok = pcall(mountWall, root, events, step, self.scroll.AbsoluteSize.X - 12)
	if not ok then
		local partial = root:FindFirstChild("WallWitness")
		if partial then partial:Destroy() end
	end
	local lost = if event.casualties and event.casualties > 0 then "   ·   " .. event.casualties .. " lost here" else ""
	local line = label(root, "Practice   /   Step " .. step .. lost, 13, true)
	line.TextColor3 = Color3.fromRGB(243, 209, 134)
	label(root, event.text, 14).Name = "WallAccount"
	local function leave(edit: boolean, change: any?)
		if not current() then return end
		self.uiRevision += 1
		self.walk = nil
		if edit then
			self.selectedSquad = id
			self.scroll.CanvasPosition = Vector2.zero
		else
			self.reportOffset = walk.offset
		end
		if change then
			self.bends[id] = { before = self.routes[id], after = change }
			self.routes[id] = copyRoutes(change.routes)[id]
			self.status = squad.label .. " turn at GATE added. Review the new line before trying it."
			self.result, self.revealedEvents = nil, 0
		end
		self.refresh()
	end
	if walk.shortfall then label(root, walk.shortfall, 14) end
	local change = Review.bend(report, walk, Config)
	if change then
		local bend = button(root, "Add GATE turn for " .. squad.label, Color3.fromRGB(50, 86, 72), function()
			leave(true, change)
		end)
		bend.Name = "AddGateTurn"
	end
	local actions = row(root, 44)
	local back = button(actions, "Full report", Color3.fromRGB(57, 62, 76), function() leave(false) end)
	local edit = button(actions, "Edit " .. squad.label, Color3.fromRGB(100, 71, 43), function() leave(true) end)
	back.Name, edit.Name = "WallReport", "WallEdit"
	back.Size, edit.Size = UDim2.new(.5, -3, 1, 0), UDim2.new(.5, -3, 1, 0)
end

function Controller:_drawRoutes()
	local canvas = self.canvas
	local layer = self.routeLayer
	if not canvas or not layer or not canvas.Parent or not layer.Parent then
		return
	end
	for _, child in layer:GetChildren() do
		child:Destroy()
	end
	if canvas.AbsoluteSize.X < 1 or canvas.AbsoluteSize.Y < 1 then
		return
	end
	-- Reset the board first so stepping backwards restores tower fire and walls.
	do
		for _, objective in Config.OBJECTIVES do
			local structure = canvas:FindFirstChild(objective.id)
			if structure and structure:IsA("Frame") then
				local caption = structure:FindFirstChild("BarricadeState") or structure:FindFirstChild("GateState")
				if caption and caption:IsA("TextLabel") then caption.Text = objective.short end
				structure.BackgroundColor3 = if objective.id == "keep" then Color3.fromRGB(178, 151, 96)
					elseif objective.id == "barricade" then Color3.fromRGB(105, 72, 45)
					else Color3.fromRGB(158, 148, 128)
			end
			local range = canvas:FindFirstChild(objective.id .. "Range")
			if range and range:IsA("Frame") then range.Visible = true end
		end
	end
	local walk = self.walk
	local banner = self.trial and self.trial.banner
	local shown = if walk then walk.steps[walk.id] else self.revealedEvents
	for _, squad in Config.SQUADS do
		if (walk and walk.id ~= squad.id) or (banner and squad.id ~= "archers") then continue end
		local color = colorFrom(squad.color)
		local route = self.routes[squad.id] or {}
		if walk or (banner and banner.reading and not banner.reading.entered) then
			route = approach(route, self.result.phaseEvents[shown].position)
		end
		for index = 2, #route do
			line(layer, routePointToPixels(canvas, route[index - 1]), routePointToPixels(canvas, route[index]), color, 5)
		end
		for index, point in route do
			local marker = feature(layer, squad.id .. "Point" .. index, point, color, if index == 1 then 16 else 12, if index == 1 then 16 else 12)
			marker.ZIndex = 5
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = marker
		end
	end
	if self.trial and self.trial.flight then
		local old = self.trial.flight.previous
		local route = self.routes.vanguard
		if old then
			local points = { route[1], old.point, route[3] }
			for i = 1, 2 do
				local a, b = points[i], points[i+1]
				for j = 1, 9 do
					local speck = feature(layer, "OldLine", {
						x = a.x + (b.x-a.x)*j/10, y = a.y + (b.y-a.y)*j/10,
					}, Color3.fromRGB(230, 240, 216), 3, 3)
					speck.ZIndex = 6
				end
			end
		end
		-- A gilded bird sits on the one turn the player can move.
		local bird = feature(layer, "Kestrel", route[2], Color3.fromRGB(243, 158, 60), 7, 15)
		bird.ZIndex = 7
		local edge = Instance.new("UIStroke")
		edge.Thickness, edge.Color, edge.Parent = 2, Color3.fromRGB(63, 36, 24), bird
		for _, side in { -1, 1 } do
			local wing = feature(layer, "KestrelWing", route[2], Color3.fromRGB(255, 225, 135), 11, 5)
			wing.Position += UDim2.fromOffset(side*7, -2)
			wing.Rotation, wing.ZIndex = -side*27, 8
		end
	end
	if not banner and self.trial and self.trial.anchor then
		local anchor = assert(Config.objective(self.trial.anchor)).position
		local origin = Config.EAST_TOWER
		local gold = Color3.fromRGB(255, 223, 123)
		-- Underline the chosen leg on the approach side. A bow into the
		-- courtyard suggested a breach even when the riders held at EAST.
		-- The 38px offset clears the 30px replay rim and the flags below.
		local intervals = if anchor.x == origin.x then 0 elseif anchor.x == Config.GATE.x then 6 else 12
		for i = 0, intervals do
			local t = i / math.max(1, intervals)
			local size = if i == intervals then 8 else 3
			local spark = feature(layer, "Waylight" .. i, {
				x = origin.x + (anchor.x - origin.x) * t, y = origin.y,
			}, gold, size, size)
			spark.Position += UDim2.fromOffset(0, 38)
			spark.Rotation, spark.ZIndex = 45, 7
		end
	end
	local events = self.result and self.result.phaseEvents
	if typeof(events) == "table" then
		for index = 1, math.min(shown, #events) do
			local event = events[index]
			if event.feature == "gate" then
				local gate = canvas:FindFirstChild("gate")
				local caption = gate and gate:FindFirstChild("GateState")
				if caption and caption:IsA("TextLabel") then
					if event.code == "objectiveWon" then
						caption.Text = "OPEN"
					elseif event.code == "objectiveHeld" or event.code == "objectiveSkipped" then
						caption.Text = "SHUT"
					end
				end
			end
			if event.code == "objectiveWon" and typeof(event.feature) == "string" then
				local structure = canvas:FindFirstChild(event.feature)
				if structure and structure:IsA("Frame") then
					structure.BackgroundColor3 = Color3.fromRGB(103, 170, 113)
					local caption = structure:FindFirstChild("BarricadeState")
					if caption and caption:IsA("TextLabel") then caption.Text = "CLEAR" end
				end
				local range = canvas:FindFirstChild(event.feature .. "Range")
				if range and range:IsA("Frame") then
					range.Visible = false
				end
			end
		end
	end
	local current = typeof(events) == "table" and events[shown] or nil
	if self.trial and not banner and not self.trial.drill and not self.trial.flight and not self.trial.echo and self.result then
		current = Trial.wall(self.result) or current
	end
	if current and typeof(current.position) == "table" then
		local review = if self.trial then self.trial.review else self.comparison
		if not walk and not banner and review and review.jump == shown and review.previous then
			local before = feature(layer, "EarlierEvent", review.previous, Color3.fromRGB(163, 220, 242), 28, 28)
			before.BackgroundTransparency, before.Rotation, before.ZIndex = 1, 45, 6
			local stroke = Instance.new("UIStroke")
			stroke.Color, stroke.Thickness, stroke.Parent = before.BackgroundColor3, 3, before
		end
		local marker = feature(layer, "ServerEvent", current.position, Color3.fromRGB(255, 244, 166), 54, 54)
		marker.BackgroundTransparency = 1
		local rim = Instance.new("UIStroke")
		rim.Color, rim.Thickness = marker.BackgroundColor3, 3
		rim.Parent = marker
		marker.ZIndex = 6
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = marker
	end
end

function Controller:_pointFromInput(input: InputObject): Point?
	local canvas = self.canvas
	if not canvas or canvas.AbsoluteSize.X < 1 or canvas.AbsoluteSize.Y < 1 then
		return nil
	end
	local localX = math.clamp(input.Position.X - canvas.AbsolutePosition.X, 0, canvas.AbsoluteSize.X)
	local localY = math.clamp(input.Position.Y - canvas.AbsolutePosition.Y, 0, canvas.AbsoluteSize.Y)
	return Config.snapPoint(
		localX / canvas.AbsoluteSize.X * Config.GRID_SIZE,
		(1 - localY / canvas.AbsoluteSize.Y) * Config.GRID_SIZE
	)
end

function Controller:_recordPoint(point: Point)
	local stroke = self.stroke
	if not stroke then
		return
	end
	-- Only an explicit GATE touch may correct a one-step rise on the
	-- horizontal tower-to-gate run. Otherwise monotonic clamping pushes
	-- the gate behind the wall. A larger detour stays exactly as drawn.
	local gate = Config.GATE
	if point.x == gate.x and point.y == gate.y and stroke[#stroke].y == gate.y + Config.GRID_STEP then
		local tower = if stroke[#stroke].x < gate.x then Config.WEST_TOWER else Config.EAST_TOWER
		local left, right = math.min(tower.x, gate.x), math.max(tower.x, gate.x)
		for i = #stroke, 1, -1 do
			local sample = stroke[i]
			if sample.y < gate.y or sample.x < left or sample.x > right then break end
			if sample.x == tower.x and sample.y == tower.y then
				for j = #stroke, i + 1, -1 do stroke[j] = nil end
				break
			end
		end
	end
	local previous = stroke[#stroke]
	point.y = math.clamp(math.max(point.y, previous.y), previous.y, Config.KEEP.y)
	if point.x == previous.x and point.y == previous.y then
		return
	end
	table.insert(stroke, copyPoint(point))
	local objective = assert(Config.objective(self.objectives[self.selectedSquad]))
	-- Keep the target vertex when smoothing a touch stroke to six route points.
	-- This prevents early movement samples from silently erasing the tower turn.
	self.stroke = PracticeSiege.simplifyRoute(stroke, 24, objective.position)
	-- Reserve a final point only if lifting would still need to add KEEP.
	local atKeep = point.x == Config.KEEP.x and point.y == Config.KEEP.y
	local budget = if atKeep then Config.MAX_ROUTE_POINTS else Config.MAX_ROUTE_POINTS - 1
	self.routes[self.selectedSquad] = PracticeSiege.simplifyRoute(self.stroke, budget, objective.position)
	self.result = nil
	self.status = "Drawing " .. tostring(Config.squad(self.selectedSquad).label) .. " — lift to finish at the keep."
	self:_showStatus()
	self:_drawRoutes()
end

function Controller:_finishRoute()
	local route = self.routes[self.selectedSquad]
	if not route then
		return
	end
	local keep = { x = Config.KEEP.x, y = Config.KEEP.y }
	local last = route[#route]
	if last.x ~= keep.x or last.y ~= keep.y then
		table.insert(route, keep)
	end
	self.dragBackup = nil
	self.status = tostring(Config.squad(self.selectedSquad).label) .. " route ends at the keep."
	self:_disconnectDrawing()
	self:_showStatus()
	self:_drawRoutes()
	self.refresh()
end

function Controller:_waypoint(point: Point)
	local route = self.routes[self.selectedSquad]
	if #route < 2 then
		self.status = "Clear this route and try again."
	elseif point.y <= Config.DEPLOYMENT_MAX_Y then
		self.status = "Tap above the flags to add a turn."
	elseif point.y >= Config.KEEP.y then
		self.status = "The last line already goes to the keep."
	elseif point.y < route[#route - 1].y then
		self.status = "That turn goes backwards. Undo the last turn first."
	elseif pointDistance(point, route[#route - 1]) == 0 then
		self.status = "That turn is already marked."
	elseif #route >= Config.MAX_ROUTE_POINTS then
		self.status = "Six points used. Undo a turn to make room."
	else
		table.insert(route, #route, copyPoint(point))
		self.replayToken += 1
		self.result = nil
		self.status = string.format("Turn added. %d of 6 points. Tap again or try the plan.", #route)
	end
	self.refresh()
end

function Controller:_beginDrawing(input: InputObject)
	if self.walk or self.busy or self.drawing or not self.visible then
		return
	end
	local banner = self.trial and self.trial.banner
	if (self.trial and self.trial.drill) or (banner and banner.reading) then return end
	local first = self:_pointFromInput(input)
	if not first then return end
	local tap = self.trial ~= nil or self.tapMode
	local touch = input.UserInputType == Enum.UserInputType.Touch
	local squad = assert(Config.squad(self.selectedSquad))
	if not tap and touch then
		-- On a phone, swiping the rest of the board scrolls the sheet.
		-- Only the selected 44px deployment handle captures a drawing.
		local start = routePointToPixels(self.canvas, squad.start)
		local size = self.canvas.AbsoluteSize
		-- The painted flag is at 95% of the board height. Move its hit
		-- rectangle inside the edge without moving the actual deployment.
		local left = math.clamp(start.X - 22, 0, math.max(0, size.X - 44))
		local top = math.clamp(start.Y - 22, 0, math.max(0, size.Y - 44))
		local at = Vector2.new(input.Position.X, input.Position.Y) - self.canvas.AbsolutePosition
		if at.X < left or at.X > left + 44 or at.Y < top or at.Y > top + 44 then return end
	end
	self:_disconnectDrawing()
	self.drawing, self.activeInput = true, input
	local revealedAtPress = self.revealedEvents
	local x0, y0 = input.Position.X, input.Position.Y
	local bend, place
	if banner then
		local origin = self.canvas.AbsolutePosition
		bend, place = banner:hit(self.canvas, x0-origin.X, y0-origin.Y)
	end
	local moved = false
	local function track(event: InputObject)
		if math.abs(event.Position.X - x0) > 9 or math.abs(event.Position.Y - y0) > 9 then moved = true end
	end
	local function abort()
		if self.activeInput ~= input then return end
		self:_disconnectDrawing()
		self.refresh()
	end
	self.focusConnection = UserInputService.WindowFocusReleased:Connect(abort)
	if not tap then
		self.dragBackup = {
			id = squad.id, route = self.routes[squad.id], result = self.result, status = self.status,
			revealedEvents = self.revealedEvents,
		}
		self.routes[squad.id] = { copyPoint(squad.start) }
		self.stroke = { copyPoint(squad.start) }
		self.result = nil
		self.replayToken += 1
		if self.scroll then self.scroll.ScrollingEnabled = false end
		if not touch and first.y > Config.DEPLOYMENT_MAX_Y then self:_recordPoint(first) end
	end
	self.moveConnection = UserInputService.InputChanged:Connect(function(changed)
		if self.activeInput ~= input then return end
		if touch then
			if changed ~= input then return end
		elseif changed.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		if changed.UserInputState == Enum.UserInputState.Cancel then abort(); return end
		track(changed)
		if tap or (touch and not moved) then return end
		local point = self:_pointFromInput(changed)
		if point and point.y > Config.DEPLOYMENT_MAX_Y then self:_recordPoint(point) end
	end)
	self.endConnection = UserInputService.InputEnded:Connect(function(ended)
		local matches = if touch then ended == input else ended.UserInputType == Enum.UserInputType.MouseButton1
		if not matches or self.activeInput ~= input then return end
		if ended.UserInputState == Enum.UserInputState.Cancel then abort(); return end
		track(ended)
		if tap then
			self:_disconnectDrawing()
			if moved then
				-- The table defers redraws during a gesture. Catch up on a
				-- replay that advanced, leaving ordinary scrolling alone.
				if self.revealedEvents ~= revealedAtPress then self.refresh() end
				return
			end
			if banner then
				if bend and place then banner.pick(bend, place) end
			elseif self.trial and self.trial.flight then
				local allowed = self.trial.flight.allowed
				if not allowed or allowed() then
					self:_setTurn(first)
					self.refresh()
				end
			elseif self.trial then
				local id = Trial.landing(first)
				if id then self:_aim(id) end
			else
				self:_waypoint(first)
			end
			return
		end
		if not moved then abort(); return end
		local point = self:_pointFromInput(ended)
		if point and point.y > Config.DEPLOYMENT_MAX_Y then self:_recordPoint(point) end
		if #self.routes[squad.id] == 1 then abort(); return end
		self:_finishRoute()
	end)
end

function Controller:_request(): { [string]: any }
	return {
		kind = "practiceSiege",
		version = Config.VERSION,
		routes = copyRoutes(self.routes),
		objectives = copyObjectives(self.objectives),
		defensePlan = if self.trial and self.trial.flight then "towerCrossfire"
			elseif self.trial and self.trial.drill then self.trial.drill.post else Config.DEFENSE_PLAN,
	}
end

function Controller:_acceptResult(result: any)
	self.busy = false
	local banner = self.trial and self.trial.banner
	if banner then
		local report = if type(result) == "table" and result.ok == true then result.practiceSiege else nil
		if Drill.matches(report, self:_request(), Config) and banner:accept(report) then
			self.result, self.revealedEvents = report, banner.reading.step
		else
			banner.problem = "No matching report. Both turns are saved. Try casting again."
		end
		if self.scroll then self.scroll.CanvasPosition = Vector2.zero end
		self.refresh()
		return
	end
	if typeof(result) ~= "table" or result.ok ~= true or typeof(result.practiceSiege) ~= "table"
		or typeof(result.practiceSiege.phaseEvents) ~= "table" then
		self.status = tostring((typeof(result) == "table" and result.message) or "The realm did not return practice results.")
		self.result = nil
		self.refresh()
		return
	end
	if self.trial and self.trial.flight then
		local flight, report = self.trial.flight, result.practiceSiege
		local reading = if Drill.matches(report, self:_request(), Config) then Flight.read(report, Config) else nil
		if reading then
			self.result, self.revealedEvents = report, reading.step
			flight.reading, self.status = reading, reading.line
		else
			self.status = "That report does not match this flight. Try the line again."
		end
		self.refresh()
		return
	end
	if self.trial and self.trial.drill and not Drill.matches(result.practiceSiege, self:_request(), Config) then
		self.result = nil
		self.status = "That report does not match this attack. Try the post again."
		self.refresh()
		return
	end
	self.result = result.practiceSiege
	if typeof(self.result.validated) == "table" then
		self.routes = copyRoutes(self.result.validated.routes)
		self.objectives = copyObjectives(self.result.validated.objectives)
	end
	if self.trial then
		local drill = self.trial.drill
		if drill then
			drill.records[drill.post] = self.result
			self.status = Drill.describe(drill, self.result, Review)
		else
			self.status = Trial.read(self.trial, self.result)
			self.trial.account = self.status
			self.trial.pulse = true
			self.trial.review = if self.trial.last then Review.compare(self.trial.first, self.result, Config.SQUADS) else nil
			self.trial.proof = Trial.testimony(self.trial.first, self.trial.last, self.trial.review)
		end
		self.revealedEvents = #self.result.phaseEvents
		self.refresh()
		return
	end
	self.comparison = Review.compare(self.lastAccepted, self.result, Config.SQUADS)
	self.lastAccepted = self.result
	self.status = "The realm accepted the plan. Reading the assault in order…"
	self.revealedEvents = 0
	self.manual = false
	self.replayToken += 1
	local token = self.replayToken
	self.refresh()
	local events = self.result.phaseEvents
	if typeof(events) ~= "table" then
		return
	end
	task.spawn(function()
		for index = 1, #events do
			task.wait(if index == 1 then 0.2 else 0.55)
			if self.replayToken ~= token or self.result == nil or not self.visible then
				return
			end
			self.revealedEvents = index
			self.status = events[index].text
			self.refresh()
		end
		if self.replayToken == token then
			self.status = if self.result.outcome == "attackerWin"
				then "Practice fort taken. Change a target or route and try again."
				else "The practice fort held. Read the reasons, adjust the plan, and retry."
			self.refresh()
		end
	end)
end

function Controller:_seek(index: number)
	if self.walk or self.trial or self.busy or self.drawing or not self.result or not self.visible then return end
	local events = self.result.phaseEvents
	if #events == 0 then return end
	self.manual = true
	self.replayToken += 1
	self.revealedEvents = math.clamp(index, 1, #events)
	self.status = events[self.revealedEvents].text
	self.refresh()
end

function Controller:_submit()
	if self.walk or self.busy or self.drawing or not self.visible then
		return
	end
	if self.trial and self.trial.banner then
		if not self.trial.banner:ready() then return end
	elseif self.trial and self.trial.flight then
		if self.trial.flight.reading then return end
	elseif self.trial and self.trial.drill then
		if self.trial.drill.watch or not self.trial.drill.post then return end
	elseif self.trial and self.trial.first and (not self.trial.anchor or self.trial.last) then
		return
	end
	local request = self:_request()
	local valid, problem = Config.validateRequest({
		version = request.version,
		routes = request.routes,
		objectives = request.objectives,
		defensePlan = request.defensePlan,
	})
	if not valid then
		self.status = problem or "Finish all three routes first."
		self.result = nil
		self.refresh()
		return
	end
	self.busy = true
	if self.trial and self.trial.banner then self.trial.banner.problem = nil end
	self.status = if self.trial and self.trial.flight then "Toma is watching the Vanguard…"
		elseif self.trial and self.trial.drill then "Testing the defense…"
		elseif self.trial then "The bell hangs still. Waiting for the vision…" else "The realm is checking this practice plan…"
	self.result = nil
	self.replayToken += 1
	self.requestToken += 1
	local requestToken = self.requestToken
	self.refresh()
	local function current(): boolean
		return self.requestToken == requestToken and self.visible and self.busy
	end
	local function finished(result: any)
		if current() then self:_acceptResult(result) end
	end
	local ok = pcall(function()
		self.submit(request, finished, current)
	end)
	if not ok then
		finished({ ok = false, message = "The realm did not answer. Your routes are saved; try again." })
	end
	task.delay(30, function()
		finished({ ok = false, message = "The realm took too long. Your routes are saved; try again." })
	end)
end

function Controller:reset()
	self:_disconnectDrawing()
	self.lastAccepted, self.comparison = nil, nil
	self.walk, self.bends, self.reportOffset = nil, {}, nil
	self.routes, self.objectives = Config.defaults()
	self.tapMode = false
	self.selectedSquad = Config.SQUADS[1].id
	self.status = "Routes reset. Choose a squad and draw another plan."
	self.busy = false
	self.result = nil
	self.revealedEvents = 0
	self.replayToken += 1
	self.requestToken += 1
end

-- Arthur's Bolt is a private reading of the two completed reports. Turn
-- the page without starting another siege, losing the map or leaving War.
function Controller:_turnBolt(page: any)
	if page then
		local prior = self.trial.page
		page.motion = if prior and prior.bolt == page.bolt then prior.motion else { age = 0 }
	end
	self.trial.page = page
	self.uiRevision += 1
	if self.scroll then self.scroll.CanvasPosition = Vector2.zero end
	self.refresh()
end

local function boltArt(parent: Frame, page: any, width: number, shown: () -> boolean): boolean
	local module = script.Parent:FindFirstChild("ArthurVision")
	if not module or not module:IsA("ModuleScript") or width < 212 then return false end
	return require(module).mount(parent, page, width, shown, page.motion)
end

-- From Arthur’s testimony to a third, independently editable route.
-- Hide and Back each restore the right layer of the two saved plans.
local function lastBanner(report: any): any?
	local module = script.Parent:FindFirstChild("LastBanner")
	if not module or not module:IsA("ModuleScript") then return nil end
	return require(module).new(report, Config)
end

function Controller:_takeBanner(banner: any)
	banner.home = {
		routes = self.routes, objectives = self.objectives, selected = self.selectedSquad,
		status = self.status, result = self.result, shown = self.revealedEvents,
	}
	self.trial.banner = banner
	self.selectedSquad = "archers"
	self.result, self.revealedEvents = nil, 0
	self.routes = copyRoutes(banner:routes())
	self.uiRevision += 1
	self.scroll.CanvasPosition = Vector2.zero
	self.refresh()
end

function Controller:_bannerPage(root: Frame, banner: any, stillHere: (() -> boolean)?)
	local trial, scroll, revision = self.trial, self.scroll, self.uiRevision
	local function ready()
		return self.uiRevision == revision and self.visible and self.trial == trial and trial.banner == banner
			and not self.busy and not self.drawing and (not stillHere or stillHere())
	end
	local function top()
		self.uiRevision += 1
		scroll.CanvasPosition = Vector2.zero
		self.refresh()
	end
	local function choose(r: number, c: number)
		if not ready() or not banner:choose(r, c) then return end
		self.routes = copyRoutes(banner:routes())
		self.uiRevision += 1
		self.refresh()
	end
	banner.pick = choose
	local reading = banner.reading
	if not reading then
		label(root, "MERLIN   /   THE LAST BANNER", 15, true)
		label(root, "Practice only. Your city troops are safe.", 13)
		label(root, "“I see two banners, Merlin. Where are my Archers?”", 15, true)
		label(root, "Keep the other squads on course. Turn the gold line at the wall, then skirt the brown barricade.", 14)
		for r, words in { { "West", "Gate", "East" }, { "Left", "Middle", "Right" } } do
			label(root, if r == 1 then "1   Turn inward at the wall" else "2   Cross the courtyard", 14, true)
			local choices = row(root, 44)
			for c, word in words do
				local picked = banner.choices[r] == c
				local item = button(choices, (if picked then "✓ " else "") .. word,
					if picked then Color3.fromRGB(124, 82, 36) else Color3.fromRGB(43, 60, 80), function() choose(r,c) end)
				item.Name, item.LayoutOrder = "Bend" .. r .. c, c
				item.Size, item.TextSize = UDim2.new(1/3, -4, 1, 0), 13
				item.Active, item.AutoButtonColor = not self.busy, not self.busy
			end
		end
	else
		local title, line, score = banner:account()
		label(root, "PRACTICE   /   " .. string.upper(title), 15, true)
		if not reading.entered then
			pcall(mountWall, root, reading.report.phaseEvents, reading.step, scroll.AbsoluteSize.X - 12)
		else
			local holder = Instance.new("Frame")
			holder.Name, holder.Size = "BannerStage", UDim2.new(1, 0, 0, 132)
			holder.BackgroundTransparency, holder.Parent = 1, root
			local function shown(): boolean
				if self.uiRevision ~= revision or not self.visible or not holder.Parent or not scroll.Parent then return false end
				local y = holder.AbsolutePosition.Y - scroll.AbsolutePosition.Y
				local h = scroll.AbsoluteSize.Y
				return h > 0 and math.min(h,y+132) - math.max(y,0) >= math.min(132,h)*0.9
			end
			local ok, mounted = pcall(function()
				local module = script.Parent:FindFirstChild("LastBannerScene")
				return module and require(module).mount(holder, Config, reading.report, scroll.AbsoluteSize.X - 12, shown, reading.motion)
			end)
			if not ok or not mounted then holder:Destroy() end
		end
		label(root, score, 15, true).Name = "BannerScore"
		label(root, line, 14)
		label(root, reading.event.text, 14).Name = "BannerReason"
	end
	local actions = row(root, 44)
	actions.LayoutOrder = if reading then 0 else 1
	local main = if reading then "Change line" elseif self.busy then "Casting…" else "Cast Waylight"
	local enabled = not self.busy and (reading ~= nil or banner:ready())
	local cast = button(actions, main, if enabled then Color3.fromRGB(82, 63, 133) else Color3.fromRGB(55, 55, 64), function()
		if not enabled or not ready() then return end
		if reading then
			banner:retry()
			self.result, self.revealedEvents = nil, 0
			top()
		else
			scroll.CanvasPosition = Vector2.zero
			self:_submit()
		end
	end)
	cast.Name, cast.Active, cast.AutoButtonColor = if reading then "RetryBanner" else "CastBanner", enabled, enabled
	local back = button(actions, "Back to Arthur", Color3.fromRGB(47, 82, 75), function()
		if not ready() then return end
		local home = banner.home
		self.routes, self.objectives, self.selectedSquad = home.routes, home.objectives, home.selected
		self.status, self.result, self.revealedEvents = home.status, home.result, home.shown
		trial.banner = nil
		top()
	end)
	back.Name, back.Active, back.AutoButtonColor = "LeaveBanner", not self.busy, not self.busy
	back.Size, cast.Size = UDim2.new(.5, -3, 1, 0), UDim2.new(.5, -3, 1, 0)
	if banner.problem or self.busy then
		local note = label(root, if self.busy then "Waiting for the practice report…" else banner.problem, 14, true)
		note.Name, note.LayoutOrder = "BannerNotice", -1
		note.TextColor3 = Color3.fromRGB(247, 212, 148)
	end
end

function Controller:_showBolt(root: Frame, board: Frame?, current: () -> boolean, onBack: () -> ())
	local trial, scroll, revision = self.trial, self.scroll, self.uiRevision
	local page = trial.page
	local function ready()
		return self.uiRevision == revision and trial.page == page and current()
	end
	local function choose(id: string)
		if not ready() then return end
		local nextPage = Trial.boltPage(trial.proof, page.bolt, id)
		if nextPage then self:_turnBolt(nextPage) end
	end
	label(root, "MERLIN    /    ARTHUR’S BOLT", 15, true)
	label(root, "Practice only. No orders or rewards.", 13)
	local line = label(root, page.line, 15)
	line.Name = "ArthurLine"
	local question = label(root, page.question, 15, true)
	question.Name = "ArthurQuestion"
	question.TextColor3 = Color3.fromRGB(248, 211, 136)
	if page.bolt ~= "gift" then
		local wall = page.bolt == "proof"
		local options = if wall then Trial.anchors else { "gate", "eastTower", "riders" }
		local choices = row(root, if wall then 70 else 48)
		for index, id in options do
			local name = if wall then assert(Config.objective(id)).short
				elseif id == "gate" then "Gate" elseif id == "eastTower" then "Tower" else "Riders"
			local pick = button(choices, name, Color3.fromRGB(49, 65, 84), function() choose(id) end)
			pick.Name, pick.LayoutOrder = "Bolt_" .. id, index
			pick.Size = UDim2.new(1/3, -4, 1, 0)
			if wall then
				-- A broken line at the gate. Towers have solid stone below
				-- their merlons. The entire labelled tile is the tap target.
				pick.TextYAlignment = Enum.TextYAlignment.Bottom
				local function stone(x: number, y: number, w: number, h: number)
					local block = Instance.new("Frame")
					block.Name = "Masonry"
					block.Position, block.Size = UDim2.new(0.5, x, 0, y), UDim2.fromOffset(w, h)
					block.BorderSizePixel, block.Active = 0, false
					block.BackgroundColor3 = Color3.fromRGB(206, 199, 181)
					block.Parent = pick
				end
				if id == "gate" then
					stone(-21, 11, 42, 7)
					stone(-21, 18, 10, 24)
					stone(11, 18, 10, 24)
				else
					stone(-17, 17, 34, 25)
					for x = -17, 9, 13 do stone(x, 10, 8, 7) end
				end
			end
		end
	else
		local account = card(root, Color3.fromRGB(31, 56, 59))
		label(account, "First ride   /   EAST   ·   stopped", 14, true)
		label(account, "Waylight   /   GATE   ·   inside", 14, true)
		label(account, trial.review.score, 14)
		local ok, banner = pcall(lastBanner, self.result)
		if ok and banner then
			local accept = button(root, "Lead the Archers   ·   Last Banner", Color3.fromRGB(113, 77, 34), function()
				if ready() then self:_takeBanner(banner) end
			end)
			accept.Name = "TakeBanner"
		end
	end

	-- Use the idle square beside the text in landscape. In portrait the
	-- scene follows the decision and starts when the player scrolls to it.
	local holder = Instance.new("Frame")
	holder.Name, holder.BackgroundColor3 = "ArthurBoard", Color3.fromRGB(26, 34, 49)
	holder.Size = UDim2.new(1, 0, 0, 132)
	if board then holder.Position = UDim2.new(0, 0, 0.5, -66) end
	holder.Parent = board or root
	local function shown(): boolean
		if self.uiRevision ~= revision or not self.visible or not holder.Parent or not scroll.Parent then return false end
		if board then return board.Parent ~= nil and board.AbsoluteSize.Y >= 132 end
		local y = holder.AbsolutePosition.Y - scroll.AbsolutePosition.Y
		local viewport = scroll.AbsoluteSize.Y
		return viewport > 0 and math.min(y+132,viewport)-math.max(y,0) >= math.min(132,viewport)*0.9
	end
	local width = if board then board.Size.X.Offset else scroll.AbsoluteSize.X - 12
	local ok, mounted = pcall(boltArt, holder, page, width, shown)
	if not ok or not mounted then holder:Destroy() end
	if page.bolt == "gift" then
		local repeatStory = button(root, "Tell it again", Color3.fromRGB(65, 58, 105), function()
			if ready() then self:_turnBolt(Trial.boltPage(trial.proof, "offer")) end
		end)
		repeatStory.Name = "RepeatBolt"
	end
	local close = button(root, "Back to the two rides", Color3.fromRGB(45, 83, 78), function()
		if ready() then self:_turnBolt(nil) end
	end)
	close.Name = "LeaveBolt"
	local war = button(root, "Back to War", Color3.fromRGB(65, 42, 35), function()
		if ready() then onBack() end
	end)
	war.Name = "BackToWar"
end

function Controller:build(parent: ScrollingFrame, onBack: () -> (), board: Frame?,
	returnToElin: ((ProximityPrompt) -> ())?, stillHere: (() -> boolean)?, hang: (() -> ())?)
	self:_disconnectDrawing()
	self.canvas = nil
	self.routeLayer = nil
	self.visible = true
	self.scroll = parent
	self.uiRevision += 1
	local revision = self.uiRevision

	local root = Instance.new("Frame")
	root.Name = "PracticeSiege"
	root.Size = UDim2.new(1, -12, 0, 0)
	root.AutomaticSize = Enum.AutomaticSize.Y
	root.BackgroundTransparency = 1
	root.Parent = parent
	local rootLayout = Instance.new("UIListLayout")
	rootLayout.Padding = UDim.new(0, 7)
	rootLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rootLayout.Parent = root

	local walk, record = self.walk, self.result
	local selected = assert(Config.squad(if walk then walk.id else self.selectedSquad))
	local chosen = assert(Config.objective(self.objectives[selected.id]))
	local function canWalk(): boolean
		return self.uiRevision == revision and self.visible and not self.trial and self.result == record
			and self.walk == walk and not self.busy and not self.drawing and (not stillHere or stillHere())
	end
	local trial = self.trial
	local flight = trial and trial.flight
	local banner = trial and trial.banner
	local drill = trial and trial.drill
	local echoPaused = trial and not drill and self.result and self.revealedEvents < #self.result.phaseEvents
	local function mayRead(): boolean
		return self.uiRevision == revision and self.visible and self.trial == trial and not self.busy and not self.drawing
			and trial and trial.proof ~= nil and trial.last == self.result and not drill and not echoPaused
			and (not stillHere or stillHere())
	end
	if trial and trial.page and trial.proof and not banner and not drill then
		self:_showBolt(root, board, mayRead, onBack)
		return
	end
	if banner then
		self:_bannerPage(root, banner, stillHere)
	elseif flight then
		label(root, "TOMA   /   KESTREL RUN", 16, true).LayoutOrder = -3
		label(root, "Practice troops only. Lead the red Vanguard to GATE clear of both towers.", 14, true).LayoutOrder = -2
		label(root, "Tap the light strip above the flags to move the bird, or pick a turn.", 14).LayoutOrder = -1
	elseif drill then
		local name = if drill.watch then "NIGHT WATCH    /    " .. drill.watch else "CAPTAIN ELIN    /    WAVE " .. drill.wave
		label(root, name .. " OF 2", 16, true).LayoutOrder = -12
		if not drill.watch then label(root, Drill.brief(drill.wave), 14).LayoutOrder = -11 end
		label(root, "Practice only. Your city troops are safe.", 13).LayoutOrder = -10
		if drill.watch then
			local report = card(root, Color3.fromRGB(29, 35, 43))
			report.LayoutOrder = -9
			local note = label(report, self.status, 14, true)
			note.Name, self.statusLabel = "PracticeStatus", note
			if self.result and self.result.outcome == "defenderWin" and drill.watch == 2 then
				label(report, "DAWN AT RING FORT", 16, true).TextColor3 = Color3.fromRGB(255, 215, 145)
				label(report, "Elin turns the bent hinge in her palm. “I kept it to remember the night I chose wrong. You read them both. The next watch is yours.”", 14)
				local origin = self.originPrompt
				if origin and origin.Name == "TrainDefense" and returnToElin then
					local leave = button(report, "Return to Elin", Color3.fromRGB(43, 94, 83), function()
						if self.uiRevision == revision and self.originPrompt == origin and not self.drawing then returnToElin(origin) end
					end)
					leave.Name, leave.LayoutOrder = "ReturnToElin", 1
				end
			end
		end
	elseif trial then
		label(root, "MERLIN    /    THE GATE THAT STOOD", 15, true)
		local scene = row(root, 86)
		local portrait = Instance.new("Frame")
		portrait.Name, portrait.LayoutOrder = "Caster", 1
		portrait.Size = UDim2.fromOffset(78, 86)
		portrait.BackgroundColor3 = Color3.fromRGB(36, 45, 71)
		portrait.Parent = scene
		Effigy.mount(portrait, trial.source, self.busy)
		local guidance = if echoPaused then "Echo holds this moment. Choose End to see the whole vision." else Trial.prompt(trial)
		local prompt = label(scene, guidance, 14, true)
		prompt.LayoutOrder = 2
		prompt.Size = UDim2.new(1, -84, 1, 0)
		prompt.TextYAlignment = Enum.TextYAlignment.Center
		label(root, "You are Merlin. Practice only. No real troops spent.", 13)
	elseif walk then
		self:_wallPage(root, canWalk)
	else
		label(root, "PRACTICE SIEGE", 17, true)
		label(root, "You attack with practice troops. Your city troops are safe.", 14, true)
		local force = Config.FORCES
		label(root, string.format("%d Vanguard   ·   %d Archers   ·   %d Riders", force.vanguard, force.archers, force.riders), 14)
		label(root, if self.tapMode then "Clear a route to start over. Tap each turn. The last line joins the keep."
			elseif board then "Drag from the lit flag through its marked target. Lift to reach the keep. Scroll here for orders."
			else "Drag from the lit flag through its marked target. Lift to reach the keep. Swipe elsewhere to scroll.", 14)
		label(root, "The enemy guards GATE. Clearing a tower stops its fire. Only the open gate lets troops in. Dodge the brown barricade.", 13)

		local squadRow = row(root, 44)
		for index, squad in Config.SQUADS do
			local item = button(squadRow, squad.label, if squad.id == self.selectedSquad then colorFrom(squad.color) else Color3.fromRGB(48, 48, 58), function()
				if self.uiRevision ~= revision or self.busy or self.drawing then return end
				self.selectedSquad = squad.id
				if not self.result then
					self.status = if self.tapMode then "Clear route to start over, then tap each turn." else "Draw " .. squad.label .. " through " .. tostring(Config.objective(self.objectives[squad.id]).label) .. "."
				end
				self.refresh()
			end)
			item.LayoutOrder = index
			item.Size = UDim2.new(1 / #Config.SQUADS, -4, 1, 0)
		end

		local target = button(root, "Target: " .. chosen.label .. "  ·  Tap to change", Color3.fromRGB(70, 58, 40), function()
			if self.uiRevision ~= revision or self.busy or self.drawing then return end
			local index = Config.objectiveIndex(self.objectives[self.selectedSquad]) % #Config.OBJECTIVES + 1
			local nextObjective = Config.OBJECTIVES[index]
			self.objectives[self.selectedSquad] = nextObjective.id
			self.routes[self.selectedSquad] = Config.defaultRoute(self.selectedSquad, nextObjective.id)
			self.result = nil
			self.replayToken += 1
			self.status = selected.label .. " now aims for " .. nextObjective.label .. ". Its route was reset through that target."
			self.refresh()
		end)
		target.Name = "ObjectiveButton"

		local mode = button(root, if self.tapMode then "Tap turns   /   Switch to drawing" else "Drawing   /   Switch to tap turns", Color3.fromRGB(45, 70, 76), function()
			if self.busy or self.drawing or self.uiRevision ~= revision then return end
			self.tapMode = not self.tapMode
			if not self.result then
				self.status = if self.tapMode then "Clear route to start over. Tap each turn. The keep is linked for you."
					else "Draw through your target. Lift to join the keep."
			end
			self.refresh()
		end)
		mode.Name = "ToggleWaypoints"
	end

	-- Flatten the rotated route segments inside one clipped board. Ordinary
	-- Frame clipping can let rotated children escape over the scrolling tabs.
	local canvas = Instance.new("CanvasGroup")
	canvas.Name = "RouteCanvas"
	canvas.Size = if board then UDim2.fromScale(1, 1) else UDim2.new(1, 0, 0, math.max(1, parent.AbsoluteSize.X - 12))
	canvas.BackgroundColor3 = Color3.fromRGB(82, 102, 66)
	canvas.BorderSizePixel = 0
	canvas.ClipsDescendants = true
	canvas.Active = not walk and not (banner and banner.reading)
	canvas.Parent = board or root
	self.canvas = canvas
	local function resizeCanvas()
		if not board and canvas.Parent and canvas.AbsoluteSize.X > 0 then
			canvas.Size = UDim2.new(1, 0, 0, canvas.AbsoluteSize.X)
		end
	end

	if flight then
		local strip = feature(canvas, "FlightLane", {x=50,y=20}, Color3.fromRGB(255,255,217), 1, 1)
		strip.Size, strip.BackgroundTransparency = UDim2.fromScale(.94,.14), .76
		for _, side in {-1,1} do
			local trim = feature(canvas,"LaneEdge",{x=50,y=20+7*side},Color3.fromRGB(248,246,207),1,1)
			trim.Size, trim.BackgroundTransparency = UDim2.new(.94,0,0,1),.32
		end
	end
	for towerId, tower in { westTower = Config.WEST_TOWER, eastTower = Config.EAST_TOWER } do
		local range = feature(canvas, towerId .. "Range", tower, Color3.fromRGB(220, 171, 71), 1, 1)
		range.Size = UDim2.fromScale(tower.range * 2 / Config.GRID_SIZE, tower.range * 2 / Config.GRID_SIZE)
		range.BackgroundTransparency = 0.76
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = range
	end

	-- Leave a visible gap only where squads can enter. A cleared tower
	-- loses its range circle, but its section of stone remains in place.
	local half = Config.GATE.openingHalfWidth
	for _, side in { -1, 1 } do
		local edge = Config.GATE.x + side * half
		local boundary = if side < 0 then 0 else Config.GRID_SIZE
		local wall = feature(canvas, if side < 0 then "WestWall" else "EastWall",
			{ x = (edge + boundary) / 2, y = Config.FRONT_WALL_Y }, Color3.fromRGB(143, 139, 125), 1, 8)
		wall.Size = UDim2.new(math.abs(boundary - edge) / Config.GRID_SIZE, 0, 0, 8)
		wall.ZIndex = 1
		local post = feature(canvas, "GatePost", { x = edge, y = Config.FRONT_WALL_Y }, Color3.fromRGB(250, 222, 149), 4, 36)
		post.ZIndex = 3
	end
	for _, objective in Config.OBJECTIVES do
		local featureColor = if objective.id == "keep" then Color3.fromRGB(178, 151, 96)
			elseif objective.id == "barricade" then Color3.fromRGB(105, 72, 45)
			else Color3.fromRGB(158, 148, 128)
		local marker = feature(canvas, objective.id, objective.position, featureColor, 45, 28)
		-- The resolver charges only path length inside this rectangle.
		-- A fixed-size label here used to cover most of the safe margin.
		if objective.id == "barricade" then
			local area = Config.BARRICADE
			marker.Size = UDim2.fromScale((area.maximum.x - area.minimum.x) / Config.GRID_SIZE,
				(area.maximum.y - area.minimum.y) / Config.GRID_SIZE)
		end
		marker.ZIndex = 5
		if not trial and objective.id == chosen.id then
			local edge = Instance.new("UIStroke")
			edge.Name = "AssignedTarget"
			edge.Thickness, edge.Color = 3, Color3.fromRGB(255, 229, 147)
			edge.Parent = marker
		end
		if objective.id == "westTower" or objective.id == "eastTower" then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = marker
		end
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Font = Enum.Font.GothamBold
		text.TextColor3 = Color3.fromRGB(25, 24, 23)
		text.TextSize = 12
		text.Text = objective.short
		if objective.id == "gate" then text.Name = "GateState" end
		if objective.id == "barricade" then
			-- The label sits where the middle courtyard handle belongs.
			-- Retain the full brown obstacle and mark its footprint instead.
			if banner and not banner.reading then
				text.Visible = false
				for _, at in { .15, .5, .85 } do
					local post = Instance.new("Frame")
					post.Name, post.Size, post.BorderSizePixel = "Stake", UDim2.new(.12, 0, 1, 0), 0
					post.Position, post.BackgroundColor3 = UDim2.fromScale(at-.06,0), Color3.fromRGB(224, 173, 100)
					post.Active, post.Parent = false, marker
				end
			end
			text.Name = "BarricadeState"
			text.AnchorPoint, text.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0, -4)
			text.Size = UDim2.fromOffset(54, 18)
			text.BackgroundTransparency, text.BorderSizePixel = 0.1, 0
			text.BackgroundColor3, text.TextColor3 = Color3.fromRGB(26, 31, 29), Color3.fromRGB(255, 241, 206)
			local corner = Instance.new("UICorner")
			corner.CornerRadius, corner.Parent = UDim.new(0, 4), text
		end
		text.ZIndex = 3
		text.Parent = marker
	end
	for _, squad in Config.SQUADS do
		if (walk and walk.id ~= squad.id) or (banner and squad.id ~= "archers") then continue end
		local flag = feature(canvas, squad.id .. "Flag", squad.start, colorFrom(squad.color), 22, 22)
		if squad.id == selected.id and not trial then
			-- Keep the outline inside the flag at the short landscape edge.
			local rim = Instance.new("Frame")
			rim.Name, rim.Size = "SelectedFlag", UDim2.fromOffset(18, 18)
			rim.Position, rim.BackgroundTransparency = UDim2.fromOffset(2, 2), 1
			rim.Parent = flag
			local border = Instance.new("UIStroke")
			border.Thickness, border.Color = 2, Color3.fromRGB(255, 229, 147)
			border.Parent = rim
		end
		flag.ZIndex = 6
		local letter = Instance.new("TextLabel")
		letter.Size = UDim2.fromScale(1, 1)
		letter.BackgroundTransparency = 1
		letter.Text = squad.short
		letter.TextColor3 = Color3.new(1, 1, 1)
		letter.Font = Enum.Font.GothamBold
		letter.TextSize = 14
		letter.ZIndex = 6
		letter.Parent = flag
	end

	-- In sibling mode the route layer sits behind the towers. Keep the
	-- six handles above that stone, and let the gold path run beneath.
	if banner then banner:marks(canvas, feature) end
	local routeLayer = Instance.new("Frame")
	routeLayer.Name = "Routes"
	routeLayer.Size = UDim2.fromScale(1, 1)
	routeLayer.BackgroundTransparency = 1
	routeLayer.Active = false
	routeLayer.ZIndex = 4
	routeLayer.Parent = canvas
	self.routeLayer = routeLayer
	canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		resizeCanvas()
		self:_drawRoutes()
	end)
	canvas.InputBegan:Connect(function(input)
		if self.uiRevision ~= revision then return end
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:_beginDrawing(input)
		end
	end)
	task.defer(function()
		if self.canvas == canvas then
			resizeCanvas()
			self:_drawRoutes()
		end
	end)

	if walk or banner then return end
	if flight then
		local function active(): boolean
			return self.uiRevision == revision and self.visible and self.trial == trial and not self.drawing
				and not self.busy and (not stillHere or stillHere())
		end
		flight.allowed = active
		local turns = row(root, 44)
		local current = self.routes.vanguard[2]
		for index, site in Flight.turns do
			local chosen = current.x == site.x and current.y == site.y
			local tint = if chosen then Color3.fromRGB(130, 70, 38) else Color3.fromRGB(45, 76, 63)
			local choice = button(turns, (if chosen then "✓ " else "") .. site.name, tint, function()
				if not active() then return end
				self:_setTurn(site)
				self.refresh()
			end)
			choice.Name, choice.LayoutOrder = "Flight_" .. site.id, index
			choice.Size = UDim2.new(1/3, -4, 1, 0)
		end
		if flight.reading then
			local clear = flight.reading.clear
			local result = label(root, if clear then "CLEAR OF FIRE" else "TRY A NEW TURN", 15, true)
			result.TextColor3 = if clear then Color3.fromRGB(151,235,181) else Color3.fromRGB(255,203,137)
			result.Name = if clear then "FlightBadge" else "FlightHint"
			result.Size = UDim2.new(1,0,0,44)
			result.TextYAlignment = Enum.TextYAlignment.Center
		else
			local fly = button(root, if self.busy then "Flying…" else "Fly this line", Color3.fromRGB(98,67,37), function()
				if active() then self:_submit() end
			end)
			fly.Name, fly.Active = "FlyLine", not self.busy
		end
		local panel = card(root)
		local report = label(panel, self.status, 14, true)
		report.Name, self.statusLabel = "FlightReport", report
		local comparison = Flight.compare(flight.previous, flight.reading)
		if comparison then label(panel, comparison, 14) end
		if self.result then
			local text = if self.result.outcome == "attackerWin" then "Fort taken" else "Fort held"
			label(panel, text .. ". Toma scores only the approach.", 13)
		end
		if hang and flight.reading and flight.reading.clear then
			local stitch = button(root, "Stitch my route", Color3.fromRGB(43,94,83), function()
				if active() then hang() end
			end)
			stitch.Name = "StitchRoute"
			label(root, "Look on the green cloth beside Toma. The thread lasts for this visit.", 13)
		end
		local back = button(root, "Back to War", Color3.fromRGB(65,42,35), function()
			if self.uiRevision == revision and not self.drawing then onBack() end
		end)
		back.Name = "BackToWar"
		return
	end
	if drill then
		local function showRecord(record: any)
			self.result = record
			self.revealedEvents = if drill.focus then drill.focus.step else #record.phaseEvents
			self.status = if drill.focus then drill.focus.title .. "\n" .. drill.focus.lines
				else Drill.describe(drill, record, Review)
			self.refresh()
		end
		local answered = drill.watch and self.result and self.result.outcome == "defenderWin"
		local choices = row(root, 44)
		choices.LayoutOrder = -8
		choices.Visible = not answered
		for index, post in Drill.posts do
			if answered then break end
			local active = drill.post == post.id
			local choice = button(choices, post.label, if active then Color3.fromRGB(131, 81, 39) else Color3.fromRGB(50, 64, 86), function()
				if self.uiRevision ~= revision or self.busy or (stillHere and not stillHere()) then return end
				drill.post = post.id
				local record = drill.records[post.id]
				if drill.watch then
					self.result = record
					self.revealedEvents = #record.phaseEvents
					self.status = Drill.lesson(drill, Review)
					if record.outcome ~= "defenderWin" then self.status ..= "\nTry the other post." end
					if self.scroll then self.scroll.CanvasPosition = Vector2.zero end
					self.refresh()
					return
				end
				if record then
					showRecord(record)
				else
					self:_submit()
				end
			end)
			choice.Name, choice.LayoutOrder = post.id, index
			choice.Size = UDim2.new(0.5, -3, 1, 0)
			choice.Active, choice.AutoButtonColor = not self.busy, not self.busy
		end
		local compared = drill.records.guardGate and drill.records.holdKeep
		if drill.watch then
			if answered and drill.watch == 1 then
				local nextCall = button(root, "Hear the second scout", Color3.fromRGB(43, 94, 83), function()
					if self.uiRevision == revision then self:_watch(3 - drill.wave, 2) end
				end)
				nextCall.Name, nextCall.LayoutOrder = "NextScout", -3
			end
		elseif compared then
			local difference = Drill.difference(drill, Review)
			if difference then
				-- Each side belongs to the button above it. A missing carving
				-- leaves both the comparison and the text account playable.
				local ok, shown = pcall(function()
					local module = script.Parent:FindFirstChild("ElinVision")
					if not module or not module:IsA("ModuleScript") then return nil end
					return require(module).mount(root, drill, difference.step, self.revealedEvents, parent.AbsoluteSize.X - 12)
				end)
				if ok and shown then
					shown.LayoutOrder = -7
					label(root, "Shield = held. Bent hinge = breached.", 13, true).LayoutOrder = -6
				elseif not ok then
					warn("Elin miniature unavailable: " .. tostring(shown))
				end
				local focus = button(root, if drill.focus then "Full report" else "Show first change",
					Color3.fromRGB(65, 58, 105), function()
						if self.uiRevision ~= revision or self.busy or not self.result then return end
						drill.focus = if drill.focus then nil else difference
						showRecord(self.result)
					end)
				focus.Name, focus.LayoutOrder = "DefenseChange", -3
			end
		end
		if compared and not drill.focus and not drill.watch then
			if drill.wave == 2 and Drill.watchable(trial.waves, Review) then
				local watch = button(root, "Take the night watch", Color3.fromRGB(78, 65, 120), function()
					if self.uiRevision ~= revision or self.busy then return end
					self:_watch(if drill.post == "guardGate" then 1 else 2, 1)
				end)
				watch.Name, watch.LayoutOrder = "NightWatch", -2
			end
			local change = button(root, if drill.wave == 1 then "Face the second army" else "Replay the first army", Color3.fromRGB(43, 94, 83), function()
				if self.uiRevision ~= revision or self.busy then return end
				self:_defend(if drill.wave == 1 then 2 else 1)
				self.refresh()
			end)
			change.Name = "NextWave"
			if drill.wave == 1 then change.LayoutOrder = -2 end
		end
	elseif trial then
		if trial.first and self.result then
			local result = self.result
			local steps = Trial.echoes(result)
			if steps.gate and steps.eastTower and steps.riders then
				-- The table preserves scroll across steps. Keep the timeline
				-- before the changing caption, art and two-ride comparison.
				local echoes = row(root, 44)
				for index, choice in { { "gate", "Gate" }, { "eastTower", "East" }, { "riders", "Riders" }, { "end", "End" } } do
					local key = choice[1]
					local step = steps[key]
					local active = trial.echo == key
					local ink = if active then Color3.fromRGB(104, 77, 142) else Color3.fromRGB(56, 56, 91)
					local action = if key == "end" then "End\nEcho" else "Echo\n" .. choice[2]
					local cast = button(echoes, action, ink, function()
						if self.uiRevision ~= revision or self.result ~= result or self.busy or self.drawing then return end
						trial.echo, trial.showFirst = key, nil
						trial.pulse = true
						self.revealedEvents = step
						self.status = if key == "end" then trial.account
							else string.format("Echo   /   %d of %d\n%s", step, #result.phaseEvents, result.phaseEvents[step].text)
						self.refresh()
					end)
					cast.Name, cast.LayoutOrder = "Echo_" .. key, index
					cast.Size = UDim2.new(0.25, -5, 1, 0)
				end
				-- The board, account and draft always belong to the current
				-- plan. Only the carved model can look back to the first ride.
				local previous = trial.last == result and self.revealedEvents >= steps.riders
					and trial.review and trial.review.previous and Trial.echoes(trial.first).riders
				local first = previous and trial.showFirst and trial.echo == "riders"
				local vision = if first then trial.first else result
				if self.revealedEvents >= steps.riders then
					local event = vision.phaseEvents[if first then previous else steps.riders]
					local prefix = if first then "First ride · " elseif previous then "Waylight · " else "Riders "
					local caption = label(root, rideCaption(event, prefix), 14, true)
					caption.Name = "RideCaption"
				else
					label(root, "Cast Echo to revisit the wall.", 14, true)
				end
				local pulse = trial.pulse == true
				trial.pulse = false
				local ok, problem = pcall(mountVision, root, vision.phaseEvents, if first then previous else self.revealedEvents, parent.AbsoluteSize.X - 12, pulse)
				if not ok then warn("Ring Fort miniature unavailable: " .. tostring(problem)) end
				if previous then
					local choices = row(root, 76)
					for index, title in { "First ride", "Waylight" } do
						local before = index == 1
						local event = if before then trial.first.phaseEvents[previous] else result.phaseEvents[steps.riders]
						local selectedRide = (if first then true else false) == before
						local ink = if selectedRide then Color3.fromRGB(88, 64, 124) else Color3.fromRGB(38, 46, 66)
						local ride = button(choices, (if selectedRide then "✓  " else "") .. title, ink, function()
							if self.uiRevision ~= revision or self.trial ~= trial or self.result ~= result or self.busy or self.drawing then return end
							trial.echo, trial.pulse, trial.showFirst = "riders", true, before
							self.revealedEvents = steps.riders
							self.status = title .. "\n" .. event.text
							self.refresh()
						end)
						ride.Name, ride.LayoutOrder = if before then "RideFirst" else "RideNow", index
						ride.Size, ride.TextYAlignment = UDim2.new(0.5, -3, 1, 0), Enum.TextYAlignment.Top
						drawRide(ride, event, before)
					end
				end
				if trial.proof and not echoPaused then
					local ask = button(root, "Arthur’s Bolt   ·   Show him the turn", Color3.fromRGB(98, 69, 43), function()
						if mayRead() then self:_turnBolt(Trial.boltPage(trial.proof, "offer")) end
					end)
					ask.Name = "ArthurBolt"
				end
			end
		end
		if trial.first then
			local landings = row(root, 44)
			for index, id in Trial.anchors do
				local target = assert(Config.objective(id))
				local action = if id == "eastTower" then "Hold at\nEAST" else "Ride to\n" .. target.short
				local cast = button(landings, action, if trial.anchor == id then Color3.fromRGB(135, 87, 34) else Color3.fromRGB(44, 62, 91), function()
					if self.uiRevision == revision then self:_aim(id) end
				end)
				cast.Name, cast.LayoutOrder = "Land_" .. id, index
				cast.Size = UDim2.new(1 / 3, -4, 1, 0)
			end
		end
		if trial.anchor and not trial.last and not self.busy then
			label(root, "Will the Riders get inside?", 14, true)
			local predictions = row(root, 44)
			for index, choice in { { "enteredFort", "Through the gate" }, { "blockedAtWall", "Stopped at wall" } } do
				local key = choice[1]
				local selected = trial.prediction == key
				local shade = if selected then Color3.fromRGB(104, 77, 142) else Color3.fromRGB(44, 62, 91)
				local prediction = button(predictions, (if selected then "✓  " else "") .. choice[2], shade, function()
					if self.uiRevision ~= revision or self.busy or self.drawing or trial.last then return end
					trial.prediction = if trial.prediction == key then nil else key
					self.refresh()
				end)
				prediction.Name, prediction.LayoutOrder = "Predict_" .. key, index
				prediction.Size = UDim2.new(0.5, -3, 1, 0)
			end
		end
	else
		local editRow = row(root, 44)
		local bend = self.bends[selected.id]
		local revert = bend and not Review.changed(bend.after, self, selected.id)
		local undo = button(editRow, if revert then "Undo GATE turn" else "Undo turn", Color3.fromRGB(58, 58, 68), function()
			if self.uiRevision ~= revision or self.busy or self.drawing then return end
			local route = self.routes[self.selectedSquad]
			if revert then
				self.routes[selected.id], self.bends[selected.id] = bend.before, nil
				self.status = selected.label .. " restored to the line before the gate turn."
				self.result = nil
				self.replayToken += 1
				self.refresh()
			elseif route and #route > 2 then
				table.remove(route, #route - 1)
				self.result = nil
				self.status = selected.label .. " lost its last turn."
				self.replayToken += 1
				self.refresh()
			end
		end)
		undo.Name = "UndoRoute"
		undo.LayoutOrder = 1
		undo.Size = UDim2.new(0.5, -3, 1, 0)
		local clear = button(editRow, "Clear route", Color3.fromRGB(70, 48, 44), function()
			if self.uiRevision ~= revision or self.busy or self.drawing then return end
			self.routes[self.selectedSquad] = { copyPoint(selected.start), { x = Config.KEEP.x, y = Config.KEEP.y } }
			self.result = nil
			self.status = "Route cleared. Draw " .. selected.label .. " through " .. chosen.label .. "."
			self.replayToken += 1
			self.refresh()
		end)
		clear.Name = "ClearRoute"
		clear.LayoutOrder = 2
		clear.Size = UDim2.new(0.5, -3, 1, 0)

	end
	if self.result and not trial and #self.result.phaseEvents > 0 then
		local controls = row(root, 44)
		local count = #self.result.phaseEvents
		local here = self.revealedEvents
		for index, item in {
			{ "Previous", "Back", here - 1 },
			{ "Pause", if self.manual then "Next" else "Pause", if self.manual then here + 1 else here },
			{ "ShowAll", "Show all", count },
		} do
			local seek = button(controls, item[2], Color3.fromRGB(54, 66, 82), function()
				if self.uiRevision == revision then self:_seek(item[3]) end
			end)
			seek.Name, seek.LayoutOrder = item[1], index
			seek.Size = UDim2.new(1 / 3, -4, 1, 0)
		end
		if here > 0 then
			local cue = self.result.phaseEvents[here]
			label(root, string.format("%d / %d   ·   %s", here, count, string.upper(cue.phase)), 14, true)
		end
	end
	if echoPaused and trial.review and trial.review.jump == self.revealedEvents then
		local review = trial.review
		local comparison = card(root, Color3.fromRGB(27, 51, 53))
		if review.previous then label(comparison, "Diamond = before. Circle = now.", 14, true) end
		label(comparison, review.reason, 14)
	end
	if self.result and not trial and self.comparison then
		local review = self.comparison
		local summary = card(root, Color3.fromRGB(27, 51, 53))
		summary.Name = "PracticeComparison"
		label(summary, review.title, 14, true)
		local reached = self.revealedEvents >= (review.step or #self.result.phaseEvents)
		if reached then label(summary, review.score, 14) end
		if review.jump then
			local jump = button(summary, "First change   ·   Step " .. review.jump, Color3.fromRGB(47, 90, 83), function()
				if self.uiRevision == revision and self.comparison == review then self:_seek(review.jump) end
			end)
			jump.Name = "FirstChange"
		elseif review.step then
			label(summary, "First change   ·   Step " .. review.step, 14, true)
		end
		if review.previous and self.revealedEvents == review.jump then
			label(summary, "Diamond = before. Circle = now.", 14, true)
		end
		if reached then label(summary, review.reason, 14) end
	end
	if not (drill and drill.watch) then
		local statusCard = card(root, Color3.fromRGB(29, 35, 43))
		if drill then statusCard.LayoutOrder = -4 end
		local status = label(statusCard, self.status, 14, true)
		status.Name = "PracticeStatus"
		self.statusLabel = status
	end

	if not drill and (not trial or not trial.first or (trial.anchor and not trial.last)) then
		local action = if not trial then "Try this plan" elseif trial.first then "Cast Waylight" else "Cast Second Sight"
		local submit = button(root, if self.busy then "Checking plan…" else action, Color3.fromRGB(107, 73, 39), function()
			if self.uiRevision == revision and (not trial or not stillHere or stillHere()) then self:_submit() end
		end)
		submit.Name = "SubmitPracticeSiege"
		submit.Active = not self.busy
		submit.AutoButtonColor = not self.busy
	end
	if trial and not drill and trial.first then
		if not echoPaused and trial.last and trial.last.outcome == "attackerWin" then
			local defend = button(root, "Defend the fort with Elin", Color3.fromRGB(43, 94, 83), function()
				if self.uiRevision ~= revision or self.busy or (stillHere and not stillHere()) then return end
				self:_defend(1)
				self.refresh()
			end)
			defend.Name = "TrainDefense"
		end
		local rewind = button(root, "Turn back time", Color3.fromRGB(65, 58, 105), function()
			if self.uiRevision == revision then self:_rewind() end
		end)
		rewind.Name = "Rewind"
	end

	local bottom = row(root, 44)
	if drill and drill.watch then bottom.LayoutOrder = -1 end
	local reset = button(bottom, if trial then "Start over" else "Reset all routes", Color3.fromRGB(56, 56, 66), function()
		if self.drawing or self.uiRevision ~= revision then return end
		self:reset()
		if drill then
			self:_defend(1)
		elseif trial then
			self.trial = Trial.new()
			self.trial.source = trial.source
			self.selectedSquad, self.status = "riders", "You hold the staff again."
		end
		self.refresh()
	end)
	reset.Name = "ResetPracticeSiege"
	reset.LayoutOrder = 1
	reset.Size = UDim2.new(0.5, -3, 1, 0)
	local back = button(bottom, "Back to War", Color3.fromRGB(65, 42, 35), function()
		if self.uiRevision == revision and not self.drawing then onBack() end
	end)
	back.Name = "BackToWar"
	back.LayoutOrder = 2
	back.Size = UDim2.new(0.5, -3, 1, 0)

	if self.result then
		local events = self.result.phaseEvents
		if self.revealedEvents >= #events and not (drill and drill.focus) then
			if not trial and Drill.matches(record, self:_request(), Config) then
				local pages = Review.walk(record, selected.id)
				local shortfall = Review.shortfall(record, Config)
				if shortfall then label(root, shortfall, 14, true).Name = "BeforeTheWall" end
				if pages then
					pages.shortfall = shortfall
					local read = button(root, "Walk the wall", Color3.fromRGB(53, 80, 88), function()
						if not canWalk() then return end
						self.replayToken += 1
						self.uiRevision += 1
						pages.offset = parent.CanvasPosition
						self.walk = pages
						parent.CanvasPosition = Vector2.zero
						self.refresh()
					end)
					read.Name = "WalkWall"
				end
			end
			local win = if drill then self.result.outcome == "defenderWin" else self.result.outcome == "attackerWin"
			local outcome = card(root, if win then Color3.fromRGB(42, 76, 49) else Color3.fromRGB(85, 47, 43))
			local outcomeLabel = label(outcome, if self.result.outcome == "attackerWin" then "FORT TAKEN" else "FORT HELD", 17, true)
			outcomeLabel.Name = "PracticeOutcome"
			if drill then
				label(outcome, if drill.post == "guardGate" then "Guard gate   /   You defend" else "Hold keep   /   You defend", 14)
			end
			local casualties = self.result.attackerCasualties
			if typeof(casualties) == "table" then
				label(outcome, string.format(
					"Attackers lost   /   Vanguard %d · Archers %d · Riders %d",
					math.floor(tonumber(casualties.vanguard) or 0),
					math.floor(tonumber(casualties.archers) or 0),
					math.floor(tonumber(casualties.riders) or 0)
				), 14)
			end
		end
		if typeof(events) == "table" then
			for index = 1, math.min(self.revealedEvents, #events) do
				local event = events[index]
				local eventCard = card(root)
				local phase = string.upper(tostring(event.phase or "stage"))
				local loss = math.floor(tonumber(event.casualties) or 0)
				local cost = if drill then (if loss == 1 then " attacker lost" else " attackers lost") else " lost"
				label(eventCard, phase .. (if loss > 0 then "  ·  " .. loss .. cost else ""), 12, true)
				label(eventCard, if drill then Drill.narrate(event) else tostring(event.text or "The realm returned no reason for this stage."), 14)
			end
			if self.revealedEvents < #events and not echoPaused and not (drill and drill.focus) then
				label(root, if self.manual then "Paused. Choose Next to continue." else "The assault is moving to the next stage…", 13)
			end
		end
	end


end

return PracticeSiege
