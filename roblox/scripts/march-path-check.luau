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
local moved, lead = 0, roblox.Vector3.zero
local scene: any = {
	CurrentCamera = { CFrame = roblox.CFrame.new(880, 6, 1100) },
	BulkMoveTo = function(_, parts, poses)
		assert(#parts == #poses)
		moved, lead = #parts, poses[1].Position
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
