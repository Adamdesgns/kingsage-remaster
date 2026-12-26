--!strict
-- Public geometry and camera projections only. This is not a Studio run.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local v, cf = r.Vector3.new, r.CFrame.new
local config, path = require("../src/shared/Config"), require("../src/shared/MarchPath")
local modules: any = { Config = config, MarchPath = path }
local container = {}
function container:WaitForChild(key) return if key == "WorldShared" then self else key end
local function load(name)
	local file = "roblox/src/server/" .. name .. ".luau"
	return luau.load(fs.readFile(file), { debugName = file, environment = {
		game = { GetService = function() return container end }, script = { Parent = container },
		require = function(key) return assert(modules[key]) end, Instance = r.Instance,
		Vector3 = r.Vector3, CFrame = r.CFrame, Color3 = r.Color3, Enum = r.Enum,
	} })()
end
modules.WorldStyle = load("WorldStyle")
local road, hills = load("SaltmarshRoad"), load("SaltmarshHills")
local towns = {
	{ id = "village-1-capital", x = 19, y = 33 },
	{ id = "village-freehold-3", x = 18, y = 44 },
}

-- Clip each march segment against the actual rotated footprint plus room
-- for the ranks. Discard distant legs before transforming their endpoints.
local function clear(a, b, p)
	local start = p.CFrame:PointToObjectSpace(v(a.x, 0, a.z))
	local delta = p.CFrame:PointToObjectSpace(v(b.x, 0, b.z)) - start
	local enter, leave = 0, 1
	for _, axis in { "X", "Z" } do
		local extent = p.Size[axis]/2 + 12
		if math.abs(delta[axis]) < 0.00001 then
			if math.abs(start[axis]) > extent then return true end
		else
			local t, margin = -start[axis]/delta[axis], extent/math.abs(delta[axis])
			enter, leave = math.max(enter, t - margin), math.min(leave, t + margin)
			if enter > leave then return true end
		end
	end
	return false
end

local function skyline(slopes, pin, eye, aim, lens, opening)
	local forward = (aim - eye).Unit
	local right = forward:Cross(v(0, 1, 0)).Unit
	local function u(point)
		local p = point - eye
		return 0.5 + lens/36 * p:Dot(right)/p:Dot(forward)
	end
	local oar = u(pin)
	local crests, front, rear = 0, math.huge, 0
	local left, middle, rightEdge = false, false, false
	local margins = { 0, 0 }
	for _, p in slopes do
		local low, high = math.huge, -math.huge
		local projected = {}
		for _, sx in { -1, 1 } do
			for _, side in { v(sx,-1,-1), v(sx,-1,1), v(sx,1,1) } do
				local point = p.CFrame:PointToWorldSpace(p.Size * side/2)
				local depth = (point - eye):Dot(forward)
				if depth <= 0 then continue end
				local x = u(point)
				table.insert(projected, { x = x, rise = (point.Y - eye.Y)/depth })
				low, high = math.min(low, x), math.max(high, x)
				if side.Y > 0 and x > 0 and x < 1 and (point.Y - eye.Y)/depth > 0.07 then
					crests += 1
					front, rear = math.min(front, depth), math.max(rear, depth)
					if x < 0.33 then left = true elseif x < 0.75 then middle = true else rightEdge = true end
				end
			end
		end
		assert(high < oar - 0.02 or low > oar + 0.02, "ridge behind the sun pin")
		assert(high < opening[1] or low > opening[2], "road or gate obscured")
		-- The floor's distant cut must stay below the land at both
		-- frame edges. Interpolate the silhouette of each convex wedge.
		for i, edge in { 0, 1 } do
			if low >= edge or high <= edge then continue end
			for _, a in projected do
				for _, b in projected do
					if a.x < edge and b.x > edge then
						local fraction = (edge - a.x)/(b.x - a.x)
						margins[i] = math.max(margins[i], a.rise + fraction * (b.rise - a.rise))
					end
				end
			end
		end
	end
	assert(math.min(margins[1], margins[2]) > 0.04, "exposed floor edge")
	assert(left and middle and rightEdge and crests >= 10 and rear - front > 160, "skyline lost a layer")
end

