--!strict
-- Actual crossing, water, visibility gate and EmberSky phase with simulated
-- camera, UI, commands and time. No Studio raster or device timing evidence.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local v, cf, e = r.Vector3.new, r.CFrame.new, r.Enum
local function noop() end
local function signal()
	local s: any = {}
	function s:Connect(callback)
		assert(not self.listener)
		self.listener = callback
		return { Disconnect = function() self.listener = nil end }
	end
	function s:fire(...) assert(self.listener)(...) end
	return s
end
local modules: any = { Config = require("../src/shared/Config"), MarchPath = require("../src/shared/MarchPath") }
local container = { WaitForChild = function(self, key) return if key == "WorldShared" then self else key end }
local services: any = { UserInputService = {
	GetFocusedTextBox = function(self) return self.typing end }, GuiService = { ReducedMotionEnabled = false }, Lighting = {ClockTime = 12}, VRService = { VREnabled = false } }
local env: any = {
	game = { GetService = function(_, key) return services[key] or container end }, script = { Parent = container },
	require = function(key) return assert(modules[key]) end, Instance = r.Instance,
	Vector3 = r.Vector3, CFrame = r.CFrame, Color3 = r.Color3, Enum = e,
	ColorSequence = r.ColorSequence, NumberSequence = r.NumberSequence, NumberSequenceKeypoint = r.NumberSequenceKeypoint,
}
local function load(name)
	local file = "roblox/src/" .. name .. ".luau"
	return luau.load(fs.readFile(file), { debugName = file, environment = env })()
end
modules.WorldStyle = load("server/WorldStyle")
local wild = r.Instance.new("Folder")
local road = load("server/SaltmarshRoad")
assert(road.build({ { id = "village-1-capital", x = 19, y = 33 }, { id = "village-freehold-3", x = 18, y = 44 } }, wild))
local crossing = wild.SaltmarshCauseway
local tower, blade = crossing.Watchtower, crossing.FerrymansChair.OarBlade
for _, p in wild:GetDescendants() do if p:IsA("BasePart") then p.Position = p.CFrame.Position end end
assert(tower.CanQuery and not blade.CanQuery)

load("server/SaltmarshBanks").build(crossing.StoneCrossing.CFrame, wild)
local bridge, boat = crossing.StoneCrossing, crossing.SaltmarshLanding.PuntFloor
local pool
for _, part in crossing:GetChildren() do
	if part.Name == "Shallows" and part.Size.Y > 180 then pool = part end
end
local sky = load("client/EmberSky")
local created, warnings, broken = 0, 0, false
env.Instance = {new = function(kind)
	created += 1
	if broken and kind == "Beam" then error("missing mist") end
	return r.Instance.new(kind)
end}
env.warn = function(msg)
	assert(msg:find("missing mist", 1, true), msg)
	warnings += 1
end
local current = load("client/SaltmarshCurrent")
local function view(x, y, z, tx, ty, tz)
	return bridge.CFrame * r.CFrame.lookAt(v(x,y,z), v(tx,ty,tz))
end
local live: any = { CFrame = view(48,5.2,32, 29,1,-11), CameraType = e.CameraType.Custom, FieldOfView = 64,
	ViewportSize = r.Vector2.new(960,540) }
