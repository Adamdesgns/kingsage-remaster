--!strict
-- Lune simulation with actual settlement and horse factories. Observe
-- the BulkMoveTo boundary, not a GPU, device, session or real stable.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v = r.CFrame.new, r.Vector3.new
local function noop() end
local modules: any = {
	Buildings = require("../src/shared/Buildings"), Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"), MarchPath = require("../src/shared/MarchPath"),
	PaddockSpec = require("../src/shared/PaddockSpec"),
}
local container: any = {}
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local heartbeat
local run = { Heartbeat = { Connect = function(_, fn)
	assert(not heartbeat)
	heartbeat = fn
	return { Disconnect = function() heartbeat = nil end }
end } }
local gui = r.Instance.new("PlayerGui")
local person = { Parent = players, UserId = 88, FindFirstChildOfClass = function(_, name)
	return if name == "PlayerGui" then gui else nil
end }
local prefs = {ReducedMotionEnabled = false}
local services: any = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"),
	Players = players, RunService = run, GuiService = prefs }
local env: any = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = r.Instance.new("Folder"), game = { GetService = function(_, name) return services[name] end },
	script = { Parent = container }, require = function(name) return assert(modules[name], name) end,
	task = { spawn = noop, defer = function(fn, ...) fn(...) end }, print = noop,
}
local function load(path)
	local file = "roblox/src/" .. path .. ".luau"
	return luau.load(fs.readFile(file), {debugName = file, environment = env})()
end
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder" } do
	modules[name] = load("server/" .. name)
end
local home: any = { id = "home", name = "Court", isCapital = true, x = 19, y = 33, buildings = {},
	kingdomId = "ours", horses = 96, stateVersion = 1 }
local away = { id = "away", kingdomId = "other", isCapital = true, x = 17, y = 45, horses = 96 }
local snapshot: any = {world={id="valley", villages={away, home}}, kingdom={id="ours"}}
local stable = cf(home.x * modules.Config.TILE_STUDS + 115, 0, home.y * modules.Config.TILE_STUDS - 60)
	* r.CFrame.Angles(0, -math.pi/2, 0)
local function box(pose, size)
	local half = size/2
	local a, b, c = pose.XVector * half.X, pose.YVector * half.Y, pose.ZVector * half.Z
	local extent = v(math.abs(a.X)+math.abs(b.X)+math.abs(c.X), math.abs(a.Y)+math.abs(b.Y)+math.abs(c.Y),
		math.abs(a.Z)+math.abs(b.Z)+math.abs(c.Z))
	return pose.Position - extent, pose.Position + extent
end
local blocks = {}
for _, level in {0,1,10,20} do
	home.buildings.stable = level
	home.stateVersion += 1
	modules.SettlementBuilder.onState(person, snapshot, "ours")
	local detail = assert(gui:FindFirstChild("SettlementDetail_home", true))
	local lot = detail.B_stable
	assert(lot:GetAttribute("Level") == level and lot:FindFirstChild("InteractPrompt",true))
	assert(math.abs(detail.Ground.CFrame.Y + detail.Ground.Size.Y/2) < 0.001)
	for _, part in lot:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		local lo, hi = box(stable:ToObjectSpace(part.CFrame), part.Size)
		if hi.Z > 13 and lo.Y < 9 then
			table.insert(blocks, {lo=lo, hi=hi, name=part.Name, level=level})
		end
	end
