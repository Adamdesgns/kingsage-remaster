--!strict
-- Project actual ViewportFrame geometry with Lune. The real game-core
-- reports also drive this module in server/test/merlin-trial.test.ts.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local config = require("../src/shared/PracticeSiegeConfig")
local new, v = r.Instance.new, r.Vector3.new
local pulses = {}
local reduced = false
local function service(_, name)
	if name == "GuiService" then return { ReducedMotionEnabled = reduced } end
	assert(name == "TweenService", "Scene requested " .. name)
	return { Create = function(_, item, info, goal)
		return { Play = function()
			table.insert(pulses, { item = item, duration = info.duration, goal = goal })
		end }
	end }
end
local path = "roblox/src/client/RingFortVision.luau"
local vision = luau.load(fs.readFile(path), { debugName = path, environment = {
	CFrame = r.CFrame, Vector3 = r.Vector3, UDim2 = r.UDim2, Color3 = r.Color3, Instance = r.Instance, Enum = r.Enum,
	game = { GetService = service },
	TweenInfo = { new = function(duration, _, _, repeats, reverses)
		assert((repeats or 0) == 0 and not reverses)
		return { duration = duration }
	end },
} })()
local parent = new("Frame")
local border = new("UIStroke")
border.Parent = parent
local function report(crossing)
	return {
		{ phase = "approach", code = "towerFire", feature = "eastTower", squad = "riders" },
		{ phase = "wall", code = "objectiveWon", feature = "gate" },
		{ phase = "wall", code = "objectiveWon", feature = "westTower" },
		{ phase = "wall", code = "objectiveWon", feature = "eastTower" },
		{ phase = "wall", code = "enteredFort", squad = "vanguard", position = config.GATE },
		{ phase = "wall", code = if crossing == config.GATE then "enteredFort" else "blockedAtWall",
			squad = "riders", position = crossing },
		{ phase = "keep", code = if crossing == config.GATE then "siegeWon" else "siegeLost", feature = "keep" },
	}
end

