--!strict
-- The standard over the gate identifies the owner. The lower bar is the
-- hold of that owner, including the fresh hold after a transfer.
local Scene = {}
local rgb = Color3.fromRGB
local ink, brass, stone = rgb(26, 29, 42), rgb(238, 189, 95), rgb(148, 144, 140)
local blue, red, ivory = rgb(32, 87, 157), rgb(146, 48, 45), rgb(255, 240, 202)

local function block(parent: Frame, name: string, x: number, dx: number, y: number, w: number, h: number, color: Color3): Frame
	local item = Instance.new("Frame")
	item.Name, item.AnchorPoint = name, Vector2.new(0.5, 0)
	item.Position, item.Size = UDim2.new(x, dx, 0, y), UDim2.fromOffset(w, h)
	item.BackgroundColor3, item.BorderSizePixel, item.ZIndex = color, 0, 7
	item.Parent = parent
	return item
end

function Scene.mount(parent: Frame, owner: string, hold: number, maximum: number)
	local paint = if owner == "Arthur" then blue else red
	local sky = block(parent, "RavenKeep", 0.5, 0, 0, 0, 92, rgb(122, 159, 183))
	sky.Size = UDim2.new(1, 0, 0, 92)
	local wall = block(sky, "Wall", 0.5, 0, 55, 0, 37, stone)
	wall.Size = UDim2.new(1, 0, 0, 37)
	for i = 1, 12 do
		block(wall, "Merlon", (i - 0.5) / 12, 0, -8, 13, 9, stone)
	end
	for _, dx in { -61, 61 } do
		local tower = block(sky, "Tower", 0.5, dx, 29, 34, 63, rgb(186, 180, 165))
		for _, x in { -13, 0, 13 } do
			block(tower, "Stone", 0.5, x, -9, 8, 10, rgb(186, 180, 165))
		end
		block(tower, "Loophole", 0.5, 0, 8, 5, 18, ink)
	end
	local gate = block(sky, "Gate", 0.5, 0, 35, 71, 57, rgb(209, 198, 183))
	block(gate, "Door", 0.5, 0, 19, 38, 38, ink)
	for i = 1, 5 do
		block(gate, "Bar", 0.5, (i - 3) * 8, 19, 3, 38, rgb(100, 71, 50))
	end
	block(gate, "Bolt", 0.5, 0, 34, 35, 4, brass)
	block(sky, "Staff", 0.5, -16, 4, 3, 31, ink)
	local flag = block(sky, "Standard", 0.5, 1, 4, 32, 22, paint)
	block(flag, "Seal", 0.5, 0, 6, 10, 10, brass).Rotation = 45
	local title = Instance.new("TextLabel")
	title.Name, title.Text = "Holder", string.format("%s   ·   %d / %d", owner, hold, maximum)
	title.BackgroundTransparency, title.ZIndex = 1, 8
	title.Font, title.TextColor3, title.TextSize = Enum.Font.GothamBold, ivory, 15
	title.Position, title.Size = UDim2.fromOffset(0, 94), UDim2.new(1, 0, 0, 25)
	title.Parent = parent
	local track = block(parent, "Hold", 0.5, 0, 122, 0, 9, rgb(59, 67, 81))
	track.Size = UDim2.new(1, -16, 0, 9)
	local fill = block(track, "Strength", 0, 0, 0, 0, 9, brass)
	fill.AnchorPoint, fill.Size = Vector2.zero, UDim2.fromScale(hold / maximum, 1)
end

return Scene
