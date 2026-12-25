--!strict
-- A still from the book. Counts describe the two stables in the memory,
-- independent of any paddock, market or timer in the player's kingdom.
local StableScene = {}
local rgb, center = Color3.fromRGB, Vector2.new(0.5, 0.5)
local ink, oak, copper = rgb(40, 32, 43), rgb(100, 55, 43), rgb(183, 99, 52)
local gold, cream = rgb(251, 193, 88), rgb(255, 236, 173)
local green, red = rgb(26, 91, 80), rgb(152, 50, 57)
local chestnut, pale = rgb(207, 113, 55), rgb(239, 222, 183)

local function shape(parent: Frame, name: string, x: number, dx: number, y: number,
	w: number, h: number, color: Color3, radius: number?): Frame
	local node = Instance.new("Frame")
	node.Name, node.AnchorPoint = name, center
	node.Position, node.Size = UDim2.new(x, dx, 0, y), UDim2.fromOffset(w, h)
	node.BackgroundColor3, node.BorderSizePixel, node.ZIndex = color, 0, 6
	node.Parent = parent
	if radius then
		local round = Instance.new("UICorner")
		round.CornerRadius, round.Parent = UDim.new(0, radius), node
	end
	return node
end

local function band(parent: Frame, name: string, x: number, y: number, fraction: number, h: number, color: Color3): Frame
	local part = shape(parent, name, x, 0, y, 0, h, color)
	part.Size = UDim2.new(fraction, 0, 0, h)
	return part
end

local function shade(node: Frame, top: Color3, bottom: Color3)
	node.BackgroundColor3 = Color3.new(1, 1, 1)
	local gradient = Instance.new("UIGradient")
	gradient.Color, gradient.Rotation = ColorSequence.new(top, bottom), 90
	gradient.Parent = node
end

local function valley(scene: Frame)
	shade(band(scene, "Morning", 0.5, 26, 1, 52, ink), rgb(104, 159, 181), rgb(255, 207, 138))
	shape(scene, "Sun", 0.506, 0, 20, 23, 23, cream, 12)
	shape(scene, "Cloud", 0.423, 0, 14, 36, 2, cream)
	shape(scene, "Cloud", 0.58, 0, 24, 37, 2, cream)
	for _, side in { -1, 1 } do
		shape(scene, "Ridge", 0.5 + side * 0.145, 0, 53, 42, 42, rgb(80, 112, 123)).Rotation = 45
		shape(scene, "Hill", 0.5 + side * 0.092, 0, 57, 32, 32, rgb(74, 103, 94)).Rotation = 45
	end
	for _, x in { 0.36, 0.40, 0.44, 0.568, 0.614, 0.648 } do
		shape(scene, "Poplar", x, 0, 48, 6, 14 + math.floor(x * 100) % 9, rgb(46, 82, 75), 4)
	end
	shade(band(scene, "Meadow", 0.5, 96, 1, 92, ink), rgb(161, 166, 88), rgb(53, 86, 68))
	-- The track recedes to the gap in the hills. Its line stays visible
	-- behind the saddle even when the horses are between the stables.
	for i = 0, 17 do
		local turn = -math.sin(i * 0.48) * 0.059
		local width = 0.035 + 0.022 * i + math.min(i, 4, 17 - i) * 0.012
		local y, h = if i == 17 then 138 else 52 + i * 5, if i == 17 then 8 else 5
		band(scene, "Road", 0.5 + turn, y, width, h, cream:Lerp(copper, i / 26))
	end
	for _, side in { -1, 1 } do
		for i = 0, 3 do
			local x = 0.5 + side * (0.18 + 0.065 * i)
			shape(scene, "Grass", x, 0, 120 + i % 2 * 7, 3, 12, rgb(193, 186, 83)).Rotation = side * 19
			shape(scene, "Flower", x, side * 2, 114 + i % 2 * 7, 5, 5, cream).Rotation = 45
		end
	end
end

