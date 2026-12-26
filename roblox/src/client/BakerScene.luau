--!strict
-- One borrowed cart, a river and a store. The lower strip compares the
-- recorded arrival with the bell. The wagon is an illustration, not a clock.
local Scene = {}
local rgb = Color3.fromRGB
local ink, cream, gold = rgb(26, 32, 46), rgb(255, 238, 191), rgb(245, 186, 78)
local wood, straw, moss = rgb(118, 66, 40), rgb(208, 152, 85), rgb(75, 112, 87)

local function block(parent: Frame, name: string, x: number, dx: number, y: number, w: number, h: number, color: Color3): Frame
	local item = Instance.new("Frame")
	item.Name, item.AnchorPoint = name, Vector2.new(0.5, 0)
	item.Position, item.Size = UDim2.new(x, dx, 0, y), UDim2.fromOffset(w, h)
	item.BackgroundColor3, item.BorderSizePixel, item.ZIndex = color, 0, 7
	item.Parent = parent
	return item
end

local function sack(parent: Frame, x: number, y: number)
	local bag = block(parent, "Sack", 0.5, x, y, 15, 19, cream)
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(0, 5), bag
	block(bag, "Tie", 0.5, 0, 3, 13, 3, straw)
end

-- A second way to choose, directly on the object that will move.
-- Keep the normal footer for small screens, gamepad and missing art.
local function target(sky: Frame, name: string, x: number, y: number, text: string, choose: (string) -> (), id: string)
	local hit = Instance.new("TextButton")
	hit.Name, hit.Text, hit.BackgroundTransparency = name, "", 1
	hit.BorderSizePixel = 0
	-- Include the visible word in the target. A label above a button
	-- can render correctly while a tap on its center misses entirely.
	local rise = if y < 20 then 0 else 21
	hit.AnchorPoint, hit.Position = Vector2.new(0.5, 0), UDim2.new(x, 0, 0, y - rise)
	-- Stay over the mill when the delayed cart passes on the left.
	-- On 268 px the door is 44 px wide and this target spans 59 px.
	local width = if name == "CheckMill" then 0.22 else 0.29
	hit.Size, hit.ZIndex = UDim2.new(width, 0, 0, 44 + rise), 9
	hit.Activated:Connect(function() choose(id) end)
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(0, 8), hit
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode, edge.Color, edge.Parent = Enum.ApplyStrokeMode.Border, gold, hit
	-- The target must never cover the wagon or the flour being counted.
	local caption = Instance.new("TextLabel")
	caption.Name, caption.Text = "Action", text
	caption.BackgroundColor3, caption.BackgroundTransparency = ink, 0.08
	caption.TextColor3, caption.TextSize, caption.Font = cream, 14, Enum.Font.GothamBold
	caption.BorderSizePixel, caption.ZIndex = 0, 10
	caption.Size = UDim2.new(1, 0, 0, 20)
	caption.Position = UDim2.fromOffset(0, if rise == 0 then 23 else 0)
	caption.Parent = hit
	hit.Parent = sky
end

