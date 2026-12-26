--!strict
-- Real client and transforms, synthetic camera, UI and collision results.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local v, cf, e = r.Vector3.new, r.CFrame.new, r.Enum
local zero = v(0,0,0)
local function signal()
	local s: any = {}
	function s:Connect(f)
		assert(not self.fn)
		self.fn = f
		return { Disconnect = function() self.fn = nil end }
	end
	function s:fire(...) assert(self.fn)(...) end
	return s
end
local input = { WindowFocusReleased = signal(), WindowFocused = signal(), GetFocusedTextBox = function(self) return self.text end }
local gui, vr = {}, { VREnabled = true }
local prompts = { PromptShown=signal(), PromptHidden=signal() }
local services = { UserInputService = input, GuiService = gui, VRService = vr, ProximityPromptService = prompts }
local beat, replaced, locationLost = signal(), signal(), signal()
local button: any
local env = {
	game = { GetService = function(_, name) return assert(services[name]) end },
	Enum = e, Color3 = r.Color3, UDim2 = r.UDim2, UDim = r.UDim, Vector2 = r.Vector2, Vector3 = r.Vector3,
	RaycastParams = { new = function() return {} end },
	Instance = { new = function(kind)
		if kind == "UICorner" then return {} end
		assert(kind == "TextButton" and not button)
		button = { Activated = signal(), Destroy = function(self) self.Parent = nil end }
		return button
	end },
}
local view = luau.load(fs.readFile("roblox/src/client/ShoulderView.luau"), { environment = env })()
local lens = { Visible = false, IsA = function(_, kind) return kind == "GuiObject" end }
local location: any = { Parent = {}, Visible = true, ZIndex = 3, Destroying = locationLost,
	FindFirstChild = function(_, name) assert(name == "SaltmarshLens"); return lens end }
local writes, casts = 0, 0
local hstate: any = { Health = 100, MoveDirection = zero, CameraOffset = zero }
local h = setmetatable({}, { __index = hstate, __newindex = function(_, name, value)
	assert(name == "CameraOffset", "changed player controls")
	hstate.CameraOffset = value
	writes += 1
end })
local root: any = { Position = v(4000,3,8000), AssemblyLinearVelocity = zero,
	IsDescendantOf = function() return true end, IsA = function(_, kind) return kind == "BasePart" end }
root.CFrame = cf(root.Position)
local character = { FindFirstChildOfClass = function() return h end, FindFirstChild = function() return root end }
local player: any = { Character = character, CharacterRemoving = signal() }
local focus = root.Position + v(0,1.35,0)
local live: any = { CameraType = e.CameraType.Custom, CameraSubject = h, FieldOfView = 70,
	FieldOfViewMode = e.FieldOfViewMode.Vertical, ViewportSize = r.Vector2.new(1280,720) }
local camera = setmetatable({}, { __index = live, __newindex = function() error("took over native camera") end })
local function aim(angle: number, radius: number)
	local look = cf(focus) * r.CFrame.Angles(0, math.rad(angle), 0)
	live.Focus, live.CFrame = look, look * cf(0,0,radius)
end
aim(0,9)
local blocked, allowed = "", true
local world: any = { CurrentCamera = camera, GetPropertyChangedSignal = function(_, name)
	assert(name == "CurrentCamera"); return replaced end,
	Spherecast = function(_, origin, radius, vector, params)
		assert(radius >= 0.35 and params.FilterDescendantsInstances[1] == character)
		assert(params.RespectCanCollide and params.FilterType == e.RaycastFilterType.Exclude)
		casts += 1
		if blocked == "gate" and origin == focus and (origin + vector).X + radius > focus.X + 1.2 then return {} end
		if blocked == "side" and origin == live.CFrame.Position then return {} end
		return nil
	end }
local function mount()
	return view.start(player, world, { Heartbeat = beat }, location, function() return allowed end)
