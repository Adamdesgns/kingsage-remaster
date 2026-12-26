--!strict
-- Emberfall's public causeway. Reads only map ids and coordinates. The
-- lookout is a landmark, never a sensor or a source of marching information.
local shared = game:GetService("ReplicatedStorage"):WaitForChild("WorldShared")
local Config = require(shared:WaitForChild("Config"))
local MarchPath = require(shared:WaitForChild("MarchPath"))
local Style = require(script.Parent:WaitForChild("WorldStyle"))
local P, M = Style.PALETTE, Style.MATERIAL
local SaltmarshRoad = {}

local function add(parent: Instance, name: string, at: CFrame, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Style.part(name, size, at, parent, color, material)
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

-- Heights are relative to the existing walkable wilderness floor. Shallow
-- relief keeps the road and the visible feet on that same plane.
local function lane(parent: Instance, origin: CFrame, start: number, finish: number, rise: number)
	local length = finish - start
	local center = origin * CFrame.new(0, rise, (start + finish) / 2)
	add(parent, "WornRoad", center, Vector3.new(16, 0.12, length), P.dirt, M.dirt)
	for side = -1, 1, 2 do
		add(parent, "WheelTrack", center * CFrame.new(side * 3.6, 0.052, 0),
			Vector3.new(1.1, 0.06, length), P.pathEdge, M.dirt)
	end
end

local function marsh(parent: Instance, crossing: CFrame)
	-- A long cylinder does not guarantee an oval water surface. Use a
	-- flat channel under the punt and round both ends with overlapping
	-- pools. Slightly lower surfaces keep their rims from flickering.
	local water = Color3.fromRGB(58, 100, 102)
	local function pool(x: number, y: number, z: number, length: number, width: number, yaw: number, shape: Enum.PartType)
		local cf = crossing * CFrame.new(x, y, z) * CFrame.Angles(0, yaw, math.pi / 2)
		local part = add(parent, "Shallows", cf, Vector3.new(0.12, length, width), water, Enum.Material.SmoothPlastic)
		part.Shape = shape
		part.Reflectance = 0.12
	end
	pool(0, 0.04, 0, 182, 47, -0.09, Enum.PartType.Block)
	pool(-90, 0.01, 0, 72, 72, 0, Enum.PartType.Cylinder)
	pool(90, -0.02, 6, 61, 61, 0, Enum.PartType.Cylinder)
	-- Buried low edge in the channel, high edge in the grass. Grow a
	-- pair of tapering blades from the bank rather than standing boxes
	-- on its rim. Vary their angle so each clump reads from both sides.
	local function sedge(x: number, z: number, yaw: number, span: number, depth: number, height: number)
		local bank = crossing * CFrame.new(x, 0.055, z) * CFrame.Angles(0, yaw, 0)
		local mound = add(parent, "SedgeBank", bank, Vector3.new(span, 0.88, depth), P.moss, M.grass)
		mound.Shape = Enum.PartType.Wedge
		for side = -1, 1, 2 do
			local length = if side == 1 then height else height * 0.73
			local root = bank * CFrame.new(side * 0.38, -0.12, 0.27) * CFrame.Angles(0, side * 0.43, -side * 0.39)
			-- +Z is the broad end. Turn it down into the turf.
			local reed = add(parent, "Reeds", root * CFrame.new(0, length/2, 0) * CFrame.Angles(math.pi/2, 0, 0),
				Vector3.new(0.29, 1.14, length), if side == 1 then P.crop else P.straw, M.grass)
			reed.Shape = Enum.PartType.Wedge
		end
	end
	sedge(-104, 33, 0.56, 25, 9, 5.4)
	sedge(-40, 20, 0.04, 26, 7, 4.1)
	sedge(15, -21.5, math.pi + 0.16, 6.1, 6.8, 3.1)
	sedge(111, -15.7, math.pi - 0.66, 23, 9.2, 5)
	add(parent, "StoneCrossing", crossing, Vector3.new(20, 0.38, 64), P.cobbleLight, M.road)
	for side = -1, 1, 2 do
		local edge = crossing * CFrame.new(side * 9.2, 0, 0)
		add(parent, "LowParapet", edge * CFrame.new(0, 1.05, 0), Vector3.new(1.6, 2, 64), P.stoneDark, M.stone)
		add(parent, "Coping", edge * CFrame.new(0, 2.22, 0), Vector3.new(2, 0.4, 64), P.stoneWarm, M.block)
		for z = -31, 31, 31 do
			add(parent, "Pier", edge * CFrame.new(0, 1.6, z), Vector3.new(2.6, 3.2, 2.6), P.stone, M.block)
			add(parent, "PierCap", edge * CFrame.new(0, 3.35, z), Vector3.new(3, 0.42, 3), P.roofSlate, M.roof)
		end
	end
end

-- Rhys's flat-bottomed punt, drawn up beside the raised flood mark. The
-- notched oar on the chair is still the only interaction. This old boat
-- carries neither passengers nor information about the current world.
local function ferryLanding(parent: Instance, crossing: CFrame)
	local landing = Instance.new("Model")
	landing.Name = "SaltmarshLanding"
	local cf, v, turn = CFrame.new, Vector3.new, CFrame.Angles
	local pier = crossing * cf(22, 0, -24) * turn(0, 0.2, 0)
	local boat = pier * cf(5, 0, 14.88)
	local count, budget = 0, 18
	local function piece(name: string, frame: CFrame, size: Vector3, color: Color3, material: Enum.Material?): Part
		count += 1
		assert(count <= budget, "Saltmarsh landing exceeded visual part budget")
		return add(landing, name, frame, size, color, material or Enum.Material.Wood)
	end
	local function round(name: string, frame: CFrame, length: number, diameter: number, color: Color3, material: Enum.Material?)
		local part = piece(name, frame, v(length, diameter, diameter), color, material)
		part.Shape = Enum.PartType.Cylinder
	end

	-- The foot of the walk sits on the bank. Its far end reaches the near
	-- gunwale. An old tide stain circles the post above the rope turns.
	local post = pier * cf(-2.8, 0, 9.9)
	local upright = turn(0, 0, math.pi / 2)
	local hemp = Color3.fromRGB(168, 137, 88)
	piece("LandingBoards", pier * cf(0, 0.15, 0), v(7.2, 0.3, 22.8), Color3.fromRGB(112, 93, 74), M.timber)
	round("MooringPost", post * cf(0, 2.05, 0) * upright, 4.1, 1.02, P.timberDark)
	round("FloodMark", post * cf(0, 3.32, 0) * upright, 0.18, 1.06, Color3.fromRGB(162, 157, 129))
	round("HempTurns", post * cf(0, 2.48, 0) * upright, 0.42, 1.18, hemp, M.cloth)

	-- A shallow draught, flared ends, two thwarts and the worn red paint
	-- left under the oak rails. No Seat or moving physics assembly.
	piece("PuntFloor", boat * cf(0, 0.17, 0), v(15, 0.28, 5.85), P.timberDark, M.timber)
	for _, side in { -1, 1 } do
		local sideFrame = boat * cf(0, 0, side * 2.93)
		piece("Hull", sideFrame * cf(0, 0.73, 0), v(16, 1.3, 0.34), Color3.fromRGB(117, 62, 46))
		piece("Gunwale", sideFrame * cf(0, 1.46, 0), v(16.25, 0.19, 0.45), P.timberLight)
		piece("Transom", boat * cf(side * 7.75, 1.07, 0) * turn(0, 0, -side * 0.58),
			v(0.34, 2.46, 6.18), P.timber, M.timber)
		piece("Thwart", boat * cf(side * 3.55, 1.14, 0), v(1.55, 0.22, 5.6), P.timberLight)
	end
	local pin = boat * cf(-5.25, 1.78, -2.93)
	round("TiePin", pin * upright, 0.78, 0.38, P.timberDark)
	-- The line dips under its own weight. Join two short lengths rather
	-- than simulating a rope on every client.
	local tie = (post * cf(0, 2.48, 0)).Position
	local dip = (tie + pin.Position) / 2 - v(0, 0.37, 0)
	local function rope(a: Vector3, b: Vector3)
		round("Hawser", CFrame.lookAt((a + b) / 2, b) * turn(0, math.pi / 2, 0),
			(b - a).Magnitude + 0.04, 0.17, hemp, M.cloth)
	end
	rope(tie, dip)
	rope(dip, pin.Position)

	-- The steering sweep rests across both rails, clear of the mooring.
	local grip, blade = v(4.5, 1.685, -4.2), v(-5.6, 1.685, 4.3)
	local sweep = boat * CFrame.lookAt(grip, blade) * turn(0, math.pi / 2, 0)
	local length = (blade - grip).Magnitude
	round("SteeringSweep", sweep * cf(length / 2, 0, 0), length, 0.26, P.timberLight)
	piece("SweepBlade", sweep * cf(length + 0.85, 0, 0), v(2.1, 0.18, 0.94), P.timber)
	landing:SetAttribute("VisualPartCount", count)
	landing:SetAttribute("VisualPartBudget", budget)
	landing.Parent = parent
end

-- The thirteenth guest. A single static landmark for everyone, including
-- visitors who have never spoken with Merlin. No Seat, quest or command.
local function ferrymansChair(parent: Instance, crossing: CFrame)
	local chair = Instance.new("Model")
	chair.Name = "FerrymansChair"
	-- The near bank on the left coming from the first keep. Face both the
	-- road and the approaching traveller, clear of the stone parapet.
	local cf, v, turn = CFrame.new, Vector3.new, CFrame.Angles
	local feet = crossing * cf(12, 0, -40) * turn(0, math.pi + 0.68, 0)
	local count, budget = 0, 20
	local function piece(name: string, offset: CFrame, size: Vector3, colour: Color3, material: Enum.Material?): Part
		count += 1
		assert(count <= budget, "Ferryman's chair exceeded visual part budget")
		return add(chair, name, feet * offset, size, colour, material or Enum.Material.Wood)
	end

	-- Worn seat boards, paired stretchers and a rail back.
	local oak = Color3.fromRGB(134, 106, 77)
	for _, side in { -1, 1 } do
		local x = side * 1.15
		for _, z in { -1, 1 } do
			piece("OakLeg", cf(x, 0.85, z), v(0.34, 1.7, 0.34), P.timber)
		end
		piece("Stretcher", cf(x, 0.71, 0), v(0.18, 0.23, 1.72), P.timberDark)
		piece("BackPost", cf(x, 3.18, -1), v(0.34, 2.46, 0.34), P.timber)
	end
	for i = -1, 1 do
		piece("SeatBoard", cf(0, 1.84, i * 0.84), v(2.88, 0.28, 0.81), if i == 0 then P.timberLight else oak)
	end
	piece("LowerRail", cf(0, 3, -1), v(2, 0.41, 0.23), oak)
	piece("CrestRail", cf(0, 4.01, -1), v(2, 0.64, 0.29), oak)

	-- The oar rests against the back. Two cuts beneath the pin mark the
	-- two nights. Both the oar and the prompt are readable from the road.
	local oar = cf(-2.91, 0.092, -0.36) * turn(-0.086, 0, -0.57)
	piece("OarGrip", oar * cf(0, 0.36, 0), v(0.29, 0.72, 0.29), P.timberDark)
	piece("OarShaft", oar * cf(0, 3.11, 0), v(0.26, 4.86, 0.26), P.timberLight)
	piece("OarBand", oar * cf(0, 5.39, 0), v(0.34, 0.29, 0.34), P.iron, M.iron)
	local blade = piece("OarBlade", oar * cf(0, 6.58, 0), v(0.96, 2.12, 0.23), P.timber)
	piece("SunPin", oar * cf(0, 6.99, 0.14) * turn(0, 0, math.pi / 4), v(0.43, 0.43, 0.08), P.bannerGold, M.iron)
	for _, offset in { -0.14, 0.14 } do
		piece("Notch", oar * cf(offset, 6.17, 0.12) * turn(0, 0, -0.22), v(0.08, 0.47, 0.04), P.timberDark)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ReadOar"
	prompt.ActionText = "Read the carving"
	prompt.ObjectText = "The empty chair"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ClickablePrompt = true
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 15
	prompt.Parent = blade
	chair:SetAttribute("VisualPartCount", count)
	chair:SetAttribute("VisualPartBudget", budget)
	chair.Parent = parent
end

local function lookout(parent: Instance, tower: CFrame)
	local function piece(name: string, offset: CFrame, size: Vector3, color: Color3, material: Enum.Material)
		return add(parent, name, tower * offset, size, color, material)
	end
	local base = piece("Watchtower", CFrame.new(0, 13, 0), Vector3.new(13, 26, 13), P.stoneDark, M.stone)
	base.CanCollide, base.CanQuery, base.CastShadow = true, true, true
	piece("Foundation", CFrame.new(0, 1, 0), Vector3.new(15, 2, 15), P.stone, M.block)
	piece("Door", CFrame.new(-6.55, 4.2, 0), Vector3.new(0.3, 7, 4), P.timberDark, M.timber)
	piece("WatchDeck", CFrame.new(0, 26, 0), Vector3.new(17, 1.3, 17), P.timberDark, M.timber)
	for side = -1, 1, 2 do
		piece("ArrowLoop", CFrame.new(0, 17, side * 6.55), Vector3.new(1, 4, 0.25), P.window, M.iron)
		piece("Rail", CFrame.new(0, 28, side * 7), Vector3.new(15, 2.5, 1), P.timberLight, M.timber)
		piece("Rail", CFrame.new(side * 7, 28, 0), Vector3.new(1, 2.5, 15), P.timberLight, M.timber)
		for z = -7, 7, 14 do
			piece("OakPost", CFrame.new(side * 7, 30, z), Vector3.new(1.4, 10, 1.4), P.timberDark, M.timber)
		end
		piece("SlateRoof", CFrame.new(side * 5, 36, 0) * CFrame.Angles(0, 0, -side * math.atan(0.6)),
			Vector3.new(12, 1.1, 20), P.roofSlate, M.roof).CastShadow = true
	end
	piece("Ridge", CFrame.new(0, 39, 0), Vector3.new(1.3, 1.6, 21), P.timberDark, M.timber)
	local lamp = piece("Beacon", CFrame.new(0, 31, 0), Vector3.new(2.4, 4, 2.4), P.windowGlow, Enum.Material.Neon)
	Style.pointLight(lamp, P.warmLight, 1.25, 17)
	piece("Mast", CFrame.new(0, 43, 0), Vector3.new(0.52, 12, 0.52), P.timberDark, M.timber)
	piece("Pennant", CFrame.new(4, 46, 0), Vector3.new(8, 4, 0.18), P.banner, M.cloth)
	piece("GoldHem", CFrame.new(4, 44.6, 0), Vector3.new(8, 0.45, 0.23), P.bannerGold, M.cloth)
end

function SaltmarshRoad.build(villages: { any }, parent: Instance): ((number, number) -> boolean)?
	local origin, target = false, false
	for _, v in villages do
		if v.id == "village-1-capital" and v.x == 19 and v.y == 33 then origin = true end
		if v.id == "village-freehold-3" and v.x == 18 and v.y == 44 then target = true end
	end
	if not origin or not target then return nil end
	local path = MarchPath.build(villages, {
		fromVillageId = "village-1-capital", targetVillageId = "village-freehold-3", route = "road",
	}, Config)
	if not path or #path.points ~= 6 then return nil end
	local crossingAt = path.length / 4 - path.distances[2]
	local span = path.distances[3] - path.distances[2]
	if crossingAt < 180 or span - crossingAt < 180 then return nil end
	for i = 2, #path.distances do
		if path.distances[i] - path.distances[i - 1] + 8 > Config.MAX_PART_STUDS then return nil end
	end
	-- A changed layout must never put the marsh or its tower on a town.
	local cx, _, cz = MarchPath.sample(path, 0.25)
	for _, town in villages do
		local dx, dz = town.x * Config.TILE_STUDS - cx, town.y * Config.TILE_STUDS - cz
		if math.max(math.abs(dx), math.abs(dz)) < Config.WALL_HALF + 180 then return nil end
	end
	local folder = Instance.new("Folder")
	folder.Name = "SaltmarshCauseway"
	local crossing: CFrame = CFrame.identity
	for i = 2, #path.points do
		local a, b = path.points[i - 1], path.points[i]
		local cf = CFrame.new(a.x, -1.05, a.z) * CFrame.Angles(0, math.atan2(b.x - a.x, b.z - a.z), 0)
		local length = path.distances[i] - path.distances[i - 1]
		-- Extend under the next segment to fill corner wedges. Alternate
		-- elevations keep intersecting tread surfaces from flickering.
		if i == 3 then
			crossing = cf * CFrame.new(0, 0, crossingAt)
			lane(folder, cf, 0, crossingAt - 32, 0.04)
			lane(folder, cf, crossingAt + 32, length + 8, 0.04)
		else
			lane(folder, cf, 0, length + (if i == #path.points then 0 else 8), if i % 2 == 0 then 0 else 0.04)
		end
	end
	marsh(folder, crossing)
	lookout(folder, crossing * CFrame.new(29, 0, 44))
	-- An optional story prop must never block the route or wilderness.
	local built, reason = pcall(ferrymansChair, folder, crossing)
	if not built then warn("Saltmarsh chair unavailable: " .. tostring(reason)) end
	local moored, failure = pcall(ferryLanding, folder, crossing)
	if not moored then warn("Saltmarsh landing unavailable: " .. tostring(failure)) end
	folder.Parent = parent

	return function(x: number, z: number): boolean
		local localPos = crossing:PointToObjectSpace(Vector3.new(x, 0, z))
		if math.abs(localPos.X) < 160 and math.abs(localPos.Z) < 75 then return true end
		for i = 2, #path.points do
			local a, b = path.points[i - 1], path.points[i]
			local dx, dz = b.x - a.x, b.z - a.z
			local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / (dx * dx + dz * dz), 0, 1)
			if (x - a.x - t * dx)^2 + (z - a.z - t * dz)^2 < 24^2 then return true end
		end
		return false
	end
end

return SaltmarshRoad
