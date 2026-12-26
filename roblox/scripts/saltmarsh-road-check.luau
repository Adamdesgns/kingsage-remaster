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

-- Retain the conservative ellipse for the punt. A box around a round
-- pool can also include dry land, so require the rendered surface too.
local landing = assert(folder:FindFirstChild("SaltmarshLanding", true), "Missing the ferry landing")
local function covers(pool: Part, q: Vector3): boolean
	if pool.Shape == r.Enum.PartType.Block then
		return math.abs(q.Y) <= pool.Size.Y / 2 and math.abs(q.Z) <= pool.Size.Z / 2
	end
	assert(pool.Shape == r.Enum.PartType.Cylinder)
	local radius = math.min(pool.Size.Y, pool.Size.Z) / 2
	return q.Y^2 + q.Z^2 <= radius^2
end
local function surface(point: Vector3, inset: boolean?): number?
	local top: number? = nil
	for _, pool in pools do
		local q = pool.CFrame:PointToObjectSpace(point)
		if covers(pool, q) and (not inset or (2 * q.Y / pool.Size.Y)^2 + (2 * q.Z / pool.Size.Z)^2 <= 1) then
			top = math.max(top or -math.huge, pool.CFrame.Y + pool.Size.X / 2)
		end
	end
	return top
end
local ropes, rails = {}, {}
local boards, punt = landing.LandingBoards, landing.PuntFloor
local count = 0
for _, item in landing:GetDescendants() do
	assert(item:IsA("Part") and item.Parent == landing and not item.CanQuery, "Expected only decorative parts")
	count += 1
	for sx = -1, 1, 2 do
		for sy = -1, 1, 2 do
			for sz = -1, 1, 2 do
				local p = item.CFrame:PointToWorldSpace(item.Size * r.Vector3.new(sx, sy, sz) / 2)
				local bank = crossing.CFrame:PointToObjectSpace(p)
				assert(bank.X > 16 and bank.X < 40 and bank.Z > -36 and bank.Z < -3, "Ferry left its berth")
				assert(preventsTree(p.X, p.Z), "Tree on ferry")
				local level = surface(p)
				assert(level == surface(p, true), "Ferry beyond the protected water footprint")
				if item == boards then
					assert((level ~= nil) == (sz > 0), "Boardwalk must reach both land and water")
					if sy < 0 then assert(math.abs(bank.Y) < 0.01, "Floating boardwalk") end
				else
					assert(level, "Boat or mooring stranded on dry land")
					if item == punt then
						assert((p.Y - level) * sy > 0.02, "The punt floor should break the surface")
					end
				end
			end
		end
	end
	if item.Name == "Hawser" then
		local half = item.CFrame.RightVector * (item.Size.X / 2)
		table.insert(ropes, {item.CFrame.Position - half, item.CFrame.Position + half})
	elseif item.Name == "Gunwale" then
		table.insert(rails, item)
	end
