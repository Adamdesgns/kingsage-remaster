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
local outcrops = load("SaltmarshOutcrops")

-- Sample the *inside* of each tilted rock, looking for a point buried
-- in a supporting walkable wedge, independent of neighbouring rocks.
local function anchored(p, slopes)
	for _, h in slopes do
		if (h.CFrame.Position-p.CFrame.Position).Magnitude > 140 then continue end
		local relative = h.CFrame:ToObjectSpace(p.CFrame)
		for _, x in {0,-0.4,0.4,-0.7,0.7} do
			for _, y in {-0.55,0,-0.75} do
				local inside = v(x,y,-0.4)
				if inside.Magnitude > 0.96 then continue end
				local q = relative:PointToWorldSpace(inside * p.Size/2)
				if math.abs(q.X) < h.Size.X/2-0.25 and math.abs(q.Z) < h.Size.Z/2-0.25
					and q.Y > -h.Size.Y/2 and q.Y < q.Z*h.Size.Y/h.Size.Z-0.25 then return true end
			end
		end
	end
	return false
end

-- The sightline check uses prop box corners for clearance, then points
-- on the real block or ellipsoid to measure breaks in the old silhouette.
local function view(scene, rocks, slopes, eye, aim, lens, gap)
	local forward = (aim-eye).Unit
	local right = forward:Cross(v(0,1,0)).Unit
	local up = right:Cross(forward)
	local function project(point)
		local ray = point-eye
		local depth = ray:Dot(forward)
		if depth <= 0 then return nil end
		return 0.5 + lens/36 * ray:Dot(right)/depth, lens/36 * ray:Dot(up)/depth, depth
	end
	local function span(p)
		local lo,hi,near,bottom,top = math.huge,-math.huge,math.huge,math.huge,-math.huge
		for _, x in {-1,1} do for _, y in {-1,1} do for _, z in {-1,1} do
			local u,rise,depth = project(p.CFrame:PointToWorldSpace(v(x,y,z)*p.Size/2))
			if u then bottom,top=math.min(bottom,rise),math.max(top,rise); lo,hi,near = math.min(lo,u),math.max(hi,u),math.min(near,depth) end
		end end end
		return lo,hi,near,bottom,top
	end
	local old, left, rightSide = {},0,0
	if lens == 25 then
		for _, h in slopes do
			local points = {}
			for _, x in {-1,1} do
				for _, vertex in {v(x,-1,-1),v(x,-1,1),v(x,1,1)} do
					local u,y = project(h.CFrame:PointToWorldSpace(vertex*h.Size/2))
					if u then table.insert(points,{u,y}) end
				end
			end
			if #points>0 then table.insert(old,points) end
		end
	end
	local function rise(point)
		local u,y = project(point)
		if not u or u < 0.015 or u > 0.975 or (u > 0.33 and u < 0.63) then return end
		local top = -math.huge
		for _, polygon in old do
			for _, a in polygon do for _, b in polygon do
				if a[1]<=u and b[1]>u then
					top = math.max(top, a[2]+(u-a[1])*(b[2]-a[2])/(b[1]-a[1]))
				end
			end end
		end
		if top == -math.huge then return end
		if u<0.33 then left=math.max(left,y-top) else rightSide=math.max(rightSide,y-top) end
	end
	for _, p in rocks do
		local low,high,depth,bottom,top = span(p)
		if high<0 or low>1 then continue end
		assert(high < gap[1] or low > gap[2], "gate road narrowed")
		if lens == 20 and low < 0.66 and high > 0.54 then assert(depth > 240, "in front of lookout") end
		if lens ~= 25 then
			for _, name in {"OarGrip","OarShaft","OarBand","OarBlade","SunPin"} do
				local a,b,_,c,d = span(assert(scene:FindFirstChild(name,true)))
				assert(math.max(a-high,low-b,c-top,bottom-d)>0.008,"crowded oar")
			end
		elseif p.Shape == r.Enum.PartType.Ball then
			for i=0,12 do
				local angle = i*math.pi/12
				rise(p.CFrame:PointToWorldSpace(v(math.cos(angle),math.sin(angle),0)*p.Size/2))
			end
		else
			for _,x in {-1,1} do for _,z in {-1,1} do
				rise(p.CFrame:PointToWorldSpace(v(x,1,z)*p.Size/2))
			end end
		end
	end
	if lens == 25 then
		print("Watch profile above previous slopes, pixels at width 700",left*700,rightSide*700)
		assert(left * 700 > 4 and rightSide * 700 > 7)
	end
end

