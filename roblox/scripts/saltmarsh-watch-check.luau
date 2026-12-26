--!strict
-- Real public builder, parts and ray geometry under Lune. Studio,
-- lighting on a device and phone performance still need a playtest.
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
local road, watch = load("SaltmarshRoad"), load("SaltmarshWatch")
local towns = {
	{ id = "village-1-capital", x = 19, y = 33 },
	{ id = "village-freehold-3", x = 18, y = 44 },
}
local wild = r.Instance.new("Folder")
assert(not watch.build(r.CFrame.identity,wild))
local reserved = assert(road.build(towns,wild))
local causeway = wild.SaltmarshCauseway
local bridge = causeway.StoneCrossing.CFrame
local base, lamp = causeway.Watchtower, causeway.Beacon
local foot = base.CFrame * cf(0,-base.Size.Y/2,0)
assert(not watch.build(bridge * cf(5,0,0),wild) and not wild:FindFirstChild("SaltmarshWatch"))
local partial = r.Instance.new("Folder")
local damaged = causeway:Clone()
damaged.Parent = partial
damaged.Beacon:Destroy()
assert(not watch.build(bridge,partial) and not partial:FindFirstChild("SaltmarshWatch"))
local originals = {}
for _, part in causeway:GetDescendants() do
	if part:IsA("BasePart") then
		originals[part] = { part.CFrame, part.Size, part.CanCollide, part.CanQuery, part.CanTouch }
	end
