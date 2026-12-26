--!strict
-- Run the real causeway and current on Lune parts. Camera, streaming, clock,
-- motion preference and BulkMoveTo are simulated. No live data or services.
local r, fs, luau = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau")
local v, cf = r.Vector3.new, r.CFrame.new
local modules: any = {Config = require("../src/shared/Config"), MarchPath = require("../src/shared/MarchPath")}
local container = {WaitForChild = function(self, key) return if key == "WorldShared" then self else key end}
local settings = {ReducedMotionEnabled = false}
local warned = 0
local env: any = {
	game = {GetService = function(_, key) return if key == "GuiService" then settings else container end},
	script = {Parent = container}, require = function(key) return assert(modules[key]) end,
	Vector3 = r.Vector3, Color3 = r.Color3, CFrame = r.CFrame, Instance = r.Instance, Enum = r.Enum,
	warn = function(msg) warned += 1; assert(string.find(msg, "test bulk failure", 1, true), msg) end,
}
local function load(path)
	return luau.load(fs.readFile("roblox/src/"..path..".luau"), {environment = env})()
end
modules.WorldStyle = load("server/WorldStyle")
local wild = r.Instance.new("Folder")
assert(load("server/SaltmarshRoad").build({
	{id="village-1-capital", x=19, y=33}, {id="village-freehold-3", x=18, y=44},
}, wild))
local road = wild.SaltmarshCauseway
local bridge = road.StoneCrossing
local landing = road.SaltmarshLanding
local boat = landing.PuntFloor
local pool
local exclusions = {}
local function reserve(part, x, z)
	table.insert(exclusions, {name=part.Name, frame=part.CFrame, x=x, z=z})
end
reserve(bridge, 11, 32)
reserve(boat, 8.7, 3.25)
reserve(landing.LandingBoards, 3.7, 11.5)
for _, item in road:GetChildren() do
	if item.Name == "Shallows" and item.Size.Y > 180 then pool = item end
	if item.Name == "SedgeBank" then reserve(item, item.Size.X / 2 + 0.1, item.Size.Z / 2 + 0.1) end
end
-- The sloping silt bars have a wider buried footprint than the
-- visible beach. Keep the crests outside even that larger radius.
load("server/SaltmarshBanks").build(bridge.CFrame, wild)
local silt = {}
for _, item in wild.SaltmarshBanks:GetChildren() do
	if item.Name == "TideLine" then table.insert(silt, item) end