local function test()
	local scene = r.Instance.new("Folder")
	assert(road.build(towns, scene))
	local crossing = scene:FindFirstChild("StoneCrossing", true).CFrame
	assert(not hills.build(crossing, scene, towns), "hills over missing terrain")
	local two = #towns == 2
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, town in towns do
		local x, z = town.x * config.TILE_STUDS, town.y * config.TILE_STUDS
		x0, x1 = math.min(x0, x-260), math.max(x1, x+260)
		z0, z1 = math.min(z0, z-260), math.max(z1, z+260)
	end
	for i, tile in config.groundTiles(x0, x1, z0, z1) do
		modules.WorldStyle.part("RegionGround" .. i, v(tile.sx, 2, tile.sz),
			cf(tile.cx, -2.05, tile.cz), scene, r.Color3.new(), r.Enum.Material.Grass)
	end
	local altered = table.clone(towns)
	altered[#towns] = { id = towns[#towns].id, x = 19, y = 37 }
	assert(not hills.build(crossing, scene, altered) and not hills.build(crossing * cf(3,0,0), scene, towns))
	assert(not scene:FindFirstChild("SaltmarshHills"))
	local reserve = assert(hills.build(crossing, scene, towns))
	local model = scene.SaltmarshHills
	local parts = model:GetDescendants()
	local count = #scene:GetDescendants()
	assert(hills.build(crossing, scene, towns) and #scene:GetDescendants() == count and not reserve(0,0))
	assert(#parts == model:GetAttribute("VisualPartCount") and #parts <= model:GetAttribute("VisualPartBudget") and #parts <= 50)

	-- All footprints within each hill overlap one common point. Their
	-- union cannot enclose a pocket. Different groups must leave an exit
	-- both between them and behind them at the edge of the floor.
	local cores = { {-384,-512}, {-342,-232}, {-44,-247}, {94,-441}, {102,387}, {86,509},
		{-106,777}, {-125,576}, {-107,381} }
	if two then table.insert(cores, {211,119})
	else table.insert(cores, {282,116}); table.insert(cores, {337,276}) end
	local slopes, shrubs, peaks, boxes = {}, {}, {}, {}
	for _, p in parts do
		assert(p:IsA("BasePart") and p.Anchored and not p.CanTouch)
		if p.Name == "Gorse" then
			assert(not p.CanCollide and not p.CanQuery and not p.CastShadow)
			table.insert(shrubs, p)
			continue
		end
		assert(p:IsA("WedgePart") and p.CanCollide and p.CanQuery and p.Size.Y < p.Size.Z)
		table.insert(slopes, p)
		local peak = p.CFrame:PointToWorldSpace(v(0,p.Size.Y/2,p.Size.Z/2))
		local key = string.format("%.1f/%.1f", peak.X, peak.Z)
		local other = peaks[key]
		if not other then peaks[key] = p; continue end
		peaks[key] = nil
		assert(p.CFrame.ZVector:Dot(other.CFrame.ZVector) < -0.999 and p.Size.Y == other.Size.Y and p.Size.X == other.Size.X)
		local core = nil
		for i, pair in cores do
			local at = p.CFrame:PointToObjectSpace(crossing.Position + v(pair[1],0,pair[2]))
			if math.abs(at.X) < p.Size.X/2 and at.Z > -p.Size.Z/2 and at.Z < p.Size.Z/2 + other.Size.Z then core = i end
		end
		assert(core, "detached slope or possible pocket")
		local box = boxes[core] or { math.huge, -math.huge, math.huge, -math.huge }
		boxes[core] = box
		for _, half in { p, other } do
			for _, sx in { -1, 1 } do for _, sz in { -1, 1 } do
				local foot = half.CFrame:PointToWorldSpace(half.Size * v(sx,-1,sz)/2)
				assert(reserve(foot.X, foot.Z) and math.abs(foot.Y + 1.05) < 0.005)
				assert(foot.X > x0+18 and foot.X < x1-18 and foot.Z > z0+18 and foot.Z < z1-18)
				box[1], box[2] = math.min(box[1],foot.X), math.max(box[2],foot.X)
				box[3], box[4] = math.min(box[3],foot.Z), math.max(box[4],foot.Z)
			end end
		end
	end
	assert(not next(peaks) and #boxes == #cores and #shrubs == 9)
	for _, bush in shrubs do
		local seated = false
		for _, p in slopes do
			local pt = p.CFrame:PointToObjectSpace(bush.CFrame.Position)
			if math.abs(pt.X) < p.Size.X/2 and math.abs(pt.Z) < p.Size.Z/2
				and math.abs(pt.Y - pt.Z * p.Size.Y/p.Size.Z) < 0.01 then seated = true end
		end
		assert(seated, "floating gorse")
	end
	local west, east, north, south = math.huge, -math.huge, math.huge, -math.huge
	for i, a in boxes do
		west, east = math.min(west, a[1]-18), math.max(east, a[2]+18)
		north, south = math.min(north, a[3]-18), math.max(south, a[4]+18)
		for j = 1, i - 1 do
			local b = boxes[j]
			assert(math.max(a[1]-b[2], b[1]-a[2], a[3]-b[4], b[3]-a[4]) > 18, "pinched exit")
		end
		local x, z = crossing.X, crossing.Z
		assert(a[1]>x+170 or a[2]<x-170 or a[3]>z+163 or a[4]<z-163, "crossing intrusion")
		for _, town in towns do
			local tx, tz = town.x * config.TILE_STUDS, town.y * config.TILE_STUDS
			assert(a[1]>tx+240 or a[2]<tx-240 or a[3]>tz+375 or a[4]<tz-240, "town or battlefield intrusion")
		end
	end
	local pin = scene:FindFirstChild("SunPin", true).CFrame.Position
	skyline(slopes, pin, v(4222,4.25,8159.16), v(4206.6,1.8,8131.29), 23, {0.76,0.87})
	skyline(slopes, pin, v(4184,4,8091.5), v(4206,8.8,8131), 20, {0.79,0.815})
	local routes = 0
	for _, from in towns do for _, to in towns do
		if from == to then continue end
		for _, kind in { "road", "woods" } do
			local track = assert(path.build(towns, { fromVillageId = from.id, targetVillageId = to.id, route = kind }, config))
			for i = 2, #track.points do
				local a,b = track.points[i-1], track.points[i]
				if math.max(a.x,b.x)<west or math.min(a.x,b.x)>east or math.max(a.z,b.z)<north or math.min(a.z,b.z)>south then continue end
				for _, p in slopes do assert(clear(a,b,p), "intercepted " .. kind .. " from " .. from.id .. " to " .. to.id) end
			end
			routes += 1
		end
	end end
	assert(routes == 2 * #towns * (#towns - 1))
	print(string.format("PASS  %d towns, %d hillside parts, %d routes, both views, open exits and floor edges", #towns, #parts, routes))
end
test()
for i, xy in { {28,12}, {4,41}, {39,14}, {29,36}, {16,22}, {45,35}, {11,11}, {45,26} } do
	table.insert(towns, { id = "other-" .. i, x = xy[1], y = xy[2] })
end
test()
