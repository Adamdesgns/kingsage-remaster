--!strict
-- Test the six-part renderer's actual BulkMoveTo output. Lune CFrames
-- with simulated clock, camera, parts and heartbeat. No live player.
local r, fs, luau = require("@lune/roblox"), require("@lune/fs"), require("@lune/luau")
local path, config = require("../src/shared/MarchPath"), require("../src/shared/Config")
local v, cf = r.Vector3.new, r.CFrame.new
local tick
local run = {Heartbeat = {Connect = function(_, cb)
	tick = cb
	return {Disconnect = function() tick = nil end}
end}}
local container = {WaitForChild = function(self, key) return if key == "WorldShared" then self else key end}
local created, batches, batchSize = 0, 0, 21
local scene = {
	CurrentCamera = {CFrame = cf(1100,6,1100)},
	BulkMoveTo = function(_, parts, poses, mode)
		assert(#parts == batchSize and #poses == batchSize and mode == r.Enum.BulkMoveMode.FireCFrameChanged)
		batches += 1
		for i, part in parts do
			assert(part.Anchored and not part.CanTouch and not part.CanCollide and not part.CanQuery and not part.CastShadow)
			part.CFrame = poses[i]
		end
	end,
}
local modules: any = {Config=config, MarchPath=path, TimeUtil={isoToEpoch=tonumber}}
local env: any = {
	game={GetService=function(_, key) return if key == "RunService" then run else container end},
	Vector3=r.Vector3, Color3=r.Color3, CFrame=r.CFrame, Enum=r.Enum, workspace=scene,
	Instance={new=function() created += 1; return {Destroy=function() end} end},
	require=function(name) return assert(modules[name]) end,
}
local function load(name)
	return luau.load(fs.readFile("roblox/src/"..name..".luau"), {environment=env})()
end
modules.SoldierBuild, modules.BattleConfig = load("shared/SoldierBuild"), load("shared/BattleConfig")
local columns = load("client/MarchColumns")
local villages = {{id="A", x=4, y=4}, {id="B", x=7, y=4}}
local now = 0
local function clock() return now end
local function check(army, recall, accelerated)
	local row: any = {id="ours", kingdomId="ours", fromVillageId="A", targetVillageId="B", route="road",
		kind="attack", status=if recall then "returning" else "outbound", army=army, departedAt="100"}
	local fraction = if recall then 0.5 else 1
	if recall then row.returnFromFraction = fraction end
	local route = assert(path.build(villages, row, config))
	local speed = if accelerated then 88 else 4
	local duration = route.length * fraction / speed
	row.arrivesAt = tostring(100 + duration)
	local foreign = table.clone(row)
	foreign.id, foreign.kingdomId = "foreign", "other"
	local snapshot = {kingdom={id="ours", color="#62b7dc"}, world={villages=villages}, marches={row, foreign}}
	now = 100 + duration * 0.4
	created, batches = 0, 0
	columns.update(snapshot, clock)
	assert(#columns.activeLegs() == 1 and created == 22)
	local leg = columns.activeLegs()[1]
	local formation = assert(leg.formation)
	local previous = {}
	local contacts, swings = 0, 0
	local high, low = -math.huge, math.huge
	for frame = 1, 144 do
		now += 1/60
		tick()
		assert(created == 22 and batches == frame+1)
		local t = assert(path.fraction(now, 100, 100+duration, recall, fraction))
		local x,y,z,dx,dz = path.sample(route, t)
		assert((leg.root.Position - v(x,y,z)).Magnitude < 0.001)
		assert(leg.root.LookVector:Dot(v(dx,0,dz)) * (if recall then -1 else 1) > 0.999)
		for i, body in formation.bodies do
			local pieces = body.parts
			local stance
			local sole = {}
			for j = 5, 6 do
				local part = pieces[j]
				local bottom = part.CFrame:PointToWorldSpace(v(0,-part.Size.Y/2,0))
				local hip = leg.root:PointToObjectSpace(part.CFrame:PointToWorldSpace(v(0,part.Size.Y/2,0)))
				local gap = bottom.Y - math.abs(part.CFrame.ZVector.Y) * part.Size.Z/2 - y
				assert(gap > -0.001 and gap < 0.18)
				assert(math.abs(hip.Z - (if i == 1 then 0 else 3.6)) < 0.002, "detached from hip")
				assert(hip.Y >= pieces[1].CFrame.Y - y - pieces[1].Size.Y/2 - 0.01, "gap under tunic")
				sole[j] = leg.root:PointToObjectSpace(bottom).Z
				local key = i*10+j
				if gap < 0.0001 then
					stance = true
					if previous[key] and not accelerated then
						assert(math.abs(bottom.X - previous[key]) < 0.003, "sliding on a walking route")
						contacts += 1
					end
					previous[key] = bottom.X
				else
					previous[key] = nil
				end
			end
			assert(stance)
			local arm = pieces[3]
			if i == 1 then
				local grip = arm.CFrame:PointToWorldSpace(v(-arm.Size.X/2,-arm.Size.Y*0.42,0))
				local localGrip = formation.pole.CFrame:PointToObjectSpace(grip)
				assert(math.abs(localGrip.X) < 0.01 and math.abs(localGrip.Z) < 0.01 and math.abs(localGrip.Y)<5)
				assert(formation.pole.CFrame.UpVector.Y > 0.999)
			else
				local pitch = leg.root:VectorToObjectSpace(arm.CFrame.UpVector).Z
				if math.abs(sole[5]-sole[6]) > 0.8 then
					assert(pitch*(sole[5]-sole[6]) > 0, "arm must oppose the step")
					swings += 1
				end
			end
			local yaw = leg.root:VectorToObjectSpace(pieces[1].CFrame.LookVector).X
			high, low = math.max(high,yaw), math.min(low,yaw)
		end
	end
	assert((accelerated or contacts > 350) and swings > 80 and high-low > 0.09)
	columns.update(nil, clock)
	assert(not tick and not leg.formation)
end
check({spear=1, archer=1, lightCavalry=1}, false, false)
check({archer=3}, true, false)
check({heavyCavalry=3}, false, true)
print("PASS  six-part marching gait, planted walking contacts, hip clearance, opposed swing, all three bearers, recall and compressed travel")

batchSize = 75
-- The lead position follows the exact two segments. A 90 degree change of
-- heading used to throw the last rank twenty studs sideways in a frame.
for _, recall in {false,true} do
	local row = {id="turn",kingdomId="ours",fromVillageId="A",targetVillageId="B",
		route="road", kind="attack",status=if recall then "returning" else "outbound",
		army={axe=12},departedAt="100",returnFromFraction=if recall then 1 else nil}
	local route = assert(path.build(villages,row,config))
	local duration = route.length / 4
	row.arrivesAt = tostring(100 + duration)
	local corner = route.distances[2]
	local x,y,z = path.sample(route,corner/route.length)
	scene.CurrentCamera.CFrame = cf(x,5,z)
	now = 100 + (if recall then duration - corner/4 else corner/4) - 3
	columns.update({kingdom={id="ours",color="#62b7dc"},world={villages=villages},marches={row}},clock)
	local leg = columns.activeLegs()[1]
	local last = leg.root:PointToWorldSpace(v(3.6,0,14.4))
	for i=1,360 do
		now += 1/60
		tick(1/60)
		local at = assert(path.fraction(now,100,100+duration,recall,1))
		local px,py,pz = path.sample(route,at)
		assert((leg.root.Position - v(px,py,pz)).Magnitude < 0.002)
		local tail = leg.root:PointToWorldSpace(v(3.6,0,14.4))
		assert((tail - last).Magnitude < 0.26, "rear rank snapped at a corner")
		last = tail
	end
	columns.update(nil,clock)
end
print("PASS  the rear rank wheels round the first turn in both directions without moving the lead clock")
