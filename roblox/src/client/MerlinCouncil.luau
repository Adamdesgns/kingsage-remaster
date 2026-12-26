--!strict
-- Private story panel. A memory has no remotes, countdowns, world camera
-- changes or persistence. The close button and choices stay outside the scroll.
local GuiService = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local Story = require(script.Parent:WaitForChild("MerlinStory"))

local Beacon = require(script.Parent:WaitForChild("BeaconMemory"))
-- A missing optional page must not hold up spawning or other chapters.
local function optional(name: string): any
	local module = script.Parent:FindFirstChild(name)
	if not module then return nil end
	local ok, value = pcall(require, module)
	return if ok and typeof(value) == "table" then value else nil
end
local Bell = optional("BakerBell")
local BeaconScene = optional("BeaconScene")
local Council = {}
function Council.installBell(detail: Model)
	if Bell and type(Bell.install) == "function" then Bell.install(detail) end
end

function Council.atBell(detail: Model, prompt: ProximityPrompt): boolean
	return Bell ~= nil and type(Bell.here) == "function" and Bell.here(detail, prompt)
end

function Council.bellCenter(prompt: ProximityPrompt): Vector3?
	if Bell and type(Bell.center) == "function" then return Bell.center(prompt) end
	return nil
end

local ink = Color3.fromRGB(22, 28, 43)
local cream = Color3.fromRGB(252, 240, 211)
local gold = Color3.fromRGB(241, 190, 105)
local sage = Color3.fromRGB(135, 216, 181)
local muted = Color3.fromRGB(192, 201, 220)
local selected: ProximityPrompt? = nil
local container: Frame? = nil
local cleanup: { RBXScriptConnection } = {}
local viewport: RBXScriptConnection? = nil
local originalSelection: GuiObject? = nil
local revision = 0

local function round(node: GuiObject, size: number)
	local edge = Instance.new("UICorner")
	edge.CornerRadius = UDim.new(0, size)
	edge.Parent = node
end

local function box(parent: Instance, name: string, color: Color3, z: number): Frame
	local node = Instance.new("Frame")
	node.Name = name
	node.BackgroundColor3 = color
	node.BorderSizePixel = 0
	node.ZIndex = z
	node.Parent = parent
	return node
end

-- A failed illustration must not take the footer or clock with it.
-- A complete pair of 64 x 94 targets must fit on the 268 px glass,
-- including both labels in the bottom 105 px on a short phone.
local function mountBeacon(body: ScrollingFrame, lit: string?): (Frame?, any)
	if not BeaconScene or type(BeaconScene.mount) ~= "function" then return nil, nil end
	local hill = box(body, "Pendragon", ink, 6)
	hill.Size = UDim2.new(1, -8, 0, 136)
	local ok, points = pcall(function()
		local pair = BeaconScene.mount(hill, lit)
		if type(pair) ~= "table" then return nil end
		for id, side in { oak = -1, ash = 1 } do
			local p = pair[id]
			if typeof(p) ~= "Vector2" or not (p.X*side >= 32 and p.X*side + 32 <= 134
				and p.Y-32 >= 136-105 and p.Y+62 <= 136) then return nil end
		end
		return pair
	end)
	if ok and points then return hill, points end
	hill:Destroy()
	return nil, nil
end

local function label(parent: Instance, name: string, text: string, size: number, color: Color3): TextLabel
	local node = Instance.new("TextLabel")
	node.Name = name
	node.BackgroundTransparency = 1
	node.Font = Enum.Font.GothamMedium
	node.TextSize = size
	node.TextXAlignment = Enum.TextXAlignment.Left
	node.TextColor3 = color
	node.Text = text
	node.ZIndex = 7
	node.Parent = parent
	return node
end

local function button(parent: Instance, name: string, text: string, primary: boolean, callback: () -> ()): TextButton
	local node = Instance.new("TextButton")
	node.Name = name
	node.Text = text
	node.Font = Enum.Font.GothamBold
	node.TextSize = 14
	node.TextWrapped = true
	node.BackgroundColor3 = if primary then gold else Color3.fromRGB(56, 69, 94)
	node.TextColor3 = if primary then ink else cream
	node.ZIndex = 8
	node.Activated:Connect(callback)
	round(node, 6)
	node.Parent = parent
	return node
end

