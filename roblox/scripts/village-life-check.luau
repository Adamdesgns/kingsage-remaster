--!strict
-- Drive actual owner-side town renderers with an isolated scene and heartbeat.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local callbacks: { [any]: boolean } = {}
local heartbeat = {}
function heartbeat:Connect(fn)
	callbacks[fn] = true
	return { Disconnect = function() callbacks[fn] = nil end }
end
local scene: any = { children = {} }
function scene:GetChildren() return self.children end
function scene:FindFirstChild(name)
	for _, child in self.children do if child.Name == name then return child end end
	return nil
end
local moves: { [string]: number } = {}
local lead: any = nil
local horse: any = nil
local streetParts: any = {}
local world: any = {
	BulkMoveTo = function(_, parts, poses)
		assert(#parts == #poses and #parts > 0)
		local folder = parts[1].Parent
		assert(folder.Parent ~= nil and folder:GetAttribute("VisualPartCount") == #parts)
		moves[folder.Name] = (moves[folder.Name] or 0) + 1
		if folder.Name == "VillageFolk" then
			lead = poses[1].Position
			streetParts = parts
		elseif folder.Name == "PaddockHerd" then
			horse = poses[1].Position
		end
		for i, part in parts do
			assert(part.Parent == folder and part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch)
			part.CFrame = poses[i]
		end
	end,
}
local modules: any = { Config = { TILE_STUDS = 400 } }
local env = {
	game = { GetService = function(_, name)
		if name == "RunService" then return { Heartbeat = heartbeat } end
		return { WaitForChild = function(self, key) return if key == "WorldShared" then self else key end }
	end },
	require = function(key) return assert(modules[key], key) end,
	workspace = world, Enum = rb.Enum, Vector3 = rb.Vector3, CFrame = rb.CFrame, Color3 = rb.Color3,
	Instance = { new = function(kind)
		local item: any = {}
		if kind == "Folder" then
			table.insert(scene.children, item)
			function item:SetAttribute(name, value) self[name] = value end
			function item:GetAttribute(name) return self[name] end
			function item:Destroy()
				table.remove(scene.children, assert(table.find(scene.children, self)))
				self.Parent = nil
			end
		end
		return item
	end },
}
local function load(path: string)
	return luau.load(fs.readFile("roblox/src/" .. path .. ".luau"), { environment = env })()
end
for _, key in { "SoldierBuild", "VillagerSpec", "PaddockSpec" } do
	modules[key] = load("shared/" .. key)
end
local villagers, herd = load("client/Villagers"), load("client/Paddock")
local home: any = { id = "one", kingdomId = "ours", isCapital = true, x = 1, y = 2, horses = 12, realmOfPower = 1000 }
local other: any = { id = "two", kingdomId = "them", isCapital = true, x = 6, y = 2, horses = 96, realmOfPower = 100 }
local snapshot: any = { world = { id = "first", villages = { other, home } }, kingdom = { id = "ours" }, battleSessions = {} }

-- Sweep the renderer itself, including the stretch between each pair of
-- waypoints. Checking just the endpoints missed walks through the hall.
local function walkTheStreet()
	local occupants: any = {}
	local origin = rb.Vector3.new(400, 0, 800)
	local previous: any = {}
	local planted, stride, leftHigh, rightHigh = 0, 0, 0, 0
	local function frame(dt: number, routine: boolean)
		table.clear(moves)
		for fn in callbacks do fn(dt) end
		assert(moves.VillageFolk == 1 and #streetParts == 56)
		if #occupants == 0 then
			for _, item in streetParts do
				if item.Name == "Kirtle" then table.insert(occupants, {}) end
				occupants[#occupants][item.Name] = item
			end
		end
		assert(#occupants == 4)
		for i, person in occupants do
			local at = person.Kirtle.CFrame.Position - origin
			-- The largest keep ends at 40.4, with entry trim to 42.28.
			-- The loaded figures fit inside a two-stud radius. The east
			-- guide is at (7, 70), the captain at (-7.5, 149).
			assert(at.Z >= 44.3 and at.Z <= 128.1 and math.abs(at.X) <= 11.01, "walker off the paved courts")
			assert((at.X - 7)^2 + (at.Z - 70)^2 >= 15.9, "load crossed Merlin")
			assert((at.X + 7.5)^2 + (at.Z - 149)^2 >= 36, "load crossed Elin")
			if routine then
				assert(at.Z >= 62.99, "unwarned villager took shelter")
				assert(math.abs(at.X) > 10.9 or at.Z < 63.01 or at.Z > 127.99, "crossed outside a court")
			end
			for j = 1, i - 1 do
				local otherAt = occupants[j].Kirtle.CFrame.Position - origin
				assert((at - otherAt).Magnitude > 4, "two carriers collided")
			end
			local l, r = person.LeftShoe, person.RightShoe
			local ly, ry = l.CFrame.Y - l.Size.Y / 2, r.CFrame.Y - r.Size.Y / 2
			assert(math.abs(math.min(ly, ry) - 0.6) < 0.002, "soles sank into or floated above StreetMain")
			leftHigh, rightHigh = math.max(leftHigh, ly), math.max(rightHigh, ry)
			local old = previous[i]
			if old then
				local distance = (old.at - at).Magnitude
				assert(distance < dt * 10 + 0.25, "walker teleported")
				-- Compare planted soles only during straight, uninterrupted strides.
				if routine and distance > dt * 5.9 and at.X == old.at.X and at.Z > 72 and at.Z < 117 then
					if ly < 0.601 and old.ly < 0.601 and ry > 0.61 and old.ry > 0.61 then
						assert((l.CFrame.Position - old.left).Magnitude < 0.005, "planted shoe skated")
						planted += 1
					end
					stride = math.max(stride, (l.CFrame.Position - r.CFrame.Position).Magnitude)
				end
			end
			previous[i] = { at = at, left = l.CFrame.Position, ly = ly, ry = ry }
		end
		local baker = occupants[3]
		assert(math.abs(baker.LoafOne.CFrame.Y - baker.BreadBoard.CFrame.Y - 0.225) < 0.001, "loaf left the tray")
		assert(baker.BreadBoard.CFrame.Y < baker.Head.CFrame.Y - 1, "platter covers the baker's face")
	end
	local away = { targetVillageId = other.id, status = "at_walls" }
	local watch = { targetVillageId = home.id, status = "approaching" }
	snapshot.watchReports = { away }
	villagers.update(snapshot, 10)
	local town = scene:FindFirstChild("VillageFolk")
	for _ = 1, 41 * 24 do frame(1 / 24, true) end
	assert(planted > 50 and leftHigh > 0.85 and rightHigh > 0.85 and stride > 1.8, "no alternating strides")
	-- One warning among several, a partial withdrawal, a recall, then
	-- another warning before the square is repopulated.
	snapshot.watchReports = { away, watch }
	villagers.update(snapshot, 51)
	for _ = 1, 48 do frame(1 / 24, false) end
	snapshot.watchReports = {}
	villagers.update(snapshot, 53)
	for _ = 1, 24 do frame(1 / 24, false) end
	snapshot.watchReports = { watch }
	for i = 1, 14 * 24 do
		if i % 24 == 1 then villagers.update(snapshot, 54 + i / 24) end
		frame(1 / 24, false)
	end
	for _, person in occupants do
		local at = person.Kirtle.CFrame.Position - origin
		assert(at.Z < 61 and math.abs(math.abs(at.X) - 6) < 0.01, "failed to gather beside the keep")
	end
	snapshot.watchReports = {}
	villagers.update(snapshot, 69)
	for _ = 1, 18 * 24 do frame(1 / 24, false) end
	for _ = 1, 48 do frame(1 / 24, true) end
	assert(scene:FindFirstChild("VillageFolk") == town, "watch rebuilt the crowd")
	snapshot.watchReports = { watch, { targetVillageId = home.id, status = "at_walls" } }
	villagers.update(snapshot, 90)
	assert(not scene:FindFirstChild("VillageFolk") and not next(callbacks), "walkers at a besieged gate")
	snapshot.watchReports = nil
	villagers.update(nil, 91)
	print("PASS  paved courts, planted feet, loaded clearance, private watch, interrupted shelter and return")
end
walkTheStreet()

-- A whole return journey can finish outside the camera radius. A fresh
-- alarm there must start at each errand, even while the last pose is stale.
local function repeatAlarm()
	local function advance(dt: number)
		for fn in callbacks do fn(dt) end
	end
	local watch = { targetVillageId = home.id, status = "approaching" }
	local first = {}
	villagers.update(snapshot, 3897)
	advance(3) -- start from mid-stride, away from the spawn points
	snapshot.watchReports = { watch }
	villagers.update(snapshot, 3900)
	advance(1)
	for i, part in streetParts do
		if part.Name == "Kirtle" then first[i] = part.CFrame.Position end
	end
	advance(15)
	world.CurrentCamera = { CFrame = rb.CFrame.new(400, 5, 5000) }
	snapshot.watchReports = {}
	villagers.update(snapshot, 3916)
	local before = moves.VillageFolk
	advance(20)
	assert(moves.VillageFolk == before, "off-camera withdrawal moved parts")
	snapshot.watchReports = { watch }
	villagers.update(snapshot, 3936)
	world.CurrentCamera = nil
	advance(1)
	local seen = 0
	for i, at in first do
		seen += 1
		assert((streetParts[i].CFrame.Position - at).Magnitude < 0.01, "second alarm did not start from the errand")
	end
	assert(seen == 4)
	advance(15)
	for i in first do
		local at = streetParts[i].CFrame.Position - rb.Vector3.new(400, 0, 800)
		assert(at.Z < 61 and math.abs(math.abs(at.X) - 6) < 0.01, "second alarm left a walker in the market")
	end
	snapshot.watchReports = nil
	villagers.update(nil, 3952)
	assert(not next(callbacks) and #scene:GetChildren() == 0)
	print("PASS  repeat alarm after off-camera withdrawal, all four return to cover")
end

local function show(at: number, folk: boolean, horses: boolean)
	villagers.update(snapshot, at)
	herd.update(snapshot)
	local n = (if folk then 1 else 0) + (if horses then 1 else 0)
	assert(#scene:GetChildren() == n, "duplicate or orphaned town detail")
	assert((scene:FindFirstChild("VillageFolk") ~= nil) == folk, "wrong square")
	assert((scene:FindFirstChild("PaddockHerd") ~= nil) == horses, "wrong paddock")
	table.clear(moves)
	local count = 0
	for tick in callbacks do
		count += 1
		tick(0.5)
	end
	assert(count == n and (moves.VillageFolk or 0) == (if folk then 1 else 0), "villagers never walked")
	assert((moves.PaddockHerd or 0) == (if horses then 1 else 0), "paddock failed to move")
end
show(100, true, true)
local street = scene:FindFirstChild("VillageFolk")
local stable = scene:FindFirstChild("PaddockHerd")
local start = lead
show(101, true, true)
assert((lead - start).Magnitude > 0.1, "a heartbeat must advance the walker")
for i = 2, 60 do show(100 + i, true, true) end
assert(street == scene:FindFirstChild("VillageFolk") and stable == scene:FindFirstChild("PaddockHerd"))
snapshot.battleSessions = { { status = "open", defenderVillageId = other.id } }
show(170, true, true)
snapshot.battleSessions[1].defenderVillageId = home.id
show(171, false, true)
show(172, false, true)
snapshot.battleSessions = {}
show(173, true, true)
home.realmOfPower = 990
show(174, false, true)
local online = snapshot
snapshot = nil
show(175, false, false)
snapshot = online
show(176, false, true)
show(3773, false, true)
show(3774, true, true)
home.realmOfPower = 980
show(3774.5, true, true) -- reconnect must also preserve the cooldown
home.horses = 0
show(3775, true, false)
home.kingdomId, other.kingdomId = "them", "ours"
show(3776, true, true)
assert(math.abs(lead.X - 2400) < 200, "the old capital's street survived a transfer")
other.realmOfPower = 90
show(3777, false, true)
other.kingdomId, home.kingdomId = "them", "ours"
show(3778, true, false)
home.kingdomId = "them"
show(3779, false, false)
home.kingdomId, home.horses = "ours", 12
show(3780, true, true)
snapshot = nil
show(3781, false, false)
print("PASS  owner streets, paddock, 60 refreshes, siege, mourning, new capital and cleanup")

snapshot = online
show(3800, true, true)
for i, axis in { "x", "y" } do
	local oldStreet, oldStable = scene:FindFirstChild("VillageFolk"), scene:FindFirstChild("PaddockHerd")
	local before, grazing = lead, horse
	home[axis] += 1
	show(3800 + i, true, true)
	local delta = if axis == "x" then rb.Vector3.new(400, 0, 0) else rb.Vector3.new(0, 0, 400)
	assert((lead - before - delta).Magnitude < 0.01, "walkers stayed behind after capital moved")
	assert((horse - grazing - delta).Magnitude < 0.01, "herd stayed behind after capital moved")
	assert(oldStreet.Parent == nil and oldStable.Parent == nil, "old town still rendered")
end
home.x, home.y = 1, 2
show(3803, true, true)
home.realmOfPower = 970
show(3804, false, true)
snapshot = nil
show(3805, false, false)
snapshot = online
snapshot.world.id = "second"
show(3806, true, true) -- same capital ID in a new world
home.realmOfPower = 960
show(3807, false, true)
snapshot.kingdom.id, home.kingdomId = "new", "new"
show(3808, true, true) -- same capital ID under a new owner
snapshot.kingdom.id, home.kingdomId = nil, nil
show(3809, false, false)
snapshot.kingdom.id, home.kingdomId = "ours", "ours"
show(3810, true, true)
snapshot = nil
show(3811, false, false)
snapshot = online
home.realmOfPower = 950
show(3812, true, true) -- a loss across a gap is not one observed step
home.y = nil
show(3813, false, false)
home.y = 2
print("PASS  same-ID capital moved on both axes, mourning scoped to world and owner")
repeatAlarm()
