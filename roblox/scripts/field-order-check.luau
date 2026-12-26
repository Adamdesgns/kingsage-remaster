--!strict
-- Run the actual live field callbacks with disposable input, camera and
-- receipt doubles. No game service, accounts, real armies or HTTP.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local src = fs.readFile("roblox/src/client/init.client.luau")
local function section(a, b)
	local start = assert(src:find(a, 1, true), a)
	return src:sub(start, assert(src:find(b, start, true), b) - 1)
end
local controller = table.concat({
	"local inBattleView = false; local buildBattlePanel; local camera = workspace.CurrentCamera",
	section('local function refreshViewport()', 'banner:GetPropertyChangedSignal("Visible")'),
	section("local function makeLabel(", "-- The world stays visually quiet"),
	section("local connectionRevision =", "-- ---- war-table row"),
	"local callVisible = true; local restoreFieldCall = function() callVisible = not inBattleView end",
	section("local battleViewId:", "-- The one banner"),
	section("-- Reconnect the overhead view", "-- Check live orders on receipt"),
	"return enterBattle, exitBattle, buildBattlePanel, function() connectionRevision += 1 end, function() return callVisible end",
}, "\n")
local function signal()
	local signal = {}
	function signal:Connect(fn)
		assert(not self.fire, "listener leaked")
		self.fire = fn
		return { Disconnect = function() self.fire = nil end }
	end
	return signal
end
local input = {
	InputBegan = signal(), InputEnded = signal(), InputChanged = signal(), WindowFocusReleased = signal(),
	GetFocusedTextBox = function() return nil end,
}
local objects, calls, moves, rallies, messages = {}, {}, {}, {}, {}
local function new(class)
	local object = { ClassName = class, Activated = signal(), Visible = true }
	function object:Destroy() table.clear(objects) end
	table.insert(objects, object)
	return object
end
local function control(name)
	for _, item in objects do
		if item.Name == name or item.Text == name then return item end
	end
	error("Missing field control " .. name)
end
local function press(name) control(name).Activated.fire() end
local function ignore() end
local v, vec, cf = rb.Vector3.new, rb.Vector2.new, rb.CFrame.new
local clock = 100
local battle = { id = "ford", defenderVillageId = "end", attackerKingdomId = "ours", status = "open", openedAt = 90, acceptedOrders = 0 }
local config = luau.load(fs.readFile("roblox/src/shared/BattleConfig.luau"), {environment={Color3=rb.Color3}})()
local camera = { ViewportSize = vec(390, 844), CFrame = cf(), FieldOfView = 70 }
function camera:ViewportPointToRay(x, y)
	assert(x == 110 and y == 220)
	return { Origin = v(15, 100, 21), Direction = v(0, -1, 0) }
end
local swap, sizeChanged = signal(), signal()
function camera:GetPropertyChangedSignal(name) assert(name == "ViewportSize"); return sizeChanged end
local scene = {
	start = function() return true end, stop = ignore, observeOrders = ignore,
	center = function() return v(0,0,0) end, footAnchor = function() return v(0,0,34) end,
	renderedCount = function() return 150 end, squadLabel = tostring,
	orderSquad = function(id, point)
		table.insert(moves, { id, point })
		return config.toOrderSpace(point.X, point.Z, 0, 0)
	end,
	rallySquad = function(id) table.insert(rallies,id) end,
}
local root = { CFrame = cf(), IsA = function(_, kind) return kind == "BasePart" end }
local character = { FindFirstChild = function() return root end }
local nextReply, deferred = "accept", nil
local function invoke(_, request)
	table.insert(calls, request)
	if nextReply == "lost" then error("network interruption") end
	if nextReply == "late" then
		deferred = coroutine.running()
		coroutine.yield()
	end
	return { ok = nextReply ~= "denied", message = nextReply }
