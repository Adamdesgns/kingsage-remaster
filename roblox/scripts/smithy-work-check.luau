--!strict
-- Drive the owner-only animation with a real-shaped private job, a synthetic
-- server clock and replaceable models. No network, Studio or game saves.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local tick: any = nil
local connections = 0
local heartbeat = {}
function heartbeat:Connect(callback)
	assert(not tick, "two active loops")
	tick = callback
	connections += 1
	return { Disconnect = function() tick = nil end }
end
local env = {
	game = { GetService = function(_, name)
		if name == "RunService" then return { Heartbeat = heartbeat } end
		return { WaitForChild = function(self, child) return if child == "TimeUtil" then child else self end }
	end },
	require = function(name) assert(name == "TimeUtil"); return { isoToEpoch = tonumber } end,
	Color3 = r.Color3, CFrame = r.CFrame, Vector3 = r.Vector3,
}
local animation = luau.load(fs.readFile("roblox/src/client/SmithyWork.luau"), { environment = env })()
local owner = 27
local clock = 101
local function now() return clock end
local function privateDetail(id, player)
	local model = r.Instance.new("Model")
	model:SetAttribute("OwnerUserId", player)
	model:SetAttribute("VisibilityLayer", "OwnerDetail")
	model:SetAttribute("VillageId", id)
	local building = r.Instance.new("Model")
	building.Name, building.Parent = "B_smithy", model
	building:SetAttribute("Level", 2)
	building:SetAttribute("VillageId", id)
	local bellows = r.Instance.new("Part")
	bellows.Name, bellows.Parent = "Bellows", building
	bellows.Size, bellows.CFrame = r.Vector3.new(5, 2, 4), r.CFrame.new(-10, 2, 29) * r.CFrame.Angles(0, 0.35, 0)
	local hearth = r.Instance.new("Part")
	hearth.Name, hearth.Parent = "ForgeHearth", building
	hearth.Color = r.Color3.fromRGB(44, 47, 52)
	model.Parent = r.Instance.new("Folder")
	return model, bellows, hearth
end
local home, bellows, hearth = privateDetail("home", owner)
local other, otherBellows = privateDetail("far", 9)
local details = { home = home, far = other }
local job = { id = "research-1", villageId = "home", kingdomId = "mine", startedAt = "100", completesAt = "110" }
local state = {
	kingdom = { id = "mine" }, researchJobs = { job }, world = { villages = {
		{ id = "home", kingdomId = "mine", buildings = { smithy = 2 } },
		{ id = "far", kingdomId = "other", buildings = { smithy = 3 } },
	} },
}
local base, tint = bellows.CFrame, hearth.Color
local function update() animation.update(state, details, owner, now) end
local function quiet()
	assert(not tick and bellows.CFrame == base and hearth.Color == tint and otherBellows.CFrame == base)
end
update()
assert(tick and connections == 1 and hearth.Color ~= tint and bellows.CFrame ~= base)
local moved = bellows.CFrame
for _ = 1, 20 do update() end
assert(connections == 1 and bellows.CFrame == moved, "heartbeat reset the stroke")
clock = 101.5
tick(0.1)
assert(bellows.CFrame ~= moved and bellows.CFrame.Position.Y < base.Position.Y)
clock = 101
tick(0.1)
assert(bellows.CFrame == moved, "an identical server instant must give the same pose")
clock = 110
tick(0.1)
quiet()
clock = 101
update()
state.world.villages[1].kingdomId = "other"
update()
quiet()
state.world.villages[1].kingdomId = "mine"
job.villageId = "far"
update()
quiet()
job.villageId = "home"
job.kingdomId = "other"
update()
quiet()
job.kingdomId = "mine"
update()
local replacement, nextBellows, nextHearth = privateDetail("home", owner)
details.home = replacement
update()
assert(bellows.CFrame == base and hearth.Color == tint and nextBellows.CFrame == moved)
animation.update(nil, details, owner, now)
assert(nextBellows.CFrame == base and nextHearth.Color == tint)
quiet()
details.home = home
for _, start in { "bad", "102", "110" } do
	job.startedAt = start
	update()
	quiet()
end
job.startedAt = "100"
update()
state.researchJobs = {}
update()
quiet()
state.researchJobs = { job }
update()
home.Parent = nil
tick(0.1)
quiet()
print("PASS  private smithy follows accepted research, synced time, ownership, replacement and cleanup")

-- Exercise the actual connection gate and verify every owner-model change
-- and state update reaches the same animation entry point.
local client = fs.readFile("roblox/src/client/init.client.luau")
local function slice(first, last)
	local start = assert(client:find(first, 1, true))
	return client:sub(start, assert(client:find(last, start, true)) - 1)
end
local latest = { status = "online", snapshot = state, outdated = false }
local sync = luau.load(slice("local function refreshSmithy()", "local function setShellVisible") .. "return refreshSmithy", {
	environment = { SmithyWork = animation, latest = latest, localDetails = details, player = { UserId = owner }, nowServerSeconds = now },
})()
home.Parent = r.Instance.new("Folder")
sync()
assert(tick and bellows.CFrame == moved)
latest.status = "offline"
sync()
quiet()
latest.status = "online"
sync()
assert(tick)
latest.outdated = true
sync()
quiet()
for _, code in {
	slice("local function installPrivateDetail", "local function watchShell"),
	slice("local function bindPrivateFolder", "local folder = workspace:WaitForChild"),
	slice("stateSync.OnClientEvent:Connect", "print("),
} do assert(code:find("refreshSmithy()", 1, true)) end
local builder = fs.readFile("roblox/src/server/SettlementBuilder.luau")
local smithy = assert(builder:match('elseif building == "smithy" then(.-)elseif building == "timber"'))
assert(smithy:find('add("ForgeHearth"', 1, true) and smithy:find('add("Bellows"', 1, true))
print("PASS  clone installation, revocation and connection updates drive the same local smithy")
