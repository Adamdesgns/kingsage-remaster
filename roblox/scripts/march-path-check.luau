--!strict
-- Execute the real path, client renderer, soldiers and frame callback with
-- Lune datatypes. No Studio, graphics, performance or multiplayer claims.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Path = require("../src/shared/MarchPath")
local config = require("../src/shared/Config")
local tile = config.TILE_STUDS
local villages = {
	{ id = "A", x = 4, y = 4 }, { id = "B", x = 20, y = 4 },
	{ id = "C", x = 12, y = 4 }, { id = "D", x = 12, y = 14 },
	{ id = "E", x = 12, y = 24 },
}
for _, a in villages do
	for _, b in villages do
		if a == b then continue end
		for _, route in { "road", "woods" } do
			local march = { fromVillageId = a.id, targetVillageId = b.id, route = route }
			local path = assert(Path.build(villages, march, config))
			local x0, y0, z0, _, dz0 = Path.sample(path, 0)
			local x1, y1, z1, _, dz1 = Path.sample(path, 1)
			assert(x0 == a.x * config.TILE_STUDS and z0 == a.y * config.TILE_STUDS + config.WALL_HALF + 16)
			assert(x1 == b.x * config.TILE_STUDS and z1 == b.y * config.TILE_STUDS + config.WALL_HALF + 16)
			assert(y0 == 0 and y1 == 0 and dz0 == 1 and dz1 == -1)
			for step = 0, 1000 do
				local x, y, z = Path.sample(path, step / 1000)
				assert(x >= 4 * tile - 260 and x <= 20 * tile + 260 and z >= 4 * tile - 260 and z <= 24 * tile + 260)
				assert(y >= -1.05 and y <= 0)
				for _, town in villages do
					assert(math.max(math.abs(town.x * tile - x), math.abs(town.y * tile - z)) > config.WALL_HALF)
				end
			end
		end
	end
end
local order: any = { fromVillageId = "A", targetVillageId = "B", route = "road" }
local road = assert(Path.build(villages, order, config))
order.route = "woods"
assert(assert(Path.build(villages, order, config)).length > road.length)
assert(Path.fraction(103, 100, 110, false, 1) == Path.fraction(103, 103, 106, true, 0.3))
assert(Path.fraction(104.5, 103, 106, true, 0.3) == 0.15)
assert(Path.fraction(106, 103, 106, true, 0.3) == nil)
assert(Path.fraction(102, 103, 103, true, 0) == nil)
print("PASS  40 gate paths clear walls, stay on terrain and trace recalls")

