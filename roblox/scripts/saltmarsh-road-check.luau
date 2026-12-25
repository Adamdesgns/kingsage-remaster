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
local chair = assert(folder:FindFirstChild("FerrymansChair", true), "Missing the ferryman's chair")
local tread, parts, water = {}, 0, 0
for _, piece in folder:GetDescendants() do
	if not piece:IsA("BasePart") then continue end
	if piece.Parent ~= chair then parts += 1 end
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

-- The marker stands on dry ground on the near bank. Check all eight corners
-- of every piece, including the sloping oar. Test against a bounding box
-- enclosing each of the three shallow pools.
local prompt = assert(chair.OarBlade:FindFirstChild("ReadOar"))
assert(prompt:IsA("ProximityPrompt") and prompt.ActionText == "Read the carving" and prompt.ObjectText == "The empty chair")
assert(prompt.KeyboardKeyCode == r.Enum.KeyCode.E and prompt.GamepadKeyCode == r.Enum.KeyCode.ButtonX)
assert(prompt.ClickablePrompt and prompt.HoldDuration == 0 and not prompt.RequiresLineOfSight)
local anchor = crossing.CFrame:PointToObjectSpace(chair.OarBlade.CFrame.Position)
local reader = r.Vector3.new(0, 3, anchor.Z)
assert((anchor - reader).Magnitude < prompt.MaxActivationDistance - 1, "Must be reachable on the centreline")
assert(chair.SunPin.Material == r.Enum.Material.Metal and chair:FindFirstChild("OarShaft"))
local chairParts, feet, cuts, oarBottom = 0, 0, 0, math.huge
local pools = {}
for _, item in folder:GetDescendants() do
	if item.Name == "Shallows" then table.insert(pools, item) end
end
for _, piece in chair:GetDescendants() do
	if piece == prompt then continue end
	assert(piece:IsA("Part") and piece.Parent == chair and not piece.CanQuery)
	chairParts += 1
	if piece.Name == "Notch" then cuts += 1 end
	if piece.Name == "OakLeg" then
		feet += 1
		assert(math.abs(piece.CFrame.Y - piece.Size.Y / 2 - crossing.CFrame.Y) < 0.01, "Floating chair")
	end
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			for sz = -1, 1, 2 do
				local p = piece.CFrame:PointToWorldSpace(piece.Size * r.Vector3.new(sx, sy, sz) / 2)
				local bank = crossing.CFrame:PointToObjectSpace(p)
				assert(bank.X > 8.5 and bank.X < 17 and bank.Z > -45 and bank.Z < -36, "Chair outside dry verge")
				assert(bank.Y > -0.01 and preventsTree(p.X, p.Z), "Buried detail or tree conflict")
				if piece.Name == "OarGrip" then oarBottom = math.min(oarBottom, bank.Y) end
				for _, pool in pools do
					local localPoint = pool.CFrame:PointToObjectSpace(p)
					assert(math.abs(localPoint.Y) > pool.Size.Y / 2 or math.abs(localPoint.Z) > pool.Size.Z / 2, "Chair in marsh")
				end
			end
		end
	end
end
assert(feet == 4 and cuts == 2 and math.abs(oarBottom) < 0.01)
assert(chairParts == chair:GetAttribute("VisualPartCount"))
assert(chairParts <= chair:GetAttribute("VisualPartBudget") and chairParts <= 20)
print(string.format("PASS  Ferryman's chair on dry verge, one readable oar, %d parts", chairParts))
