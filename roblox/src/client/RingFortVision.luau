--!strict
-- A carved record of the wall, private to Merlin's lesson. No workspace
-- model, world camera, input, network request, simulation or player data.
local Vision = {}
local NAME = "RingFortVision"
local BUDGET = 66
local cf, turn, v, rgb = CFrame.new, CFrame.Angles, Vector3.new, Color3.fromRGB
local ivory, sand, shadow = rgb(248, 228, 184), rgb(205, 174, 128), rgb(114, 92, 83)
local brass, oak, ink = rgb(214, 154, 74), rgb(115, 60, 37), rgb(24, 27, 48)
local ruby, indigo, light = rgb(194, 42, 46), rgb(101, 67, 167), rgb(255, 185, 66)
local SCALE = 0.32 -- board columns to studs on the miniature

-- Inspect ONLY the revealed prefix. A tower going quiet is not a breach.
-- The rider token cannot appear until its own decision, even for a plan
-- whose drawn line already passes through an open gate.
local function read(config: any, events: any, shown: number): any?
	if typeof(events) ~= "table" or typeof(shown) ~= "number" or not (shown >= 1 and shown <= 32)
		or shown ~= math.floor(shown) then return nil end
	local state: any = {}
	for index = 1, shown do
		local event = events[index]
		if typeof(event) ~= "table" or typeof(event.phase) ~= "string" or typeof(event.code) ~= "string" then return nil end
		local code, feature = event.code, event.feature
		if event.phase == "wall" then
			if code == "objectiveWon" or code == "objectiveHeld" or code == "objectiveSkipped" then
				if feature ~= "gate" and feature ~= "eastTower" and feature ~= "westTower" then return nil end
				if state[feature] ~= nil then return nil end
				state[feature] = code == "objectiveWon"
			elseif code == "enteredFort" or code == "blockedAtWall" then
				if event.squad ~= "riders" then continue end
				local point = event.position
				if state.riders or state.gate == nil or typeof(point) ~= "table" or point.y ~= config.FRONT_WALL_Y
					or typeof(point.x) ~= "number" or not (point.x >= config.WEST_TOWER.x and point.x <= config.EAST_TOWER.x) then
					return nil
				end
				if code == "enteredFort" and (not state.gate or point.x ~= config.GATE.x) then return nil end
				state.riders, state.x = code, point.x
			else
				return nil
			end
		elseif event.phase == "keep" then
			if feature ~= "keep" or (code ~= "siegeWon" and code ~= "siegeLost") then return nil end
			state.captured = code == "siegeWon"
		elseif event.phase ~= "approach" and event.phase ~= "courtyard" then
			return nil
		end
	end
	return state
end