end
local latest = { status="online", snapshot={} }
local guiService = { GetGuiInset = function() return vec(0, 0), vec(0, 0) end, MenuIsOpen=false }
local env = {
	camera = camera, workspace = { CurrentCamera = camera, GetPropertyChangedSignal = function(_, key)
		assert(key == "CurrentCamera")
		return swap
	end }, gui = { Enabled = true }, GuiService = guiService,
	player = { Character = character }, UserInputService = input, BattleConfig = config, BattleScene = scene,
	Instance = { new = new }, Enum = rb.Enum, Color3 = rb.Color3, Vector2 = rb.Vector2, Vector3 = rb.Vector3,
	CFrame = rb.CFrame, UDim = rb.UDim, UDim2 = rb.UDim2, TimeUtil = { isoToEpoch = tonumber },
	os = { clock = function() return clock end }, nowServerSeconds = function() return clock end,
	battleById = function(id) return if id == battle.id then battle else nil end, villageById = function() return {} end,
	villageLabel = tostring, myKingdomId = function() return "ours" end, battleVerdict = function() return "Held" end,
	MerlinCouncil = { close = ignore }, exitTableView = ignore, refreshLocalPromptAvailability = ignore, refreshHudModeVisibility = ignore, latest = latest,
	OrderFeedback = { UNCERTAIN = "unknown" }, toast = function(line) table.insert(messages, line) end,
	queueCommand = { InvokeServer = invoke }, task = { spawn = function(fn) coroutine.wrap(fn)() end },
}
local path = "roblox/src/client/FieldTap.luau"
if fs.isFile(path) then env.FieldTap = luau.load(fs.readFile(path), {environment = env})() end
local enter, leave, rebuild, interrupt, callVisible = luau.load(controller, {environment=env})()
local function begin(kind, processed)
	local finger = { UserInputType = kind or rb.Enum.UserInputType.Touch, Position = v(110,220,0) }
	input.InputBegan.fire(finger, processed == true)
	return finger
end
local function release(finger, processed)
	finger.UserInputState = rb.Enum.UserInputState.End
	input.InputEnded.fire(finger, processed == true)