local maxParts = 0
local function show(data, shown, width, pulse)
	local old = parent:FindFirstChild("RingFortVision")
	local n = #pulses
	vision.mount(parent, config, data, shown, width, pulse)
	local view = assert(parent:FindFirstChild("RingFortVision"), "Missing vision")
	assert(view ~= old and border.Parent == parent and #parent:GetChildren() == 2)
	assert(view:IsA("ViewportFrame") and not view.Active and view.LightColor.R > view.LightColor.B)
	assert(view.Size.X.Scale == 1 and view.Size.X.Offset == 0 and view.Size.Y.Offset <= 136)
	local camera = assert(view:FindFirstChildOfClass("Camera"))
	-- Lune exposes CurrentCamera through serialization only.
	local xml = r.serializeModel({ view }, true)
	local ref = assert(xml:match('<Ref name="CurrentCamera">([^<]+)</Ref>'))
	assert(ref == xml:match('<Item class="Camera" referent="([^"]+)"'))
	local height = view.Size.Y.Offset
	local focal = height / 2 / math.tan(math.rad(camera.FieldOfView / 2))
	local count = 0
	for _, part in view:GetDescendants() do
		if part == camera then continue end
		assert(part:IsA("BasePart") and part.Parent == view)
		assert(part.Anchored and not part.CanQuery and not part.CanCollide and not part.CanTouch)
		count += 1
		-- Include the terminal dimensions of the single expanding ring.
		local size = if part.Name == "Echo" then pulses[#pulses].goal.Size else part.Size
		for sx = -1, 1, 2 do
			for sy = -1, 1, 2 do
				for sz = -1, 1, 2 do
					local corner = part.CFrame:PointToWorldSpace(size * v(sx, sy, sz) / 2)
					local p = camera.CFrame:PointToObjectSpace(corner)
					assert(p.Z < 0 and math.abs(focal * p.X / p.Z) < width / 2
						and math.abs(focal * p.Y / p.Z) < height / 2, part.Name .. " clipped at " .. width)
				end
			end
		end
	end
	maxParts = math.max(maxParts, count)
	assert(count <= 66 and #pulses == n + (if pulse then 1 else 0))
	if pulse then
		local flash = pulses[#pulses]
		assert(flash.item == view.Echo and flash.duration > 0 and flash.duration < 1)
		assert(flash.goal.Transparency == 1 and flash.goal.Size.Y > view.Echo.Size.Y)
	else
		assert(not view:FindFirstChild("Echo"))
	end
	return view
end

for _, width in { 220, 256, 292, 328 } do
	local before = report(config.EAST_TOWER)
	local after = report(config.GATE)
	local closed = show(before, 1, width, false)
	local defender = closed.KeepPennon.Color
	assert(closed.GateBolt.CFrame.X == 0 and closed.EastFire and closed.WestFire)
	-- Indexing a future event here would expose the outcome during Echo.
	local short = setmetatable({after[1], after[2]}, {__index = function() error("Read past the cursor") end})
	local gate = show(short, 2, width, true)
	assert(gate.GateBolt.CFrame.X + gate.GateBolt.Size.X / 2 < 0 and gate.EastFire and gate.WestFire)
	assert(not gate:FindFirstChild("Riders") and not gate:FindFirstChild("Waylight"))
	local east = show(after, 4, width, true)
	assert(east.EastEmbers and east.WestEmbers and east.EastWall and east.EastTower)
	assert(not east:FindFirstChild("EastFire") and not east:FindFirstChild("Riders"))
	local vanguard = show(after, 5, width, false)
	assert(not vanguard:FindFirstChild("Riders") and not vanguard:FindFirstChild("Waylight"))
	local entered = show(after, 6, width, true)
	assert(entered.Riders.CFrame.Z < 0 and entered.Waylight and entered.HorseHead and not entered:FindFirstChild("WallStop"))
	assert(entered.KeepPennon.Color == defender, "Revealed victory before the last event")
	local full = show(after, 7, width, true)
	assert(full.KeepPennon.Color ~= defender and full.Riders.CFrame.Z < 0)
	local rewind = show(before, 7, width, true)
	assert(rewind.KeepPennon.Color == defender and rewind.WallStop and rewind.Riders.CFrame.X > 6
		and rewind.Riders.CFrame.Z > 2 and rewind.Waylight)
	local west = report(config.WEST_TOWER)
	west[3].code, west[4].code = "objectiveHeld", "objectiveHeld"
	local other = show(west, 6, width, true)
	assert(other.Riders.CFrame.X < -6 and other.WallStop and other.WestFire and other.EastFire)
	before[2].code = "objectiveSkipped"
	local shut = show(before, 4, width, false)
	assert(shut.GateBolt.CFrame.X == 0 and shut.EastEmbers and not shut:FindFirstChild("Riders"))
end
print(string.format("PASS  Ring Fort private projections, bolt, torch, pennons, Riders, rewind and pulse (%d parts max)", maxParts))

reduced = true
local count = #pulses
vision.mount(parent, config, report(config.GATE), 6, 292, true)
local still = assert(parent:FindFirstChild("RingFortVision"))
assert(still:FindFirstChild("Riders") and not still:FindFirstChild("Echo") and #pulses == count, "Reduced motion must retain riders without ripples")
reduced = false

local function reject(events, n)
	local count = #pulses
	vision.mount(parent, config, events, n, 292, true)
	assert(not parent:FindFirstChild("RingFortVision") and #parent:GetChildren() == 1 and border.Parent == parent)
	assert(#pulses == count, "Malformed report cast a spell")
end
reject(nil, 1)
for _, n in { 0, -1, 1.5, 0/0, math.huge, 8 } do reject(report(config.GATE), n) end
for _, point in { false, {}, {x = 0/0, y = 34}, {x = 50, y = 88}, {x = 900, y = 34} } do
	local bad = report(config.GATE)
	bad[6].position = point
	reject(bad, 6)
end
local inconsistent = report(config.GATE)
inconsistent[2].code = "objectiveHeld"
reject(inconsistent, 6)
inconsistent[3] = inconsistent[2]
reject(inconsistent, 3)
reject({false}, 1)
reject({{phase = "wall", code = "siegeWon"}}, 1)
print("PASS  Missing, malformed, contradictory and out-of-range events leave the ordinary map available")
