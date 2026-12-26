--!strict
-- A still illustration in the book. The storyteller supplies the stage and
-- the banner's fate. The seal only identifies the order that was left.
local SupperScene = {}
local rgb = Color3.fromRGB
local center = Vector2.new(0.5, 0.5)
local shadow, wine = rgb(29, 27, 42), rgb(105, 36, 52)
local oak, brass, gold, ivory = rgb(103, 53, 42), rgb(171, 101, 49), rgb(244, 181, 80), rgb(255, 234, 176)
local blue = rgb(34, 83, 107)

-- Horizontal fractions keep the window, throne and table settings separate
-- as the page widens. Individual carvings stay the same size on a phone.
local function shape(parent: Frame, name: string, x: number, dx: number, y: number,
	w: number, h: number, color: Color3, radius: number?): Frame
	local item = Instance.new("Frame")
	item.Name, item.AnchorPoint = name, center
	item.Position, item.Size = UDim2.new(x, dx, 0, y), UDim2.fromOffset(w, h)
	item.BackgroundColor3, item.BorderSizePixel, item.ZIndex = color, 0, 6
	item.Parent = parent
	if radius then
		local corner = Instance.new("UICorner")
		corner.CornerRadius, corner.Parent = UDim.new(0, radius), item
	end
	return item
end

local function wash(item: Frame, top: Color3, bottom: Color3)
	item.BackgroundColor3 = Color3.new(1, 1, 1)
	local gradient = Instance.new("UIGradient")
	gradient.Color, gradient.Rotation = ColorSequence.new(top, bottom), 90
	gradient.Parent = item
end

local function hall(scene: Frame, dawn: boolean, night: boolean)
	wash(scene, if dawn then rgb(57, 69, 92) else rgb(48, 33, 48),
		if dawn then rgb(145, 144, 154) elseif night then rgb(69, 64, 93) else rgb(174, 87, 59))
	for row = 0, 4 do
		shape(scene, "Mortar", 0.5, 0, row * 18 + 6, 0, 1, shadow).Size = UDim2.new(1, 0, 0, 1)
		for i = 1, 4 do
			local bond = shape(scene, "Joint", (i - row % 2 * 0.5) / 5, 0, row * 18 + 15, 1, 17, shadow)
			bond.BackgroundTransparency = 0.45
		end
	end
	local cloth = shape(scene, "WallHanging", 0.138, 0, 31, 39, 62, blue)
	shape(cloth, "Tail", 0.5, 0, 61, 27, 27, blue).Rotation = 45
	for _, side in { -1, 1 } do
		shape(cloth, "Braid", 0.5, side * 16, 30, 2, 60, gold)
		shape(cloth, "Hem", 0.5, side * 8, 68, 2, 23, gold).Rotation = side * 45
	end
	shape(cloth, "Rod", 0.5, 0, 6, 53, 4, brass)
	shape(cloth, "Star", 0.5, 0, 33, 17, 17, gold).Rotation = 45
	shape(cloth, "Star", 0.5, 0, 33, 17, 17, gold)
	shape(cloth, "Sun", 0.5, 0, 33, 11, 11, ivory, 6)
end