end
local function refuse(reason, change, restore)
	local n = #calls
	local finger = begin()
	if change then change(finger) end
	release(finger)
	if restore then restore() end
	assert(#calls == n, reason .. " spent a field order")
end
-- Enter from the War tab without activating the on-foot ribbon.
assert(enter(battle))
assert(not callVisible(), "table entry left the field call over the active camera")
leave()
assert(callVisible(), "leaving the field lost the call")
assert(enter(battle) and not callVisible())
local finger = begin()
assert(#calls == 0 and #moves == 0, "Touch-down spent an order before the player could pan")
finger.Position = v(138,220,0)
input.InputChanged.fire(finger)
finger.Position = v(110,220,0)
release(finger)
assert(#calls == 0, "Dragging back to the origin sent an order")
refuse("pinch", function() release(begin()) end)
refuse("focus loss", function() input.WindowFocusReleased.fire() end)
refuse("long press", function() clock += 1 end)
refuse("disconnect and recovery", interrupt)
refuse("camera replacement", function() env.workspace.CurrentCamera = {} end, function() env.workspace.CurrentCamera = camera end)
refuse("viewport rotation", function() camera.ViewportSize = vec(844,390) end, function() camera.ViewportSize = vec(390,844) end)
refuse("menu", function() guiService.MenuIsOpen = true end, function() guiService.MenuIsOpen = false end)
refuse("offline", function() latest.status = "offline" end, function() latest.status = "online" end)
refuse("resolved", function() battle.status = "resolved" end, function() battle.status = "open" end)
refuse("order count changed", function() battle.acceptedOrders = 1 end, function() battle.acceptedOrders = 0 end)
refuse("count changed and repainted", function() battle.acceptedOrders = 1; rebuild() end, function() battle.acceptedOrders = 0; rebuild() end)
refuse("posture switch", function() press("Walk the field") end, function() press("Overhead") end)
refuse("squad switch", function() press(config.SQUADS[2].label) end, function() press(config.SQUADS[1].label) end)
release(begin(nil, true))
release(begin(), true)
local cancelled = begin()
cancelled.UserInputState = rb.Enum.UserInputState.Cancel
input.InputEnded.fire(cancelled, false)
assert(#calls == 0)
battle.attackerKingdomId = "foreign"
rebuild()
refuse("defender")
assert(not control("Hint").Text:find("already settled"), "An open defense looks finished")
battle.attackerKingdomId = "ours"
rebuild()
print("PASS  field camera drag, pinch, UI, interruption, rotation, changed squad, defender and closed battle")
nextReply = "denied"
release(begin())
assert(#calls == 1 and #moves == 0 and messages[#messages] == "denied", "A refusal moved a squad")
nextReply = "lost"
release(begin())
assert(#calls == 2 and #moves == 0 and messages[#messages] == "unknown", "An uncertain order moved a squad")
nextReply = "accept"
release(begin(rb.Enum.UserInputType.MouseButton1))
local x, y = config.toOrderSpace(15, 21, 0, 0)
assert(#calls == 3 and #moves == 1 and calls[3].x == x and calls[3].y == y and calls[3].squad == moves[1][1])
assert(calls[3].battleId == battle.id and calls[3].kind == "battleOrder" and moves[1][2] == v(15,0,21))
assert(calls[3].expectedOrders == 0, "ground tap lost the observed order count")
press("Walk the field")
nextReply = "denied"
press("Rally")
assert(#rallies == 0, "A refusal started a rally")
nextReply = "accept"
press("Rally")
assert(#rallies == 1 and calls[#calls].kind == "battleRally" and calls[#calls].expectedOrders == 0)
release(begin())
assert(#moves == 2, "An intentional tap on foot was lost")
battle.acceptedOrders = 3
rebuild()
press("Fall back")
assert(calls[#calls].kind == "battleRetreat" and calls[#calls].expectedOrders == 3)
battle.acceptedOrders = 0
rebuild()
print("PASS  only accepted orders animate, reviewed count on ground, Rally and retreat, and no spend across refresh")
for _, boundary in { "reenter", "resolved", "reconnect", "offline" } do
	nextReply, deferred = "late", nil
	release(begin())
	assert(deferred and #moves == 2)
	if boundary == "reenter" then leave(); assert(enter(battle))
	elseif boundary == "resolved" then battle.status = "resolved"
	elseif boundary == "offline" then latest.status = "offline"
	else interrupt() end
	assert(coroutine.resume(deferred))
	assert(#moves == 2, "A late receipt moved the wrong scene after " .. boundary)
	battle.status, latest.status = "open", "online"
end
-- Resolve actual button bounds at the same inset-adjusted sizes the
-- battle panel receives. This is not a font or device measurement.
local firstCamera, firstSize = camera, sizeChanged
local interrupted = begin()
camera = table.clone(camera)
camera.CFrame = cf()
sizeChanged = signal()
env.workspace.CurrentCamera = nil
swap.fire()
env.workspace.CurrentCamera = camera
swap.fire()
assert(not firstSize.fire and sizeChanged.fire and camera.CFrame.Position == v(0,118,128))
local beforeSwap = #calls
release(interrupted)
assert(#calls == beforeSwap)
nextReply = "accept"
release(begin())
assert(#calls == beforeSwap + 1, "Replacement camera could no longer give orders")
local staleCharge, staleRetreat = control("Charge").Activated.fire, control("Fall back").Activated.fire
local n = #calls
press("Walk the field")
staleCharge()
staleRetreat()
assert(#calls == n, "Old panel sent an order")
local before = camera.CFrame
refuse("zoom", function() camera.CFrame *= cf(0,0,4) end, function() camera.CFrame = before end)
refuse("camera turn", function() camera.CFrame *= rb.CFrame.Angles(0,0.02,0) end, function() camera.CFrame = before end)
press("Overhead")
local function measure()
	local panel = control("BattlePanel")
	local function box(node)
		if node == env.gui then return 0, 0, camera.ViewportSize.X, camera.ViewportSize.Y end
		local x, y, w, h = box(node.Parent)
		local p = node.Position or rb.UDim2.fromOffset(0,0)
		local size = node.Size
		return x + p.X.Scale*w + p.X.Offset, y + p.Y.Scale*h + p.Y.Offset,
			size.X.Scale*w + size.X.Offset, size.Y.Scale*h + size.Y.Offset
	end
	local area = {}
	local left, top, width, height = box(panel)
	assert(top >= 48 and top + height <= camera.ViewportSize.Y - 8)
	for _, item in objects do
		if item.ClassName ~= "TextButton" then continue end
		local x, y, w, h = box(item)
		assert(w >= 44 and h >= 44, "Small battle button: " .. item.Text .. " " .. w .. " x " .. h)
		assert(x >= left and y >= top and x+w <= left+width+0.01 and y+h <= top+height)
		for _, prev in area do
			assert(x >= prev.x + prev.w or prev.x >= x+w or y >= prev.y+prev.h or prev.y >= y+h,
				"Overlapping controls " .. item.Text .. " and " .. prev.text)
		end
		table.insert(area, {x=x,y=y,w=w,h=h,text=item.Text})
	end
	return #area
end
guiService.GetGuiInset = function() return vec(0, 40), vec(0,0) end
for _, size in { vec(320,568), vec(360,780), vec(390,844), vec(568,320), vec(844,390), vec(1440,900) } do
	camera.ViewportSize = size
	rebuild()
	assert(measure() == 7)
	press("Walk the field")
	assert(measure() == 8)
	press("Overhead")
	battle.attackerKingdomId = "foreign"
	rebuild()
	assert(measure() == 1)
	battle.attackerKingdomId = "ours"
end
print("PASS  field controls at six viewport sizes on foot, overhead and in defense")
leave()
assert(camera.CameraType == rb.Enum.CameraType.Custom and firstCamera.CameraType == rb.Enum.CameraType.Scriptable)
assert(not input.InputBegan.fire and not input.InputChanged.fire and not input.InputEnded.fire and not input.WindowFocusReleased.fire)
print("PASS  delayed receipts after re-entry, settlement or reconnect, all field listeners released")

-- Sample the presentation path independently of the server heartbeat.
-- A faraway body must never drag the animated column to a field corner.
local movie = fs.readFile("roblox/src/client/BattleScene.luau")
local follow = movie:sub(assert(movie:find("-- RALLY (slice 2)", 1, true)),
	assert(movie:find("-- adaptive budget: measure", 1, true)) - 1)
local register = movie:match("function BattleScene%.rallySquad.-\nend")
local sample = { status = "open", center = v(400,0,600) }
local human = { Health = 100 }
function character:FindFirstChildOfClass(name) return if name == "Humanoid" then human else nil end
character.Parent = env.workspace
local animate = luau.load("local state, scene = field, field\n" .. assert(register) .. "\nreturn function()\n" .. follow .. "\nend",
	{ environment = { field = sample, BattleConfig = config, BattleScene = scene, Players = { LocalPlayer = env.player } } })()
local n = #moves
root.Position = v(400,3,600)
scene.rallySquad("archers")
animate()
assert(#moves == n + 1 and moves[#moves][1] == "archers")
root.Position = v(4500,3,7300)
animate()
assert(#moves == n + 1, "Returning home pulled the local rally to a distant corner")
root.Position = v(490,3,675)
animate()
assert(#moves == n + 2, "The real corner of the field must still work")
human.Health = 0
animate()
human.Health = 100
env.player.Character = table.clone(character)
animate()
assert(#moves == n + 2, "Dead or replaced character kept steering the squad")
scene.rallySquad("archers")
animate()
assert(#moves == n + 3)
sample.status = "resolved"
animate()
assert(#moves == n + 3, "A closed field still accepted local movement")
print("PASS  visible rally freezes outside the field, on death, on replacement and after settlement")

-- Run the actual scene with real part offsets and the same narrow panel.
-- A participant learns only the total from the battle row. The salute does
-- not identify which squad, which order, or where the attacker pointed.
do
	local world = rb.Instance.new("Workspace")
	local beat, batches = signal(), 0
	local parts = {}
	rb.implementMethod("Workspace", "BulkMoveTo", function(_, items, poses, mode)
		assert(#items == 2 * 6 + 9 and #items == #poses and mode == rb.Enum.BulkMoveMode.FireCFrameChanged)
		batches += 1
		for i, part in items do parts[part.Name] = poses[i] end
	end)
	local shared = { WaitForChild = function(self, key) return if key == "WorldShared" then self else key end }
	local services = { ReplicatedStorage = shared, GuiService = guiService, RunService = { Heartbeat = beat },
		Players = { LocalPlayer = { CharacterRemoving = signal() } } }
	local modules = { BattleConfig = config, Config = require("../src/shared/Config"),
		BattlefieldDressing = require("../src/shared/BattlefieldDressing") }
	local runtime = { game = { GetService = function(_, key) return assert(services[key]) end },
		workspace = world, Instance = rb.Instance, Enum = rb.Enum, Color3 = rb.Color3, Vector3 = rb.Vector3,
		CFrame = rb.CFrame, Random = { new = function() return {} end }, require = function(name) return assert(modules[name]) end }
	modules.SoldierBuild = luau.load(fs.readFile("roblox/src/shared/SoldierBuild.luau"), { environment = runtime })()
	local actual = luau.load(movie, { environment = runtime, debugName = "BattleScene" })()
	scene.start, scene.stop, scene.observeOrders = actual.start, actual.stop, actual.observeOrders
	local function pose(dt, expected)
		local before = batches
		beat.fire(dt)
		assert(batches == before + 1 and actual.renderedCount() == 2)
		for _, squad in config.SQUADS do
			local pole = parts[squad.id .. "BannerPole"]
			local tip = parts[squad.id .. "BannerFinial"]
			local foot = pole.Position - pole.RightVector * 5.5
			local angle = if squad.id == "vanguard" then expected else 0
			assert(math.abs(foot.Y) < 0.001 and math.abs(tip.Y - 11.15 * math.cos(math.rad(angle))) < 0.001,
				squad.id .. " unexpected standard height " .. tip.Y)
			assert((tip.Position - foot - pole.RightVector * 11.15).Magnitude < 0.001)
		end
	end
	camera.ViewportSize = vec(320, 568)
	battle.attackerArmy, battle.defenderArmy = { axe = 1 }, { spear = 1 }
	battle.attackerKingdomId, battle.defenderKingdomId = "foreign", "third"
	assert(not enter(battle) and not beat.fire, "bystander entered a private field")
	local issued = #calls
	for _, attack in { false, true } do
		battle.attackerKingdomId = if attack then "ours" else "foreign"
		battle.defenderKingdomId = if attack then "foreign" else "ours"
		battle.status, battle.acceptedOrders = "open", 1
		assert(enter(battle))
		local frame = camera.CFrame
		pose(0.4, 0)
		if not attack then assert(control("Hint").Text == "Attacker: 1 order" and measure() == 1) end
		battle.acceptedOrders = 3
		rebuild()
		pose(0.2, 13)
		rebuild()
		pose(0.2, 26)
		if attack then assert(control("Heading").Text:find("2 orders left") and measure() == 7)
		else assert(control("Hint").Text == "Attacker: 3 orders" and measure() == 1) end
		battle.acceptedOrders = 2
		rebuild()
		pose(0.41, 0)
		battle.acceptedOrders = 3
		rebuild()
		pose(0.4, 0)
		guiService.ReducedMotionEnabled = true
		battle.acceptedOrders = 4
		rebuild()
		pose(0.4, 0)
		if not attack then assert(control("Hint").Text == "Attacker: 4 orders") end
		guiService.ReducedMotionEnabled = false
		latest.status = "offline"
		rebuild()
		battle.acceptedOrders, latest.status = 5, "online"
		rebuild()
		pose(0.4, 0)
		assert(camera.CFrame == frame and #calls == issued and not battle.outcome)
		leave()
		assert(not beat.fire and #world:GetChildren() == 0)
	end
	print("PASS  one standard dips for confirmed attack orders on either side, silent join, reconnect, reduced motion and private seats")
end
