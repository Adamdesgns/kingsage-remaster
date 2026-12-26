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