local function lookout(scene: Frame, dawn: boolean, night: boolean, held: boolean?)
	local arch = shape(scene, "Arch", 0.816, 0, 39, 83, 74, shadow, 32)
	local sky = shape(arch, "Window", 0.5, 0, 39, 73, 66, shadow, 27)
	if night then
		wash(sky, rgb(31, 37, 78), rgb(82, 100, 150))
		shape(sky, "Moon", 0.5, -14, 15, 12, 12, ivory, 6)
		for _, dx in { -24, -4, 17, 26 } do
			shape(sky, "Star", 0.5, dx, 15 + dx % 7, 2, 2, ivory)
		end
	else
		wash(sky, if dawn then rgb(120, 176, 212) else rgb(163, 79, 106),
			if dawn then rgb(255, 229, 170) else rgb(255, 167, 87))
		shape(sky, "Sun", 0.5, -17, if dawn then 31 else 40, 16, 16, ivory, 8)
		shape(sky, "Cloud", 0.5, -18, 29, 25, 2, ivory).BackgroundTransparency = 0.6
	end
	shape(sky, "Hill", 0.5, -16, 52, 26, 26, rgb(73, 84, 110)).Rotation = 45
	shape(sky, "Hill", 0.5, 17, 53, 22, 22, rgb(65, 79, 103)).Rotation = 45
	local stone = rgb(45, 50, 73)
	shape(sky, "Fort", 0.5, 4, 47, 40, 19, stone)
	for _, side in { -1, 1 } do
		shape(sky, "Tower", 0.5, 4 + side * 13, 42, 12, 27, stone)
		for i = -1, 1 do
			shape(sky, "Battlement", 0.5, 4 + side * 13 + i * 4, 28, 3, 6, stone)
		end
		shape(sky, "Lantern", 0.5, 4 + side * 13, 38, 3, 6, if dawn then shadow else gold)
	end
	shape(sky, "Gate", 0.5, 4, 50, 11, 17, shadow, 6)
	shape(sky, "Hillside", 0.5, 0, 57, 73, 13, rgb(52, 71, 79))
	if not dawn or held == true then
		shape(sky, "Flagstaff", 0.5, 1, 23, 2, 31, shadow)
		shape(sky, "Banner", 0.5, 11, 13, 19, 10, wine)
		shape(sky, "Device", 0.5, 9, 13, 5, 5, gold).Rotation = 45
	elseif held == false then
		shape(sky, "BrokenStaff", 0.5, 3, 36, 2, 20, shadow).Rotation = 76
		shape(sky, "FallenBanner", 0.5, 4, 41, 13, 11, wine).Rotation = -13
		shape(sky, "Device", 0.5, 4, 41, 5, 5, gold).Rotation = 45
		shape(sky, "Tatter", 0.5, 1, 48, 4, 7, wine).Rotation = -13
		shape(sky, "Tatter", 0.5, 9, 46, 3, 5, wine).Rotation = -13
	end
	shape(arch, "Sill", 0.5, 0, 72, 88, 8, if dawn then rgb(148, 141, 141) else rgb(116, 86, 80))
end

local function chair(scene: Frame, guest: boolean)
	local back = shape(scene, "KingsChair", 0.5, 0, 49, 70, 73, oak, 12)
	shape(back, "CarvedRail", 0.5, 0, 32, 62, 59, brass, 10)
	local cushion = shape(back, "Velvet", 0.5, 0, 33, 54, 53, wine, 8)
	wash(cushion, rgb(158, 44, 54), rgb(86, 30, 53))
	for _, side in { -1, 1 } do
		shape(back, "Post", 0.5, side * 33, 34, 8, 62, brass, 2)
		shape(back, "Finial", 0.5, side * 33, 1, 9, 9, gold).Rotation = 45
		shape(back, "Arm", 0.5, side * 31, 58, 14, 17, oak, 4)
		shape(back, "Boss", 0.5, side * 31, 54, 9, 9, gold, 5)
		for i = 1, 3 do
			shape(back, "Stud", 0.5, side * 22, 10 + i * 12, 3, 3, gold).Rotation = 45
		end
	end
	shape(back, "Seat", 0.5, 0, 60, 50, 8, rgb(176, 54, 54), 4)
	if guest then
		-- A pair of crossed oars identifies the ferryman's place.
		for _, angle in { -35, 35 } do
			shape(back, "Oar", 0.5, 0, 28, 4, 40, ivory, 2).Rotation = angle
			shape(back, "Blade", 0.5, if angle < 0 then 10 else -10, 42, 9, 14, gold, 3).Rotation = angle
		end
		return
	end
	shape(back, "Crown", 0.5, 0, 13, 26, 7, gold, 2)
	for i = -1, 1 do
		shape(back, "Prong", 0.5, i * 10, 8, 5, if i == 0 then 17 else 11, gold).Rotation = i * 18
		shape(back, "Pearl", 0.5, i * 12, if i == 0 then 0 else 3, 4, 4, ivory, 2)
	end
	shape(back, "Jewel", 0.5, 0, 13, 5, 5, blue).Rotation = 45
end

local function board(scene: Frame, dawn: boolean)
	-- Planks widen towards the reader. The brass-edged runner leads back
	-- to the single untouched place setting at the far end of the table.
	for i = 0, 9 do
		local patina = if dawn then rgb(119, 89, 81) else rgb(160, 85, 49)
		local plank = shape(scene, "TablePlank", 0.5, 0, 82 + i * 6, 0, 6, patina:Lerp(oak, i * 0.065))
		plank.Size = UDim2.new(0.55 + i * 0.05, 0, 0, 6)
		local border = shape(scene, "Braid", 0.5, 0, 82 + i * 6, 62 + i * 4, 6, brass)
		shape(border, "Runner", 0.5, 0, 3, 56 + i * 4, 6, blue)
	end
	shape(scene, "Skirt", 0.5, 0, 140, 0, 3, shadow).Size = UDim2.new(1, 0, 0, 4)
	for i = -2, 2 do
		shape(scene, "Embroidery", 0.5, i * 13, 131, if i == 0 then 8 else 4, if i == 0 then 8 else 4, gold).Rotation = 45
	end