function Scene.mount(parent: Frame, page: any, choose: (string) -> ())
	local sky = block(parent, "Valley", 0.5, 0, 0, 0, 98, rgb(108, 155, 181))
	sky.Size = UDim2.new(1, 0, 0, 98)
	sky.ClipsDescendants = true
	local dusk = Instance.new("UIGradient")
	dusk.Color = ColorSequence.new(rgb(115, 150, 196), rgb(255, 235, 195))
	dusk.Parent = sky
	sky.BackgroundColor3 = cream
	for i, x in { 0.05, 0.14, 0.27, 0.62, 0.94 } do
		local hill = block(sky, "Hill", x, 0, 23 + i%3 * 5, 54, 39, rgb(90, 122, 117))
		local round = Instance.new("UICorner")
		round.CornerRadius, round.Parent = UDim.new(0.5, 0), hill
	end
	local grass = block(sky, "Meadow", 0.5, 0, 48, 0, 50, moss)
	grass.Size = UDim2.new(1, 0, 0, 50)
	local road = block(sky, "Road", 0.5, 0, 71, 0, 11, straw)
	road.Size = UDim2.new(1, 0, 0, 11)
	local stream = block(sky, "River", 0.5, 0, 32, 34, 66, rgb(38, 98, 145))
	for _, y in { 8, 20, 52 } do block(stream, "Ripple", 0.5, 0, y, 21, 2, rgb(150, 207, 236)) end
	if page.bridge then
		for i = -3, 3 do block(sky, "Plank", 0.5, i * 7, 67, 6, 18, wood) end
		block(sky, "Handrail", 0.5, 0, 60, 50, 3, wood)
		for _, x in { -21, 21 } do block(sky, "Pier", 0.5, x, 57, 4, 30, wood) end
	else
		for i = -2, 2 do block(sky, "Ford", 0.5, i * 7, 74 + i%2 * 3, 5, 3, rgb(171, 196, 198)) end
	end
	local store = block(sky, "Mill", 0.83, 0, 34, 59, 51, rgb(189, 154, 107))
	block(store, "Roof", 0.5, 0, -8, 67, 11, wood)
	block(store, "BellArch", 0.5, 0, -29, 22, 22, ink)
	local bell = block(store, "Bronze", 0.5, 0, -26, 10, 12, gold)
	block(bell, "Lip", 0.5, 0, 9, 15, 3, cream)
	block(bell, "Clapper", 0.5, 0, 12, 3, 3, gold)
	if page.stage == "bell" then bell.Rotation = 28 end
	block(store, "Door", 0.5, 0, 14, 44, 37, ink)
	for i = 1, page.stock do sack(store, if i == 1 then -9 else 9, 30) end
	if page.stock == 1 then
		-- At the bell, leave two pixels on either side of the 32 px
		-- cart between the last bridge pier and the mill at phone width.
		local x = if page.stage == "bell" then 0.653
			elseif page.stage == "bridge" and page.due > page.bell then 0.32 else 0.15
		local wagon = block(sky, "Wagon", x, 0, 56, 32, 12, wood)
		sack(wagon, 0, -17)
		for _, dx in { -10, 10 } do
			local wheel = block(wagon, "Wheel", 0.5, dx, 7, 12, 12, ink)
			local corner = Instance.new("UICorner")
			corner.CornerRadius, corner.Parent = UDim.new(0, 6), wheel
			block(wheel, "Hub", 0.5, 0, 4, 4, 4, straw)
		end
	end
	if page.canPick then
		target(sky, "SendCart", 0.16, 38, page.actions[1].text, choose, page.actions[1].id)
		target(sky, "WaitPlanks", 0.5, 50, page.actions[2].text, choose, page.actions[2].id)
	elseif page.stage == "bridge" then
		target(sky, "PullRope", 0.83, 2, "Ring", choose, "ringBell")
	elseif page.stage == "bell" then
		target(sky, "CheckMill", 0.83, 44, "Stores", choose, "openStores")
	end
	local line = block(parent, "Time", 0.5, 0, 113, 0, 6, rgb(59, 67, 81))
	line.Size = UDim2.new(1, -24, 0, 6)
	local span = page.span
	if page.compare then
		-- Show both journeys against the same fixed bell. The gold
		-- diamond remains the ride the player just chose.
		local previous = if page.due == page.roadDue then page.bridgeDue else page.roadDue
		block(line, "OtherWagon", previous / span, 0, -3, 10, 12, cream)
	end
	if page.due then
		local arrival = block(line, "Arrival", page.due / span, 0, -4, 11, 11, gold)
		arrival.Rotation = 45
	end
	block(line, "Bell", page.bell / span, 0, -7, 3, 20, cream)
end

return Scene
