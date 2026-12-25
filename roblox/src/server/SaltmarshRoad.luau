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
	-- Three overlapping shallows, each at a slightly different elevation.
	-- A continuous solid floor remains under all the water and stonework.
	local water = Color3.fromRGB(58, 100, 102)
	local function pool(x: number, y: number, z: number, length: number, width: number, yaw: number)
		local cf = crossing * CFrame.new(x, y, z) * CFrame.Angles(0, yaw, math.pi / 2)
		local part = add(parent, "Shallows", cf, Vector3.new(0.12, length, width), water, Enum.Material.SmoothPlastic)
		part.Shape = Enum.PartType.Cylinder
		part.Reflectance = 0.12
	end
	pool(0, 0.04, 0, 182, 47, -0.09)
	pool(-80, 0.01, 10, 125, 56, 0.24)
	pool(89, -0.02, -11, 102, 63, -0.34)
	for i, offset in { {-108, 27}, {-76, -11}, {-40, 15}, {43, -18}, {82, 8}, {117, -32} } do
		local bank = crossing * CFrame.new(offset[1], 0, offset[2]) * CFrame.Angles(0, i, 0)
		add(parent, "SedgeBank", bank, Vector3.new(12, 1.1, 6), P.moss, M.grass)
		for side = -1, 1, 2 do
			add(parent, "Reeds", bank * CFrame.new(side, 1.4, 0) * CFrame.Angles(0, 0, -side * 0.32),
				Vector3.new(0.8, 3 + side * 0.6, 1.4), if side == 1 then P.crop else P.straw, M.grass)
		end
	end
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