function Vision.mount(parent: Frame, config: any, events: any, shown: number, width: number, pulse: boolean)
	local previous = parent:FindFirstChild(NAME)
	if previous and previous:IsA("ViewportFrame") then previous:Destroy() end
	local state = read(config, events, shown)
	if not state then return end

	-- Assemble off-tree. Failure must leave neither a blank card nor a
	-- partial model in the scrolling panel.
	local view = Instance.new("ViewportFrame")
	view.Name = NAME
	view.BackgroundColor3 = rgb(17, 22, 40)
	view.BorderSizePixel = 0
	view.Size = UDim2.new(1, 0, 0, math.clamp(math.round(width / 2.35), 88, 136))
	view.Active = false
	view.Ambient = rgb(131, 139, 176)
	view.LightColor = rgb(255, 220, 164)
	view.LightDirection = v(0.75, -1, -0.8).Unit
	local camera = Instance.new("Camera")
	camera.FieldOfView = 24
	camera.CFrame = CFrame.lookAt(v(2.1, 14.7, 25.4), v(0, 1.37, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	local count = 0
	local function piece(name: string, frame: CFrame, size: Vector3, color: Color3, material: Enum.Material?): Part
		count += 1
		assert(count <= BUDGET, "Ring Fort vision exceeded visual budget")
		local part = Instance.new("Part")
		part.Name, part.CFrame, part.Size, part.Color = name, frame, size, color
		part.Anchored, part.CastShadow = true, false
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.Material = material or Enum.Material.SmoothPlastic
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = view
		return part
	end
	local function disc(name: string, at: Vector3, height: number, diameter: number, color: Color3): Part
		local part = piece(name, cf(at) * turn(0, 0, math.pi / 2), v(height, diameter, diameter), color)
		part.Shape = Enum.PartType.Cylinder
		return part
	end
	local function pennon(name: string, at: Vector3, color: Color3)
		piece(name .. "Staff", cf(at + v(0, 0.8, 0)), v(0.12, 1.7, 0.12), brass)
		piece(name .. "Pennon", cf(at + v(0, 1.27, 0)) * turn(0, -0.22, -0.11) * cf(0.74, 0, 0),
			v(1.48, 0.72, 0.14), color)
	end

	-- Indigo enamel, a gold edge and pale masonry. Dark negative space
	-- remains in the gateway so a cleared door reads at phone scale.
	piece("Plinth", cf(0, -0.5, 0), v(20.8, 0.5, 9.2), ink)
	piece("GoldLeaf", cf(0, -0.26, 0), v(21, 0.14, 9.4), brass)
	piece("Field", cf(0, -0.11, 0), v(20.7, 0.22, 9.1), rgb(45, 69, 78))
	local standard = if state.captured then indigo else ruby
	piece("Keep", cf(0, 1.65, -3), v(6.8, 3.3, 2.1), sand)
	piece("KeepCrown", cf(0, 3.4, -3), v(7.1, 0.35, 2.42), ivory)
	piece("KeepDoor", cf(0, 1.29, -1.93), v(2.9, 2.58, 0.16), ink)
	piece("SunPin", cf(0, 2.91, -1.79) * turn(0, 0, math.pi / 4), v(0.51, 0.51, 0.18), brass)
	pennon("Keep", v(0, 4.28, -3), standard)

	local opening = config.GATE.openingHalfWidth * SCALE
	local east = (config.EAST_TOWER.x - config.GATE.x) * SCALE
	local focus = v(0, 0.07, 0.95)
	for _, side in { -1, 1 } do
		local name = if side == 1 then "East" else "West"
		local fallen = state[if side == 1 then "eastTower" else "westTower"]
		local x = side * east
		piece("Slate", cf(side * 1.85, 3.91, -3) * turn(0, 0, -side * 0.23), v(3.88, 0.26, 2.81), rgb(77, 86, 123))
		piece("Silk", cf(side * 2, 2.48, -1.91), v(0.53, 1.53, 0.18), standard)
		local span = 9.7 - opening
		local wall = cf(side * (opening + span / 2), 0, 0)
		piece(name .. "Wall", wall * cf(0, 0.94, 0), v(span, 1.88, 1.04), sand)
		piece("Coping", wall * cf(0, 1.94, 0), v(span, 0.25, 1.18), ivory)
		for _, offset in { 3.76, 4.93, 9.22 } do
			piece("Merlon", cf(side * offset, 2.27, 0), v(0.67, 0.5, 0.92), ivory)
		end
		disc("Footing", v(x, 0.29, 0), 0.58, 3.54, shadow)
		disc(name .. "Tower", v(x, 1.97, 0), 3.18, 3.06, ivory)
		piece("ArrowSlit", cf(x, 2.16, 1.53), v(0.32, 1.08, 0.12), ink)
		disc("Cornice", v(x, 3.53, 0), 0.4, 3.44, brass)
		disc("Turret", v(x, 3.82, 0), 0.36, 3.67, ivory)
		for _, edge in { -1, 1 } do
			piece("Battlement", cf(x + edge * 1.17, 4.16, 0), v(0.62, 0.55, 1.1), ivory)
		end
		if fallen then
			disc(name .. "Embers", v(x, 4.04, 0.37), 0.12, 1.02, ink)
		else
			pennon(name, v(x - 0.57, 4, -0.56), ruby)
			piece(name .. "Fire", cf(x, 4.47, 0.63) * turn(0, 0, math.pi / 4),
				v(0.84, 0.84, 0.84), light, Enum.Material.Neon)
		end
		if fallen ~= nil then focus = v(x, 4.1, 0.37) end

		local pier = side * (opening + 0.48)
		piece("GatePier", cf(pier, 1.47, 0), v(0.96, 2.94, 1.53), ivory)
		piece("PierCap", cf(pier, 3, 0), v(1.17, 0.34, 1.78), brass)
		local leaf = if state.gate then side * (opening * 1.5) else side * opening / 2
		piece("OakDoor", cf(leaf, 1.17, 0.92), v(opening - 0.04, 2.34, 0.22), oak)
		piece("Hinge", cf(leaf, 0.47, 1.05), v(1.78, 0.14, 0.13), brass)
	end
	local bolt = if state.gate then -opening * 1.65 else 0
	piece("GateBolt", cf(bolt, 1.18, 1.12), v(2.28, 0.27, 0.25), light, Enum.Material.Metal)
	piece("BoltGrip", cf(bolt - 0.72, 1.18, 1.36), v(0.39, 0.6, 0.32), ivory)

	if state.riders then
		-- One signet for the whole squad. Its position is the recorded wall
		-- encounter, even at End. It makes no claim about who survived.
		local entered = state.riders == "enteredFort"
		local x = (state.x - config.GATE.x) * SCALE
		local z = if entered then -1.54 else 2.79
		local function trail(a: Vector3, b: Vector3)
			local length = (b - a).Magnitude
			if length < 0.01 then return end
			piece("Waylight", CFrame.lookAt((a + b) / 2, b), v(0.29, 0.085, length + 0.08), light, Enum.Material.Neon)
		end
		local eastTurn, landing = v(east, 0.065, 2.79), v(x, 0.065, 2.79)
		trail(v(9.06, 0.065, 4.35), eastTurn)
		trail(eastTurn, landing)
		if entered then trail(landing, v(x, 0.065, z)) end
		disc("Riders", v(x, 0.19, z), 0.34, 1.79, brass)
		disc("Seal", v(x, 0.39, z), 0.19, 1.58, indigo)
		local knight = cf(x, 0.49, z)
		piece("Mane", knight * cf(0.22, 0.61, 0) * turn(0, 0, 0.31), v(0.83, 1.33, 0.59), indigo)
		piece("Neck", knight * cf(-0.04, 0.65, 0.12) * turn(0, 0, 0.31), v(0.62, 1.41, 0.68), ivory)
		piece("HorseHead", knight * cf(-0.57, 1.26, 0.11) * turn(0, 0, 0.4), v(1.44, 0.7, 0.71), ivory)
		piece("Ear", knight * cf(-0.03, 1.71, 0.12) * turn(0, 0, -0.3), v(0.26, 0.51, 0.46), ivory)
		piece("Bridle", knight * cf(-0.9, 1.12, 0.11) * turn(0, 0, 0.4), v(0.19, 0.75, 0.76), oak)
		piece("Eye", knight * cf(-0.39, 1.39, 0.45), v(0.2, 0.2, 0.2), ink).Shape = Enum.PartType.Ball
		if not entered then
			for _, sign in { -1, 1 } do
				piece("WallStop", knight * cf(0, 2.67, 0.17) * turn(0, 0, sign * math.pi / 4),
					v(1.44, 0.33, 0.33), rgb(255, 89, 51), Enum.Material.Neon)
			end
		end
		focus = v(x, 0.09, z)
	end

	-- One short ripple on an explicit cast or rewind. Repainting for a
	-- heartbeat, rotation or resize never restarts the spell.
	if pulse then
		-- A missing preference must not take the static lesson down.
		local ok, reduced = pcall(function() return game:GetService("GuiService").ReducedMotionEnabled end)
		if ok and reduced then pulse = false end
	end
	if pulse then
		local ripple = disc("Echo", focus, 0.09, 0.86, light)
		ripple.Material, ripple.Transparency = Enum.Material.Neon, 0.28
		local fade = TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tweens = game:GetService("TweenService")
		tweens:Create(ripple, fade, { Size = v(0.09, 3.12, 3.12), Transparency = 1 }):Play()
	end
	view.Parent = parent
end

return Vision