-- A common scale makes the reversal legible even without colour. The
-- vertical rule is the deadline. A shorter bar clears it on either night.
local function bar(parent: Instance, name: string, ms: number, limit: number, scale: number, y: number)
	local line = box(parent, name, ink, 6)
	line.Size = UDim2.new(1, 0, 0, 26)
	line.Position = UDim2.fromOffset(0, y)
	local title = label(line, "Route", name, 14, cream)
	title.Size = UDim2.fromOffset(58, 26)
	local value = label(line, "Duration", Story.time(ms), 14, cream)
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.Size = UDim2.fromOffset(70, 26)
	value.Position = UDim2.new(1, -70, 0, 0)
	local track = box(line, "Track", Color3.fromRGB(57, 67, 87), 6)
	track.Size = UDim2.new(1, -136, 0, 7)
	track.Position = UDim2.fromOffset(60, 10)
	local fill = box(track, "Elapsed", if name == "Road" or name == "Ash" then gold else sage, 7)
	fill.Size = UDim2.fromScale(ms / scale, 1)
	local tick = box(track, "Deadline", cream, 8)
	tick.Position = UDim2.new(limit / scale, -1, 0, -5)
	tick.Size = UDim2.fromOffset(2, 17)
end

function Council.holds(prompt: ProximityPrompt): boolean
	return selected == prompt
end

function Council.currentPrompt(): ProximityPrompt?
	return selected
end

function Council.isOpen(): boolean
	return container ~= nil
end

function Council.close()
	local frame, prompt = container, selected
	if not frame then return end
	revision += 1
	selected, container = nil, nil
	for _, connection in cleanup do connection:Disconnect() end
	table.clear(cleanup)
	if viewport then viewport:Disconnect(); viewport = nil end
	local current = GuiService.SelectedObject
	if current and current:IsDescendantOf(frame) then
		GuiService.SelectedObject = if originalSelection and originalSelection.Parent then originalSelection else nil
	end
	originalSelection = nil
	frame:Destroy()
	if prompt and prompt.Name == "ReadBell" and Bell and type(Bell.stop) == "function" then Bell.stop(prompt) end
	if prompt and prompt.Parent then prompt.Enabled = true end
end

