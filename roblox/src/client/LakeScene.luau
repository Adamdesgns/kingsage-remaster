--!strict
-- An illustration inside Merlin's book. Its caller owns the memory, including
-- which repair took place. No live settlement or travel state is read here.
local LakeScene = {}
local rgb = Color3.fromRGB
local center = Vector2.new(0.5, 0.5)
local ink, gold, cream = rgb(29, 36, 51), rgb(255, 200, 103), rgb(255, 241, 202)
local slate, masonry, limestone = rgb(91, 74, 78), rgb(164, 121, 91), rgb(226, 175, 120)
local deep, foam, water = rgb(24, 69, 87), rgb(166, 234, 222), rgb(67, 160, 173)

-- Keep the horizon and water levels in pixels. The banks and the spans
-- between them use fractions of the page so the river widens with the book.
local function shape(parent: Frame, name: string, x: number, offset: number, y: number,
	w: number, h: number, color: Color3, radius: number?): Frame
	local item = Instance.new("Frame")
	item.Name, item.AnchorPoint = name, center
	item.Position = UDim2.new(x, offset, 0, y)
	item.Size = UDim2.fromOffset(w, h)
	item.BackgroundColor3, item.BorderSizePixel = color, 0
	item.ZIndex, item.Parent = 6, parent
	if radius then
		local round = Instance.new("UICorner")
		round.CornerRadius, round.Parent = UDim.new(0, radius), item
	end
	return item
end

local function span(parent: Frame, name: string, left: number, right: number, y: number, h: number, color: Color3): Frame
	local part = shape(parent, name, (left + right) / 2, 0, y, 0, h, color)
	part.Size = UDim2.new(right - left, 0, 0, h)
	return part
end

local function wash(part: Frame, top: Color3, bottom: Color3)
	part.BackgroundColor3 = Color3.new(1, 1, 1)
	local gradient = Instance.new("UIGradient")
	gradient.Color, gradient.Rotation = ColorSequence.new(top, bottom), 90
	gradient.Parent = part
end

local function landscape(scene: Frame)
	wash(span(scene, "Sky", 0, 1, 20, 40, ink), rgb(143, 90, 111), rgb(255, 193, 116))
	shape(scene, "Halo", 0.73, 0, 22, 42, 42, gold, 21).BackgroundTransparency = 0.65
	shape(scene, "Sun", 0.73, 0, 22, 26, 26, cream, 13)
	shape(scene, "Haze", 0.64, 0, 14, 41, 2, rgb(255, 206, 147))
	shape(scene, "Haze", 0.80, 0, 25, 50, 2, rgb(255, 223, 161))
	for i, x in { 0.15, 0.31, 0.52, 0.64, 0.86 } do
		local size = if i % 2 == 0 then 26 else 46
		shape(scene, "Ridge", x, 0, 47, size, size, rgb(103, 78, 94)).Rotation = 45
	end
	span(scene, "FarShore", 0, 1, 38, 9, rgb(60, 64, 75))
	for _, x in { 0.04, 0.08, 0.11, 0.29, 0.33, 0.56, 0.59, 0.88, 0.93, 0.97 } do
		shape(scene, "Cypress", x, 0, 31, 7, 15 + math.floor(x * 20) % 9, rgb(54, 64, 68), 4)
	end
	local river = span(scene, "River", 0, 1, 91, 102, water)
	wash(river, rgb(84, 155, 161), rgb(22, 58, 79))
	for i = 0, 14 do
		local x = 0.73 + math.sin(i * 1.8) * 0.025
		local light = shape(scene, "Sunlight", x, 0, 42 + i * 7, 12 + (i * 13) % 25, 2, gold)
		light.BackgroundTransparency = 0.1 + i * 0.05
	end
	for _, x in { 0.59, 0.86 } do
		for i = 0, 5 do
			shape(scene, "Ripple", x, (i % 2) * 10, 50 + i * 16, 11 + i % 3 * 4, 2, foam).BackgroundTransparency = 0.55
		end
	end
	span(scene, "WestBank", 0, 0.54, 73, 50, rgb(108, 85, 70))
	span(scene, "WestLip", 0, 0.56, 64, 9, limestone)
	span(scene, "EastBank", 0.92, 1, 98, 88, rgb(103, 81, 67))
	span(scene, "EastLip", 0.90, 1, 64, 9, limestone)
	span(scene, "Turf", 0.91, 1, 57, 7, rgb(148, 145, 82))
	span(scene, "NearShore", 0, 0.50, 127, 30, rgb(39, 65, 65))
	span(scene, "NearShore", 0, 0.55, 137, 10, rgb(39, 65, 65))
	for _, x in { 0.04, 0.33, 0.45, 0.96 } do
		for i = -1, 1 do
			shape(scene, "Reed", x, i * 4, 111, 3, 15 - math.abs(i) * 4, rgb(176, 159, 81)).Rotation = i * 22
		end
	end