end

local function candle(scene: Frame, dawn: boolean, night: boolean)
	local x = 0.242
	shape(scene, "Saucer", x, 0, 106, 34, 7, brass, 4)
	shape(scene, "Stem", x, 0, 97, 7, 16, brass)
	shape(scene, "Cup", x, 0, 90, 22, 6, gold, 3)
	local h = if dawn then 6 elseif night then 17 else 28
	local y = 88 - h
	local wax = if dawn then rgb(185, 180, 169) else ivory
	shape(scene, "Wax", x, 0, 88 - h / 2, 13, h, wax, 2)
	shape(scene, "Wick", x, 0, y - 2, 2, 6, shadow)
	if dawn then
		shape(scene, "Spent", x, -3, 87, 20, 3, wax, 2)
		return
	end
	for i = 1, 3 do
		local halo = shape(scene, "Glow", x, 0, y - 10, i * 19, i * 19, gold, 30)
		halo.BackgroundTransparency = 0.87
	end
	shape(scene, "Drip", x, -4, y + 5, 3, 12, Color3.new(1, 1, 1), 2)
	shape(scene, "Flame", x, 0, y - 11, 9, 15, gold, 5).Rotation = 12
	shape(scene, "Heart", x, 0, y - 9, 5, 10, ivory, 3)
end

local function supper(scene: Frame, warm: boolean)
	shape(scene, "Plate", 0.5, 0, 109, 60, 9, rgb(203, 177, 138), 5)
	shape(scene, "Bowl", 0.5, 0, 101, 46, 18, wine, 8)
	shape(scene, "Rim", 0.5, 0, 96, 49, 10, ivory, 6)
	shape(scene, "Stew", 0.5, 0, 96, 42, 7, if warm then rgb(207, 87, 30) else rgb(126, 92, 72), 4)
	for i = -1, 1 do
		shape(scene, "Herb", 0.5, i * 10, 96, 5, 3, rgb(120, 143, 70)).Rotation = 18 * i
		if warm then
			for j = 0, 2 do
				local side = if j == 1 then 1 else -1
				local curl = shape(scene, "Steam", 0.5, i * 10, 88 - j * 6 - (if i == 0 then 5 else 0), 2, 8, ivory)
				curl.BackgroundTransparency, curl.Rotation = j * 0.2 + 0.12, side * 23
			end
		end
	end
	shape(scene, "Bread", 0.303, 0, 122, 37, 16, brass, 8)
	shape(scene, "Crust", 0.303, 0, 119, 36, 13, gold, 7)
	for i = -1, 1 do
		shape(scene, "Score", 0.303, i * 8, 118, 3, 8, ivory, 2).Rotation = 28
	end
	shape(scene, "GobletFoot", 0.694, 0, 102, 16, 3, brass)
	shape(scene, "GobletStem", 0.694, 0, 96, 4, 10, gold)
	shape(scene, "Goblet", 0.694, 0, 86, 19, 14, brass, 7)
	shape(scene, "GobletLip", 0.694, 0, 80, 21, 4, gold, 2)
end

local function orders(scene: Frame, post: string?)
	local scroll = shape(scene, "Orders", 0.77, 0, 119, 51, 24, ivory, 2)
	for _, side in { -1, 1 } do
		shape(scroll, "Roll", 0.5, side * 25, 12, 6, 28, rgb(212, 164, 105), 3)
	end
	for i = 0, 2 do shape(scroll, "Script", 0.5, -11, 7 + i * 5, 14 - i * 2, 1, oak) end
	shape(scroll, "Ribbon", 0.5, 8, 13, 7, 27, wine)
	shape(scroll, "Seal", 0.5, 8, 12, 16, 16, rgb(183, 45, 43), 8)
	if post == "guardGate" then
		shape(scroll, "GateImpression", 0.5, 8, 11, 9, 3, gold)
		for _, dx in { 5, 11 } do shape(scroll, "Pillar", 0.5, dx, 14, 3, 5, gold) end
	elseif post == "holdKeep" then
		shape(scroll, "KeepImpression", 0.5, 8, 12, 7, 7, gold).Rotation = 45
	end
end

