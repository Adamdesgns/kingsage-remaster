--!strict
-- Exercise the public Emberfall landmark with the real shared path, Roblox
-- datatypes, Part instances and WorldStyle. Studio visuals still need review.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local path = require("../src/shared/MarchPath")
local config = require("../src/shared/Config")
local modules: any = { MarchPath = path, Config = config }
local container: any = {}
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Color3 = r.Color3, Enum = r.Enum, Instance = r.Instance,
	game = { GetService = function() return container end },
	script = { Parent = container },
	require = function(key) return assert(modules[key]) end,
}
local function load(name: string)
	local file = "roblox/src/server/" .. name .. ".luau"
	return luau.load(fs.readFile(file), { debugName = file, environment = env })()
end
modules.WorldStyle = load("WorldStyle")
local road = load("SaltmarshRoad")
local folder = r.Instance.new("Folder")
local villages = {
	{ id = "village-1-capital", x = 19, y = 33 },
	{ id = "village-freehold-3", x = 18, y = 44 },
}
assert(road.build({}, folder) == nil)
villages[2].x = 20
assert(road.build(villages, folder) == nil and #folder:GetChildren() == 0)
villages[2].x = 18
table.insert(villages, { id = "intruder", x = 19, y = 37 })
assert(road.build(villages, folder) == nil and #folder:GetChildren() == 0)
table.remove(villages)
-- Other settlements on the existing gate-b-emberfall map.
for i, p in { {28, 12}, {4, 41}, {39, 14}, {29, 36}, {16, 22}, {45, 35}, {11, 11}, {45, 26} } do
	table.insert(villages, { id = "other-" .. i, x = p[1], y = p[2] })
end
local preventsTree = assert(road.build(villages, folder))
local route = assert(path.build(villages, {
	fromVillageId = villages[1].id, targetVillageId = villages[2].id, route = "road",
}, config))
local crossing = folder:FindFirstChild("StoneCrossing", true)
local tower = folder:FindFirstChild("Watchtower", true)
assert(crossing and tower and folder:FindFirstChild("Beacon", true))
local x, _, z = path.sample(route, 0.25)
assert(math.abs(crossing.CFrame.X - x) < 0.01 and math.abs(crossing.CFrame.Z - z) < 0.01)
assert(preventsTree(tower.CFrame.X, tower.CFrame.Z) and not preventsTree(0, 0))
local tread, parts, water = {}, 0, 0
for _, piece in folder:GetDescendants() do
	if not piece:IsA("BasePart") then continue end
	parts += 1
	local size = piece.Size
	assert(math.max(size.X, size.Y, size.Z) <= config.MAX_PART_STUDS and piece.Anchored)
	assert(not piece.CanTouch and (piece == tower or not piece.CanCollide))
	if piece.Name == "WornRoad" or piece == crossing then table.insert(tread, piece) end
	if piece.Name == "Shallows" then
		water += 1
		local top = piece.CFrame.Y + size.X / 2
		assert(top > -1.05 and top < crossing.CFrame.Y + crossing.Size.Y / 2)
	end
end
assert(parts < 90 and water == 3 and tower.Size.Y >= 25)
for i = 0, 2702 do
	local px, _, pz = path.sample(route, i / 2702)
	assert(preventsTree(px, pz))
	local onRoad = false
	for _, pavement in tread do
		local localPos = pavement.CFrame:PointToObjectSpace(r.Vector3.new(px, 0, pz))
		if math.abs(localPos.X) <= pavement.Size.X / 2 + 0.01 and math.abs(localPos.Z) <= pavement.Size.Z / 2 + 0.01 then
			onRoad = true
			break
		end
	end
	assert(onRoad, "Road misses marching path at " .. i)
end
print(string.format("PASS  Saltmarsh crossing, tower, water, collision and tree clearances (%d parts, 2703 path samples)", parts))
