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
local world = {
	BulkMoveTo = function(_, parts, poses)
		assert(#parts == #poses and #parts > 0)
		local folder = parts[1].Parent
		assert(folder.Parent ~= nil and folder:GetAttribute("VisualPartCount") == #parts)
		moves[folder.Name] = (moves[folder.Name] or 0) + 1
		if folder.Name == "VillageFolk" then lead = poses[1].Position end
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
local snapshot: any = { world = { villages = { other, home } }, kingdom = { id = "ours" }, battleSessions = {} }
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
show(3773, false, true)
show(3774, true, true)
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