end
assert(#silt == 4)
local created, calls, clock, enabled = 0, 0, 0, true
env.Instance = {new = function(kind) created += 1; return r.Instance.new(kind) end}
local current = load("client/SaltmarshCurrent")
local eye = bridge.CFrame * r.CFrame.lookAt(v(36,5.3,8), v(20.5,2.85,-20))
local camera = {CFrame = eye}
local world = {
	CurrentCamera = camera,
	FindFirstChild = function(_, name) assert(name == "Wilderness"); return wild end,
	GetServerTimeNow = function() return clock end,
	BulkMoveTo = function(_, parts, poses, mode)
		assert(#parts == 20 and #poses == 20 and mode == r.Enum.BulkMoveMode.FireCFrameChanged)
		calls += 1
		for i, part in parts do part.CFrame = poses[i] end
	end,
}
local tick
local run = {Heartbeat = {Connect = function(_, cb)
	tick = cb
	return {Disconnect = function() tick = nil end}
end}}
local function ripples() return wild:FindFirstChild("SaltmarshCurrent") end
local stop = current.start(run, world, function() return enabled end)
pool.Parent = nil
tick(0.5)
assert(not ripples() and created == 0, "must ignore outlying pools")
pool.Parent = road
-- Rejoining while MooredPunt already rocks: the fixed boards define rest.
boat.CFrame *= r.CFrame.Angles(0.009,0.008,0.031)
tick(0.5)
local first = assert(ripples())
local parts = first:GetChildren()
assert(#parts == 20 and created == 21)
local last, alpha, totals = {}, {}, {Eddy = 0, Current = 0, GunwaleRipple = 0}
for i, part in parts do
	totals[part.Name] += 1
	assert(part.Anchored and not part.CanQuery and not part.CanCollide and not part.CanTouch and not part.CastShadow)
	last[i], alpha[i] = part.CFrame.Position, part.Transparency
end
assert(totals.Current == 12 and totals.Eddy == 6 and totals.GunwaleRipple == 2)
-- Use conservative bounding boxes in each obstacle's own frame. All four
-- corners must remain on the uppermost sheet, even while the light fades.
local function footprint(part, i)
	local a, b = part.Size.X / 2, part.Size.Z / 2
	local localPose = pool.CFrame:ToObjectSpace(part.CFrame)
	assert(math.abs(localPose.X - pool.Size.X/2 - 0.024) < 0.002)
	assert(part.CFrame.UpVector.Y > 0.999999, "crests inherited the moving hull's tilt")
	for _, x in {-a, a} do
		for _, z in {-b, b} do
			local q = localPose:PointToWorldSpace(v(x,0,z))
			assert((q.Y/(pool.Size.Y/2))^2 + (q.Z/(pool.Size.Z/2))^2 < 1, "crossed the bank")
		end
	end
	for _, bar in silt do
		local delta = part.CFrame.Position - bar.CFrame.Position
		local radius = bar.Size.Y/2 + math.sqrt(a*a+b*b)
		assert(delta.X^2 + delta.Z^2 > radius^2, "crest reached a silt bar")
	end
	for _, block in exclusions do
		local pose = block.frame:ToObjectSpace(part.CFrame)
		local x, z = pose.XVector, pose.ZVector
		assert(math.abs(pose.X) > block.x + math.abs(x.X)*a + math.abs(z.X)*b
			or math.abs(pose.Z) > block.z + math.abs(x.Z)*a + math.abs(z.Z)*b,
			"crest "..i.." reached "..block.name.." at "..tostring(pose.Position))
	end
end
-- A bright point inside the frame is not necessarily a ripple. Measure
-- both axes of the exposed shape on a 568 x 320, 70-degree phone view.
local focal = 160 / math.tan(math.rad(35))
local parapet = bridge.CFrame * r.CFrame.lookAt(v(-7,5.3,-8), v(-17,0,-8))
local function readable(part: Part, view: CFrame): boolean
	if part.Transparency >= 0.7 then return false end
	local relative = view:ToObjectSpace(part.CFrame)
	local function pixel(x: number, y: number, z: number)
		local p = relative:PointToWorldSpace(v(x,y,z))
		if p.Z >= -1 then return nil end
		local projected = r.Vector2.new(p.X,p.Y) * (-focal / p.Z)
		if math.abs(projected.X) < 284 and math.abs(projected.Y) < 160 then return projected end
		return nil
	end
	local size = part.Size
	if part.Shape == r.Enum.PartType.Ball then
		-- Even the bounding cube of an uneven Ball uses the shortest
		-- diameter. It cannot paint a long streak along the water.
		local d = math.min(size.X, size.Y, size.Z)
		size = v(d,d,d)
	else
		assert(part.Shape == r.Enum.PartType.Wedge)
	end
	local a, b, c = size.X/2, size.Y/2, size.Z/2
	local water = pool.CFrame.Y + pool.Size.X/2 - part.CFrame.Y
	assert(-b < water and water < b)
	local first, last = pixel(-a,b,c), pixel(a,b,c)
	-- The steep face ends at +Z. Project where the tilted crest cuts
	-- the water as well as the top and bottom of the steep face.
	local edge = if part.Shape == r.Enum.PartType.Ball then -c else water * c / b
	local toe, rim, base = pixel(0,water,edge), pixel(0,b,c), pixel(0,water,c)
	if not first or not last or not toe or not rim or not base then return false end
	local line = last - first
	if line.Magnitude < 9 then return false end
	local across = r.Vector2.new(-line.Y,line.X).Unit
	local slope, face = (toe-rim):Dot(across), (base-rim):Dot(across)
	return math.max(0,slope,face) - math.min(0,slope,face) >= 1.25
end
local atFerry, atRail, inStream = 0, 0, 0
local wraps, foreground = 0, 0
for step = 1, 240 do
	for _ = 1, 4 do
		clock += 1/60
		tick(1/60)
	end
	assert(calls == step and created == 21)
	for i, part in parts do
		footprint(part, i)
		if part.Name == "GunwaleRipple" and readable(part, eye) then atFerry += 1 end
		if part.Name == "Eddy" and readable(part, parapet) then atRail += 1 end
		if part.Name == "Current" and readable(part, parapet) then inStream += 1 end
		local p = part.CFrame.Position
		local delta = p - last[i]
		if delta.Magnitude > 0.2 then
			assert(part.Name ~= "Eddy" and alpha[i] > 0.999 and part.Transparency > 0.999, "visible wrap")
			wraps += 1
		else
			assert(delta.Magnitude > 0.025 and delta.Unit:Dot(part.CFrame.RightVector) > 0.985, "reversed crest")
		end
		local q = eye:PointToObjectSpace(p)
		if part.Name == "GunwaleRipple" and part.Transparency < 0.7 and q.Z < -3
			and math.abs(q.X/q.Z) < 0.74 and math.abs(q.Y/q.Z) < 0.34 then foreground += 1 end
		last[i], alpha[i] = p, part.Transparency
	end
end
assert(wraps >= 14 and foreground > 90)
print(("Foam  %d ferry, %d eddy and %d stream samples at least 9 by 1.25 px"):format(atFerry, atRail, inStream))
assert(atFerry > 175 and atRail > 230 and inStream > 270, "current collapsed into points on a narrow view")
for _, part in parts do
	assert(part.Shape == r.Enum.PartType.Wedge and part.Size.X > 3 * part.Size.Z, "lost crest silhouette")
end
print("PASS  20 inert crests, 240 batched steps, river footprint, hull and landing clearance, low camera framing and invisible wraps")
settings.ReducedMotionEnabled = true
tick(0.1)
tick(1)
assert(ripples() == first and calls == 240 and created == 21)
camera.CFrame = bridge.CFrame * cf(141,0,0)
tick(0.5)
assert(ripples() == first)
camera.CFrame = bridge.CFrame * cf(156,0,0)
tick(0.5)
assert(not ripples())
camera.CFrame = bridge.CFrame * cf(141,0,0)
tick(0.5)
assert(not ripples())
camera.CFrame = eye
tick(0.5)
tick(0.5)
assert(ripples() and calls == 240 and created == 42)
settings.ReducedMotionEnabled = false
clock = 1784000000
tick(0.5)
assert(calls == 241)
for _, anchor in {boat, landing.LandingBoards, pool, bridge, road} do
	local parent = anchor.Parent
	anchor.Parent = nil
	tick(0.1)
	assert(not ripples())
	anchor.Parent = parent
	tick(0.5)
	assert(ripples())
end
local before = ripples()
local replacement = pool:Clone()
pool.Parent = nil
replacement.Parent = road
tick(0.1)
assert(ripples() and ripples() ~= before and not before.Parent)
world.CurrentCamera = nil
tick(0.1)
assert(not ripples())
world.CurrentCamera = camera
tick(0.5)
assert(ripples())
enabled = false
tick(0.1)
assert(not ripples())
enabled = true
tick(0.5)
assert(ripples())
stop()
stop()
assert(not tick and not ripples() and warned == 0)
print("PASS  reduced motion, distance hysteresis, stream-out, source replacement, interruption, idempotent cleanup")
local stopBroken = current.start(run, world, function() return true end)
tick(0.5)
assert(ripples())
world.BulkMoveTo = function() error("test bulk failure") end
tick(0.1)
assert(not tick and not ripples() and warned == 1)
stopBroken()
print("PASS  tilted ferry on entry keeps the water level, optional animation fails independently")
