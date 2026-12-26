--!strict
-- Exercise the actual Lune parts and shared clock, with simulated camera,
-- frame signal, streaming and BulkMoveTo. No live world or player access.
local r, fs, luau = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau")
local v, cf = r.Vector3.new, r.CFrame.new
local wild = r.Instance.new("Folder")
local road = r.Instance.new("Folder")
road.Name, road.Parent = "SaltmarshCauseway", wild
local bridge = r.Instance.new("Part")
bridge.Name, bridge.CFrame = "StoneCrossing", cf(4186.05,-1.05,8151.49) * r.CFrame.Angles(0,0.00926,0)
local clock, enabled, stepped, warned = 0, true, 0, 0
local camera = { CFrame = bridge.CFrame }
local moving = {}
local world = {
	CurrentCamera = camera,
	GetServerTimeNow = function() return clock end,
	FindFirstChild = function(_, n) assert(n == "Wilderness") return wild end,
	BulkMoveTo = function(_, parts, poses, mode)
		assert(#parts == 24 and #poses == 24 and mode == r.Enum.BulkMoveMode.FireCFrameChanged)
		for i, part in parts do part.CFrame = poses[i] end
		moving = parts
		stepped += 1
	end,
}
local tick
local run = { Heartbeat = { Connect = function(_, f)
	tick = f
	return { Disconnect = function() tick = nil end }
end } }
local flight = luau.load(fs.readFile("roblox/src/client/MarshGulls.luau"), {
	environment = { CFrame = r.CFrame, Color3 = r.Color3, Vector3 = r.Vector3, Instance = r.Instance, Enum = r.Enum,
		warn = function(msg) print(msg) warned += 1 end }
})()
local function flock() return wild:FindFirstChild("SaltmarshGulls") end
local function on() return enabled end
local stop = flight.start(run, world, on)
tick(5)
assert(not flock())
bridge.Parent = road
tick(0.5)
local first = flock()
assert(first and #first:GetChildren() == 24)
local function birds()
	local birds = {}
	for _, part in flock():GetChildren() do
		assert(part.Anchored and not part.CanQuery and not part.CanCollide and not part.CanTouch and not part.CastShadow)
		if part.Name == "Breast" then table.insert(birds,part) end
	end
	assert(#birds == 3)
	return birds
end

-- Measure the animated parts, including the banking and lagging wingtips.
-- A Ball occupies only its shortest diameter, even with a long Size.Z.
local function seams(i, breast)
	local n = (i - 1) * 8
	assert(moving[n + 1] == breast)
	local head, bill, tail = moving[n + 2], moving[n + 3], moving[n + 4]
	assert(head.Name == "Head" and bill.Name == "Bill" and tail.Name == "Tail")
	assert(head.Shape == r.Enum.PartType.Ball)
	local radius = math.min(head.Size.X, head.Size.Y, head.Size.Z) / 2
	local size = breast.Size
	local neck = breast.CFrame:PointToObjectSpace(head.CFrame.Position)
	local gap = neck.Magnitude - math.min(size.X, size.Y, size.Z) / 2 - radius
	if breast.Shape == r.Enum.PartType.Cylinder then
		local pastEnd = math.max(0, math.abs(neck.X) - size.X / 2)
		local pastSide = math.max(0, math.sqrt(neck.Y^2 + neck.Z^2) - size.Y / 2)
		gap = math.sqrt(pastEnd^2 + pastSide^2) - radius
	end
	assert(gap < -0.02, ("gull head gap %.4f studs"):format(gap))
	assert(breast.Shape == r.Enum.PartType.Cylinder and size.Y == size.Z)
	-- The cylinder's +X is the bird's forward axis. Undo its fixed
	-- quarter-turn to recover the original flight frame for all checks.
	local root = breast.CFrame * r.CFrame.Angles(0, -math.pi / 2, 0)
	local function seated(point, name)
		local p = root:PointToObjectSpace(point)
		assert(math.abs(p.Z) < size.X / 2 - 0.02 and math.sqrt(p.X^2 + p.Y^2) < size.Y / 2 - 0.02, name)
	end
	local base = bill.CFrame:PointToWorldSpace(v(0, 0, bill.Size.Z / 2))
	assert((base - head.CFrame.Position).Magnitude < radius - 0.015, "bill misses head")
	seated(tail.CFrame:PointToWorldSpace(v(0, 0, -tail.Size.Z / 2)), "tail misses breast")
	local front = root:PointToObjectSpace(bill.CFrame:PointToWorldSpace(v(0, 0, -bill.Size.Z / 2)))
	local back = root:PointToObjectSpace(tail.CFrame:PointToWorldSpace(v(0, 0, tail.Size.Z / 2)))
	assert(front.Z < -1.18 and back.Z > 1.21 and neck.X > size.X / 2, "lost gull profile")
	for side = -1, 1, 2 do
		local j = if side < 0 then n + 5 else n + 7
		local wing, tip = moving[j], moving[j + 1]
		assert(wing.Name == "Wing" and tip.Name == "Tip")
		local arm = wing.CFrame.XVector * (side * wing.Size.X / 2)
		seated(wing.CFrame.Position - arm, "wing misses breast")
		local elbow = tip.CFrame.Position - tip.CFrame.XVector * (side * tip.Size.X / 2)
		assert((wing.CFrame.Position + arm - elbow).Magnitude < 0.003, "detached wingtip")
	end
	return root
end
local list = birds()
local starts, previous = {}, {}
for i, part in list do starts[i], previous[i] = part.CFrame, part.CFrame end
for step = 1, 384 do
	clock = step / 24
	tick(1/24)
	assert(stepped == step)
	for i, bird in list do
		local root = seams(i, bird)
		local pos = bridge.CFrame:PointToObjectSpace(bird.CFrame.Position)
		assert(pos.Y > 8.9 and pos.Y < 25.1 and pos.X > 20 and pos.X < 86 and pos.Z < 22.1)
		local velocity = bird.CFrame.Position - previous[i].Position
		assert(velocity.Magnitude < 0.64 and velocity.Unit:Dot(root.LookVector) > 0.998)
		local axis = v(53 - pos.X, 0, -10 - pos.Z)
		assert(bridge.CFrame:VectorToWorldSpace(axis).Unit:Dot(bird.CFrame.UpVector) > 0.12, "bank faces outward")
		for j = 1, i - 1 do assert((list[j].CFrame.Position - bird.CFrame.Position).Magnitude > 8) end
		previous[i] = bird.CFrame
	end
end
for i,bird in list do assert((bird.CFrame.Position-starts[i].Position).Magnitude<0.002) end
print("PASS  three continuous banked flight paths, 24 inert parts, 384 single-batch frames")
print("PASS  1152 gull poses with connected head, bill, tail, wing roots and feather tips")
camera.CFrame = bridge.CFrame * cf(200,0,0)
tick(0.1)
assert(flock()==first)
camera.CFrame = bridge.CFrame * cf(221,0,0)
tick(0.1)
assert(not flock())
camera.CFrame = bridge.CFrame * cf(200,0,0)
tick(1)
assert(not flock())
camera.CFrame = bridge.CFrame
clock = 16 * 10000
tick(1)
assert(flock() ~= first)
for i,bird in birds() do assert((bird.CFrame.Position-starts[i].Position).Magnitude<0.002) end
enabled = false
tick(0.2)
assert(not flock())
enabled = true
tick(0.5)
assert(flock())
road.Parent = nil
tick(0.1)
assert(not flock())
road.Parent = wild
tick(1)
assert(flock())
stop()
stop()
assert(not tick and not flock() and warned == 0)
print("PASS  streamed bridge, distance hysteresis, clock skip, interruption and double teardown")