end
local kit = assert(watch.build(bridge,wild))
local count = #wild:GetDescendants()
assert(watch.build(bridge,wild) == kit and #wild:GetDescendants() == count)
assert(kit.Parent == wild and #kit:GetDescendants() == kit:GetAttribute("VisualPartCount"))
assert(#kit:GetDescendants() == 28 and kit:GetAttribute("VisualPartBudget") == 28)
assert(base.CanQuery and base.CanCollide and lamp:FindFirstChildOfClass("PointLight"))
for p, original in originals do
	assert(p:IsDescendantOf(causeway) and p.CFrame == original[1] and p.Size == original[2])
	assert(p.CanCollide == original[3] and p.CanQuery == original[4] and p.CanTouch == original[5])
end
local function contains(p, localPoint)
	local q = p.CFrame:PointToObjectSpace(foot:PointToWorldSpace(localPoint))
	return math.abs(q.X) <= p.Size.X/2+0.003 and math.abs(q.Y) <= p.Size.Y/2+0.003 and math.abs(q.Z) <= p.Size.Z/2+0.003
end
local function joins(first, second, x,y,z)
	local point = v(x,y,z)
	for _, a in {kit, causeway} do for _, p in a:GetChildren() do
		if p.Name == first and contains(p,point) then
			for _, b in {kit, causeway} do for _, q in b:GetChildren() do
				if q.Name == second and contains(q,point) then return end
			end end
		end
	end end
	error(first .. " missed " .. second .. " at " .. tostring(point))
end

for _, p in kit:GetDescendants() do
	assert(p:IsA("Part") and p.Parent == kit and p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow)
	for _, sx in {-1,1} do for _, sy in {-1,1} do for _, sz in {-1,1} do
		local corner = p.CFrame:PointToWorldSpace(p.Size*v(sx,sy,sz)/2)
		local at = foot:PointToObjectSpace(corner)
		assert(reserved(corner.X,corner.Z) and math.abs(at.X)<9 and math.abs(at.Z)<9 and at.Y>=-0.005 and at.Y<39)
		if p.Name == "Threshold" and sy < 0 then assert(math.abs(at.Y)<0.005) end
	end end end
end
joins("Threshold","Foundation",-7.45,0.8,0)
joins("DoorLintel","Door",-6.55,7.67,0)
for _, side in {-1,1} do
	joins("DoorJamb","Foundation",-6.8,1.98,side*2.35)
	joins("DoorJamb","DoorLintel",-6.8,7.65,side*2.35)
	joins("StrapHinge","Door",-6.68,4.85+1.7*side,0)
	joins("StrapHinge","DoorJamb",-6.72,4.85+1.7*side,-2)
	joins("LoopSill","ArrowLoop",0,15.03,side*6.55)
	joins("LoopLintel","ArrowLoop",0,18.97,side*6.55)
	joins("KingPost","Ridge",0,38.32,side*7)
	joins("KingPost","GableTie",0,34.25,side*7)
	for _, endX in {-1,1} do
		joins("OakKnee","Watchtower",endX*6.13,20.8,side*6.13)
		joins("OakKnee","WallPlate",endX*7.45,24.74,side*6.74)
		joins("WallPlate","WatchDeck",endX*7,25.37,side*7)
		joins("WatchDeck","OakPost",endX*7,26,side*7)
		joins("GableTie","OakPost",endX*7,34.1,side*7)
		joins("BeaconRib","AshPan",endX*1.24,29.1,side*1.24)
		joins("BeaconRib","SmokeHood",endX*1.24,32.9,side*1.24)
	end
end
joins("BeaconPedestal","WatchDeck",0,26.635,0)
joins("BeaconPedestal","AshPan",0,28.86,0)
joins("AshPan","Beacon",0,29.12,0)
joins("SmokeHood","Beacon",0,32.9,0)
joins("SmokeHood","BrassVent",0,33.2,0)
print("PASS  28 inert watch pieces, gallery knees, tied gables, threshold, slits and supported beacon")

-- Clip a finite segment against each real oriented part (or only its
-- ground footprint for the road audit).
local function clear(a,b,part,radius,groundOnly)
	local p = part.CFrame:PointToObjectSpace(a)
	local delta = part.CFrame:PointToObjectSpace(b) - p
	local enter, leave = 0,1
	for _, axis in {"X","Y","Z"} do
		if axis == "Y" and groundOnly then continue end
		local extent = part.Size[axis]/2 + radius
		if math.abs(delta[axis]) < 0.00001 then
			if math.abs(p[axis]) > extent then return true end
		else
			local midpoint = -p[axis] / delta[axis]
			local reach = extent / math.abs(delta[axis])
			enter, leave = math.max(enter,midpoint-reach), math.min(leave,midpoint+reach)
			if enter > leave then return true end
		end
	end
	return false
end

-- The original rail hides the bottom of the lantern from below. Leave
-- daylight to the upper pane on both banks, through the real gallery.
for _, eye in {v(4184,4,8091.5),bridge:PointToWorldSpace(v(-8,5.1,130))} do
	local pane = lamp.CFrame.Position + v(0,0.9,0)
	for _, item in kit:GetChildren() do
		assert(clear(eye,base.CFrame.Position,item,0.12,false), "lens target behind " .. item.Name)
		assert(clear(eye,causeway.Pennant.CFrame.Position,item,0.12,false), "covered pennant")
		assert(clear(eye,pane,item,0.12,false), "covered beacon")
	end
	for _, old in causeway:GetChildren() do
		if old:IsA("BasePart") and old ~= lamp then
			assert(clear(eye,pane,old,0.12,false), "beacon behind original " .. old.Name)
		end
	end
end
for _, item in kit:GetChildren() do
	assert(clear(v(4184,4,8091.5),causeway.FerrymansChair.SunPin.CFrame.Position,item,0.25,false))
	assert(clear(bridge:PointToWorldSpace(v(0,5,44)),causeway.Door.CFrame.Position,item,0.15,false))
	for _, side in {-1,1} do
		assert(clear(foot:PointToWorldSpace(v(0,6,side*55)),foot:PointToWorldSpace(v(0,17,side*6.55)),item,0.18,false))
	end
end
print("PASS  both banks see the beacon, original lens target and pennant, open slits, door and sun pin")

-- The 18-stud square above cheaply rejects distant legs. One woods
-- path runs close to the south face. Project each part's eight corners
-- onto the route normal to measure its actual sideways clearance.
local envelope = { CFrame = foot, Size = v(18,39,18) }
local closest = math.huge
local function checkLeg(p,q)
	local a,b = v(p.x,0,p.z),v(q.x,0,q.z)
	if clear(a,b,envelope,8,true) then return end
	local normal = (b-a):Cross(v(0,1,0)).Unit
	for _, part in kit:GetChildren() do
		local low,high = math.huge,-math.huge
		for _, x in {-1,1} do for _, y in {-1,1} do for _, z in {-1,1} do
			local point = part.CFrame:PointToWorldSpace(part.Size * v(x,y,z)/2)
			local distance = normal:Dot(point - a)
			low,high = math.min(low,distance),math.max(high,distance)
		end end end
		local gap = math.max(low,-high)
		assert(gap >= 8, string.format("%s leaves %.3f studs for ranks",part.Name,gap))
		closest = math.min(closest,gap)
	end
end
for i, xy in { {28,12}, {4,41}, {39,14}, {29,36}, {16,22}, {45,35}, {11,11}, {45,26} } do
	table.insert(towns,{id="other-" .. i,x=xy[1],y=xy[2]})
end
local routes = 0
for _, a in towns do for _, b in towns do
	if a == b then continue end
	for _, kind in {"road","woods"} do
		local lane = assert(path.build(towns,{fromVillageId=a.id,targetVillageId=b.id,route=kind},config))
		for i=2,#lane.points do
			checkLeg(lane.points[i-1],lane.points[i])
		end
		routes += 1
	end
end end
assert(routes == 180 and closest < math.huge)
print(string.format("PASS  all 180 routes clear, %.3f studs for ranks on the close woodland path",closest))
