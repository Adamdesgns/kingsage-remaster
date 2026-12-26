--!strict
-- Pendragon Beacon, seen through Merlin's glass. The caller supplies the lit
-- brazier. This view has no input, clock, remotes or connection to the map.
local TweenService = game:GetService("TweenService")
local Scene = {}
local v, at, turn, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local stone, slate, shadow = rgb(122, 126, 153), rgb(81, 88, 119), rgb(39, 42, 65)
local brass, iron, red = rgb(228, 167, 79), rgb(51, 46, 60), rgb(157, 47, 59)
local neon = Enum.Material.Neon
local quarter = math.pi / 2

local function dusk(parent: Frame): Frame
	local sky = Instance.new("Frame")
	sky.Name = "PendragonBeacon"
	sky.BorderSizePixel = 0
	sky.BackgroundColor3 = rgb(255, 255, 255)
	sky.Size = UDim2.fromScale(1, 1)
	sky.ZIndex = parent.ZIndex
	sky.ClipsDescendants = true
	local gradient = Instance.new("UIGradient")
	local stop = ColorSequenceKeypoint.new
	gradient.Color = ColorSequence.new({
		stop(0, rgb(25, 33, 71)), stop(0.24, rgb(90, 80, 131)),
		stop(0.43, rgb(225, 132, 102)), stop(0.55, rgb(255, 187, 114)), stop(1, rgb(58, 51, 90)),
	})
	gradient.Rotation = 90
	gradient.Parent = sky

	local function fleck(x: number, y: number, diameter: number, transparency: number)
		local dot = Instance.new("Frame")
		dot.Name = if diameter > 3 then "Moon" else "Star"
		dot.Size = UDim2.fromOffset(diameter, diameter)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Position = UDim2.fromScale(x, y)
		dot.BackgroundColor3 = rgb(255, 230, 184)
		dot.BorderSizePixel = 0
		dot.BackgroundTransparency = transparency
		dot.Parent = sky
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = dot
	end
	fleck(0.17, 0.21, 29, 0.86)
	fleck(0.17, 0.21, 17, 0.04)
	for _, point in { {0.06, 0.12}, {0.3, 0.24}, {0.38, 0.08}, {0.71, 0.12}, {0.86, 0.25}, {0.95, 0.06} } do
		fleck(point[1], point[2], 2, 0.34)
	end
	return sky
end

