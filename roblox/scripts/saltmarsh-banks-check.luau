--!strict
-- Build the real floor, bridge and scenery using public map coordinates.
-- The sightlines below are geometric checks, not rendered Studio views.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local v = r.Vector3.new
local config = require("../src/shared/Config")
local path = require("../src/shared/MarchPath")
local modules: any = {
	Config = config, MarchPath = path, Buildings = require("../src/shared/Buildings"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"),
}
local container: any = { SaltmarshBanks = "SaltmarshBanks" }
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
function container:FindFirstChild(name) return self[name] end
local function noop() end
local scene = r.Instance.new("Folder")
local services = {
	ServerStorage = r.Instance.new("Folder"), ReplicatedStorage = container,
	Players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end },
}
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = scene, game = { GetService = function(_, key) return services[key] end },
	script = { Parent = container }, require = function(key) return assert(modules[key], key) end,
	task = { spawn = noop }, print = noop,
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SaltmarshBanks", "SettlementBuilder" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end
local villages = {
	{ id = "village-1-capital", x = 19, y = 33 },
	{ id = "village-freehold-3", x = 18, y = 44 },
}
modules.SettlementBuilder.onState({}, { world = { villages = villages } }, "visitor")
local world = scene.Wilderness
local crossing = assert(world:FindFirstChild("StoneCrossing", true)).CFrame
local model = assert(world:FindFirstChild("SaltmarshBanks"), "Wilderness did not install banks")
local n = #world:GetDescendants()
local excludes = modules.SaltmarshBanks.build(crossing, world)
assert(#world:GetDescendants() == n and not excludes(0, 0), "duplicate or global tree exclusion")
local ground = {}
for _, item in world:GetChildren() do
	if item.Name:match("^RegionGround") then table.insert(ground, item) end
	if item.Name == "TreeTrunk" then
		assert(not excludes(item.CFrame.X, item.CFrame.Z), "scatter tree inside a bank")
	end
end
local function supported(point)
	for _, tile in ground do
		local p = tile.CFrame:PointToObjectSpace(point)
		if math.abs(p.X) <= tile.Size.X / 2 and math.abs(p.Z) <= tile.Size.Z / 2
			and math.abs(p.Y - tile.Size.Y / 2) < 0.005 then return true end
	end
	return false
end
local rocks, ledges, trunks, crowns = {}, {}, {}, {}
local all = model:GetDescendants()
assert(#all == model:GetAttribute("VisualPartCount") and #all <= model:GetAttribute("VisualPartBudget") and #all <= 65)
for _, p in all do
	assert(p:IsA("BasePart") and p.Anchored and not p.CanTouch)
	local rock = p.Name == "StoneLedge" or p.Name == "SlopingSlate"
	local solid = rock or p.Name == "BankTrunk"
	assert(p.CanCollide == solid and p.CanQuery == solid, "incorrect collision " .. p.Name)
	if p.Name == "StoneLedge" then table.insert(ledges, p) end
	if p.Name == "BankTrunk" then table.insert(trunks, p) end
	if p.Name == "BankCrown" then table.insert(crowns, p) end
	if rock then
		table.insert(rocks, p)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local foot = p.CFrame:PointToWorldSpace(p.Size * v(sx, -1, sz) / 2)
				assert(supported(foot) and excludes(foot.X, foot.Z), "unrooted rock or unreserved tree spot")
				local bank = crossing:PointToObjectSpace(foot)
				assert(math.abs(bank.X) >= 25 and (math.abs(bank.Z) >= 65 or bank.X > 86), "obstructed tower, landing or road")
				assert(math.max(math.abs(bank.X), math.abs(bank.Z)) < 158, "outside the reserved crossing")
			end
		end
	end
end
for _, trunk in trunks do
	local root = trunk.CFrame.Position - trunk.CFrame.XVector * (trunk.Size.X / 2)
	local planted = false
	for _, stone in ledges do
		local p = stone.CFrame:PointToObjectSpace(root)
		if math.abs(p.X) + 1 < stone.Size.X / 2 and math.abs(p.Z) + 1 < stone.Size.Z / 2
			and math.abs(p.Y - stone.Size.Y / 2) < 0.005 then planted = true end
	end
	assert(planted, "trunk missed its planting ledge")
end
assert(#rocks >= 12 and #trunks >= 6)
print(string.format("PASS  %d bank pieces, %d grounded rocks, %d rooted trees, clear bridge and landing", #all, #rocks, #trunks))

-- A ball cannot stretch along its longest axis. Trace solid contact
-- back to a planted trunk, including the narrow pair over the lookout.
local function radius(p)
	return math.min(p.Size.X, p.Size.Y, p.Size.Z) / 2
end
local attached = {}
for _, trunk in trunks do
	local tip = trunk.CFrame:PointToWorldSpace(v(trunk.Size.X/2, 0, 0))
	local found = false
	for _, leaf in crowns do
		if (leaf.CFrame.Position - tip).Magnitude < radius(leaf) - 1 then
			attached[leaf], found = true, true
		end
	end
	assert(found, "bare trunk on the bank")
end
local function join()
	local changed = false
	for _, a in crowns do
		if attached[a] then continue end
		for b in attached do
			if (a.CFrame.Position - b.CFrame.Position).Magnitude < radius(a) + radius(b) - 1 then
				attached[a], changed = true, true
				break
			end
		end
	end
	return changed
end
while join() do end
assert(#crowns == 20)
for _, leaf in crowns do
	assert(attached[leaf], "detached alder at " .. tostring(crossing:PointToObjectSpace(leaf.CFrame.Position)))
end
print("PASS  twenty solid bank crowns, each rooted with more than one stud of contact")

do
	-- A visible trail should run uninterrupted from the worn road, past the
	-- front of the seat and onto the boardwalk. Test both edges of a boot.
	local tracks, arcs = {}, {}
	for _, p in all do
		if p.Name == "FerryTrack" then table.insert(tracks, p) end
		if p.Name == "TideLine" then table.insert(arcs, p) end
	end
	assert(#tracks == 2 and #arcs == 4)
	local road = world.SaltmarshCauseway
	local boards = road.SaltmarshLanding.LandingBoards
	local function onTop(p, point)
		local q = p.CFrame:PointToObjectSpace(point)
		return math.abs(q.X) <= p.Size.X/2 and math.abs(q.Z) <= p.Size.Z/2
	end
	for i=0,60 do
		local a, b = v(7.5,0,-43.3), v(12.6,0,-41.25)
		if i > 30 then a, b = b, v(20,0,-34.65) end
		local middle = a:Lerp(b, (if i > 30 then i-30 else i) / 30)
		for _, side in {-0.64,0,0.64} do
			local point = crossing:PointToWorldSpace(middle + (b-a).Unit:Cross(v(0,1,0))*side)
			local visible = onTop(boards, point)
			for _, track in tracks do
				local level = track.CFrame.Y + track.Size.Y/2 - crossing.Y
				assert(level > 0.01 and level < 0.06 and not track.CanQuery and not track.CanCollide)
				if onTop(track, point) then visible = true end
			end
			assert(visible, "gap in the worn path at " .. tostring(middle))
			if i == 60 then assert(onTop(boards,point), "track ends short of the boards") end
		end
	end
	-- Sample along the crown of each bar. The edge must meet water on one
	-- side and run into solid ground on the other, without a floating lip.
	local function wet(at)
		for _, p in road:GetChildren() do
			if p.Name ~= "Shallows" then continue end
			local q = p.CFrame:PointToObjectSpace(at)
			if p.Shape == r.Enum.PartType.Block then
				if math.abs(q.Y) <= p.Size.Y/2 and math.abs(q.Z) <= p.Size.Z/2 then return true end
			elseif q.Y*q.Y + q.Z*q.Z < (p.Size.Y/2)^2 then return true end
		end
		return false
	end
	for _, bar in arcs do
		local size = bar.Size
		assert(bar.Shape == r.Enum.PartType.Cylinder and size.Y == size.Z and bar.CFrame.XVector.Y > 0.99)
		local shore, dry, buried = 0, 0, 0
		for i = -100,100 do
			local point = bar.CFrame:PointToWorldSpace(v(size.X/2, 0, i*size.Z/200))
			local y = point.Y - crossing.Y
			assert(y < 0.225 and y < size.X, "high ledge over the path")
			if y < 0 then buried += 1
			elseif wet(point) then
				assert(y > 0.105, "edge cuts through the middle of the bar")
				shore += 1
			else dry += 1 end
		end
		assert(shore > 9 and dry > 9 and buried > 9, "shoreline missing one side")
	end
	print("PASS  183 footpath samples from the cart track to the boardwalk, four pitched bars at the waterline")

end

-- Each walking-height approach must see a varied canopy over the horizon
-- while the central 50 studs remain an uninterrupted view down the road.
for i, view in {
	{ v(2, 5.15, -55), v(21, 7.25, -20) },
	{ v(36, 5.3, 8), v(21, 2.85, -20) },
} do
	local camera = crossing * r.CFrame.lookAt(view[1], view[2])
	local pin = camera:PointToObjectSpace(world.SaltmarshCauseway.FerrymansChair.SunPin.CFrame.Position)
	local low, high, visible = 1, 0, 0
	for _, crown in crowns do
		local p = camera:PointToObjectSpace(crown.CFrame.Position)
		if p.Z < -45 and math.abs(p.X / p.Z) < 0.75 then
			if i == 1 then
				-- The oar silhouette needs a gap in the line of tree crowns
				-- behind it, even when no foreground object blocks the reader.
				local margin = math.max(crown.Size.X, crown.Size.Z) / 2 + 3
				assert(math.abs(p.X - p.Z * pin.X / pin.Z) > margin, "crown directly behind the sun pin")
			end
			local elevation = p.Y / -p.Z
			if elevation > 0.045 and elevation < 0.32 then
				low, high, visible = math.min(low, elevation), math.max(high, elevation), visible + 1
			end
		end
	end
	assert(visible >= 4 and high - low > 0.04, "lost the broken skyline")
end

-- The public Emberfall graph also carries diagonal, return and woodland
-- routes past the banks. Clip every leg against each slab in local space,
-- including an eight-stud allowance on either side for marching ranks.
local saltmarsh = assert(table.remove(villages, 2))
for i, p in { {28, 12}, {4, 41}, {39, 14}, {29, 36}, {16, 22}, {45, 35}, {11, 11}, {45, 26} } do
	if i == 8 then table.insert(villages, saltmarsh) end
	table.insert(villages, { id = "other-" .. i, x = p[1], y = p[2] })
end
local function clear(a, b, rock)
	local first = rock.CFrame:PointToObjectSpace(v(a.x, 0, a.z))
	local delta = rock.CFrame:PointToObjectSpace(v(b.x, 0, b.z)) - first
	local enter, leave = 0, 1
	for _, axis in { "X", "Z" } do
		local extent = rock.Size[axis] / 2 + 8
		if math.abs(delta[axis]) < 0.00001 then
			if math.abs(first[axis]) > extent then return true end
		else
			local t, margin = -first[axis] / delta[axis], extent / math.abs(delta[axis])
			enter, leave = math.max(enter, t - margin), math.min(leave, t + margin)
			if enter > leave then return true end
		end
	end
	return false
end
local routes = 0
for _, from in villages do
	for _, to in villages do
		if from == to then continue end
		for _, kind in { "road", "woods" } do
			local track = assert(path.build(villages, { fromVillageId = from.id, targetVillageId = to.id, route = kind }, config))
			for i = 2, #track.points do
				for _, rock in rocks do
					assert(clear(track.points[i - 1], track.points[i], rock), "covered a march from " .. from.id .. " to " .. to.id)
				end
			end
			routes += 1
		end
	end
end
assert(routes == 180)
print("PASS  both walking sightlines, 180 directional route checks with rank clearance")

-- Rhys's belongings travel with the punt. Test against the real landing
-- built above, including both gunwales and the entire steering sweep.
local road = world.SaltmarshCauseway
local landing, kit = road.SaltmarshLanding, assert(road:FindFirstChild("PuntFittings"))
local floor, sweep = landing.PuntFloor, landing.SteeringSweep
local boat = floor.CFrame * r.CFrame.new(0, -0.17, 0)
assert(kit:IsA("Model") and kit.Parent == landing.Parent)
assert(#kit:GetDescendants() == kit:GetAttribute("VisualPartCount") and #kit:GetChildren() == 16)
assert(kit:GetAttribute("VisualPartBudget") == 16 and #landing:GetDescendants() == 18)
local function contains(part, point)
	local a = part.CFrame:PointToObjectSpace(point) / (part.Size / 2)
	if math.abs(a.X) > 1.005 then return false end
	if part.Shape == r.Enum.PartType.Cylinder then return a.Y^2 + a.Z^2 <= 1.01 end
	return math.max(math.abs(a.Y), math.abs(a.Z)) <= 1.005
end
local function joined(first, second, x, y, z)
	local at = boat:PointToWorldSpace(v(x,y,z))
	assert(contains(first,at) and contains(second,at), first.Name .. " missed " .. second.Name)
end
local function misses(p, a, b, radius)
	local start = p.CFrame:PointToObjectSpace(a)
	local delta = p.CFrame:PointToObjectSpace(b) - start
	local enter, leave = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local half = p.Size[axis]/2 + radius
		if math.abs(delta[axis]) < 0.00001 then
			if math.abs(start[axis]) > half then return true end
		else
			local mid, range = -start[axis]/delta[axis], half/math.abs(delta[axis])
			enter, leave = math.max(enter, mid-range), math.min(leave, mid+range)
			if enter > leave then return true end
		end
	end
	return false
end
local half = sweep.CFrame.RightVector * sweep.Size.X/2
local hinge = road.FerrymansChair.SunPin
local guards = 0
for _, p in kit:GetDescendants() do
	assert(p:IsA("Part") and p.Parent == kit and p.Anchored and not p.CanQuery and not p.CanCollide and not p.CanTouch and not p.CastShadow)
	assert(misses(p,sweep.CFrame.Position-half,sweep.CFrame.Position+half,sweep.Size.Y/2), "fouled steering sweep")
	for _, eye in { v(4222,4.25,8159.16), v(4184,4,8091.5) } do
		assert(misses(p,eye,hinge.CFrame.Position,0.3), "covered the oar")
	end
	for _, x in {-1,1} do for _, y in {-1,1} do for _, z in {-1,1} do
		local point = p.CFrame:PointToWorldSpace(p.Size*v(x,y,z)/2)
		local q, bank = boat:PointToObjectSpace(point), crossing:PointToObjectSpace(point)
		assert(math.abs(q.X)<8 and math.abs(q.Z)<3.45 and q.Y>0.25 and q.Y<2.8, "fitting outside the punt")
		assert(bank.X>16 and bank.X<40 and bank.Z> -36 and bank.Z< -3 and excludes(point.X,point.Z), "outside the berth")
	end end end
	if p.Name == "LanternGuard" then
		guards += 1
		local x = boat:PointToObjectSpace(p.CFrame.Position).X
		joined(p,kit.LanternFoot,x,1.4,-0.52)
		joined(p,kit.LanternHood,x,2.37,-0.52)
	end
end

local function side(name, axis, sign)
	for _, item in landing:GetChildren() do
		if item.Name == name and boat:PointToObjectSpace(item.CFrame.Position)[axis] * sign > 0 then return item end
	end
	error("missing support " .. name)
end
local tied = false
for _, line in landing:GetChildren() do
	if line.Name == "Hawser" and contains(line,kit.HempEye.CFrame.Position) then tied = true end
end
assert(tied and kit.HempEye.Size.Y > landing.TiePin.Size.Y)
joined(kit.HempEye,landing.TiePin,-5.25,1.78,-2.93)
joined(kit.CleatHorn,landing.TiePin,-5.25,2.045,-2.93)
assert(math.abs(kit.CleatHorn.CFrame.XVector:Dot(kit.HempEye.CFrame.XVector))<0.01)
local hull = side("Hull","Z",1)
joined(kit.BrassRail,hull,0,1.29,3.09)
joined(kit.CarvedSun,hull,-0.6,0.77,3.09)
joined(kit.SunInlay,kit.CarvedSun,-0.6,0.77,3.16)
assert(kit.SunInlay.Color == hinge.Color and kit.SunInlay.Material == hinge.Material)
joined(kit.FoldedCloak,side("Thwart","X",1),3.55,1.25,1)
joined(kit.CloakTurn,kit.FoldedCloak,3.55,1.455,2.45)
joined(kit.CloakTurn,side("Gunwale","Z",1),3.55,1.54,2.93)
joined(kit.CloakTail,kit.CloakTurn,3.55,1.62,3.2)
joined(kit.CloakPleat,kit.CloakTail,3.04,1.08,3.29)
joined(kit.WornHem,kit.CloakTail,3.69,0.66,3.29)
joined(kit.LanternFoot,side("Thwart","X",-1),-3.55,1.25,-0.52)
joined(kit.HornPane,kit.LanternFoot,-3.55,1.407,-0.52)
joined(kit.HornPane,kit.LanternHood,-3.55,2.362,-0.52)
joined(kit.LanternVent,kit.LanternHood,-3.55,2.53,-0.52)
assert(guards == 2)

local partial = r.Instance.new("Folder")
local empty = r.Instance.new("Folder")
empty.Name, empty.Parent = "SaltmarshCauseway", partial
local berth = landing:Clone()
berth.TiePin:Destroy()
berth.Parent = empty
assert(modules.SaltmarshBanks.build(crossing,partial) and not empty:FindFirstChild("PuntFittings"), "partial landing got fittings")
print("PASS  16 punt fittings, tied cleat, inlaid sun, draped cloak, guarded lantern and clear sweep")
