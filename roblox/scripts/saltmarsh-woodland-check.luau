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
local woodland = load("SaltmarshWoodland")

-- Intersect a vertical line with each wedge's slanted top, independently
-- from the planting code. The root must reach the highest face throughout
-- its footprint, including the downhill edge.
local function heightAt(slopes, point)
	local top = -math.huge
	for _, p in slopes do
		local delta = point - p.CFrame.Position
		local along = delta:Dot(p.CFrame.ZVector)
		if math.abs(along) > p.Size.Z/2 or math.abs(delta:Dot(p.CFrame.XVector)) > p.Size.X/2 then continue end
		local foot = p.CFrame:PointToWorldSpace(v(0, -p.Size.Y/2, -p.Size.Z/2))
		local ridge = p.CFrame:PointToWorldSpace(v(0, p.Size.Y/2, p.Size.Z/2))
		local y = foot.Y + (ridge.Y - foot.Y) * ((point - foot):Dot(p.CFrame.ZVector) / p.Size.Z)
		top = math.max(top, y)
	end
	return top
end

local function supported(trunk, slopes)
	assert(trunk.Name == "HillTrunk" and trunk.Shape == r.Enum.PartType.Cylinder)
	assert(trunk.CFrame.XVector.Y > 0.999 and trunk.Size.Y == trunk.Size.Z)
	local foot = trunk.CFrame:PointToWorldSpace(v(-trunk.Size.X/2, 0, 0))
	local tip = trunk.CFrame:PointToWorldSpace(v(trunk.Size.X/2, 0, 0))
	assert(math.abs(heightAt(slopes, foot) - foot.Y - 1) < 0.01, "root missed the uppermost slope")
	for i = 0, 15 do
		local theta = i * math.pi / 8
		local edge = foot + v(math.sin(theta), 0, math.cos(theta)) * (trunk.Size.Y / 2)
		local top = heightAt(slopes, edge)
		assert(top >= foot.Y and top < tip.Y - 6, "exposed or buried trunk")
	end
	local pair = trunk:GetChildren()
	assert(#pair == 2)
	local attached = false
	for _, leaf in pair do
		assert(leaf.Name == "HillCrown" and leaf.Shape == r.Enum.PartType.Ball)
		if (leaf.CFrame.Position - tip).Magnitude < 0.01 then attached = true end
	end
	local centre = (pair[1].CFrame.Position + pair[2].CFrame.Position) / 2
	for _, leaf in pair do
		local localPoint = leaf.CFrame:PointToObjectSpace(centre)
		assert((localPoint / (leaf.Size / 2)).Magnitude < 1, "crown lobes separated")
	end
	-- Corner projections from the requested dimensions can hide sky
	-- between the real round lobes. Require a continuous crown at distance.
	local function radius(p)
		return math.min(p.Size.X, p.Size.Y, p.Size.Z) / 2
	end
	local seam = radius(pair[1]) + radius(pair[2]) - (pair[1].CFrame.Position - pair[2].CFrame.Position).Magnitude
	assert(seam > 2, "pinched hill crown, overlap " .. tostring(seam))
	assert(attached, "crown detached from trunk")
end

-- Project all eight corners of each part's bounding box. Check the
-- entire oar, not just its sun pin. Allow daylight around both landmarks.
local function view(scene, grove, slopes, eye, aim, lens, opening, expected)
	local forward = (aim - eye).Unit
	local right = forward:Cross(v(0,1,0)).Unit
	local up = right:Cross(forward)
	local function project(point)
		local ray = point - eye
		local depth = ray:Dot(forward)
		if depth <= 0 then return nil end
		return 0.5 + lens/36 * ray:Dot(right)/depth, lens/36 * ray:Dot(up)/depth
	end
	local function bounds(p)
		local lo, hi, bottom, top = math.huge, -math.huge, math.huge, -math.huge
		for _, x in {-1,1} do for _, y in {-1,1} do for _, z in {-1,1} do
			local u, h = project(p.CFrame:PointToWorldSpace(v(x,y,z) * p.Size/2))
			if not u then continue end
			lo, hi = math.min(lo,u), math.max(hi,u)
			bottom, top = math.min(bottom,h), math.max(top,h)
		end end end
		return {lo,hi,bottom,top}
	end
	-- A high tree hidden behind another ridge does not break the skyline.
	-- Bound each convex wedge at the actual projected tip of a crown.
	local faces = {}
	for _, slope in slopes do
		local corners = {}
		for _, x in {-1,1} do
			for _, side in { v(x,-1,-1), v(x,-1,1), v(x,1,1) } do
				local u,h = project(slope.CFrame:PointToWorldSpace(slope.Size * side / 2))
				if u then table.insert(corners,{u,h}) end
			end
		end
		if #corners > 0 then table.insert(faces,corners) end
	end
	local function skyline(x)
		local top = -math.huge
		for _, corners in faces do
			for _, a in corners do for _, b in corners do
				if a[1] <= x and x < b[1] then
					top = math.max(top,a[2] + (x-a[1])/(b[1]-a[1]) * (b[2]-a[2]))
				end
			end end
		end
		return top
	end
	local oar = {}
	for _, name in { "OarGrip", "OarShaft", "OarBand", "OarBlade", "SunPin" } do
		table.insert(oar, bounds(assert(scene:FindFirstChild(name, true))))
	end
	local trees, canopy, exposed = 0, 0, {}
	for _, part in grove:GetDescendants() do
		local box = bounds(part)
		if box[2] < 0 or box[1] > 1 then continue end
		assert(box[2] < opening[1] or box[1] > opening[2], "gate road lost its opening")
		if lens == 20 then assert(box[2] < 0.54 or box[1] > 0.66, "lookout hidden") end
		for _, blade in oar do
			assert(math.max(blade[1] - box[2], box[1] - blade[2], blade[3] - box[4], box[3] - blade[4]) > 0.008,
				"tree crowded the oar")
		end
		if part.Name == "HillTrunk" then trees += 1 end
		if part.Name == "HillCrown" and not exposed[part.Parent] then
			local x,y = project(part.CFrame:PointToWorldSpace(v(0,part.Size.Y/2,0)))
			local onRidge = if lens == 23 then x > 0.54 and x < 0.76 else x < 0.41
			local top = skyline(x)
			if onRidge and top > -math.huge and y > top + 0.01 then
				canopy += 1
				exposed[part.Parent] = true
			end
		end
	end
	assert(trees == expected and canopy >= 3, "missing skyline trees")
end

local function test()
	local scene = r.Instance.new("Folder")
	assert(road.build(towns, scene))
	local crossing = scene:FindFirstChild("StoneCrossing", true).CFrame
	assert(not woodland.build(crossing, scene), "trees over missing terrain")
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
	local reserve = assert(hills.build(crossing, scene, towns))
	local slopes = {}
	local hillCount = #scene.SaltmarshHills:GetDescendants()
	for _, p in scene.SaltmarshHills:GetChildren() do
		if p:IsA("WedgePart") then table.insert(slopes,p) end
	end
	local grove = assert(woodland.build(crossing, scene))
	local count = #scene:GetDescendants()
	assert(woodland.build(crossing, scene) == grove and #scene:GetDescendants() == count, "duplicated woodland")
	assert(grove.Parent == scene and #scene.SaltmarshHills:GetDescendants() == hillCount and hillCount <= 50)
	assert(grove:GetAttribute("VisualPartBudget") == 48 and #grove:GetDescendants() == grove:GetAttribute("VisualPartCount"))
	assert(#grove:GetDescendants() <= 48 and #grove:GetChildren() == 16)
	for _, p in grove:GetDescendants() do
		assert(p:IsA("Part") and p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow)
	end
	local roots = {}
	for _, trunk in grove:GetChildren() do
		supported(trunk, slopes)
		local at = trunk.CFrame.Position
		assert(reserve(at.X,at.Z), "new tree outside reserved hillside")
		local footprint = v(at.X,0,at.Z)
		for _, root in roots do assert((root - footprint).Magnitude > 10, "trunks bunched") end
		table.insert(roots, footprint)
	end
	view(scene, grove, slopes, v(4222,4.25,8159.16), v(4206.6,1.8,8131.29), 23, {0.76,0.87}, 10)
	view(scene, grove, slopes, v(4184,4,8091.5), v(4206,8.8,8131), 20, {0.79,0.815}, 6)
	grove:Destroy()
	for _, p in slopes do p.CanCollide = false end
	assert(not woodland.build(crossing, scene) and not scene:FindFirstChild("SaltmarshWoodland"), "trees on missing support")
	print(string.format("PASS  %d towns, 16 rooted trees, 48 noninteractive parts, both views clear of the oar and gate", #towns))
end
test()
for i, xy in { {28,12}, {4,41}, {39,14}, {29,36}, {16,22}, {45,35}, {11,11}, {45,26} } do
	table.insert(towns, { id = "other-" .. i, x = xy[1], y = xy[2] })
end
test()
