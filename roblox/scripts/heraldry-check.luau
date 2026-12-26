--!strict
-- Actual settlement geometry and clone boundaries, simulated client view.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local function noop() end
local modules: any = {
	Buildings = require("../src/shared/Buildings"), Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"), MarchPath = require("../src/shared/MarchPath"),
}
local container: any = {}
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local services: any = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"), Players = players }
local scene, gui = r.Instance.new("Folder"), r.Instance.new("PlayerGui")
local player = { Parent = players, UserId = 88, FindFirstChildOfClass = function(_, name)
	return if name == "PlayerGui" then gui else nil
end }
local warnings = 0
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = scene, game = { GetService = function(_, name) return services[name] end },
	script = { Parent = container }, require = function(name) return assert(modules[name], name) end,
	task = { spawn = noop, defer = function(fn, ...) fn(...) end }, print = noop, warn = function() warnings += 1 end,
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder" } do
	modules[name] = luau.load(fs.readFile("roblox/src/server/" .. name .. ".luau"), { environment = env })()
end
local home = { id = "home", name = "Court", isCapital = true, x = 19, y = 33, buildings = {}, kingdomId = "ours", stateVersion = 1 }
local away = { id = "away", name = "Hill", kingdomId = "other", x = 17, y = 45 }
for _, kind in modules.Buildings.ORDER do home.buildings[kind] = 14 end
modules.SettlementBuilder.onState(player, { world = { villages = { home, away } } }, "ours")
local source = assert(gui:FindFirstChild("SettlementDetail_home", true))
local function copy()
	local clone = source:Clone()
	clone:SetAttribute("PrivatePlayerGuiSource", nil)
	clone.Parent = scene.Settlements
	return clone
end
local clock, samples, allowed = 0, 0, true
local camera = { CFrame = source.GateBanner.CFrame }
local view: any = {
	CurrentCamera = camera,
	FindFirstChild = function(_, name) return scene:FindFirstChild(name) end,
	GetServerTimeNow = function() samples += 1; return clock end,
}
local tick: any
local run = { Heartbeat = { Connect = function(_, fn)
	assert(not tick)
	tick = fn
	return { Disconnect = function() tick = nil end }
end } }
local detail = copy()
local details = { home = detail }
local heraldry = luau.load(fs.readFile("roblox/src/client/Heraldry.luau"), { environment = env })()
local stop = heraldry.start(run, view, details, player.UserId, function(id) return allowed and id == home.id end)
local function sample(t: number)
	clock = t
	tick(0.1)
	assert(tick and warnings == 0, "cloth animation failed")
end
local still, fabric = {}, {}
local function record(root, private)
	for _, part in root:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		local name = part.Name
		local loose = name == "GateBanner" or name == "GateTowerBanner" or name == "AcademyBanner"
			or name == "HangingCloth" or name:match("^Stall%dTableSkirt$")
		table.insert(if private and loose then fabric else still, { part = part, frame = part.CFrame })
	end
end
for _, model in scene.Settlements:GetChildren() do record(model, model == detail) end
record(gui, false)
assert(#fabric == 9, "Unexpected settlement fabric inventory")
local function quiet(items)
	for _, item in items do assert(item.part.CFrame == item.frame, "moved " .. item.part.Name) end
end

local count = #detail:GetDescendants()
for _, item in fabric do
	local part, base = item.part, item.frame
	camera.CFrame = base
	local top = r.CFrame.new(0, part.Size.Y / 2, 0)
	local bottom = top:Inverse()
	local previous, minimum, maximum = nil, 100, 0
	for n = 0, 240 do
		sample(1780000000 + n / 15)
		local p = part.CFrame
		assert(((p * top).Position - (base * top).Position).Magnitude < 0.002, "pin drift")
		assert((p.XVector - base.XVector).Magnitude < 0.0001, "top edge twisted")
		local hem = (p * bottom).Position
		local shift = base:PointToObjectSpace(hem)
		assert(math.abs(shift.X) < 0.002 and shift.Z > 0 and shift.Z < 0.16 * part.Size.Y, "wrong axis")
		if part.Name == "AcademyBanner" then assert(shift.Z < 0.43, "hit the pediment") end
		if part.Name == "HangingCloth" then assert(hem.X > base.X, "market cloth did not lift east") end
		if previous then assert((hem - previous).Magnitude < 0.15, "cloth jerked") end
		previous = hem
		minimum, maximum = math.min(minimum, shift.Z), math.max(maximum, shift.Z)
	end
	assert(maximum - minimum > part.Size.Y * 0.015, "lost wind variation")
	local moved = part.CFrame
	sample(850)
	sample(1780000016)
	assert(part.CFrame == moved, "same instant, different pose")
	quiet(still)
end
assert(#detail:GetDescendants() == count, "animation added geometry")
print("PASS  nine pinned hems on the real town, 2169 time samples, unchanged posts, lighting, forge, shells and private source")

camera.CFrame = source.GateBanner.CFrame
local old = samples
for n = 1, 120 do clock = n / 120; tick(1 / 120) end
assert(samples - old <= 15 and samples - old >= 14, "unbounded sample rate")
allowed = false
sample(2)
quiet(fabric)
allowed = true
sample(3)
assert(detail.GateBanner.CFrame ~= source.GateBanner.CFrame)
view.CurrentCamera = nil
sample(4)
quiet(fabric)
view.CurrentCamera = camera
sample(5)
local replacement = copy()
details.home = replacement
sample(6)
quiet(fabric)
local base = source.GateBanner.CFrame
assert(replacement.GateBanner.CFrame ~= base)
for _, pair in { { "OwnerUserId", 99 }, { "VisibilityLayer", "Shell" }, { "Foreign", true },
	{ "VillageId", "away" }, { "PrivatePlayerGuiSource", true } } do
	local before = replacement:GetAttribute(pair[1])
	replacement:SetAttribute(pair[1], pair[2])
	sample(7)
	sample(8)
	assert(replacement.GateBanner.CFrame == base, "kept a revoked detail")
	replacement:SetAttribute(pair[1], before)
	sample(9)
	assert(replacement.GateBanner.CFrame ~= base)
end
camera.CFrame = base * r.CFrame.new(0, 0, 150)
sample(10)
assert(replacement.GateBanner.CFrame == base, "out of range")
camera.CFrame = base
sample(11)
stop()
stop()
assert(not tick and replacement.GateBanner.CFrame == base)
quiet(still)
print("PASS  15 Hz cap, ownership, offline, range, camera loss, replacement and stop")

-- A decorative failure must undo earlier poses and silence its own callback.
heraldry.start(run, view, details, player.UserId, function() return true end)
sample(12)
assert(replacement.GateBanner.CFrame ~= base)
view.GetServerTimeNow = function() error("clock unavailable") end
tick(0.1)
assert(not tick and warnings == 1 and replacement.GateBanner.CFrame == base)
print("PASS  optional wind failure restored the original cloth and disconnected")