-- The same device appears on a lintel and on the saddle leather.
local function mark(parent: Frame, rowan: boolean, dx: number, y: number)
	local badge = shape(parent, if rowan then "Sprig" else "Gate", 0.5, dx, y, 17, 17, if rowan then green else red, 5)
	local rim = Instance.new("UIStroke")
	rim.Color, rim.Thickness, rim.Parent = gold, 1, badge
	if rowan then
		shape(badge, "Stem", 0.5, 0, 9, 2, 11, cream)
		for _, sign in { -1, 1 } do
			shape(badge, "Leaf", 0.5, sign * 3, if sign < 0 then 6 else 9, 4, 7, cream, 2).Rotation = sign * 43
		end
	else
		shape(badge, "Beam", 0.5, 0, 6, 10, 3, cream)
		for _, sign in { -1, 1 } do
			shape(badge, "Post", 0.5, sign * 4, 9, 3, 10, cream)
		end
	end
end

local function portrait(door: Frame, x: number, dir: number, light: boolean)
	local coat = if light then pale else chestnut
	local mane = if light then rgb(139, 108, 77) else rgb(79, 43, 40)
	local horse = shape(door, "Horse", x, 0, 31, 34, 43, coat)
	horse.BackgroundTransparency = 1
	-- Side profile above the half door. A pale mane and the chestnut's
	-- blaze also distinguish them in silhouette at the narrowest width.
	local function cut(name: string, dx: number, y: number, w: number, h: number, color: Color3, angle: number, radius: number?)
		shape(horse, name, 0.5, dir * dx, y, w, h, color, radius).Rotation = dir * angle
	end
	cut("Mane", -11, 25, 10, 29, mane, 12, 5)
	cut("Neck", -6, 30, 16, 31, coat, 13, 6)
	cut("Ear", -8, 7, 4, 10, coat, -32, 2)
	cut("Ear", -2, 6, 4, 9, coat, 10, 2)
	cut("Cheek", -4, 16, 16, 17, coat, 0, 8)
	cut("Face", 4, 19, 21, 13, coat, 40, 5)
	cut("Forelock", -5, 10, 10, 5, mane, -12, 3)
	if not light then cut("Blaze", 8, 16, 11, 3, cream, 45, 2) end
	cut("Muzzle", 11, 25, 11, 9, if light then rgb(165, 132, 116) else mane, 29, 4)
	cut("Nostril", 13, 24, 3, 2, ink, 24, 1)
	cut("Eye", 0, 15, 4, 4, ink, 0, 2)
	cut("Catchlight", 1, 14, 1, 1, cream, 0)
	cut("Halter", 7, 21, 2, 13, gold, 43)
end

local function stable(scene: Frame, rowan: boolean, count: number)
	local dir = if rowan then 1 else -1
	local door = band(scene, if rowan then "Rowan" else "Elin", if rowan then 0.175 else 0.825, 67, 0.312, 74, oak)
	local lintel = if rowan then green else red
	local shadeRoom = band(door, "Interior", 0.5, 28, 0.9, 49, ink)
	shade(shadeRoom, ink, rgb(79, 49, 43))
	for i = 0, 3 do
		band(door, "Slate", 0.5, -14 + i * 5, 0.56 + 0.17 * i, 6, lintel:Lerp(ink, i / 8))
	end
	band(door, "Lintel", 0.5, 4, 1.06, 5, copper)
	for _, side in { -1, 1 } do
		shape(door, "Timber", 0.5 + side * 0.465, 0, 39, 5, 67, copper)
		shape(door, "Peg", 0.5 + side * 0.465, 0, 11, 3, 3, gold)
	end
	mark(door, rowan, 0, -6)
	if count == 1 then
		portrait(door, 0.5, dir, not rowan)
	elseif count == 2 then
		portrait(door, 0.278, dir, false)
		portrait(door, 0.722, dir, true)
	else
		for i = 1, 6 do
			shape(door, "Straw", 0.09 + i * 0.11, 0, 44, 14, 2, if i % 2 == 0 then gold else copper).Rotation = 27 * (-1)^i
		end
	end
	band(door, "HalfDoor", 0.5, 60, 0.90, 26, rgb(123, 70, 48))
	for i = 1, 5 do
		shape(door, "Joint", 0.05 + i * 0.15, 0, 61, 1, 23, oak)
	end
	band(door, "Rail", 0.5, 48, 0.93, 5, rgb(215, 147, 80))
	band(door, "Rail", 0.5, 72, 0.93, 4, copper)
	band(door, "Hinge", if rowan then 0.16 else 0.84, 59, 0.24, 5, ink)
	shape(door, "Bolt", if rowan then 0.205 else 0.795, 0, 59, 3, 3, gold, 2)
	shape(door, "Latch", if rowan then 0.85 else 0.15, 0, 59, 8, 8, gold).Rotation = 45