end
mount()()
assert(not beat.fn and not button)
vr.VREnabled = false
local stop = mount()
local function press() button.Activated:fire() end
local function centered() assert(not button.Visible and h.CameraOffset == zero, "camera stayed over shoulder") end
local function offer()
	for _ = 1,4 do beat:fire(0.21) end
	assert(button.Visible and button.Text == "Shoulder view" and button.Size.Y.Offset >= 44)
end
local function engage()
	offer()
	press()
	beat:fire(0.13)
	local half = h.CameraOffset.Magnitude
	beat:fire(0.13)
	assert(half > 0 and math.abs(h.CameraOffset.Magnitude - 2*half) < 0.001)
	assert(button.Visible and button.Text == "Center view")
end
for _ = 1,60 do beat:fire(1/60) end
assert(writes == 0 and casts == 0)
engage()
hstate.MoveDirection = v(0,0,1)
root.AssemblyLinearVelocity = v(0,0,16)
for angle = 0,360,2 do
	aim(angle,9)
	root.CFrame = cf(root.Position) * r.CFrame.Angles(0, math.rad(180-angle), 0)
	beat:fire(1/60)
	local offset = root.CFrame:VectorToWorldSpace(h.CameraOffset)
	assert((offset-live.CFrame.RightVector*1.35).Magnitude < 0.001, "steering shifted the camera to the wrong side")
end
press()
centered()
beat:fire(0.8)
centered()
hstate.MoveDirection, root.AssemblyLinearVelocity = zero, zero
aim(0,5)
live.ViewportSize = r.Vector2.new(320,780)
engage()
assert(h.CameraOffset.Magnitude < 0.32, "portrait pushed the avatar out of frame")
aim(0,0.5)
beat:fire(0.01)
centered()
print("PASS  no idle camera writes or casts, walk, opposing turns through 360 degrees, instant cancel, portrait and first person")
aim(0,9)
live.ViewportSize = r.Vector2.new(1280,720)
for _, obstacle in { "gate", "side" } do
	offer()
	local before = writes
	blocked = obstacle
	press()
	centered()
	assert(writes == before, "shifted before the obstruction check")
	blocked = ""
end
engage()
blocked = "gate"
live.CFrame = live.CFrame + live.CFrame.RightVector*1.35
beat:fire(0.01)
centered()
blocked = ""
aim(0,9)
for _, change in {
	{gui,"MenuIsOpen",true}, {gui,"ReducedMotionEnabled",true}, {input,"text",true}, {vr,"VREnabled",true},
	{hstate,"Health",0}, {hstate,"SeatPart",{}}, {player,"Character",nil}, {location,"Visible",false},
	{live,"CameraType",e.CameraType.Scriptable}, {live,"CameraSubject",{}}, {live,"ViewportSize", r.Vector2.new(250,510)},
	{lens,"Visible",true},
} do
	engage()
	local obj, key = change[1], change[2]
	local prior = obj[key]
	obj[key] = change[3]
	beat:fire(0.01)
	centered()
	obj[key] = prior
end
offer()
allowed = false
press()
centered()
allowed = true
engage()
allowed = false
beat:fire(0.01)
centered()
allowed = true
print("PASS  gate and lateral clearance, lens priority, reduced motion, stale tap, motion interruption, death and menus")
engage()
player.CharacterRemoving:fire(character)
centered()
engage()
input.WindowFocusReleased:fire()
centered()
beat:fire(1)
centered()
input.WindowFocused:fire()
engage()
world.CurrentCamera = nil
replaced:fire()
centered()
world.CurrentCamera = camera
engage()
hstate.CameraOffset = v(0,1,0)
local before = writes
beat:fire(0.01)
beat:fire(1)
assert(writes == before and h.CameraOffset == v(0,1,0) and not button.Visible)
hstate.CameraOffset = zero
engage()
locationLost:fire()
stop()
centered()
assert(not button.Parent and not beat.fn and not player.CharacterRemoving.fn and not replaced.fn and not input.WindowFocused.fn)
assert(not prompts.PromptShown.fn and not prompts.PromptHidden.fn)
print("PASS  focus, respawn, camera replacement, another controller's offset and teardown")