-- Record the actual BulkMoveTo poses and simulated lifetime of each folder.
local frame: any = nil
local heartbeat = { Connect = function(_, callback)
	assert(not frame)
	frame = callback
	return { Disconnect = function() frame = nil end }
end }
local moved, lead, leadFolder = 0, roblox.Vector3.zero, nil
local scene: any = {
	CurrentCamera = { CFrame = roblox.CFrame.new(880, 6, 1100) },
	BulkMoveTo = function(_, parts, poses)
		assert(#parts == #poses)
		moved, lead, leadFolder = #parts, poses[1].Position, parts[1].Parent
		for _, part in parts do
			assert(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch)
		end
	end,
}
-- Stubs let the client write its Part properties and parent to the fake scene.
local folderCount = 0
local env: any = {
	Vector3 = roblox.Vector3, Color3 = roblox.Color3, CFrame = roblox.CFrame, Enum = roblox.Enum,
	game = { GetService = function(_, name)
		if name == "RunService" then return { Heartbeat = heartbeat } end
		local container: any = {}
		function container:WaitForChild(child) return if child == "WorldShared" then container else child end
		return container
	end },
	workspace = scene,
	Instance = { new = function(kind)
		local item = { Destroy = function() folderCount -= 1 end }
		if kind == "Folder" then folderCount += 1 end
		return item
	end },
}
local function load(path: string): any
	return luau.load(fs.readFile("roblox/src/" .. path .. ".luau"), { environment = env })()
end
local modules: any = {
	MarchPath = Path, Config = config, SoldierBuild = load("shared/SoldierBuild"),
	BattleConfig = load("shared/BattleConfig"), TimeUtil = { isoToEpoch = tonumber },
}
env.require = function(key) return modules[key] end
-- Count work at the renderer boundary, not elapsed time on this host.
local samples, orientations, largestSort = 0, 0, 0
modules.MarchPath = table.clone(Path)
modules.MarchPath.sample = function(path, t)
	samples += 1
	return Path.sample(path, t)
end
env.CFrame = setmetatable({ lookAt = function(...)
	orientations += 1
	return roblox.CFrame.lookAt(...)
end }, { __index = roblox.CFrame })
env.table = table.clone(table)
env.table.sort = function(list, comparator)
	largestSort = math.max(largestSort, #list)
	return table.sort(list, comparator)
end
local columns = load("client/MarchColumns")
local now = 101
local function clock() return now end
local snapshot: any = { kingdom = { id = "me", color = "#62b7dc" }, world = { villages = villages }, marches = {} }
local function attack(id: string): any
	return { id = id, kingdomId = "me", fromVillageId = "A", targetVillageId = "B", kind = "attack",
		route = "road", status = "outbound", army = { spear = 1000, archer = 200 }, departedAt = "100", arrivesAt = "110" }
end
for _, bad in { {kingdomId = "rival"}, {status = "awaiting_battle"}, {kind = "scout"}, {army = {spear=0}}, {route = "bad"} } do
	local row = attack("test")
	for k, v in bad do row[k] = v end
	snapshot.marches = { row }
	columns.update(snapshot, clock)
	assert(not frame and folderCount == 0 and #columns.activeLegs() == 0)
end
snapshot.marches = { attack("1"), attack("2"), attack("3") }
columns.update(snapshot, clock)
assert(moved == 150 and folderCount == 2 and #columns.activeLegs() == 3)
local x = lead.X
now = 102
frame()
assert(lead.X > x)
local recalled = attack("1")
recalled.status, recalled.departedAt, recalled.arrivesAt, recalled.returnFromFraction = "returning", "102", "104", 0.2
snapshot.marches = { recalled }
columns.update(snapshot, clock)
now = 103
frame()
assert(math.abs(x - lead.X) < 0.01 and moved == 75 and folderCount == 1)
scene.CurrentCamera.CFrame = roblox.CFrame.new(5000, 5000, 5000)
frame()
assert(folderCount == 0)
now = 104
frame()
assert(not frame and folderCount == 0)
-- A return after a battle uses its new departure time and surviving bodies.
local home = attack("4")
home.status, home.kind, home.army = "returning", "return", { archer = 1 }
home.departedAt, home.arrivesAt = "104", "124"
scene.CurrentCamera.CFrame = roblox.CFrame.new(20 * tile, 6, 4 * tile + 216)
snapshot.marches = { home }
columns.update(snapshot, clock)
assert(moved == 9 and math.abs(lead.X - 20 * tile) < 0.01 and folderCount == 1)
-- An updated survivor count can share all route and time fields. Only
-- the geometry may be reused. The formation has to match the new roster.
local replacement = table.clone(home)
replacement.army = { archer = 2 }
local oldPath = columns.activeLegs()[1].path
snapshot.marches = { replacement }
columns.update(snapshot, clock)
frame()
assert(columns.activeLegs()[1].path == oldPath and moved == 15 and folderCount == 1, "stale survivor count")
snapshot.marches = { home }
columns.update(snapshot, clock)
frame()
assert(moved == 9 and folderCount == 1)
local different = table.clone(home)
different.army = { spear = 1 }
local before = columns.activeLegs()[1]
snapshot.marches = { different }
columns.update(snapshot, clock)
frame()
assert(columns.activeLegs()[1] ~= before and columns.activeLegs()[1].path == oldPath)
assert(moved == 9 and folderCount == 1 and columns.activeLegs()[1].march.army.spear == 1)
snapshot.marches = { home }
columns.update(snapshot, clock)
frame()
print("PASS  a revised survivor count replaces the formation without rebuilding its route")
-- The original home falls. The server keeps the same march ID and
-- returning status but starts a fresh leg from A to its new home D.
local previous = columns.activeLegs()[1]
columns.update(snapshot, clock)
assert(columns.activeLegs()[1] == previous, "an ordinary heartbeat should reuse the path")
local detour = table.clone(home)
detour.fromVillageId, detour.targetVillageId = "D", "A"
detour.departedAt, detour.arrivesAt = "124", "144"
snapshot.marches = { detour }
now = 124
scene.CurrentCamera.CFrame = roblox.CFrame.new(4 * tile, 6, 4 * tile + 216)
columns.update(snapshot, clock)
local nextLeg = columns.activeLegs()[1]
assert(nextLeg ~= previous and nextLeg.path ~= previous.path, "a captured home invalidates the old path")
assert(nextLeg.started == 124 and nextLeg.ends == 144 and nextLeg.turn == 1)
frame()
assert(moved == 9 and math.abs(lead.X - 4 * tile) < 0.01 and folderCount == 1)
local xEnd, _, zEnd = Path.sample(nextLeg.path, 0)
assert(xEnd == 12 * tile and zEnd == 14 * tile + config.WALL_HALF + 16)
print("PASS  fallen home switches the path and clock under the same march ID")
columns.update(nil, clock)
assert(not frame and folderCount == 0 and #columns.activeLegs() == 0)
print("PASS  private mobile cap, animation, turn-back, survivor return, culling and cleanup")

-- Two distant roads, with enough simultaneous armies on either road to
-- overwhelm the 3D cap. The map and orders must still see every own leg.
table.insert(villages, { id = "F", x = 20, y = 14 })
snapshot.marches = {}
local perRoad = 512
for i = perRoad, 1, -1 do
	for _, remote in { false, true } do
		local row = attack(string.format("%s-%04d", if remote then "south" else "north", i))
		if remote then row.fromVillageId, row.targetVillageId = "D", "F" end
		row.departedAt, row.arrivesAt = "200", tostring(300 + (i % 19))
		if i % 5 == 0 then row.status, row.kind = "returning", "return"
		elseif i % 7 == 0 or i == 38 then row.status, row.returnFromFraction = "returning", 0.45 end
		table.insert(snapshot.marches, row)
	end
end
local foreign = attack("foreign")
foreign.kingdomId, foreign.departedAt, foreign.arrivesAt = "rival", "200", "400"
table.insert(snapshot.marches, foreign)
now = 199
columns.update(snapshot, clock)
assert(frame and folderCount == 0 and #columns.activeLegs() == 2 * perRoad)
local function verify(at: number, camera: any, maxSamples: number)
	now = at
	scene.CurrentCamera = if camera then { CFrame = camera } else nil
	samples, orientations, largestSort = 0, 0, 0
	leadFolder = nil
	frame()
	local expected = {}
	for _, leg in columns.activeLegs() do
		assert(leg.march.kingdomId == "me" and leg.count == 1200)
		local fraction = Path.fraction(now, leg.started, leg.ends, leg.returning, leg.turn)
		if not fraction or not camera then continue end
		local px, py, pz = Path.sample(leg.path, fraction)
		local distance = (camera.Position - roblox.Vector3.new(px, py, pz)).Magnitude
		if distance <= Path.VISIBLE_RANGE then table.insert(expected, { leg = leg, distance = distance }) end
	end
	-- Independent full sort is the reference for range, ties and draw order.
	table.sort(expected, function(a, b)
		return a.distance < b.distance or (a.distance == b.distance and a.leg.march.id < b.leg.march.id)
	end)
	local count = math.min(#expected, Path.MAX_COLUMNS)
	assert(#columns.activeLegs() == 2 * perRoad and folderCount == count)
	for i = 1, count do
		local formation = assert(expected[i].leg.formation, "wrong nearest army")
		if i == 1 then assert(leadFolder == formation.folder, "incorrect lead army") end
	end
	assert(orientations == count, "built " .. orientations .. " root frames for " .. count .. " visible columns")
	assert(samples <= maxSamples, "sampled a route outside the camera's reach")
	assert(largestSort <= Path.MAX_COLUMNS, "sorted a full army list during a frame")
end
local north = roblox.CFrame.new(4 * tile, 0, 4 * tile + config.WALL_HALF + 16)
verify(200, north, perRoad)
verify(200, north + roblox.Vector3.new(0, Path.VISIBLE_RANGE, 0), perRoad)
verify(200, north + roblox.Vector3.new(0, Path.VISIBLE_RANGE + 1, 0), perRoad)
verify(247.125, roblox.CFrame.new(12 * tile, 20, 4 * tile + 238), perRoad)
verify(247.125, roblox.CFrame.new(16 * tile, 20, 14 * tile + 238), perRoad)
verify(248, nil, 0)

-- The real table still follows the first six arrivals with no 3D camera.
-- Tie-breaking by ID puts north-0019, -0038 (recall), -0057, -0076,
-- -0095 (survivors) and -0114 first, all due at t=300.
do
	local step, close
	local markers, trails = {}, {}
	local shared = { WaitForChild = function(_, name) return name end }
	local map = luau.load(fs.readFile("roblox/src/client/MarchMap.luau"), { environment = {
		game = { GetService = function(_, key)
			if key == "RunService" then
				return { Heartbeat = { Connect = function(_, callback)
					step = callback
					return { Disconnect = function() step = nil end }
				end } }
			end
			return { WaitForChild = function() return shared end }
		end },
		script = { Parent = shared },
		require = function(name) return if name == "MarchColumns" then columns else modules[name] end,
		Vector2 = roblox.Vector2, UDim2 = roblox.UDim2, Color3 = roblox.Color3, Enum = roblox.Enum,
		Instance = { new = function(kind)
			local item = { Destroy = function(self) self.gone = true end }
			if kind == "TextLabel" then table.insert(markers, item)
			elseif kind == "Frame" then table.insert(trails, item) end
			return item
		end },
	} })()
	local holder = {
		Size = roblox.UDim2.fromOffset(300, 300),
		Destroying = { Connect = function(_, callback) close = callback end },
	}
	local mapNow = now
	map.draw(holder, snapshot, function() return mapNow end)
	assert(#markers == 6 and step and close)
	assert(markers[1].Text == "›" and markers[2].Text == "»" and markers[5].Text == "»")
	local outbound, recall = markers[1].Position.X.Offset, markers[2].Position.X.Offset
	assert(recall < outbound, "the recalled army displayed an unvisited part of the road")
	mapNow = 280
	step(0.1)
	assert(markers[1].Position.X.Offset > outbound and markers[2].Position.X.Offset < recall)
	mapNow = 300
	step(0.1)
	for index = 1, 6 do assert(markers[index].gone) end
	assert(step and #markers == 12, "the next six columns disappeared when the first group reached the walls")
	local function verifyMap(at)
		local live, expected = {}, {}
		for _, arrow in markers do
			if not arrow.gone then table.insert(live, arrow) end
		end
		for _, leg in columns.activeLegs() do
			if leg.started <= at and leg.ends > at then table.insert(expected, leg) end
		end
		table.sort(expected, function(a, b)
			return a.ends < b.ends or (a.ends == b.ends and a.march.id < b.march.id)
		end)
		assert(#live == math.min(6, #expected))
		local liveTrails = 0
		for _, route in trails do
			if route.Name == "MarchTrail" and not route.gone then liveTrails += 1 end
		end
		assert(liveTrails == #live)
		for i, arrow in live do
			local leg = expected[i]
			local t = assert(Path.fraction(at, leg.started, leg.ends, leg.returning, leg.turn))
			local x, _, z = Path.sample(leg.path, t)
			assert(math.abs(arrow.Position.X.Offset - x * 6 / tile) <= 1)
			assert(math.abs(arrow.Position.Y.Offset - z * 6 / tile) <= 1)
			assert(arrow.Text == (if leg.returning then "»" else "›"))
		end
	end
	verifyMap(300)
	for _, later in { 301, 302.3, 315, 317.5, 318 } do
		mapNow = later
		step(0.1)
		verifyMap(later)
	end
	assert(not step and frame, "the map and the 3D renderer must have separate lifetimes")
	close()
end
print("PASS  the map replaces expired arrows and trails with the next six private marches without a 3D camera")
verify(249, roblox.CFrame.new(0, 0, -2000), 0)
verify(303, roblox.CFrame.new(20 * tile, 8, 4 * tile + 238), perRoad)
verify(318, north, 0)
assert(not frame and folderCount == 0)
columns.update(nil, clock)
print("PASS  1,024 private marches match reference selection, timing and camera jumps within bounded rendering work")

-- A restored realm can reuse the numerical order sequence with all the
-- same timing fields. Never draw the earlier owner's uniform or route.
do
	now = 100
	scene.CurrentCamera = { CFrame = north }
	local same = attack("reused")
	local first = { world = { id = "first", villages = villages }, player = { id = "rowan" },
		kingdom = snapshot.kingdom, marches = {same} }
	columns.update(first, clock)
	local old = columns.activeLegs()[1]
	assert(old.formation and folderCount == 1)
	local second = table.clone(first)
	second.player = { id = "other" }
	second.kingdom = {id = "ruler", color = "#efbd38"}
	local movedOrder = table.clone(same)
	movedOrder.kingdomId = second.kingdom.id
	second.marches = { movedOrder }
	columns.update(second, clock)
	local fresh = columns.activeLegs()[1]
	assert(fresh ~= old and fresh.march.kingdomId == "ruler" and not old.formation, "reused a foreign march")
	frame()
	assert(fresh.formation and folderCount == 1)
	local movedWorld = table.clone(second)
	local towns = table.clone(villages)
	towns[1] = {id = "A", x = 5, y = 4}
	movedWorld.world = {id = "second", villages = towns}
	columns.update(movedWorld, clock)
	frame()
	assert(columns.activeLegs()[1].path.points[1].x == 5*tile and not fresh.formation, "old realm coordinates")
	movedWorld.marches = {movedOrder, table.clone(movedOrder)}
	columns.update(movedWorld, clock)
	frame()
	assert(#columns.activeLegs() == 1 and folderCount == 1, "one column per receipt")
	columns.update(nil, clock)
	assert(not frame and folderCount == 0)
end
print("PASS  reused march ID cannot retain another owner's army, realm geometry or duplicate formation")