function Council.open(gui: ScreenGui, prompt: ProximityPrompt, memory: any, train: (() -> ())?, lantern: any?,
	market: { atRack: (() -> boolean)?, atBell: number? }?, stillHere: (() -> boolean)?): boolean
	local carving = prompt.Name == "ReadOar"
	local atRack = market and market.atRack
	local witness = nil
	if carving and market then
		if market.atBell == 1 then
			witness = "“I saw that cart at the ford,” says Rhys. “By the time it crossed, Elin had cut her bread in two.”"
		elseif market.atBell == 2 then
			witness = "“First wheels over my bridge,” says Rhys. “The boy brought me the heel of a loaf. Still warm.”"
		end
	end
	local rack = prompt.Name == "ReadBell"
	if not carving and not rack and prompt.Name ~= "MeetMerlin" then return false end
	if not workspace.CurrentCamera or container then return false end
	local story = if rack then nil else Story.begin(memory, carving)
	if not rack and not story then return false end
	local chapter = if carving or rack then nil else Beacon.begin(lantern, Story.time)
	local reading = false
	local secondSight = false
	local tale: any = nil
	local volume: any = nil
	local library = {}
	local function addChapter(id: string, name: string, title: string, text: string, image: string)
		if carving or (rack and id ~= "BakerBell") then return end
		local lesson, art = optional(text), optional(image)
		if rack then
			if lesson and type(lesson.begin) == "function" then
				volume = { id = id, title = title, mount = if art then art.mount else nil }
				tale = lesson.begin(true, prompt:GetAttribute("FlourAtBell"))
			end
			return
		end
		if lesson and art and type(lesson.begin) == "function" and type(art.mount) == "function" then
			table.insert(library, { id = id, name = name, title = title, begin = lesson.begin, mount = art.mount })
		end
	end
	addChapter("WinterRoad", "The Winter Road", "WINTER", "WinterMemory", "WinterMap")
	addChapter("LakeDebt", "The Lake’s Debt", "THE LAKE", "LakeMemory", "LakeScene")
	addChapter("ColdSupper", "The King Who Waited", "THE HALL", "SupperMemory", "SupperScene")
	addChapter("EmptySaddle", "The Empty Saddle", "STABLES", "SaddleMemory", "StableScene")
	addChapter("BridgeGuest", "The Guest at the Bridge", "THE BRIDGE", "GuestMemory", "SupperScene")
	addChapter("SilverPennant", "The Silver Pennant", "TOURNEY", "PennantMemory", "PennantScene")
	addChapter("CountSeal", "The Count’s Seal", "RAVEN KEEP", "SealMemory", "SealScene")
	addChapter("BakerBell", "The Baker’s Bell", "BEACON", "BakerMemory", "BakerScene")
	if rack and (not tale or not atRack or not atRack()) then return false end
	local frame = box(gui, "MerlinCouncil", ink, 5)
	frame.Active = true
	frame.AnchorPoint = Vector2.new(0, 0)
	round(frame, 12)
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Transparency = gold, 0.25
	stroke.Parent = frame
	container, selected = frame, prompt
	originalSelection = GuiService.SelectedObject
	prompt.Enabled = false

	local function fitRelief(relief: Frame)
		local width = frame.Size.X.Offset - 32
		relief.Visible = width >= 176 and frame.Size.Y.Offset >= 372
		local cap = if relief.Name == "ChairRelief" then 152 else 118
		relief.Size = UDim2.new(1, -8, 0, math.clamp(math.floor(width * 0.43), 76, cap))
	end
	local fitBeacon: (() -> ())? = nil
	local function resize()
		local camera = workspace.CurrentCamera
		if not camera or container ~= frame then return end
		local a, b = GuiService:GetGuiInset()
		local size = camera.ViewportSize - a - b
		local width = math.clamp(math.floor(size.X) - 20, 1, 464)
		local height = math.clamp(math.floor(size.Y) - 20, 1, if secondSight then 524
			elseif carving then (if witness then 398 else 298) elseif reading or tale or #library > 2 then 524 else 428)
		frame.Size = UDim2.fromOffset(width, height)
		frame.Position = UDim2.fromOffset(a.X + math.floor((size.X - width) / 2), a.Y + size.Y - height - 10)
		local relief = frame:FindFirstChild("Crossing", true) or frame:FindFirstChild("ChairRelief", true)
		if relief and relief:IsA("Frame") then fitRelief(relief) end
		if fitBeacon then fitBeacon() end
	end
	-- Respawn and device changes may replace the Camera without resizing
	-- its predecessor. Keep the page, focus and scroll while it changes.
	local function trackCamera()
		if container ~= frame then return end
		if viewport then viewport:Disconnect(); viewport = nil end
		local camera = workspace.CurrentCamera
		if not camera then return end
		viewport = camera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
		resize()
	end
	table.insert(cleanup, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(trackCamera))
	trackCamera()
	table.insert(cleanup, prompt.Destroying:Connect(function()
		if selected == prompt then Council.close() end
	end))
	-- Streaming can remove a parent without destroying the child prompt.
	table.insert(cleanup, prompt.AncestryChanged:Connect(function()
		if selected == prompt and not prompt:IsDescendantOf(workspace) then Council.close() end
	end))
	table.insert(cleanup, Input.InputBegan:Connect(function(event, processed)
		if not processed and (event.KeyCode == Enum.KeyCode.ButtonB or event.KeyCode == Enum.KeyCode.Q) then
			Council.close()
		end
	end))

	local function draw()
		revision += 1
		local current = revision
		-- A touch release can beat the next range or warning check.
		local function canCast(): boolean
			if current ~= revision then return false end
			if stillHere and not stillHere() then Council.close(); return false end
			return true
		end
		local winter = volume and volume.id == "WinterRoad"
		local lake = volume and volume.id == "LakeDebt"
		local supper = volume and volume.id == "ColdSupper"
		local saddle = volume and volume.id == "EmptySaddle"
		local guest = volume and volume.id == "BridgeGuest"
		local pennant = volume and volume.id == "SilverPennant"
		local seal = volume and volume.id == "CountSeal"
		local baker = volume and volume.id == "BakerBell"
		local page: any = if tale then tale.page() elseif reading and chapter then chapter.page() else (story :: Story.State).page()
		fitBeacon = nil
		secondSight = carving and page.secondSight == true
		resize()
		local old = frame:FindFirstChild("Leaf")
		if old then old:Destroy() end
		local leaf = box(frame, "Leaf", ink, 6)
		leaf.BackgroundTransparency = 1
		leaf.Size = UDim2.new(1, -24, 1, -16)
		leaf.Position = UDim2.fromOffset(12, 8)
		-- Keep the two path choices full size. At the crossing the fixed
		-- close button also lets the reader set the oar down mid-spell.
		local putBack = secondSight and page.scale ~= nil
		local closeWidth = if putBack then 126 else 66
		local close = button(leaf, "CloseStory", if putBack then "Set the oar back" else "Close", false, function()
			if revision == current then Council.close() end
		end)
		close.Size = UDim2.fromOffset(closeWidth, 44)
		close.Position = UDim2.new(1, -closeWidth, 0, 0)
		-- Keep both magic shortcuts within one tap without taking the first
		-- screenful away from the story, even after a rewind or comparison.
		local shortcuts = not carving and not reading and not tale and (train ~= nil or chapter ~= nil)
		local speaker = label(leaf, "Speaker", if shortcuts then "Play as Merlin"
			elseif volume then "MERLIN    /    " .. volume.title elseif reading then "MERLIN    /    BEACON"
			elseif secondSight then "SECOND SIGHT" elseif carving then "SALTMARSH" else "MERLIN    /    SALTMARSH", 12, gold)
		local titleWidth = 80
		speaker.Size = if shortcuts then UDim2.fromOffset(titleWidth, 32) else UDim2.new(1, -closeWidth - 4, 0, 24)
		speaker.TextWrapped = shortcuts
		if tale then
			local note = label(leaf, if saddle then "StableCount" elseif supper then "Watch" elseif lake then "Riders" else "FirstRide", page.note, 13, sage)
			note.Position, note.Size = UDim2.fromOffset(0, 24), UDim2.new(1, -70, 0, 21)
		elseif reading then
			local caption = if page.afterlight then page.note else "Bell held   ·   " .. tostring(page.moment - 1) .. "s earlier"
			local moment = label(leaf, "Bell", caption, 13, sage)
			moment.Position, moment.Size = UDim2.fromOffset(0, 24), UDim2.new(1, -70, 0, 21)
		elseif not carving then
			for i = 1, 13 do
				local place = box(leaf, "Place" .. i, if i < 13 then muted else gold, 7)
				place.Size = UDim2.fromOffset(4, 4)
				place.Position = UDim2.fromOffset((i - 1) * 6, 36)
				place.Rotation = if i == 13 then 45 else 0
				place.BackgroundTransparency = if i == 13 and not page.scale then 0 else 0.45
			end
		end
		local body = Instance.new("ScrollingFrame")
		body.Name = "Story"
		body.Position = UDim2.fromOffset(0, 49)
		body.Size = UDim2.new(1, 0, 1, -131)
		body.BackgroundTransparency, body.BorderSizePixel = 1, 0
		body.AutomaticCanvasSize = Enum.AutomaticSize.Y
		body.CanvasSize = UDim2.new()
		body.ScrollingDirection = Enum.ScrollingDirection.Y
		body.ScrollBarThickness = 4
		body.ZIndex = 6
		body.Parent = leaf
		local layout = Instance.new("UIListLayout")
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Padding = UDim.new(0, 6)
		layout.Parent = body
		local function paragraph(order: number, name: string, text: string, size: number, color: Color3)
			local node = label(body, name, text, size, color)
			node.LayoutOrder = order
			node.Size = UDim2.new(1, -8, 0, 0)
			node.AutomaticSize = Enum.AutomaticSize.Y
			node.TextWrapped = true
			node.TextYAlignment = Enum.TextYAlignment.Top
			return node
		end
		local heading = paragraph(1, "Heading", page.heading, 22, cream)
		heading.Font = Enum.Font.Garamond
		local resultFirst = page.scale or baker
		paragraph(if resultFirst then 3 else 2, "Line", page.line, 16, cream).Font = Enum.Font.Gotham
		paragraph(if resultFirst then 2 else 3, "Prompt", page.prompt, 14, gold)
		if witness and not secondSight then
			paragraph(4, "FerrymanRemembers", witness, 15, sage).Font = Enum.Font.Garamond
		end
		if page.limit and page.scale and page.road and page.woods then
			local chart = box(body, "Compare", ink, 6)
			chart.LayoutOrder = 4
			chart.Size = UDim2.new(1, -8, 0, 55)
			bar(chart, "Road", page.road, page.limit, page.scale, 0)
			bar(chart, "Woods", page.woods, page.limit, page.scale, 28)
		end
		-- The replay is optional. Keep the two clocks and verdict accessible
		-- even with no module, no graphics, or a very short landscape view.
		local chair = page.chair and not tale and not reading
		if chair or (page.vision and page.limit and page.scale) then
			local vision = optional(if chair then "ChairVision" else "CrossingVision")
			if vision and type(vision.mount) == "function" then
				local width = frame.Size.X.Offset - 32
				local relief = box(body, if chair then "ChairRelief" else "Crossing", ink, 6)
				relief.LayoutOrder = 5
				fitRelief(relief)
				-- The verdict can push the carving below a short reading
				-- window. Save its performance until the reader reaches it.
				local function onPage()
					if current ~= revision or not relief.Visible then return false end
					local y = relief.AbsolutePosition.Y - body.AbsolutePosition.Y
					local h = relief.AbsoluteSize.Y
					local seen = math.min(y+h,body.AbsoluteSize.Y) - math.max(0,y)
					return h > 0 and seen >= h * 0.8
				end
				local ok, shown = pcall(vision.mount, relief, page, width, onPage)
				if not (ok and shown) then relief:Destroy() end
			end
		end
		local function taleChoice(id: string)
			if current ~= revision or not tale then return end
			-- A button release can beat the next quarter-second range check.
			if rack and atRack and not atRack() then Council.close() return end
			if id == "book" then
				if rack then Council.close() return end
				tale, volume = nil, nil
				draw()
			elseif tale.choose(id) then
				if rack and id == "ringBell" and Bell and type(Bell.show) == "function" then
					Bell.show(prompt, tale.page().stock)
				end
				draw()
			end
		end
		local beaconHill: Frame? = nil
		if baker then
			local valley = box(body, "FlourRoad", ink, 6)
			valley.LayoutOrder, valley.Size = 4, UDim2.new(1, -8, 0, 132)
			local ok = pcall(volume.mount, valley, page, taleChoice)
			if not ok then valley:Destroy() end
		elseif seal then
			local keep = box(body, "SealKeep", ink, 6)
			keep.LayoutOrder, keep.Size = 0, UDim2.new(1, -8, 0, 136)
			local ok = pcall(volume.mount, keep, page.owner, page.hold, page.maximum)
			if not ok then keep:Destroy() end
		elseif pennant then
			local grounds = box(body, "TourneyGrounds", ink, 6)
			grounds.LayoutOrder, grounds.Size = 0, UDim2.new(1, -8, 0, 142)
			local ok = pcall(volume.mount, grounds, page.stage, page.hit)
			if not ok then grounds:Destroy() end
		elseif saddle then
			local yard = box(body, "StableYard", ink, 6)
			yard.LayoutOrder, yard.Size = 0, UDim2.new(1, -8, 0, 142)
			local ok = pcall(volume.mount, yard, page.home, page.ally, page.travelling)
			if not ok then yard:Destroy() end
		elseif guest then
			local hall = box(body, "GuestHall", ink, 6)
			hall.LayoutOrder, hall.Size = 0, UDim2.new(1, -8, 0, 142)
			local ok = pcall(volume.mount, hall, "guest", page.stage, nil)
			if not ok then hall:Destroy() end
		elseif supper then
			local hall = box(body, "KingHall", ink, 6)
			hall.LayoutOrder, hall.Size = 0, UDim2.new(1, -8, 0, 142)
			local ok = pcall(volume.mount, hall, page.stage, page.post, page.held)
			if not ok then hall:Destroy() end
		elseif lake then
			local well = box(body, "Well", ink, 6)
			well.LayoutOrder, well.Size = -2, UDim2.new(1, -8, 0, 142)
			local ok = pcall(volume.mount, well, page.repaired, if page.canPick then taleChoice else nil, page.mended, page.dryCrossing)
			if not ok then well:Destroy() end
			if page.north and page.south then
				local trips = box(body, "Journeys", ink, 6)
				trips.LayoutOrder, trips.Size = -1, UDim2.new(1, -8, 0, 26)
				for i, name in { "North", "South" } do
					local time = if i == 1 then page.north else page.south
					local text = label(trips, name, name .. "   " .. time, 15, cream)
					text.Font = Enum.Font.GothamBold
					text.Size = UDim2.new(0.5, -3, 1, 0)
					text.Position = UDim2.new((i - 1) * 0.5, if i == 1 then 0 else 3, 0, 0)
					text.TextXAlignment = Enum.TextXAlignment.Center
					text.BackgroundColor3 = Color3.fromRGB(49, 66, 80)
					text.BackgroundTransparency = 0
					round(text, 6)
				end
			end
		elseif winter then
			local map = box(body, "WinterRoadMap", ink, 6)
			map.LayoutOrder = 0
			map.Size = UDim2.new(1, -8, 0, 160)
			local ok = pcall(volume.mount, map, page.raining, page.picked, taleChoice)
			if not ok then map:Destroy() end
			if not page.picked then
				local back = button(body, "ReturnToBook", "Back to book", false, function() taleChoice("book") end)
				back.LayoutOrder = 4
				back.Size = UDim2.new(1, -8, 0, 44)
			end
		elseif reading and page.afterlight then
			local art = optional("AfterlightVision")
			if art and type(art.mount) == "function" then
				local panel = box(body, "AfterlightPanel", ink, 6)
				panel.LayoutOrder, panel.Size = 4, UDim2.new(1, -8, 0, 136)
				local function onPage(): boolean
					if current ~= revision or not panel.Parent or panel.Visible == false then return false end
					local y = panel.AbsolutePosition.Y - body.AbsolutePosition.Y
					local h = panel.AbsoluteSize.Y
					-- Keep the swing and the first step until the reader can see both.
					return h > 0 and y >= -1 and y + h <= body.AbsoluteSize.Y + 1
				end
				local ok, shown = pcall(art.mount, panel, page, frame.Size.X.Offset - 32, onPage)
				if ok and shown then beaconHill = panel else panel:Destroy() end
			end
		elseif reading then
			local hill, points = mountBeacon(body, page.lit)
			beaconHill = hill
			-- Both the brazier and its matching footer control cast the same
			-- local spell. Ignore a second touch on the old page after rewind.
			if hill and not page.lit then
				for _, id in { "oak", "ash" } do
					local point = points[id]
					local cast = button(hill, "Cast_" .. id, "", false, function()
						if canCast() and reading and chapter and chapter.choose(id) then draw() end
					end)
					cast.Size = UDim2.fromOffset(64, 94)
					cast.Position = UDim2.new(0.5, math.round(point.X) - 32, 0, math.round(point.Y) - 32)
					cast.BackgroundTransparency = 1
					cast.Selectable = false -- the footer remains reachable with a gamepad
					local caption = label(cast, "TowerName", string.upper(id), 12, cream)
					caption.Size = UDim2.new(1, 0, 0, 20)
					caption.Position = UDim2.new(0, 0, 1, -20)
					caption.TextXAlignment = Enum.TextXAlignment.Center
					caption.BackgroundTransparency, caption.BackgroundColor3 = 0.1, ink
					round(caption, 5)
				end
			end
			if page.offerAfterlight then
				local retry = button(body, "retry", "Try the other signal", false, function()
					if canCast() and chapter and chapter.choose("retry") then draw() end
				end)
				retry.LayoutOrder, retry.Size = 4, UDim2.new(1, -8, 0, 44)
			end
			local clock = page.clock
			local bellOrder = if page.offerAfterlight then 5 else 4
			paragraph(bellOrder, "BeatBell", "Beat the white line   ·   " .. Story.time(clock.remainingMs), 14, sage)
			local chart = box(body, "RaceHome", ink, 6)
			chart.LayoutOrder, chart.Size = bellOrder + 1, UDim2.new(1, -8, 0, 55)
			bar(chart, "Oak", clock.oak.returnMs, clock.remainingMs, page.span, 0)
			bar(chart, "Ash", clock.ash.returnMs, clock.remainingMs, page.span, 28)
		elseif not carving then
			-- The private chapters leave the player's Saltmarsh choice alone.
			local chapters = box(leaf, "PlayAsMerlin", ink, 6)
			chapters.Visible = shortcuts
			chapters.Position = UDim2.fromOffset(titleWidth + 6, 0)
			chapters.Size = UDim2.new(1, -titleWidth - closeWidth - 12, 0, 44)
			local split = train ~= nil and chapter ~= nil
			local size = if split then UDim2.new(0.5, -3, 1, 0) else UDim2.fromScale(1, 1)
			if train then
				local lesson = button(chapters, "MagicLesson", "Ring Fort", page.chair == true, function()
					if current ~= revision then return end
					Council.close()
					train()
				end)
				lesson.Size = size
			end
			if #library > 0 then
				paragraph(6, "MoreStories", "More of Merlin’s stories", 14, gold)
				local tales = box(body, "RoadTales", ink, 6)
				tales.LayoutOrder = 7
				local rows = math.ceil(#library / 2)
				tales.Size = UDim2.new(1, -8, 0, 54 * rows - 6)
				for i, entry in library do
					local link = button(tales, entry.id, entry.name, false, function()
						if current ~= revision then return end
						tale, volume = entry.begin(), entry
						draw()
					end)
					local row = (i - 1) // 2
					local across = math.min(2, #library - row * 2)
					local offset = ((i - 1) % 2) / across
					link.Position = UDim2.new(offset, 6 * offset, 0, 54 * row)
					link.Size = UDim2.new(1 / across, 6 / across - 6, 0, 48)
				end
			end
			if chapter then
				local light = button(chapters, "LastLight", "Last Light", false, function()
					if not canCast() then return end
					reading = true
					draw()
				end)
				light.Size = size
				if split then light.Position = UDim2.new(0.5, 3, 0, 0) end
			end
		end
		local hint = if secondSight then "Merlin’s memory · No troops sent."
			elseif carving and #page.actions > 1 then "See two nights through Merlin’s eyes."
			elseif carving then "A carving on the old road"
			elseif baker then "Practice only. No supplies spent."
			elseif seal then "Practice only. No land changes hands."
			elseif pennant then "Practice only. Borrowed mounts."
			elseif guest then "A memory of the Round Table."
			elseif saddle then "Practice only. No real trade."
			elseif supper then "Practice only. No city orders saved."
			elseif lake then "Practice only. No stone spent."
			elseif winter then "Practice   ·   Minutes and seconds"
			elseif reading and page.afterlight then "Practice only. No orders sent."
			elseif reading and not page.lit then "Practice only. Tap a tower to cast."
			else "Practice only. No troops spent."
		local foot = label(leaf, "Foot", hint, 13, muted)
		foot.Size = UDim2.new(1, 0, 0, 24)
		foot.Position = UDim2.new(0, 0, 1, -78)
		if reading then
			-- Short screens start with the decision. At the end of the
			-- scroll both braziers and their names are visible together.
			-- Reflow the existing controls without replaying the flame.
			local hill = beaconHill
			fitBeacon = function()
				local short = frame.Size.Y.Offset < 396
				heading.Visible = not short
				speaker.Text = if page.afterlight then "MERLIN    /    AFTERLIGHT" elseif short then "MERLIN    /    LAST LIGHT" else "MERLIN    /    BEACON"
				if page.afterlight then
					if hill then
						-- The hooks and the hooves must fit on the same screen.
						local available = frame.Size.Y.Offset + leaf.Size.Y.Offset + body.Size.Y.Offset
						hill.Size = UDim2.new(1, -8, 0, math.clamp(available, 105, 136))
						hill.Visible = frame.Size.X.Offset - 32 >= 268 and available >= 105
					end
					return
				end
				if hill then
					hill.LayoutOrder = if short or page.lit then 7 else 0
					hill.Visible = frame.Size.X.Offset - 32 >= 268 and frame.Size.Y.Offset - 147 >= 105
				end
				if not page.lit then
					foot.Text = if not hill or not hill.Visible then "Practice only. Choose Oak or Ash."
						elseif short then "Practice only. Scroll to the towers." else hint
				end
			end
			fitBeacon()
		end
		local first: TextButton? = nil
		local n = #page.actions
		for i, action in page.actions do
			local item = button(leaf, action.id, action.text, i == 1 and action.id ~= "road" and not (winter and not page.picked) and not page.canPick and not page.afterlight, function()
				if current ~= revision then return end
				if tale then
					taleChoice(action.id)
				elseif reading and chapter then
					if not canCast() then return end
					if action.id == "book" then
						reading = false
						chapter = Beacon.begin(lantern, Story.time)
						draw()
					elseif chapter.choose(action.id) then
						draw()
					end
				elseif action.id == "leave" then
					Council.close()
				elseif story and story.choose(action.id) then
					draw()
				end
			end)
			item.Size = UDim2.new(1 / n, if n == 1 then 0 else -4, 0, 48)
			item.Position = UDim2.new((i - 1) / n, if i == 1 then 0 else 4, 1, -50)
			if not first then first = item end
		end
		if Input:GetLastInputType().Name:match("^Gamepad") then GuiService.SelectedObject = first end
	end
	draw()
	return true
end

return Council
