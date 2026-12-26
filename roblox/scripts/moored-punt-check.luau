--!strict
-- Real public landing and motion, simulated heartbeat and camera.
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
assert(road.build(villages, folder))
local bank = folder.SaltmarshCauseway
local landing = bank.SaltmarshLanding
local function original(model)
	local map = {}
	for _, p in model:GetChildren() do map[p] = p.CFrame end
	return map
end
local function equal(map)
	for p, rest in map do
		assert((p.CFrame.Position - rest.Position).Magnitude < 0.001 and (p.CFrame.UpVector - rest.UpVector).Magnitude < 0.0001, p.Name)
	end
end
local saved, floor, ropes = original(landing), landing.PuntFloor, {}
for p in saved do if p.Name == "Hawser" then table.insert(ropes, p) end end
local tie, pin = landing.HempTurns, landing.TiePin
local function point(p, s) return p.CFrame.Position + p.CFrame.RightVector * (p.Size.X - 0.04) * s / 2 end
local a, b = ropes[1], ropes[2]
if (point(b,-1) - tie.CFrame.Position).Magnitude < 0.05 then a,b = b,a end
local tick, batches, enabled, time, warnings = nil, 0, true, 0, 0
local camera = { CFrame = saved[floor] }
local world = {
	FindFirstChild = function(_, n) assert(n == "Wilderness") return folder end,
	GetServerTimeNow = function() return time end,
	CurrentCamera = camera,
	BulkMoveTo = function(_, parts, frames, mode)
		assert(#parts == #frames and #parts >= 14 and #parts <= 30 and mode == r.Enum.BulkMoveMode.FireCFrameChanged)
		for i, p in parts do
			assert(p ~= landing.LandingBoards and p ~= tie and not p.CanCollide and p.Anchored)
			p.CFrame = frames[i]
		end
		batches += 1
	end,
}
local run = { Heartbeat = { Connect = function(_, f)
	tick = f
	return { Disconnect = function() tick = nil end }
end } }
env.warn = function(msg) warnings += 1; print(msg) end
local module = luau.load(fs.readFile("roblox/src/client/MooredPunt.luau"), {environment=env})()
local stop = module.start(run, world, function() return enabled end)
local pivot = bank.StoneCrossing.CFrame
local water
for _, part in bank:GetChildren() do
	if part.Name == "Shallows" and part.Shape == r.Enum.PartType.Block then water = part end
end
assert(water and water.CFrame.XVector.Y > 0.999)
local function checkDraught()
	local half, at = floor.Size / 2, floor.CFrame
	for _, x in {-half.X, half.X} do
		for _, z in {-half.Z, half.Z} do
			local keel = water.CFrame:PointToObjectSpace(at:PointToWorldSpace(r.Vector3.new(x, -half.Y, z)))
			local deck = water.CFrame:PointToObjectSpace(at:PointToWorldSpace(r.Vector3.new(x, half.Y, z)))
			assert(math.abs(keel.Y) < water.Size.Y/2 and math.abs(keel.Z) < water.Size.Z/2, "outside channel")
			assert(keel.X < water.Size.X/2 - 0.004, "punt lifted clear of the water")
			assert(deck.X > water.Size.X/2 + 0.004, "deck awash")
		end
	end
end
local peak, roll, prior = 0, 0, nil
for k = 0, 720 do
	time = 1_800_000_000 + k/20
	tick(if k == 0 then 0.5 else 0.05)
	assert(batches == k+1, "missing frame " .. k)
	assert((point(a,-1) - tie.CFrame.Position).Magnitude < 0.004)
	assert((point(b,1) - pin.CFrame.Position).Magnitude < 0.004)
	assert((point(a,1) - point(b,-1)).Magnitude < 0.004, "mooring parted")
	assert(point(a,1).Y < (tie.CFrame.Y + pin.CFrame.Y) / 2 - 0.05)
	local floorCF = floor.CFrame
	checkDraught()
	peak = math.max(peak, floorCF.Y - saved[floor].Y)
	roll = math.max(roll, math.abs(floorCF.LookVector.Y))
	if prior then assert((prior - pin.CFrame.Position).Magnitude < 0.03) end
	prior = pin.CFrame.Position
	for p, rest in saved do
		if p == a or p == b or p == landing.LandingBoards or p == tie or p.Name == "FloodMark" or p.Name == "MooringPost" then continue end
		assert((floorCF:PointToObjectSpace(p.CFrame.Position) - saved[floor]:PointToObjectSpace(rest.Position)).Magnitude < 0.008, "part drift " .. p.Name)
		if p.Name == "Gunwale" then
			for side = -1, 1, 2 do
				local q = landing.LandingBoards.CFrame:PointToObjectSpace(p.CFrame:PointToWorldSpace(r.Vector3.new(side*p.Size.X/2, 0, -p.Size.Z/2)))
				assert(q.Z > landing.LandingBoards.Size.Z/2, "rail struck the pier")
			end
		end
	end
	assert(math.abs(pivot:PointToObjectSpace(floorCF.Position).Y - 0.10) < floor.Size.Y/2, "punt left the water")
end
assert(peak > 0.03 and roll > 0.025 and warnings == 0)
print("PASS  721 timestamped poses, tautness and sag, rigid hull, waterline and pier clearance")
-- The same sheet can return between heartbeats. The rig never sees
-- an empty berth, but the new height still applies on its next frame.
do
	local surface, before = water.CFrame, batches
	water.Parent = nil
	water.CFrame = surface * r.CFrame.new(-0.015, 0, 0)
	water.Parent = bank
	for k = 1, 90 do
		time += 0.4
		tick(0.4)
		assert(batches == before + k)
		checkDraught()
	end
	water.CFrame = surface
	tick(0.05)
	assert(batches == before + 91)
	checkDraught()
end
print("PASS  same sheet returns between ticks, 90 lowered poses and restored surface")
-- Losing only the water sheet should park the boat. If the surface
-- streams back a little lower, the next rig must read its new height.
local surface, before = water.CFrame, batches
water.Parent = nil
tick(0.1)
equal(saved)
tick(0.6)
assert(batches == before, "rocked on a dry bank")
water.CFrame = surface * r.CFrame.new(-0.015, 0, 0)
water.Parent = bank
for k = 0, 90 do
	time += 0.4
	tick(if k == 0 then 0.51 else 0.4)
	assert(batches == before + k + 1)
	checkDraught()
end
water.Parent = nil
tick(0.1)
equal(saved)
water.CFrame, water.Parent = surface, bank
tick(0.51)
assert(batches == before + 92)
checkDraught()
print("PASS  four corners across 721 poses, water loss and 91 poses at a changed waterline")
local trim = r.Instance.new("Model")
trim.Name = "PuntFittings"
trim:SetAttribute("VisualPartCount",1)
trim.Parent = bank
tick(0.06)
equal(saved)
local lamp = pin:Clone()
lamp.Name, lamp.Parent = "StormLamp", trim
local rest = original(trim)
for k = 1, 10 do
	time += 1.3
	tick(0.51)
	assert((lamp.CFrame.Position - pin.CFrame.Position).Magnitude < 0.004)
	assert((lamp.CFrame.Position - rest[lamp].Position).Magnitude > 0.001)
	enabled = false
	tick(0.11)
	equal(saved)
	equal(rest)
	enabled = true
end
tick(0.5)
pin.Parent = nil
tick(0.1)
pin.Parent = landing
tick(0.6)
camera.CFrame = saved[floor] * r.CFrame.new(135,0,0)
tick(0.1)
equal(saved)
equal(rest)
local prev = batches
camera.CFrame = saved[floor]
lamp.CanCollide = true
tick(0.6)
assert(batches == prev)
lamp.CanCollide = false
tick(0.6)
assert(batches == prev + 1)
landing.Parent = nil
tick(0.1)
equal(saved)
equal(rest)
landing.Parent = bank
tick(0.51)
stop()
stop()
equal(saved)
equal(rest)
assert(not tick and warnings == 0)
print("PASS  staggered trim, ten interruptions, stream loss, interactive part rejected and teardown")