function Scene.mount(parent: Frame, lit: string?)
	local old = parent:FindFirstChild("PendragonBeacon")
	if old and old:IsA("Frame") then old:Destroy() end
	local sky = dusk(parent)
	local view = Instance.new("ViewportFrame")
	view.Name = "TheMarches"
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.ZIndex = 2
	view.Ambient = rgb(132, 143, 193)
	view.LightColor = rgb(248, 183, 125)
	view.LightDirection = v(0.7, -0.8, -0.55).Unit
	view.Parent = sky
	local camera = Instance.new("Camera")
	camera.FieldOfView = 21.5
	camera.CFrame = at(0, 10.8, 39) * turn(-math.atan2(6.55, 39), 0, 0)
	camera.Parent = view
	view.CurrentCamera = camera

	local function piece(name: string, size: Vector3, pose: CFrame, color: Color3, material: Enum.Material?, wedge: boolean?): BasePart
		local part: BasePart = if wedge then Instance.new("WedgePart") else Instance.new("Part")
		part.Name, part.Size, part.CFrame = name, size, pose
		part.Color, part.Material = color, material or Enum.Material.SmoothPlastic
		part.Anchored, part.CastShadow = true, false
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.Parent = view
		return part
	end
	local function drum(name: string, x: number, y: number, z: number, diameter: number, height: number, color: Color3, material: Enum.Material?)
		local body = piece(name, v(height, diameter, diameter), at(x, y, z) * turn(0, 0, quarter), color, material) :: Part
		body.Shape = Enum.PartType.Cylinder
	end

	-- Two receding ridges. The outer silhouettes fill wider tablet views.
	for index, x in { -30, -16, -3, 13, 28 } do
		local peak = if index % 2 == 0 then 5.5 else 3.8
		piece("DistantRidge", v(22, 22, 2), at(x, peak - 15.2, -16) * turn(0, 0, 0.55 + index * 0.085), rgb(102, 88, 126))
	end
	for _, x in { -23, -8, 7, 23 } do
		piece("Moor", v(22, 15, 3), at(x, -7.1, -9) * turn(0, 0, -0.26), rgb(59, 65, 98))
	end
	piece("Tor", v(27, 6, 13), at(0, -3.75, 0), rgb(47, 50, 72), Enum.Material.Slate)
	piece("Turf", v(27.1, 0.44, 13.1), at(0, -0.67, 0), rgb(65, 87, 80))
	for _, side in { -1, 1 } do
		piece("Crag", v(12, 8, 7), at(side * 16, -5, 0) * turn(0, 0, -side * 0.46), shadow)
		for i, offset in { 11.4, 13.7, 17.4, 20.1 } do
			local h = 3.5 + (i * 3 + side) % 4
			local base = if i < 3 then -1 else -3
			for _, half in { -1, 1 } do
				piece("Fir", v(1.7, h, 1.4), at(side * offset + 0.7 * half, base + h * 0.5, -2 - i % 2)
					* turn(0, -half * quarter, 0), if i % 2 == 1 then rgb(26, 48, 61) else rgb(38, 58, 75), nil, true)
			end
		end
	end

	-- Cylindrical watchtower, corbelled crown and a pair of narrow lamps.
	drum("Tower", 0, 3.2, -1, 5, 7.8, slate)
	drum("Footing", 0, -0.04, -1, 5.7, 1, shadow)
	drum("Cornice", 0, 6.85, -1, 5.5, 0.56, shadow)
	drum("Crown", 0, 7.32, -1, 6, 0.54, stone)
	for i = 1, 10 do
		local pose = at(0, 8.07, -1) * turn(0, i * math.pi / 5, 0) * at(0, 0, 2.58)
		piece("Merlon", v(0.96, 1.02, 0.78), pose, stone)
	end
	for _, side in { -1, 1 } do
		local slit = at(0, 5.36, -1) * turn(0, side * 0.74, 0) * at(0, 0, 2.49)
		piece("Reveal", v(0.56, 1.46, 0.14), slit, shadow)
		piece("Lamp", v(0.22, 1.06, 0.1), slit * at(0, 0, 0.1), rgb(254, 182, 74), neon)
	end
	piece("Gate", v(1.82, 2.98, 0.36), at(0, 1.03, 1.48), iron)
	piece("Lintel", v(2.38, 0.37, 0.52), at(0, 2.6, 1.46), stone)
	piece("Standard", v(1.38, 2.91, 0.14), at(0, 4.99, 1.58), red)
	piece("Seal", v(0.65, 0.65, 0.12), at(0, 5.25, 1.7) * turn(0, 0, math.pi / 4), brass)
	piece("Mast", v(0.14, 3.54, 0.14), at(-0.7, 9.25, -1), brass)
	piece("Pennant", v(1.65, 1.07, 0.1), at(0.15, 10.38, -1) * turn(0, 0.12, -0.075), red)
	piece("Fly", v(1.38, 0.87, 0.1), at(1.59, 10.24, -0.93) * turn(0, -0.28, 0.13), rgb(212, 70, 51))
	for i = 1, 3 do
		piece("Step", v(1.9 + i * 0.43, 0.16, 1.44), at(0, -0.22 - i * 0.06, 1.18 + i * 1.48), slate)
	end

	-- Positions are relative to the horizontal center of the glass. With
	-- vertical FOV fixed, changing its width alone cannot shift a target.
	local targets: { [string]: Vector2 } = {}
	local height = parent.Size.Y.Offset
	local focus = 0.5 * height / math.tan(math.rad(camera.FieldOfView / 2))
	local function beacon(name: string, side: number)
		local x, z = side * 8.45, 1.68
		local hot = name == lit
		local wall = at(side * 4.96, 0.72, 0.48) * turn(0, -side * 0.23, 0)
		piece("Rampart", v(6.9, 2.55, 1.83), wall, slate)
		piece("Walk", v(7, 0.34, 2.05), wall * at(0, 1.3, 0), stone)
		for i = -1, 1 do
			piece("Tooth", v(0.9, 0.83, 0.82), wall * at(i * 1.8, 1.83, 0.52), stone)
		end
		drum(name .. "Tower", x, 1.04, z, 3.9, 3.45, slate)
		drum(name .. "Cap", x, 2.79, z, 4.31, 0.49, stone)
		drum(name .. "Stem", x, 3.45, z, 0.78, 1.01, iron)
		drum(name .. "Bowl", x, 4.03, z, 2.4, 0.63, iron)
		local rim = v(x, 4.38, z)
		local point = camera.CFrame:PointToObjectSpace(rim)
		targets[name] = Vector2.new(-point.X * focus / point.Z, 0.5 * height + point.Y * focus / point.Z)
		drum(name .. "Rim", rim.X, rim.Y, rim.Z, 2.68, 0.2, if hot then rgb(255, 166, 37) else brass, if hot then neon else nil)
		piece(name .. "Banner", v(1.15, 1.96, 0.14), at(x, 1.48, z + 1.94), if side < 0 then rgb(50, 137, 132) else red)
		if not hot then return end

		local hearth = at(x, 4.42, z)
		for _, half in { -1, 1 } do
			local facing = turn(0, -half * quarter, 0)
			local tongue = hearth * turn(0, 0, -0.14) * at(half * 0.34, 1.21, 0.18)
			piece(name .. "Flame", v(0.8, 2.42, 0.68), tongue * facing, rgb(255, 227, 92), neon, true)
			local sideFire = hearth * turn(0, 0, -half * 0.46) * at(half * 0.42, 0.78, -0.06)
			piece(name .. "Flame", v(0.96, 1.56, 0.89), sideFire * facing, rgb(255, 112, 25), neon, true)
		end

		-- Keep the lit rim and flames even when the moving flare is disabled.
		local ok, reduced = pcall(function() return game:GetService("GuiService").ReducedMotionEnabled end)
		if ok and reduced then return end
		local glow = piece(name .. "Glow", v(2, 2, 2), at(x, 5.4, z), rgb(255, 143, 47), neon) :: Part
		glow.Shape, glow.Transparency = Enum.PartType.Ball, 0.48
		TweenService:Create(glow, TweenInfo.new(0.62), { Size = v(6, 6, 6), Transparency = 1 }):Play()
		for i = -1, 1 do
			local pose = hearth * at(i * 0.76, if i == 0 then 2.47 else 1.52, 0)
			local spark = piece(name .. "Spark", v(0.17, 0.17, 0.17), pose, rgb(255, 221, 124), neon)
			TweenService:Create(spark, TweenInfo.new(0.72 + 0.13 * i), {
				CFrame = spark.CFrame * at(0.74, 2.1, -0.2), Transparency = 1,
			}):Play()
		end
	end
	beacon("oak", -1)
	beacon("ash", 1)
	sky.Parent = parent
	return targets
end

return Scene
