--!strict
-- Real public geometry, client eligibility, input and lens math. Camera,
-- signals, occlusion result and UI are simulated, not device evidence.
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
local services: any = { UserInputService = { WindowFocusReleased = signal(), WindowFocused = signal(),
	GetFocusedTextBox = function(self) return self.typing end }, GuiService = {}, VRService = { VREnabled = true } }
local env: any = {
	game = { GetService = function(_, key) return services[key] or container end }, script = { Parent = container },
	require = function(key) return assert(modules[key]) end, Instance = r.Instance,
	Vector3 = r.Vector3, CFrame = r.CFrame, Color3 = r.Color3, Enum = e, RaycastParams = { new = function() return {} end },
	Vector2 = r.Vector2, UDim2 = r.UDim2, UDim = r.UDim,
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
local h = { CameraOffset = v(0,0,0), Health = 100, MoveDirection = v(0,0,0) }
local root: any = { Position = v(4184,2,8089), AssemblyLinearVelocity = v(0,0,0),
	IsA = function(_, kind) return kind == "BasePart" end, IsDescendantOf = function(_, world) return world == env.workspace end }
local character = { FindFirstChild = function() return root end, FindFirstChildOfClass = function() return h end }
root.Parent = character
local player: any = { Character = character, CharacterRemoving = signal() }
local eye = v(4184,4,8091.5)
local view = r.CFrame.lookAt(eye, tower.Position + v(1,8,0))
local live: any = { CFrame = view, CameraSubject = h, CameraType = e.CameraType.Custom, FieldOfView = 70,
	FieldOfViewMode = e.FieldOfViewMode.Vertical, ViewportSize = r.Vector2.new(360,780) }
local writes, rays, blocked = 0, 0, false
local camera = setmetatable({}, { __index = live, __newindex = function(_, key, value)
	assert(key == "FieldOfView", "lens took over the controller")
	live.FieldOfView = value
	writes += 1
end })
local replaced, beat, sync = signal(), signal(), signal()
local world: any = {
	CurrentCamera = camera, FindFirstChild = function(_, key) return if key == "Wilderness" then wild else nil end,
	GetPropertyChangedSignal = function(_, key) assert(key == "CurrentCamera"); return replaced end,
	Raycast = function(_, start, vector, params)
		assert(start == eye and (start+vector-tower.Position).Magnitude < 0.01)
		assert(params.FilterType == e.RaycastFilterType.Exclude and params.FilterDescendantsInstances[1] == character)
		rays += 1
		return { Instance = if blocked then blade else tower }
	end,
}
env.workspace = world
local ledger = { Visible = false, IsA = function(_, key) return key == "GuiObject" end }
local gui = { Enabled = true, FindFirstChild = function(_, key) assert(key == "Herald"); return ledger end }
local location = { Visible = true, Parent = gui, ZIndex = 3, Destroying = signal() }
local button: any = nil
env.Instance = { new = function(kind)
	if kind == "UICorner" then return {} end
	assert(kind == "TextButton" and not button)
	button = { Activated = signal(), InputBegan = signal(), Destroy = function(self) self.Parent = nil end }
	return button
end }
local lens = load("client/SaltmarshLens")
local run = { Heartbeat = beat }
lens.start(player, world, run, location, function() return true end)()
assert(not button and not beat.listener and writes == 0, "VR enabled the lens")
services.VRService.VREnabled = false

-- Run the same state gate and mount as the real client. An alert must
-- take priority even before the battle banner is drawn.
local function walkSource(source: string): string
	-- Keep literal boundaries, including the blank line before print, on autocrlf checkouts.
	source = source:gsub("\r\n", "\n")
	local function slice(a: string, b: string): string
		local first = assert(source:find(a,1,true), "Missing client start: " .. a)
		local last = assert(source:find(b,first,true), "Missing client boundary after " .. a)
		return source:sub(first,last-1)
	end
	return slice("local function openBattle(): any", "practiceReady = function")
		.. slice("local clearForLens = false", "-- Cosmetic modules mount")
		.. slice('local function mountWalkView(', '\nend\n\nprint(')
end
local source = fs.readFile("roblox/src/client/init.client.luau")
local excerpt = walkSource(source)
local lf = source:gsub("\r\n", "\n")
local crlf = lf:gsub("\n", "\r\n")
assert(walkSource(lf) == excerpt and walkSource(crlf) == excerpt, "Checkout changed the lens fixture")
print("PASS  LF and CRLF extract identical client battle, readiness and walk code")
local stop
local story = false
local client: any = {
	player = player, workspace = world, RunService = run, gui = gui, locationLabel = location, latest = {},
	stateSync = { OnClientEvent = sync }, holding = {}, banner = {}, holdingLabel = {}, outdatedModal = {}, battleCall = {},
	MerlinCouncil = { isOpen = function() return story end }, refreshLocalPromptAvailability = noop, interruptStory = noop,
	MarchColumns = { update = noop }, Paddock = { update = noop }, Villagers = { update = noop }, nowServerSeconds = noop,
	refreshSmithy = noop, announceNewReports = noop, refreshHud = noop,
	attach = function(name, start)
		if name == "SaltmarshLens" then stop = start(lens) else assert(name == "ShoulderView") end
	end,
}
local setMode = luau.load("local inTableView, inBattleView = false, false\n"
	.. excerpt
	.. "\nreturn function(a,b) inTableView, inBattleView = a,b end", { environment = client })()
local normal = { status = "online", snapshot = {} }
local function press() button.Activated:fire() end
local function open()
	beat:fire(0.21)
	assert(button.Visible and live.FieldOfView == 70 and button.Text:find("Look closer"))
	press()
	beat:fire(0.16)
	assert(math.abs(live.FieldOfView-63) < 0.001)
	beat:fire(0.16)
	assert(live.FieldOfView == 56 and button.Text:find("Wide view"))
end
local function released()
	assert(live.FieldOfView == 70 and not button.Visible, "missed camera handoff")
end
beat:fire(1)
press()
assert(not button.Visible and rays == 0 and writes == 0 and button.Parent == location and button.Size.Y.Offset >= 44)
sync:fire(normal)
for _ = 1, 60 do beat:fire(1/60) end
assert(button.Visible and writes == 0 and rays <= 6, "automatic zoom or costly idle checks")
local function touch()
	local finger = { UserInputType=e.UserInputType.Touch }
	if button.InputBegan.listener then button.InputBegan:fire(finger) end
	return finger
end
for _,hz in {30,60} do
	local function waitForOffer()
		for _=1,hz do beat:fire(1/hz) end
		assert(button.Visible and button.Text:find("Look closer") and live.FieldOfView==70)
	end
	for _,handoff in {"camera","respawn","alert","move"} do
		waitForOffer()
		local old = touch()
		if handoff=="camera" then
			world.CurrentCamera = setmetatable({},getmetatable(camera))
			replaced:fire()
		elseif handoff=="respawn" then
			player.CharacterRemoving:fire(character)
			character = table.clone(character)
			player.Character,root.Parent = character,character
		elseif handoff=="alert" then
			client.battleCall.Visible = true
			beat:fire(1/hz)
			client.battleCall.Visible = false
		else
			h.MoveDirection = v(1,0,0)
			beat:fire(1/hz)
			h.MoveDirection = v(0,0,0)
		end
		released()
		waitForOffer()
		button.Activated:fire(old)
		beat:fire(1/hz)
		assert(live.FieldOfView==70 and button.Text:find("Look closer"),"stale touch zoomed after "..handoff)
	end
	local early = touch()
	world.CurrentCamera = setmetatable({},getmetatable(camera))
	button.Activated:fire(early)
	assert(button.Text:find("Look closer"),"pressed before the camera changed")
	early = touch()
	character = table.clone(character)
	player.Character,root.Parent = character,character
	button.Activated:fire(early)
	assert(button.Text:find("Look closer"),"pressed before the character changed")
	local first,fresh = touch(),touch()
	button.Activated:fire(first)
	assert(button.Text:find("Look closer"))
	button.Activated:fire(fresh)
	for _=1,hz/5 do beat:fire(1/hz) end
	assert(math.abs(live.FieldOfView-60.4296875)<0.001)
	button.Activated:fire(touch())
	for _=1,hz/5+1 do beat:fire(1/hz) end
	assert(live.FieldOfView==70 and button.Text:find("Look closer"))
	world.CurrentCamera = camera
	replaced:fire()
end
print("PASS  stale lens releases ignored across handoffs, fresh 30 and 60 Hz zoom and reversal")
for _, size in { {320,640}, {390,844}, {844,390}, {1150,522} } do
	live.ViewportSize = r.Vector2.new(size[1],size[2])
	open()
	press()
	beat:fire(0.35)
end
print("PASS  disabled in VR, quiet by default, actual tower, four viewports, eased voluntary zoom and return")
services.GuiService.ReducedMotionEnabled = true
press()
assert(live.FieldOfView == 56, "reduced motion should change on tap without a travelling zoom")
press()
assert(live.FieldOfView == 70, "reduced motion zoom did not cancel on tap")
services.GuiService.ReducedMotionEnabled = false
press()
beat:fire(0.06)
assert(live.FieldOfView < 70 and live.FieldOfView > 56)
services.GuiService.ReducedMotionEnabled = true
beat:fire(0.01)
assert(live.FieldOfView == 56, "zoom ignored a change of motion preference")
press()
services.GuiService.ReducedMotionEnabled = false
print("PASS  immediate voluntary close-up and return with reduced motion, including a change mid-zoom")
for _, payload in {
	{ status = "offline", snapshot = {} }, { status = "online" }, { status = "online", outdated = true, snapshot = {} },
	{ status = "online", snapshot = { watchReports = { {} } } },
	{ status = "online", snapshot = { battleSessions = { { status = "open" } } } },
	{ status = "online", snapshot = { marches = { { status = "awaiting_battle" } } } },
} do
	open()
	sync:fire(payload)
	beat:fire(0.01)
	released()
	sync:fire(normal)
end
for _, tableView in { true, false } do
	open()
	setMode(tableView, not tableView)
	beat:fire(0.01)
	released()
	setMode(false, false)
end
for _, case in {
	{ledger, "Visible", true},
	{client.battleCall, "Visible", true}, {gui, "Enabled", false}, {services.GuiService, "MenuIsOpen", true},
	{services.UserInputService, "typing", true}, {h, "CameraOffset", v(1,0,0)}, {h, "MoveDirection", v(1,0,0)}, {h, "Health", 0},
	{root, "Position", blade.Position}, {root, "AssemblyLinearVelocity", v(0,6,0)},
	{live, "CameraType", e.CameraType.Scriptable}, {live, "CameraSubject", {}},
	{live, "CFrame", cf(eye)}, {crossing.Pennant, "Parent", nil},
} do
	open()
	local object, key = case[1], case[2]
	local old = object[key]
	object[key] = case[3]
	beat:fire(0.21)
	released()
	object[key] = old
end
open()
story = true
beat:fire(0.01)
released()
story = false
open()
blocked = true
beat:fire(0.21)
released()
blocked = false
print("PASS  live alerts, stale state, table, battle, story, chair, movement, menu, occlusion and stream loss")
open()
player.CharacterRemoving:fire(character)
released()
-- The place can retain its camera over a character handoff. A native
-- subject change may already be visible before CharacterRemoving runs.
open()
h = table.clone(h)
character = table.clone(character)
player.Character,root.Parent,live.CameraSubject=character,character,h
beat:fire(1/60)
released()
open()
services.UserInputService.WindowFocusReleased:fire()
released()
services.UserInputService.WindowFocused:fire()
open()
world.CurrentCamera = { FieldOfView = 61 }
replaced:fire()
released()
assert(world.CurrentCamera.FieldOfView == 61)
world.CurrentCamera = camera
open()
live.FieldOfView = 47
local before = writes
beat:fire(0.01)
beat:fire(0.4)
assert(live.FieldOfView == 47 and writes == before and not button.Visible)
live.FieldOfView = 70
open()
stop()
stop()
released()
assert(not button.Parent and not beat.listener and not replaced.listener and not player.CharacterRemoving.listener)
assert(not button.InputBegan.listener and not button.Activated.listener)
print("PASS  respawn, window focus, camera replacement, another FOV owner and teardown")
