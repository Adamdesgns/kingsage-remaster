--!strict
-- A private illustration of the three atlas paths. The story owns all
-- choices, timing and consequences. The map only hands back a route name.
local WinterMap = {}
local rgb = Color3.fromRGB
local ink, paper, gold = rgb(20, 31, 42), rgb(255, 244, 213), rgb(255, 203, 105)
local center = Vector2.new(0.5, 0.5)
local lanes = {
	{ id = "west", label = "OAK", color = rgb(147, 221, 176) },
	{ id = "center", label = "FORT", color = rgb(225, 215, 174) },
	{ id = "east", label = "ARCH", color = rgb(238, 165, 127) },
}

local function round(node: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = node
end

local function mark(parent: GuiObject, name: string, x: number, dx: number, y: number,
	width: number, height: number, color: Color3, radius: number?): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = center
	frame.Position = UDim2.new(x, dx, 0, y)
	frame.Size = UDim2.fromOffset(width, height)
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.ZIndex = parent.ZIndex
	frame.Parent = parent
	if radius then round(frame, radius) end
	return frame
end

local function title(parent: GuiObject, text: string, dx: number, size: number)
	local label = Instance.new("TextLabel")
	label.Name, label.Text = text, text
	label.Font, label.TextSize = Enum.Font.GothamBold, size
	label.TextColor3, label.BackgroundTransparency = paper, 1
	label.AnchorPoint, label.Position = center, UDim2.new(0.5, dx, 0.5, 0)
	label.Size = UDim2.new(1, -2 * math.abs(dx), 1, 0)
	label.ZIndex, label.Parent = parent.ZIndex, parent
end

local function endpoints(map: Frame)
	local top = mark(map, "RoundTable", 0.5, 0, 17, 88, 26, ink, 13)
	top.ZIndex = 7
	local carving = mark(top, "Carving", 0.5, -30, 13, 20, 20, gold, 10)
	mark(carving, "Inlay", 0.5, 0, 10, 14, 14, rgb(115, 66, 39), 7)
	mark(carving, "Rose", 0.5, 0, 10, 6, 6, paper).Rotation = 45
	for i = 0, 7 do
		local angle = i * math.pi / 4
		mark(carving, "Seat", 0.5, 9 * math.cos(angle), 10 + 9 * math.sin(angle), 2, 2, ink)
	end
	title(top, "TABLE", 10, 13)
	local bottom = mark(map, "PendragonBeacon", 0.5, 0, 143, 100, 26, ink, 13)
	bottom.ZIndex = 7
	mark(bottom, "Tower", 0.5, -36, 18, 10, 9, paper)
	mark(bottom, "Brazier", 0.5, -36, 14, 16, 3, gold)
	mark(bottom, "Flame", 0.5, -36, 8, 8, 8, rgb(255, 134, 58), 2).Rotation = 45
	mark(bottom, "Ember", 0.5, -36, 10, 5, 5, gold, 2)
	title(bottom, "BEACON", 10, 13)
end

local function landmark(face: GuiObject, id: string, tint: Color3)
	if id == "west" then
		mark(face, "Trunk", 0.5, 0, 21, 11, 16, rgb(187, 123, 69))
		mark(face, "Hollow", 0.5, 0, 24, 5, 9, ink, 4)
		for i = -1, 1 do
			mark(face, "Crown", 0.5, i * 10, 12 + math.abs(i) * 4, 16, 15, tint, 8)
		end
	elseif id == "center" then
		mark(face, "Rampart", 0.5, 0, 19, 32, 19, tint, 8)
		mark(face, "Courtyard", 0.5, 0, 15, 23, 8, ink, 4)
		for i = -2, 2 do
			mark(face, "Merlon", 0.5, i * 6, 9, 4, 6, tint)
		end
		mark(face, "Gate", 0.5, 0, 25, 7, 9, ink, 4)
	else
		-- Two remaining spans with daylight through the broken channel.
		for _, side in { -1, 1 } do
			mark(face, "Pier", 0.5, side * 11, 19, 17, 20, tint)
			mark(face, "Archway", 0.5, side * 11, 22, 10, 16, ink, 5)
			mark(face, "Channel", 0.5, side * 12, 8, 19, 4, tint)
		end
	end
end

local function crossing(map: Frame, raining: boolean)
	if raining then
		local flood = mark(map, "FloodedStones", 0.5, 0, 44, 76, 19, rgb(16, 80, 117), 9)
		flood.ZIndex = 7
		for _, side in { -1, 1 } do
			mark(flood, "Ripple", 0.5, side * 32, 8, 8, 2, rgb(143, 230, 244))
			mark(flood, "Ripple", 0.5, side * 30, 12, 6, 2, rgb(143, 230, 244))
		end
		title(flood, "FLOOD", 0, 12)
	else
		for i = -1, 1 do
			mark(map, "SteppingStone", 0.5, i, 44 + i * 7, 11, 5, paper, 2)
		end
	end
end

function WinterMap.mount(parent: Frame, raining: boolean, picked: string?, choose: (string) -> ())
	local old = parent:FindFirstChild("WinterMap")
	if old then old:Destroy() end
	local map = Instance.new("Frame")
	map.Name, map.Size = "WinterMap", UDim2.fromScale(1, 1)
	map.ZIndex, map.BorderSizePixel = parent.ZIndex, 0
	map.BackgroundColor3 = Color3.new(1, 1, 1)
	map.Parent = parent
	round(map, 9)
	local sky = Instance.new("UIGradient")
	sky.Color = ColorSequence.new(rgb(41, 65, 77), rgb(25, 47, 50))
	sky.Rotation, sky.Parent = 90, map

	-- Small inked pines sit in the gutters, off the roads and tap targets.
	for _, x in { 1 / 3, 2 / 3 } do
		for _, y in { 37, 119 } do
			for i = 0, 2 do
				mark(map, "Pine", x, 0, y + i * 4, 6 + i * 2, 6 + i * 2, rgb(72, 99, 98)).Rotation = 45
			end
		end
	end
	local locked = picked ~= nil
	for i, lane in lanes do
		local x = (i - 0.5) / 3
		local chosen = lane.id == picked
		local tint = if chosen then gold elseif locked then rgb(150, 165, 171) else lane.color
		local width = if chosen then 6 else 3
		if i ~= 2 then
			for _, y in { 17, 143 } do
				local road = mark(map, lane.id .. "Turn", (x + 0.5) / 2, 0, y, 0, width, tint)
				road.Size = UDim2.new(1 / 3, 0, 0, width)
				mark(map, "Waystone", x, 0, y, 8, 8, tint).Rotation = 45
			end
		end
		mark(map, lane.id .. "North", x, 0, 17, width, 71, tint).AnchorPoint = Vector2.new(0.5, 0)
		mark(map, lane.id .. "South", x, 0, 88, width, 55, tint).AnchorPoint = Vector2.new(0.5, 0)
		for _, side in { -1, 1 } do
			mark(map, "Direction", x, side * 3, 124, 9, 3, tint).Rotation = -side * 40
		end

		local face: TextButton | TextLabel
		if picked == nil then
			local button = Instance.new("TextButton")
			button.SelectionOrder = i
			button.Activated:Connect(function()
				if locked or map.Parent ~= parent or button.Parent ~= map then return end
				locked = true
				choose(lane.id)
			end)
			face = button
		else
			face = Instance.new("TextLabel")
		end
		face.Name, face.Text = lane.id, lane.label
		face.AnchorPoint, face.Position = center, UDim2.new(x, 0, 0, 88)
		face.Size = UDim2.fromOffset(72, 56)
		face.ZIndex, face.BorderSizePixel = 7, 0
		face.TextYAlignment = Enum.TextYAlignment.Bottom
		face.Font, face.TextSize = Enum.Font.GothamBold, 14
		face.BackgroundColor3, face.TextColor3 = if chosen then rgb(79, 55, 29) else ink, paper
		face.Parent = map
		round(face, 8)
		local border = Instance.new("UIStroke")
		border.ApplyStrokeMode, border.Color = Enum.ApplyStrokeMode.Border, tint
		border.Thickness, border.Parent = if chosen then 3 else 1, face
		local padding = Instance.new("UIPadding")
		padding.PaddingBottom, padding.Parent = UDim.new(0, 5), face
		landmark(face, lane.id, tint)
		if chosen then mark(face, "Selected", 0.5, -27, 10, 7, 7, gold).Rotation = 45 end
	end
	endpoints(map)
	crossing(map, raining)
end

return WinterMap
