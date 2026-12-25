--!strict
-- Private story panel. A memory has no remotes, countdowns, world camera
-- changes or persistence. The close button and choices stay outside the scroll.
local GuiService = game:GetService("GuiService")
local Input = game:GetService("UserInputService")
local Story = require(script.Parent:WaitForChild("MerlinStory"))

local Beacon = require(script.Parent:WaitForChild("BeaconMemory"))
local BeaconScene = require(script.Parent:WaitForChild("BeaconScene"))
local Council = {}
local ink = Color3.fromRGB(22, 28, 43)
local cream = Color3.fromRGB(252, 240, 211)
local gold = Color3.fromRGB(241, 190, 105)
local sage = Color3.fromRGB(135, 216, 181)
local muted = Color3.fromRGB(192, 201, 220)
local selected: ProximityPrompt? = nil
local container: Frame? = nil
local cleanup: { RBXScriptConnection } = {}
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
	local current = GuiService.SelectedObject
	if current and current:IsDescendantOf(frame) then
		GuiService.SelectedObject = if originalSelection and originalSelection.Parent then originalSelection else nil
	end
	originalSelection = nil
	frame:Destroy()
	if prompt and prompt.Parent then prompt.Enabled = true end
end

function Council.open(gui: ScreenGui, prompt: ProximityPrompt, memory: any, train: (() -> ())?, lantern: any?): boolean
	local carving = prompt.Name == "ReadOar"
	if not carving and prompt.Name ~= "MeetMerlin" then return false end
	local scene = Story.begin(memory, carving)
	local camera = workspace.CurrentCamera
	if not scene or not camera or container then return false end
	local story = scene :: Story.State
	local chapter = if carving then nil else Beacon.begin(lantern, Story.time)
	local reading = false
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

	local function resize()
		local a, b = GuiService:GetGuiInset()
		local size = camera.ViewportSize - a - b
		local width = math.clamp(math.floor(size.X) - 20, 1, 464)
		local height = math.clamp(math.floor(size.Y) - 20, 1, if carving then 298 elseif reading then 524 else 428)
		frame.Size = UDim2.fromOffset(width, height)
		frame.Position = UDim2.fromOffset(a.X + math.floor((size.X - width) / 2), a.Y + size.Y - height - 10)
	end
	resize()
	table.insert(cleanup, camera:GetPropertyChangedSignal("ViewportSize"):Connect(resize))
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
		resize()
		local page: any = if reading and chapter then chapter.page() else story.page()
		local old = frame:FindFirstChild("Leaf")
		if old then old:Destroy() end
		local leaf = box(frame, "Leaf", ink, 6)
		leaf.BackgroundTransparency = 1
		leaf.Size = UDim2.new(1, -24, 1, -16)
		leaf.Position = UDim2.fromOffset(12, 8)
		local close = button(leaf, "CloseStory", "Close", false, function()
			if revision == current then Council.close() end
		end)
		close.Size = UDim2.fromOffset(66, 44)
		close.Position = UDim2.new(1, -66, 0, 0)
		local speaker = label(leaf, "Speaker", if reading then "MERLIN    /    BEACON" elseif carving then "SALTMARSH" else "MERLIN    /    SALTMARSH", 12, gold)
		speaker.Size = UDim2.new(1, -70, 0, 24)
		if reading then
			local moment = label(leaf, "Bell", "Bell held   ·   " .. tostring(page.moment - 1) .. "s earlier", 13, sage)
			moment.Position, moment.Size = UDim2.fromOffset(0, 24), UDim2.new(1, -70, 0, 21)
		elseif not carving then
			for i = 1, 13 do
				local place = box(leaf, "Place" .. i, if i < 13 then muted else gold, 7)
				place.Size = UDim2.fromOffset(6, 6)
				place.Position = UDim2.fromOffset((i - 1) * 12, 31)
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
		paragraph(1, "Heading", page.heading, 22, cream).Font = Enum.Font.Garamond
		paragraph(if page.scale then 3 else 2, "Line", page.line, 16, cream).Font = Enum.Font.Gotham
		paragraph(if page.scale then 2 else 3, "Prompt", page.prompt, 14, gold)
		if page.limit and page.scale and page.road and page.woods then
			local chart = box(body, "Compare", ink, 6)
			chart.LayoutOrder = 4
			chart.Size = UDim2.new(1, -8, 0, 55)
			bar(chart, "Road", page.road, page.limit, page.scale, 0)
			bar(chart, "Woods", page.woods, page.limit, page.scale, 28)
		end
		if reading then
			local hill = box(body, "Pendragon", ink, 6)
			hill.LayoutOrder = 0
			hill.Size = UDim2.new(1, -8, 0, 136)
			local points = BeaconScene.mount(hill, page.lit)
			-- Both the brazier and its matching footer control cast the same
			-- local spell. Ignore a second touch on the old page after rewind.
			if not page.lit then
				for _, id in { "oak", "ash" } do
					local point = points[id]
					local cast = button(hill, "Cast_" .. id, "", false, function()
						if revision == current and reading and chapter and chapter.choose(id) then draw() end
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
			local clock = page.clock
			paragraph(4, "BeatBell", "Beat the white line   ·   " .. Story.time(clock.remainingMs), 14, sage)
			local chart = box(body, "RaceHome", ink, 6)
			chart.LayoutOrder, chart.Size = 5, UDim2.new(1, -8, 0, 55)
			bar(chart, "Oak", clock.oak.returnMs, clock.remainingMs, page.span, 0)
			bar(chart, "Ash", clock.ash.returnMs, clock.remainingMs, page.span, 28)
		elseif not carving and (train or chapter) then
			-- Put the optional spells within reach before the chart. Neither
			-- chapter depends on the road choice or consumes a permanent turn.
			local chapters = box(body, "PlayAsMerlin", ink, 6)
			chapters.LayoutOrder = 0
			chapters.Size = UDim2.new(1, -8, 0, 52)
			local split = train ~= nil and chapter ~= nil
			local size = if split then UDim2.new(0.5, -3, 1, 0) else UDim2.fromScale(1, 1)
			if train then
				local lesson = button(chapters, "MagicLesson", "Play as Merlin\nRing Fort", false, function()
					if current ~= revision then return end
					Council.close()
					train()
				end)
				lesson.Size = size
			end
			if chapter then
				local light = button(chapters, "LastLight", "Play as Merlin\nThe Last Light", false, function()
					if current ~= revision then return end
					reading = true
					draw()
				end)
				light.Size = size
				if split then light.Position = UDim2.new(0.5, 3, 0, 0) end
			end
		end
		local foot = label(leaf, "Foot", if carving then "A carving on the old road" elseif reading and not page.lit then "Practice only. Tap a tower to cast." else "Practice only. No troops spent.", 13, muted)
		foot.Size = UDim2.new(1, 0, 0, 24)
		foot.Position = UDim2.new(0, 0, 1, -78)
		local first: TextButton? = nil
		local n = #page.actions
		for i, action in page.actions do
			local item = button(leaf, action.id, action.text, i == 1 and action.id ~= "road", function()
				if current ~= revision then return end
				if reading and chapter then
					if action.id == "book" then
						reading = false
						chapter = Beacon.begin(lantern, Story.time)
						draw()
					elseif chapter.choose(action.id) then
						draw()
					end
				elseif action.id == "leave" then
					Council.close()
				elseif story.choose(action.id) then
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