local function test()
	local scene = r.Instance.new("Folder")
	assert(road.build(towns,scene))
	local crossing = scene:FindFirstChild("StoneCrossing",true).CFrame
	assert(not outcrops.build(crossing,scene))
	local west,east,north,south = math.huge,-math.huge,math.huge,-math.huge
	for _,town in towns do
		local x,z = town.x*config.TILE_STUDS,town.y*config.TILE_STUDS
		west,east,north,south = math.min(west,x-260),math.max(east,x+260),math.min(north,z-260),math.max(south,z+260)
	end
	for i,tile in config.groundTiles(west,east,north,south) do
		modules.WorldStyle.part("RegionGround"..i,v(tile.sx,2,tile.sz),cf(tile.cx,-2.05,tile.cz),scene,r.Color3.new(),r.Enum.Material.Grass)
	end
	local reserve = assert(hills.build(crossing,scene,towns))
	local grove = assert(woodland.build(crossing,scene))
	local slopes, original = {}, {}
	for _,p in scene:GetDescendants() do
		if p:IsA("BasePart") then original[p] = {p.CFrame,p.Size,p.CanCollide,p.CanQuery} end
		if p.Name=="Downland" then table.insert(slopes,p) end
	end
	assert(not outcrops.build(crossing*cf(1,0,0),scene))
	local group = assert(outcrops.build(crossing,scene))
	local count = #scene:GetDescendants()
	assert(outcrops.build(crossing,scene)==group and #scene:GetDescendants()==count)
	local rocks = group:GetDescendants()
	assert(#rocks==36 and group:GetAttribute("VisualPartBudget")==36 and group:GetAttribute("VisualPartCount")==#rocks)
	for p,old in original do
		assert(p.CFrame==old[1] and p.Size==old[2] and p.CanCollide==old[3] and p.CanQuery==old[4])
	end
	local boxes = {}
	for i,p in rocks do
		assert(p:IsA("Part") and p.Anchored and not p.CanCollide and not p.CanQuery and not p.CanTouch and not p.CastShadow)
		assert(anchored(p,slopes),"floating "..p.Name.." "..i)
		local x0,x1,z0,z1 = math.huge,-math.huge,math.huge,-math.huge
		for _,x in {-1,1} do for _,y in {-1,1} do for _,z in {-1,1} do
			local q = p.CFrame:PointToWorldSpace(v(x,y,z)*p.Size/2)
			assert(reserve(q.X,q.Z) and q.X>west+18 and q.X<east-18 and q.Z>north+18 and q.Z<south-18)
			x0,x1,z0,z1=math.min(x0,q.X),math.max(x1,q.X),math.min(z0,q.Z),math.max(z1,q.Z)
		end end end
		assert(x0>crossing.X+170 or x1<crossing.X-170 or z0>crossing.Z+163 or z1<crossing.Z-163)
		for _,trunk in grove:GetChildren() do
			local base = trunk.CFrame:PointToWorldSpace(v(1-trunk.Size.X/2,0,0))
			if base.X<x0-1 or base.X>x1+1 or base.Z<z0-1 or base.Z>z1+1 then continue end
			for y=1,trunk.Size.X do
				local q = p.CFrame:PointToObjectSpace(base+v(0,y,0))/(p.Size/2)
				if p.Shape == r.Enum.PartType.Ball then assert(q.Magnitude>1,"buried tree")
				else assert(math.max(math.abs(q.X),math.abs(q.Y),math.abs(q.Z))>1,"buried tree") end
			end
		end
		table.insert(boxes,{x0-12,x1+12,z0-12,z1+12})
	end
	view(scene,rocks,slopes,v(4222,4.25,8159.16),v(4206.6,1.8,8131.29),23,{0.76,0.87})
	view(scene,rocks,slopes,v(4184,4,8091.5),v(4206,8.8,8131),20,{0.79,0.815})
	view(scene,rocks,slopes,v(4181.1,4.6,8139.6),v(4215.3,17.9,8195.2),25,{0.85,0.96})
	local routes=0
	for _,from in towns do for _,to in towns do
		if from==to then continue end
		for _,kind in {"road","woods"} do
			local track=assert(path.build(towns,{fromVillageId=from.id,targetVillageId=to.id,route=kind},config))
			for i=2,#track.points do
				local a,b=track.points[i-1],track.points[i]
				local x0,x1=math.min(a.x,b.x),math.max(a.x,b.x)
				local z0,z1=math.min(a.z,b.z),math.max(a.z,b.z)
				for _,box in boxes do
					if x1<box[1] or x0>box[2] or z1<box[3] or z0>box[4] then continue end
					local start,finish=0,1
					for axis,offset in {x=1,z=3} do
						local delta = b[axis]-a[axis]
						if delta == 0 then continue end
						local u,w = (box[offset]-a[axis])/delta,(box[offset+1]-a[axis])/delta
						start,finish=math.max(start,math.min(u,w)),math.min(finish,math.max(u,w))
					end
					assert(start>finish,"route too close")
				end
			end
			routes += 1
		end
	end end
	group:Destroy()
	for _,h in slopes do h.CanCollide=false end
	assert(not outcrops.build(crossing,scene))
	print(string.format("PASS  %d towns, %d routes, %d buried details, trees, both shores and watchtower clear",#towns,routes,#rocks))
end
test()
for i,xy in {{28,12},{4,41},{39,14},{29,36},{16,22},{45,35},{11,11},{45,26}} do
	table.insert(towns,{id="other-"..i,x=xy[1],y=xy[2]})
end
test()