local function bridge(scene: Frame, traced: boolean)
	wash(scene, rgb(51, 78, 95), rgb(246, 185, 108))
	shape(scene, "Sun", 0.18, 0, 28, 28, 28, ivory, 14)
	for i = 0, 7 do
		local ridge = shape(scene, "Ridge", (i + 0.5) / 8, 0, 50 + i % 3 * 6, 0, 48, rgb(48, 76, 79), 18)
		ridge.Size = UDim2.new(0.125, 0, 0, 48)
	end
	local water = shape(scene, "River", 0.5, 0, 110, 0, 64, blue)
	water.Size = UDim2.new(1, 0, 0, 64)
	wash(water, rgb(70, 140, 150), rgb(34, 74, 108))
	for i = 1, 8 do
		shape(scene, "Ripples", i / 9, 0, 122 + i % 3 * 6, 18, 2, rgb(146, 197, 184))
	end
	for _, side in { -1, 1 } do
		local pier = shape(scene, "Pier", 0.5 + side * 0.375, side * 6, 96, 25, 41, shadow)
		shape(pier, "Cap", 0.5, 0, 3, 31, 7, brass)
		for i = 1, 3 do shape(pier, "Block", 0.5, 0, 6 + i * 9, 23, 8, rgb(112, 113, 109)) end
	end
	for i = 1, 8 do
		local stone = shape(scene, "Stone", (i - 0.5) / 8, 0, 75, 0, 18, rgb(123, 118, 109))
		stone.Size = UDim2.new(0.125, -1, 0, 18)
		shape(stone, "Edge", 0.5, 0, 2, 0, 4, ivory).Size = UDim2.new(1, 0, 0, 4)
	end
	if not traced then return end
	-- The gate and oar belong on individual stones. Keep their order
	-- consistent with the invitations in the footer and the spoken clue.
	for index, name in { "Elin", "Rhys" } do
		local stone = if index == 1 then 3 else 6
		local x = (stone - 0.5) / 8
		local mark = shape(scene, "Mark", x, 0, 75, 20, 18, gold, 3)
		if name == "Rhys" then
			shape(mark, "Oar", 0.5, 0, 9, 3, 15, oak).Rotation = 40
			shape(mark, "Blade", 0.5, -4, 13, 6, 7, oak, 2).Rotation = 40
		else
			shape(mark, "Gate", 0.5, 0, 6, 14, 3, oak)
			for _, dx in { -5, 5 } do shape(mark, "Post", 0.5, dx, 11, 3, 11, oak) end
		end
		local inscription = Instance.new("TextLabel")
		inscription.Name, inscription.Text, inscription.TextSize = "Maker", name, 16
		inscription.Font, inscription.TextColor3 = Enum.Font.GothamBold, ivory
		inscription.BackgroundColor3, inscription.BorderSizePixel, inscription.ZIndex = shadow, 0, 7
		inscription.AnchorPoint, inscription.Position = center, UDim2.new(x, 0, 0, 100)
		inscription.Size, inscription.Parent = UDim2.fromOffset(50, 22), scene
	end
end

local function guestCard(scene: Frame, stage: string?)
	if stage ~= "private" and stage ~= "named" and stage ~= "hidden" then return end
	local card = shape(scene, "GuestCard", 0.77, 0, 119, 54, 24, ivory, 3)
	shape(card, "Fold", 0.5, 0, 21, 52, 3, brass)
	if stage == "named" then
		local name = Instance.new("TextLabel")
		name.Name, name.Text, name.TextSize = "GuestName", "Rhys", 17
		name.Font, name.TextColor3 = Enum.Font.Garamond, shadow
		name.BackgroundTransparency, name.ZIndex = 1, 7
		name.Size, name.Parent = UDim2.new(1, 0, 1, -4), card
	elseif stage == "hidden" then
		shape(card, "Closed", 0.5, 0, 10, 50, 18, rgb(214, 171, 117), 2)
		shape(card, "WaxSeal", 0.5, 0, 10, 13, 13, wine, 7)
	end
end

function SupperScene.mount(parent: Frame, stage: string, post: string?, held: boolean?)
	local old = parent:FindFirstChild("SupperScene")
	if old then old:Destroy() end
	local scene = Instance.new("Frame")
	scene.Name, scene.ZIndex, scene.BorderSizePixel = "SupperScene", 6, 0
	scene.Size, scene.ClipsDescendants = UDim2.fromScale(1, 1), true
	scene.Parent = parent
	local dawn, night = stage == "dawn", stage == "sealed"
	local guest = stage == "guest"
	if guest and (post == "bridge" or post == "choose" or post == "elin" or post == "merlin") then
		bridge(scene, post ~= "bridge")
		return
	end
	hall(scene, dawn, night)
	lookout(scene, dawn, night, held)
	chair(scene, guest)
	board(scene, dawn)
	candle(scene, dawn, night)
	supper(scene, stage == "supper" or (guest and post ~= "done"))
	if guest then guestCard(scene, post) end
	if dawn or night then orders(scene, post) end
end

return SupperScene