end
local world = r.Instance.new("Workspace")
world.CurrentCamera.CFrame = stable * cf(-9,4.5,30)
env.workspace = world
modules.SoldierBuild = load("shared/SoldierBuild")
local herd = load("client/Paddock")
local parts, frames, calls = {}, {}, 0
r.implementMethod("Workspace","BulkMoveTo", function(_, items, poses, mode)
	assert(#items == #poses and #items <= 80 and mode == r.Enum.BulkMoveMode.FireCFrameChanged)
	parts, frames, calls = items, poses, calls + 1
end)
herd.update(snapshot)
heartbeat(0)
assert(#parts == 80)
local sizes, names, legs = {}, {}, {}
local initial = table.clone(frames)
local firstSequence = {}
for i, part in parts do
	assert(part:IsA("Part") and part.Anchored and not part.CanQuery and not part.CanCollide and not part.CanTouch)
	sizes[i], names[i] = part.Size, part.Name
	if part.Name:find("Leg") then legs[i] = true end
end
local slip, yaw, muzzle, clearance, ray = 0,0,math.huge,math.huge,0
local old, lifted, bounds = {}, {}, {}
for i = 1,8 do bounds[i] = {lo = v(100,100,100), hi = v(-100,-100,-100)} end
local owner = assert(world:FindFirstChild("PaddockHerd"))
assert(#owner:GetChildren() == 80 and owner:GetAttribute("VisualPartCount") == 80)
local function fixed(first, second, at)
	local actual = frames[first]:ToObjectSpace(frames[second] * at)
	local expected = initial[first]:ToObjectSpace(initial[second] * at)
	assert((actual.Position - expected.Position).Magnitude < 0.005, names[second] .. " detached")
end
for sample = 1, 600 do
	heartbeat(1/30)
	assert(calls == sample + 1 and #parts == 80, "must use one herd batch")
	local planted = 0
	for i = 1, 80 do
		local index = math.ceil(i / 10)
		local frame, size = frames[i], sizes[i]
		local lo,hi = box(stable:ToObjectSpace(frame),size)
		local area = bounds[index]
		area.lo, area.hi = area.lo:Min(lo), area.hi:Max(hi)
		local name = names[i]
		if name == "Muzzle" then
			muzzle = math.min(muzzle,lo.Y)
			if lo.Y < 0.2 then ray += 1 end
		end
		if name == "Barrel" then
			if old[i] then yaw = math.max(yaw,math.deg(math.acos(math.clamp(old[i].ZVector:Dot(frame.ZVector),-1,1)))) end
			old[i] = frame
		elseif legs[i] then
			assert(lo.Y > -0.001 and lo.Y < 0.24, "leg left its range")
			local sole = frame:PointToWorldSpace(v(0,-size.Y/2,0))
			if lo.Y < 0.001 then
				if old[i] then
					local delta = sole-old[i]
					slip = math.max(slip,math.sqrt(delta.X^2 + delta.Z^2))
				end
				planted += 1
				old[i] = sole
			else old[i] = nil end
			if lo.Y > 0.2 and not lifted[i] then
				if index == 1 then table.insert(firstSequence, name) end
				lifted[i] = true
			end
			if sample % 5 == 0 then
				local barrel = frames[index*10-9]
				local joint = barrel:PointToObjectSpace(frame:PointToWorldSpace(v(0,size.Y/2,0)))
				assert(math.abs(joint.X) < 0.79 and math.abs(joint.Z)<1.78 and math.abs(joint.Y)<0.89, "hip detached")
			end
		end
		if i % 10 == 0 then
			assert(planted >= 2, "lost stance")
			if sample % 5 == 0 then
				fixed(i-9,i-8,cf(0,-sizes[i-8].Y/2,0)) -- shoulder
				fixed(i-9,i-1,cf(0,sizes[i-1].Y/2,0)) -- tail root
				fixed(i-8,i,cf()) -- mane
				fixed(i-7,i-6,cf()) -- muzzle
				local poll = frames[i-7]:PointToObjectSpace(frames[i-8]:PointToWorldSpace(v(0,sizes[i-8].Y/2,0)))
				assert(math.abs(poll.X) < 0.41 and math.abs(poll.Y) < 0.69 and math.abs(poll.Z) < 0.435, "head detached")
			end
			planted = 0
		end
	end
	if sample == 90 then
		snapshot.watchReports = {{targetVillageId = home.id, status = "approaching"}}
		herd.update(snapshot)
		assert(owner == world.PaddockHerd)
	end
end
local steps = 0
for _ in lifted do steps += 1 end
assert(table.concat(firstSequence, ",") == "LeftHindLeg,LeftForeLeg,RightHindLeg,RightForeLeg")
-- Compare entire swept boxes. Different arrivals or holds cannot consume
-- the next stall's room or obstruct the existing InteractionAnchor.
for i, area in bounds do
	local lo,hi = area.lo, area.hi
	assert(lo.X > 6 or hi.X < -6, "stable steps obstructed")
	for _, block in blocks do
		local a,b = block.lo, block.hi
		local gap = math.max(a.X-hi.X, lo.X-b.X, a.Y-hi.Y, lo.Y-b.Y, a.Z-hi.Z, lo.Z-b.Z)
		assert(gap > 0.05, "horse " .. i .. " crossed " .. block.name .. " at level " .. block.level)
		clearance = math.min(clearance,gap)
	end
	for j=1,i-1 do
		local gap = math.max(bounds[j].lo.X-hi.X, lo.X-bounds[j].hi.X)
		assert(gap > 0.1, "two horses overlapped")
		clearance=math.min(clearance,gap)
	end
end
print(string.format("Herd  %d lifts, worst stance drift %.4f, turn %.2f degrees, muzzle %.3f, clearance %.3f", steps,slip,yaw,muzzle,clearance))
assert(steps == 32 and slip < 0.004 and yaw < 0.1 and muzzle > 0.02 and muzzle < 0.18 and ray>200)
print("PASS  80 actual parts, four-beat step, attached neck, mane, muzzle and tail, clear stalls and lots at 0/1/10/20")

local expected = table.clone(frames)
local before = calls
prefs.ReducedMotionEnabled = true
heartbeat(2)
prefs.ReducedMotionEnabled = false
world.CurrentCamera.CFrame = stable * cf(0,5,121)
heartbeat(12)
assert(calls == before)
world.CurrentCamera.CFrame = stable * cf(0,5,24)
heartbeat(0)
assert(calls == before + 1)
for i, pose in frames do assert(pose == expected[i], "sleep advanced the herd") end
herd.update(nil)
assert(not heartbeat and not world:FindFirstChild("PaddockHerd"))
snapshot.watchReports = {}
herd.update(snapshot)
heartbeat(20)
for i, pose in frames do
	assert((pose.Position - expected[i].Position).Magnitude < 0.004 and pose.UpVector:Dot(expected[i].UpVector) > 0.9999,
		"pose changed across dropped frames")
end
local replacement = world.PaddockHerd
home.horses = 85
herd.update(snapshot)
assert(world.PaddockHerd == replacement and replacement ~= owner)

-- An arrival or departure can cross the twelve-horse display threshold.
-- Compare every surviving joint at the same instant, both while grazing
-- and halfway through the next walk. Check the new folder before a frame
-- can hide a bad initial pose, including when reduced motion freezes it.
local function resize(total, displayed, frozen)
	local prior, beforeResize = table.clone(frames), calls
	prefs.ReducedMotionEnabled = frozen
	home.horses = total
	herd.update(snapshot)
	assert(#world.PaddockHerd:GetChildren() == displayed * 10 and calls == beforeResize)
	heartbeat(0)
	assert(calls == beforeResize + (if frozen then 0 else 1))
	prefs.ReducedMotionEnabled = false
	if frozen then heartbeat(0) end
	local drift, tilt = 0, 0
	assert(#parts == displayed * 10)
	-- This BulkMoveTo stub records poses without overwriting the initial CFrames.
	for i = 1, math.min(#prior, #parts) do
		for _, pose in {parts[i].CFrame, frames[i]} do
			drift = math.max(drift, (pose.Position - prior[i].Position).Magnitude)
			tilt = math.max(tilt, 1 - pose.UpVector:Dot(prior[i].UpVector), 1 - pose.LookVector:Dot(prior[i].LookVector))
		end
	end
	for i = #prior + 1, #parts do assert(frames[i] == initial[i], "vacated stall retained its clock") end
	print(("Herd resize  %d to %d, worst jump %.5f studs"):format(#prior/10, displayed, drift))
	assert(drift < 0.001 and tilt < 0.00001, "count change restarted a surviving horse")
end
resize(84, 7, false)
heartbeat(2.95)
local stepping = false
for i, pose in frames do
	if legs[i] and box(pose, sizes[i]).Y > 0.08 then stepping = true end
end
assert(stepping, "test must interrupt an airborne hoof")
resize(85, 8, false)
resize(12, 1, true)

-- Even a matching capital ID and location in another world start fresh.
snapshot.world.id = "new-valley"
home.horses = 96
herd.update(snapshot)
heartbeat(0)
for i, pose in initial do assert(frames[i] == pose, "another world inherited grazing clocks") end
print("PASS  surviving horses keep their pose through growth, departure and reduced motion, fresh world resets")
home.horses = 12
herd.update(snapshot)
heartbeat(0.1)
assert(#parts == 10 and #world.PaddockHerd:GetChildren() == 10)
home.horses = 0
herd.update(snapshot)
assert(not heartbeat and not world:FindFirstChild("PaddockHerd"))
home.horses = 96
herd.update(snapshot)
assert(heartbeat)
home.kingdomId = "other"
herd.update(snapshot)
assert(not heartbeat and not world:FindFirstChild("PaddockHerd"))
print("PASS  reduced motion, distance, one skipped 20s interval, warning, reconnect, private counts and owner loss")