local camera = setmetatable({}, {__index = live, __newindex = function() error("camera was changed") end})
local beat, sync, clock, moves = signal(), signal(), 274, 0
local world: any = {
	CurrentCamera = camera, FindFirstChild = function(_, key) assert(key == "Wilderness"); return wild end,
	GetServerTimeNow = function() return clock end,
	BulkMoveTo = function(_, parts, poses, mode)
		assert(#parts == 20 and #poses == 20 and mode == e.BulkMoveMode.FireCFrameChanged)
		moves += 1
		for i, part in parts do part.CFrame = poses[i] end
	end,
}
local ledger = {Visible = false, IsA = function(_, key) return key == "GuiObject" end}
local gui = {Enabled = true, FindFirstChild = function(_, key) assert(key == "Herald"); return ledger end}
local source = fs.readFile("roblox/src/client/init.client.luau")
local function slice(a,b)
	local first = assert(source:find(a,1,true))
	return source:sub(first,assert(source:find(b,first,true))-1)
end
local stop
local story = false
local client: any = {
	workspace = world, RunService = {Heartbeat = beat}, gui = gui, GuiService = services.GuiService, UserInputService = services.UserInputService, latest = {},
	stateSync = { OnClientEvent = sync }, holding = {}, banner = {}, holdingLabel = {}, outdatedModal = {}, battleCall = {},
	MerlinCouncil = { isOpen = function() return story end }, refreshLocalPromptAvailability = noop, interruptStory = noop,
	MarchColumns = { update = noop }, Paddock = { update = noop }, Villagers = { update = noop }, nowServerSeconds = noop,
	refreshSmithy = noop, announceNewReports = noop, refreshHud = noop,
	attach = function(name, start)
		assert(name == "SaltmarshCurrent"); stop = start(current)
	end,
}
local setMode = luau.load("local inTableView, inBattleView = false, false\n"
	.. slice("local function openBattle(): any", "practiceReady = function")
	.. slice("local clearForLens = false", "-- Cosmetic modules mount")
	.. slice("local function viewingMarsh()", 'attach("MerlinActing"')
	.. slice('attach("SaltmarshCurrent"', 'for _, effect in')
	.. "\nreturn function(a,b) inTableView, inBattleView = a,b end", { environment = client })()
local normal = { status = "online", snapshot = {} }
local function active()
	local group = wild:FindFirstChild("SaltmarshCurrent")
	local lit, peak = 0, 0
	if group then
		for _, item in group:GetDescendants() do
			if item:IsA("Beam") and item.Enabled then
				lit += 1
				for _, key in item.Transparency.Keypoints do peak = math.max(peak, 1-key.Value) end
			end
		end
	end
	return lit, peak
end
local function step(delta)
	services.Lighting.ClockTime = sky.sample(clock).hour
	beat:fire(delta or 0.1)
end
local function group() return wild:FindFirstChild("SaltmarshCurrent") end
-- No extra hook, private read or part for an ordinary walk. Dawn follows
-- current local sky, even if the sky itself has fallen behind the clock.
clock = 963
sync:fire(normal)
step(0.5)
local sheet = assert(group())
assert(created == 21 and #sheet:GetChildren() == 20)
for _, sample in {0, 166, 220, 386, 963, 1695, 1840} do
	clock = sample
	step()
	assert(active() == 0 and created == 21)
end
clock = 274
local normalSize = live.ViewportSize
for _, size in {{280,560},{320,640},{390,844},{844,390}} do
	live.ViewportSize = r.Vector2.new(size[1], size[2])
	step()
	assert(active() == 0 and created == 21)
end
live.ViewportSize = normalSize
services.GuiService.ReducedMotionEnabled = true
local before = moves
step(1)
step(1)
assert(active() == 0 and created == 21 and before == moves)
services.GuiService.ReducedMotionEnabled = false
step(0.5)
local lit, peak = active()
assert(lit == 9 and peak > 0.06 and peak < 0.07 and created == 36)
local links, ribbons, eddies, spans = 0, {}, {}, {}
local function sample(beam, t)
	local root = beam.Parent.CFrame
	local a, b = root*beam.Attachment0.CFrame, root*beam.Attachment1.CFrame
	local x = a.Position + a.XVector * beam.CurveSize0
	local y = b.Position - b.XVector * beam.CurveSize1
	local u = 1-t
	return a.Position*u^3 + x*(3*t*u*u) + y*(3*t*t*u) + b.Position*t^3
end
for _, item in sheet:GetDescendants() do
	if item:IsA("Beam") then
		assert(item.Texture == "" and item.FaceCamera and item.Segments == 12 and item.LightEmission == 0)
		assert(item.Attachment0.Parent == item.Parent and item.Attachment1.Parent == item.Parent)
		assert(item.Width0 > 0 and item.Width1 < 1.3)
		assert(item.Transparency.Keypoints[1].Value == 1 and item.Transparency.Keypoints[7].Value == 1)
		if item.Width1 > 1 then table.insert(spans, item) end
		table.insert(ribbons, item)
	elseif item:IsA("Attachment") then
		links += 1
	else
		assert(item:IsA("BasePart") and item.Anchored and not item.CanTouch and not item.CanQuery and not item.CanCollide and not item.CastShadow)
		if item.Name == "Eddy" and boat.CFrame:PointToObjectSpace(item.CFrame.Position).X > 8 then table.insert(eddies,item) end
	end
end
assert(#spans == 3 and #eddies == 2 and #ribbons == 9 and links == 6)
local visible, curls, wraps, prev, prior = 0, 0, 0, {}, {}
before = moves
for i = 1, 240 do
	clock += 1/15
	step(1/15)
	assert(group() == sheet and created == 36 and moves == before+i)
	for _, beam in spans do
		local center = beam.Parent.CFrame.Position
		if prev[beam] and (center - prev[beam]).Magnitude > 0.22 then
			assert(not beam.Enabled and not prior[beam], "visible jump upstream")
			wraps += 1
		end
		prev[beam], prior[beam] = center, beam.Enabled
		for n = 0, 12 do
			local t = n/12
			local p = sample(beam,t)
			local radius = (beam.Width0*(1-t)+beam.Width1*t)/2
			local q = bridge.CFrame:PointToObjectSpace(p)
			local water = pool.CFrame:PointToObjectSpace(p)
			assert(q.Y+radius < 1.65 and q.Y-radius > 0.11 and q.X-radius > 16 and q.Z-radius > -17,
				"mist touched water, approach or soldier, or climbed over the rail: "..tostring(q))
			assert(((math.abs(water.Y)+radius)/91)^2 + ((math.abs(water.Z)+radius)/23.5)^2 < 1, "mist drifted off the water")
			local hull = boat.CFrame:PointToObjectSpace(p)
			assert(hull.Z-radius > 3.45, "entered the boat")
		end
		local eye = camera.CFrame:PointToObjectSpace(center)
		if beam.Enabled and eye.Z < -2 and math.abs(eye.X/eye.Z) < .85 and math.abs(eye.Y/eye.Z) < .45 then
			visible += 1
		end
	end
	for _, crest in eddies do
		local p = camera.CFrame:PointToObjectSpace(crest.CFrame.Position)
		if crest.Transparency < 0.7 and p.Z < -2 and math.abs(p.X/p.Z) < .85 and math.abs(p.Y/p.Z) < .45 then
			curls += 1
		end
	end
end
assert(wraps >= 3 and visible > 180 and curls > 80)
print("PASS  three feathered wisps, two existing stern eddies, 240 steps, 20-part shared batch, water footprint and invisible wraps")

-- Real client gates. Keep the water running when only the extra mist is unsafe.
local original = live.CFrame
clock = 274
step()
assert(active() == 9)
for _, case in {
	{ledger, "Visible", true}, {client.battleCall, "Visible", true}, {services.GuiService, "MenuIsOpen", true},
	{services.UserInputService, "typing", true}, {live, "CameraType", e.CameraType.Scriptable},
	{live, "CFrame", view(42,1.4,20, 30,1,-10)}, {live, "CFrame", view(25,7,-107, 29,13,44)},
	{live, "CFrame", view(26,45,-11, 21,1,-5)}, {services.VRService, "VREnabled", true},
	{live, "ViewportSize", r.Vector2.new(320,620)}, {services.GuiService, "ReducedMotionEnabled", true},
} do
	local target, key = case[1], case[2]
	local old = target[key]
	target[key] = case[3]
	step()
	assert(group() == sheet and active() == 0, key)
	target[key] = old
	step(0.5)
	assert(active() == 9 and created == 36, key)
end
for _, beam in spans do
	local p = beam.Parent.CFrame.Position
	live.CFrame = r.CFrame.lookAt(p+v(0,4,0), boat.CFrame.Position)
	step()
	assert(not beam.Enabled, "entered close camera")
end
live.CFrame = original
for _, payload in {
	{status = "online", snapshot = {watchReports = {{}}}},
	{status = "online", snapshot = {battleSessions = {{status = "open"}}}},
	{status = "online", snapshot = {marches = {{status = "awaiting_battle"}}}},
	{status = "online", snapshot = {}, sessionError = "test"}, {status = "online"},
} do
	sync:fire(payload)
	step()
	assert(active() == 0 and group() == sheet)
	sync:fire(normal)
	step()
	assert(active() == 9)
end
story = true
step()
assert(active() == 0)
story = false
step()
assert(active() == 9)
clock = 963
step()
assert(active() == 0 and created == 36)
print("PASS  local dawn, quiet input, alert priority, opening the story, daybreak, camera clearance, reduced motion and small screens")

clock = 274
for _, mode in {{true,false}, {false,true}} do
	setMode(mode[1],mode[2])
	step()
	assert(not group())
	setMode(false,false)
	step(0.5)
	assert(active() == 9)
end
sync:fire({status = "offline", snapshot = {}})
step()
assert(not group())
sync:fire(normal)
step(0.5)
assert(active() == 9)
local old = group()
local parent = boat.Parent
boat.Parent = nil
step()
assert(not group() and not old.Parent)
boat.Parent = parent
step(0.5)
assert(group() ~= old and active() == 9)
local washed = group()
world.CurrentCamera = nil
step()
assert(not group() and not washed.Parent)
world.CurrentCamera = camera
broken = true
step(0.5)
assert(group() and active() == 0 and warnings == 1)
before = moves
step()
assert(moves == before+1 and active() == 0 and warnings == 1, "a failed ribbon stopped the water")
stop()
stop()
assert(not group() and not beat.listener)
print("PASS  walk-only visibility, stream and camera loss, independent error recovery and cleanup")