end

local function mill(scene: Frame, mended: boolean)
	local wall = span(scene, "MillWall", 0.014, 0.3, 66, 47, slate)
	for row = 0, 3 do
		local count = 4 + row % 2
		for i = 0, count - 1 do
			local block = span(wall, "Ashlar", i / count, (i + 1) / count, 10 + row * 10, 9,
				if (row + i) % 3 == 0 then masonry else rgb(181, 138, 99))
			block.Size = UDim2.new(1 / count, -1, 0, 9)
		end
	end
	shape(wall, "Chimney", 0.22, 0, -12, 9, 18, slate)
	shape(wall, "Crown", 0.22, 0, -21, 12, 4, limestone)
	for i = 0, 3 do
		local inset = 0.20 - i * 0.075
		span(wall, "Tile", inset, 1 - inset, -9 + i * 4, 5, rgb(186 - i * 18, 87 - i * 9, 64))
	end
	span(wall, "Eaves", -0.025, 1.025, 6, 3, slate)
	local wheel = shape(wall, "Waterwheel", 0.80, 0, 35, 24, 24, ink, 12)
	shape(wheel, "Oak", 0.5, 0, 12, 18, 18, rgb(123, 73, 47), 9)
	for i = 0, 3 do
		shape(wheel, "Spoke", 0.5, 0, 12, 2, 22, limestone).Rotation = i * 45
	end
	shape(wheel, "Axle", 0.5, 0, 12, 6, 6, gold, 3)
	if mended then
		for i = 0, 3 do
			shape(wall, "NewStone", 0.5, if i % 2 == 0 then -3 else 3, 10 + i * 10, 20, 9, limestone)
		end
		shape(wall, "Seal", 0.5, 0, 25, 12, 12, slate).Rotation = 45
		shape(wall, "Inlay", 0.5, 0, 25, 7, 7, gold).Rotation = 45
	else
		for i = 0, 2 do
			shape(wall, "Crack", 0.5, 0, 11 + i * 9, 5, 14, ink).Rotation = if i == 1 then -36 else 36
		end
		shape(wall, "Breach", 0.5, 0, 34, 17, 16, ink, 6)
		shape(wall, "Leak", 0.5, 0, 43, 12, 29, water, 5)
		shape(wall, "Current", 0.5, -2, 42, 3, 25, foam, 2)
		shape(wall, "Splash", 0.5, 0, 56, 30, 4, foam, 2)
		shape(wall, "Splash", 0.5, 6, 60, 19, 2, water)
	end
end

local function well(scene: Frame)
	local x = 0.366
	for _, offset in { -12, 12 } do
		shape(scene, "WellPost", x, offset, 61, 4, 35, rgb(70, 49, 47))
	end
	shape(scene, "Windlass", x, 0, 46, 33, 5, rgb(91, 56, 46))
	shape(scene, "Rope", x, 0, 57, 2, 20, cream)
	shape(scene, "Bucket", x, 0, 67, 10, 8, gold, 2)
	shape(scene, "Well", x, 0, 85, 32, 21, slate, 5)
	shape(scene, "Rim", x, 0, 77, 36, 13, limestone, 6)
	shape(scene, "FloodedWell", x, 0, 77, 29, 7, water, 4)
	shape(scene, "Overflow", x, -3, 87, 7, 21, water, 3)
	shape(scene, "Glint", x, -3, 86, 2, 17, foam)
	shape(scene, "Pool", x, -4, 98, 33, 3, foam, 2)

	local stone = shape(scene, "MarkerStone", 0.48, 0, 66, 32, 65, slate, 8)
	shape(stone, "Face", 0.5, -1, 31, 27, 59, rgb(143, 108, 90), 7)
	shape(stone, "HighWater", 0.5, 0, 16, 32, 4, foam)
	shape(stone, "WaterStain", 0.5, 0, 19, 29, 2, deep)
	-- A recessed cut, catching just a sliver of the evening light.
	shape(stone, "SwordCut", 0.5, 0, 42, 6, 26, ink)
	shape(stone, "Guard", 0.5, 0, 34, 19, 5, ink)
	shape(stone, "Pommel", 0.5, 0, 26, 7, 7, ink).Rotation = 45
	shape(stone, "Point", 0.5, 0, 55, 5, 5, ink).Rotation = 45
	shape(stone, "Edge", 0.5, -1, 45, 2, 18, gold)
	shape(stone, "Quillon", 0.5, 0, 33, 17, 1, gold)
	shape(scene, "Wake", 0.48, 0, 98, 40, 3, water)