end
assert(count == landing:GetAttribute("VisualPartCount") and count <= landing:GetAttribute("VisualPartBudget") and count <= 18)
assert(#ropes == 2 and #rails == 2 and landing.FloodMark.CFrame.Y > landing.HempTurns.CFrame.Y)
local tie, pin = landing.HempTurns.CFrame.Position, landing.TiePin.CFrame.Position
local near, far = ropes[1], ropes[2]
if (near[1] - tie).Magnitude > (far[1] - tie).Magnitude then near, far = far, near end
assert((near[1] - tie).Magnitude < 0.04 and (far[2] - pin).Magnitude < 0.04, "Loose end on the mooring line")
assert((near[2] - far[1]).Magnitude < 0.06 and near[2].Y < (tie.Y + pin.Y) / 2 - 0.2, "Broken or taut line")

-- Intersect the actual axis of the steering sweep with each gunwale.
-- A sweep at the right height can still miss a rail if yaw drifts.
local sweep = landing.SteeringSweep
for _, rail in rails do
	local center = rail.CFrame:PointToObjectSpace(sweep.CFrame.Position)
	local axis = rail.CFrame:VectorToObjectSpace(sweep.CFrame.RightVector)
	local at = -center.Z / axis.Z
	local contact = center + axis * at
	assert(math.abs(at) < sweep.Size.X / 2 and math.abs(contact.X) < rail.Size.X / 2, "Sweep misses a rail")
	assert(math.abs(contact.Y - (rail.Size.Y + sweep.Size.Y) / 2) < 0.01, "Sweep must rest on both rails")
end
print(string.format("PASS  Saltmarsh landing, punt draught, mooring line and steering sweep (%d parts)", count))

-- The channel must actually connect both pools. Hide all four square
-- corners inside lower round ends, including beyond the bridge camera.
local channel, ends = nil, {}
for _, pool in pools do
	assert(pool.CFrame.XVector.Y > 0.999 and not pool.CanQuery)
	if pool.Shape == r.Enum.PartType.Block then
		assert(not channel)
		channel = pool
	else
		assert(pool.Shape == r.Enum.PartType.Cylinder and pool.Size.Y == pool.Size.Z)
		table.insert(ends, pool)
	end
end
assert(channel and #ends == 2)
for _, side in {-1,1} do
	local capped = false
	for _, pool in ends do
		local function wet(z)
			local corner = channel.CFrame:PointToWorldSpace(r.Vector3.new(0, side * channel.Size.Y/2, z))
			return covers(pool, pool.CFrame:PointToObjectSpace(corner))
		end
		if wet(-channel.Size.Z/2) and wet(channel.Size.Z/2) then
			assert(pool.CFrame.Y + pool.Size.X/2 < channel.CFrame.Y + channel.Size.X/2 - 0.01)
			capped = true
		end
	end
	assert(capped, "exposed square cut at end of marsh")
end
for i = -116,116 do
	assert(surface(channel.CFrame:PointToWorldSpace(r.Vector3.new(0,i,0))), "gap across water")
end
local tufts = 0
for _, item in folder:GetDescendants() do
	if item.Name ~= "SedgeBank" then continue end
	local wet, dry = false, false
	for _, x in {-1,1} do
		for _, z in {-1,1} do
			local corner = item.CFrame:PointToWorldSpace(item.Size * r.Vector3.new(x,0,z) / 2)
			assert(preventsTree(corner.X, corner.Z))
			if surface(corner) then wet = true else dry = true end
		end
	end
	assert(wet and dry, "sedge missed the shoreline at " .. tostring(crossing.CFrame:PointToObjectSpace(item.CFrame.Position)))
	tufts += 1
end
assert(tufts == 4)
print("PASS  two round ends, 233 wet channel samples and four tufts astride the shoreline")

-- Each tapered blade must grow from a sloping hummock. Check the
-- actual broad end of the wedge, not just the middle of its box.
local reeds, fans = 0, {}
for _, part in folder:GetDescendants() do
	if part.Name ~= "Reeds" then continue end
	assert(part.Shape == r.Enum.PartType.Wedge and part.CFrame.ZVector.Y < -0.76, "blunt or inverted rush")
	local foot = part.CFrame:PointToWorldSpace(r.Vector3.new(0,0,part.Size.Z/2))
	local tip = part.CFrame:PointToWorldSpace(r.Vector3.new(0,-part.Size.Y/2,-part.Size.Z/2))
	local base
	for _, bank in crossing.Parent:GetChildren() do
		if bank.Name ~= "SedgeBank" then continue end
		local p = bank.CFrame:PointToObjectSpace(foot)
		if math.abs(p.X) < bank.Size.X/2 and math.abs(p.Z) < bank.Size.Z/2 then
			assert(bank.Shape == r.Enum.PartType.Wedge)
			assert(p.Y <= p.Z * bank.Size.Y / bank.Size.Z and p.Y > -bank.Size.Y/2, "rush clear of turf")
			base = bank
		end
	end
	assert(base and tip.Y - foot.Y > 1.5)
	if fans[base] then assert((tip - fans[base]).Magnitude > 1.4, "two blades read as one") end
	fans[base] = tip
	reeds += 1
end
assert(reeds == 8)
for _, bank in crossing.Parent:GetChildren() do
	if bank.Name == "SedgeBank" then assert(fans[bank], "empty sedge bank") end
end
print("PASS  eight tapered rushes with buried roots and distinct tips on four banks")
