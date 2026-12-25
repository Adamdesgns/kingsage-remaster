--!strict
-- A spectator's view above the rail. The same proportions and gear are
-- used for each rider. A raised lance clears the lane during recovery.
local PennantScene = {}
local rgb = Color3.fromRGB
local iron, linen, oak = rgb(38, 42, 61), rgb(254, 237, 197), rgb(103, 52, 37)
local brass, blue, red = rgb(245, 184, 61), rgb(30, 82, 149), rgb(168, 48, 42)
local center = Vector2.new(0.5, 0.5)

local function part(parent: Frame, name: string, x: number, dx: number, y: number, w: number, h: number,
	color: Color3, round: number?): Frame
	local item = Instance.new("Frame")
	item.Name, item.AnchorPoint = name, center
	item.Size, item.Position = UDim2.fromOffset(w, h), UDim2.new(x, dx, 0, y)
	item.BackgroundColor3, item.BorderSizePixel, item.ZIndex = color, 0, 6
	item.Parent = parent
	if round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius, corner.Parent = UDim.new(0, round), item
	end
	return item
end

local function field(scene: Frame, stage: string)
	local sky = Instance.new("UIGradient")
	sky.Rotation = 90
	sky.Color = ColorSequence.new(rgb(101, 148, 180), rgb(240, 202, 129))
	sky.Parent = scene
	for _, y in { 22, 74, 138 } do
		local strip = part(scene, "Rail", 0.5, 0, y, 0, 5, oak)
		strip.Size = UDim2.new(1, 0, 0, 5)
		part(strip, "Edge", 0.5, 0, 1, 0, 2, linen).Size = UDim2.new(1, 0, 0, 2)
	end
	for i = 1, 9 do
		part(scene, "Stake", i / 10, 0, 77, 3, 10, oak)
	end
	for i, color in { red, rgb(198, 221, 229), brass } do
		local x = 0.25 * i
		local post = part(scene, "Pennant", x, 0, 13, 3, 23, iron)
		part(post, "Flag", 0.5, 9, 6, 16, 10, color, 1)
		part(post, "Fly", 0.5, 16, 6, 7, 7, color).Rotation = 45
		if stage == "marks" then part(post, "Mark", 0.5, 0, 19, 8, 8, linen, 4) end
	end
	if stage == "stands" then
		for i = 1, 8 do
			local x = (i - 0.5) / 8
			part(scene, "Spectator", x, 0, 134, 17, 13, if i % 2 == 1 then iron else oak, 5)
			part(scene, "Hood", x, 0, 126, 13, 13, if i % 2 == 1 then blue else red, 7)
		end
	end
end

local function rider(scene: Frame, x: number, y: number, direction: number, stage: string, hit: boolean)
	local livery = if direction == 1 then blue else red
	local cloak = if direction == 1 then rgb(81, 146, 206) else rgb(229, 95, 53)
	local horse = part(scene, "Rider", x, 0, y, 60, 52, iron)
	horse.BackgroundTransparency = 1
	local function cut(name: string, dx: number, dy: number, w: number, h: number, color: Color3, angle: number?, radius: number?)
		local block = part(horse, name, 0.5, dx * direction, dy, w, h, color, radius)
		block.Rotation = (angle or 0) * direction
		return block
	end
	cut("Shadow", 0, 52, 47, 4, oak, 0, 2).BackgroundTransparency = 0.55
	cut("Tail", -23, 34, 6, 19, iron, 32, 3)
	for i, dx in { -16, -9, 6, 13 } do
		local angle = if stage == "finish" then 2 else if i % 2 == 0 then -22 else 23
		cut("Leg", dx, 42, 4, 17, oak, angle, 2)
		cut("Hoof", dx - 3 * math.sin(math.rad(angle)), 49, 6, 4, iron, angle, 1)
	end
	cut("Horse", -2, 32, 38, 17, rgb(178, 91, 49), 0, 8)
	cut("Barding", -5, 30, 30, 13, livery, 0, 4)
	cut("Hem", -5, 36, 30, 2, brass)
	cut("Mane", 12, 23, 8, 21, iron, 23, 3)
	cut("Neck", 16, 24, 10, 21, rgb(182, 96, 46), 22, 4)
	cut("Ear", 18, 12, 4, 8, oak, 14, 2)
	cut("Face", 22, 18, 15, 10, rgb(202, 119, 73), 30, 5)
	cut("Eye", 20, 16, 3, 3, iron, 0, 2)
	cut("Halter", 25, 20, 3, 10, brass, 31)
	cut("Rein", 15, 21, 23, 2, oak, -4)
	cut("Cloak", -9, 18, 16, 13, cloak, -20, 4)
	cut("Tabard", -2, 19, 14, 17, livery, 0, 4)
	cut("Boot", 2, 32, 6, 14, iron, -12, 2)
	cut("Helm", 0, 7, 13, 14, rgb(192, 204, 209), 0, 6)
	cut("Visor", 2, 7, 11, 3, iron)
	cut("Crest", -5, 1, 10, 3, livery, -6, 2)
	cut("Shield", -6, 20, 11, 14, brass, 0, 4)
	cut("Device", -6, 20, 6, 6, livery, 45)
	cut("Grip", 6, 20, 6, 5, linen, 0, 2)
	if stage == "contact" then
		local endY = if hit then 74 else 61
		local near = y - 6
		local dy = endY - near
		local offset = direction * (if hit then 10 else 13)
		local dx = offset - direction * 6
		local lance = part(scene, "Lance", x, (offset + direction * 6) / 2, (near + endY) / 2,
			4, math.sqrt(dx * dx + dy * dy), linen, 2)
		lance.Rotation = -math.deg(math.atan2(dx, dy))
		part(scene, "Tip", x, offset, endY, 6, 6, if hit then brass else iron, 3)
		if hit then part(scene, "Ribbon", x, offset, endY, 14, 3, livery).Rotation = 24 * direction end
	else
		cut("Lance", 8, 7, 3, 29, linen, 10, 1)
		cut("Tip", 11, -7, 4, 5, brass, 7, 2)
	end
end

function PennantScene.mount(parent: Frame, stage: string, hit: boolean)
	local prior = parent:FindFirstChild("PennantScene")
	if prior then prior:Destroy() end
	local scene = Instance.new("Frame")
	scene.Name, scene.ZIndex, scene.BorderSizePixel = "PennantScene", 6, 0
	scene.Size, scene.ClipsDescendants, scene.Parent = UDim2.fromScale(1, 1), true, parent
	field(scene, stage)
	local x = if stage == "contact" or stage == "stands" then 0.5 elseif stage == "finish" then 0.75 else 0.14
	local contact = stage == "stands" or stage == "contact"
	rider(scene, x, 47, 1, if contact then "contact" else stage, hit)
	rider(scene, 1 - x, 113, -1, if contact then "contact" else stage, true)
end

return PennantScene