end

local function crossing(scene: Frame, repaired: boolean, dry: boolean)
	if not repaired then
		for i = 0, 5 do
			local x, y = 0.575 + i * 0.062, 80 + (i % 2) * 4
			if dry then
				shape(scene, "ExposedStone", x, 0, y, 16, 17, slate, 4)
				shape(scene, "DryTop", x, 0, y - 6, 16, 7, limestone, 3)
				shape(scene, "Foam", x, 0, y + 8, 14, 2, foam)
			else
				shape(scene, "SubmergedStone", x, 0, y, 15, 11, deep, 5)
				shape(scene, "StoneTop", x, 0, y - 2, 13, 6, rgb(126, 160, 147), 3)
				shape(scene, "Wash", x, 0, y, 18, 3, water)
			end
		end
		return
	end
	local bridge = span(scene, "BridgeDeck", 0.527, 0.947, 70, 12, masonry)
	span(bridge, "Parapet", 0, 1, 1, 6, limestone)
	span(bridge, "Road", 0, 1, -2, 2, cream)
	for i = 0, 3 do
		local x = 0.05 + i * 0.30
		shape(bridge, "Pier", x, 0, 19, 12, 27, slate)
		shape(bridge, "Foot", x, 0, 31, 16, 6, limestone, 2)
		shape(bridge, "PierCap", x, 0, 5, 14, 11, limestone, 2)
		shape(bridge, "LanternPost", x, 0, -9, 3, 14, ink)
		shape(bridge, "Lamp", x, 0, -17, 6, 8, gold, 2)
	end
	for i = 0, 2 do
		local x = 0.20 + i * 0.30
		for _, side in { -1, 1 } do
			shape(bridge, "Voussoir", x + side * 0.09, 0, 14, 8, 17, masonry).Rotation = -side * 43
		end
		shape(bridge, "Keystone", x, 0, 10, 7, 8, gold)
	end
end

function LakeScene.mount(parent: Frame, repaired: boolean, choose: ((string) -> ())?, wallMended: boolean?, dryCrossing: boolean?)
	local previous = parent:FindFirstChild("LakeScene")
	if previous then previous:Destroy() end
	local scene = Instance.new("Frame")
	scene.Name, scene.ZIndex, scene.BorderSizePixel = "LakeScene", 6, 0
	scene.BackgroundColor3 = deep
	scene.Size, scene.ClipsDescendants = UDim2.fromScale(1, 1), true
	scene.Parent = parent
	landscape(scene)
	mill(scene, wallMended == true)
	well(scene)
	crossing(scene, repaired, dryCrossing == true)
	if not choose then return end
	local answered = false
	for i, id in { "wall", "bridge" } do
		local x = if i == 1 then 0.157 else 0.737
		local plaque = shape(scene, "Plaque", x, 0, 121, 76, 26, ink, 7)
		plaque.ZIndex = 7
		local rim = Instance.new("UIStroke")
		rim.Color, rim.Thickness, rim.Parent = gold, 1, plaque
		local hit = Instance.new("TextButton")
		hit.Name, hit.Text = id, if i == 1 then "Wall" else "Bridge"
		hit.AnchorPoint, hit.Position = center, UDim2.new(x, 0, 0, 84)
		hit.Size = UDim2.new(if i == 1 then 0.31 else 0.39, 0, 0, 104)
		hit.ZIndex, hit.BackgroundTransparency = 8, 1
		hit.Font, hit.TextColor3, hit.TextSize = Enum.Font.GothamBold, cream, 15
		hit.TextYAlignment, hit.SelectionOrder = Enum.TextYAlignment.Bottom, i
		hit.Parent = scene
		local pad = Instance.new("UIPadding")
		pad.PaddingBottom, pad.Parent = UDim.new(0, 7), hit
		hit.Activated:Connect(function()
			if answered or scene.Parent ~= parent or hit.Parent ~= scene then return end
			answered = true
			choose(id)
		end)
	end
end

return LakeScene