end

local function travellingHorse(group: Frame, x: number, y: number, light: boolean)
	local coat = if light then pale else chestnut
	local horse = shape(group, "Horse", x, 0, y, 37, 29, coat)
	horse.BackgroundTransparency = 1
	shape(horse, "Shadow", 0.5, -2, 28, 30, 3, oak, 2).BackgroundTransparency = 0.32
	shape(horse, "Tail", 0.5, -14, 17, 4, 14, ink, 2).Rotation = 28
	for i, leg in { -11, -7, 2, 7 } do
		shape(horse, "Leg", 0.5, leg, 22, 3, 11, if i % 2 == 0 then oak else coat).Rotation = if i % 2 == 0 then -15 else 13
	end
	shape(horse, "Body", 0.5, -3, 15, 23, 11, coat, 6)
	shape(horse, "Mane", 0.5, 6, 10, 6, 13, ink, 2).Rotation = 24
	shape(horse, "Neck", 0.5, 8, 11, 7, 15, coat, 3).Rotation = 25
	shape(horse, "Ear", 0.5, 10, 4, 3, 6, coat, 1)
	shape(horse, "Head", 0.5, 13, 8, 12, 7, coat, 3).Rotation = 32
	shape(horse, "Eye", 0.5, 12, 7, 2, 2, ink, 1)
	shape(horse, "Nose", 0.5, 17, 11, 4, 4, oak, 2)
end

local function saddle(scene: Frame)
	local rack = shape(scene, "SaddleRack", 0.5, 0, 118, 74, 8, oak, 3)
	for _, side in { -1, 1 } do
		shape(rack, "Leg", 0.5, side * 26, 14, 6, 22, oak).Rotation = -side * 12
	end
	local seat = shape(scene, "EmptySaddle", 0.5, 0, 111, 58, 24, rgb(120, 55, 36), 7)
	shape(seat, "Skirt", 0.5, -3, 20, 53, 24, rgb(153, 74, 42), 9)
	shape(seat, "Seat", 0.5, -3, 5, 50, 7, copper, 3)
	shape(seat, "Cantle", 0.5, -25, 0, 11, 18, copper, 4).Rotation = -40
	shape(seat, "Pommel", 0.5, 20, 0, 10, 17, copper, 4).Rotation = 32
	shape(seat, "Horn", 0.5, 24, -8, 11, 5, oak, 2)
	shape(seat, "Strap", 0.5, 23, 18, 6, 29, oak)
	shape(seat, "Buckle", 0.5, 23, 12, 8, 4, gold)
	shape(seat, "Stirrup", 0.5, 23, 34, 12, 10, gold, 3)
	shape(seat, "Opening", 0.5, 23, 33, 8, 6, oak, 2)
	mark(seat, true, -17, 19)
	mark(seat, false, 5, 19)
end

function StableScene.mount(parent: Frame, homeCount: number, allyCount: number, travelling: boolean)
	local old = parent:FindFirstChild("StableScene")
	if old then old:Destroy() end
	local scene = Instance.new("Frame")
	scene.Name, scene.Size, scene.ZIndex = "StableScene", UDim2.fromScale(1, 1), 6
	scene.BackgroundColor3, scene.BorderSizePixel, scene.ClipsDescendants = ink, 0, true
	scene.Parent = parent
	valley(scene)
	stable(scene, true, homeCount)
	stable(scene, false, allyCount)
	if travelling and homeCount == 0 and allyCount == 0 then
		local pair = shape(scene, "RoadPair", 0.5, 0, 66, 80, 45, ink)
		pair.BackgroundTransparency = 1
		travellingHorse(pair, 0.25, 15, false)
		travellingHorse(pair, 0.75, 29, true)
	end
	saddle(scene)
end

return StableScene
