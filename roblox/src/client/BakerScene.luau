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

function Scene.mount(parent: Frame, page: any)
	local sky = block(parent, "Valley", 0.5, 0, 0, 0, 98, rgb(108, 155, 181))
	sky.Size = UDim2.new(1, 0, 0, 98)
	local grass = block(sky, "Meadow", 0.5, 0, 48, 0, 50, moss)
	grass.Size = UDim2.new(1, 0, 0, 50)
	local road = block(sky, "Road", 0.5, 0, 71, 0, 11, straw)
	road.Size = UDim2.new(1, 0, 0, 11)
	local stream = block(sky, "River", 0.5, 0, 32, 34, 66, rgb(38, 98, 145))
	for _, y in { 8, 20, 52 } do block(stream, "Ripple", 0.5, 0, y, 21, 2, rgb(150, 207, 236)) end
	if page.bridge then
		for i = -3, 3 do block(sky, "Plank", 0.5, i * 7, 67, 6, 18, wood) end
	end
	local store = block(sky, "Mill", 0.83, 0, 34, 59, 51, rgb(189, 154, 107))
	block(store, "Roof", 0.5, 0, -8, 67, 11, wood)
	block(store, "Door", 0.5, 0, 14, 44, 37, ink)
	for i = 1, page.stock do sack(store, if i == 1 then -9 else 9, 30) end
	if page.stock == 1 then
		local x = if page.stage == "bell" then 0.64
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
	local line = block(parent, "Time", 0.5, 0, 113, 0, 6, rgb(59, 67, 81))
	line.Size = UDim2.new(1, -24, 0, 6)
	local span = page.span
	if page.due then
		local arrival = block(line, "Arrival", page.due / span, 0, -4, 11, 11, gold)
		arrival.Rotation = 45
	end
	block(line, "Bell", page.bell / span, 0, -7, 3, 20, cream)
end

return Scene
