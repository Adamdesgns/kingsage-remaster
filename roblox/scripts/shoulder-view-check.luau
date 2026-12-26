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
		button = { Activated = signal(), InputBegan = signal(), Destroy = function(self) self.Parent = nil end }
		return button
	end },
}
local view = luau.load(fs.readFile("roblox/src/client/ShoulderView.luau"), { environment = env })()
local lens = { Visible = false, IsA = function(_, kind) return kind == "GuiObject" end }
local location: any = { Parent = {}, Visible = true, ZIndex = 3, Destroying = locationLost,
	FindFirstChild = function(_, name) assert(name == "SaltmarshLens"); return lens end }
local writes, casts = 0, 0
local hstate: any = { Health = 100, MoveDirection = zero, CameraOffset = zero }
hstate.GetState = function(self) return self.state or e.HumanoidStateType.Running end
local h = setmetatable({}, { __index = hstate, __newindex = function(_, name, value)
	assert(name == "CameraOffset", "changed player controls")
	hstate.CameraOffset = value
	writes += 1
end })
local root: any = { Position = v(4000,3,8000), AssemblyLinearVelocity = zero,
	IsDescendantOf = function() return true end, IsA = function(_, kind) return kind == "BasePart" end }
root.CFrame = cf(root.Position)
local character: any = { FindFirstChildOfClass = function(self, kind)
	return if kind == "Humanoid" then h elseif kind == "Tool" then self.tool else nil
end, FindFirstChild = function() return root end }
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
-- The same button can come back under a finger after a handoff. Deliver
-- the original release after the new offer has become eligible.
local function touch()
	local finger = { UserInputType = e.UserInputType.Touch }
	if button.InputBegan.fn then button.InputBegan:fire(finger) end
	return finger
end
for _,hz in {30,60} do
	local function waitForOffer()
		for _=1,hz do beat:fire(1/hz) end
		assert(button.Visible and button.Text=="Shoulder view" and h.CameraOffset==zero)
	end
	local prompt = { Parent={} }
	for _,handoff in {"camera","respawn","prompt","warning","movement"} do
		waitForOffer()
		local finger = touch()
		if handoff=="camera" then
			world.CurrentCamera = setmetatable({},getmetatable(camera))
			replaced:fire()
		elseif handoff=="respawn" then
			player.CharacterRemoving:fire(character)
			character = table.clone(character)
			player.Character = character
		elseif handoff=="prompt" then
			prompts.PromptShown:fire(prompt)
			prompts.PromptHidden:fire(prompt)
		elseif handoff=="warning" then
			allowed=false; beat:fire(1/hz); allowed=true
		else
			hstate.MoveDirection=v(-1,0,0); beat:fire(1/hz); hstate.MoveDirection=zero
		end
		centered()
		waitForOffer()
		button.Activated:fire(finger)
		beat:fire(1/hz)
		assert(h.CameraOffset==zero and button.Text=="Shoulder view","stale touch shifted view after "..handoff)
	end
	-- Camera and character properties can update before their listeners.
	local early = touch()
	world.CurrentCamera = setmetatable({},getmetatable(camera))
	button.Activated:fire(early)
	assert(button.Text == "Shoulder view")
	early = touch()
	character = table.clone(character)
	player.Character = character
	button.Activated:fire(early)
	assert(button.Text == "Shoulder view")
	local first,fresh = touch(),touch()
	button.Activated:fire(first)
	assert(button.Text == "Shoulder view")
	button.Activated:fire(fresh)
	beat:fire(1/hz)
	assert(h.CameraOffset.Magnitude>0)
	button.Activated:fire(touch())
	centered()
	world.CurrentCamera = camera
	replaced:fire()
end
print("PASS  old shoulder touches rejected across reoffers at 30 and 60 Hz, fresh touch works")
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
-- Walk toward the short edge of a phone frame, then turn back. Translate
-- both the simulated native eye and focus by the last accepted offset.
do
	local running, falling = e.HumanoidStateType.Running, e.HumanoidStateType.Freefall
	local function steer(direction, speed, vertical)
		hstate.MoveDirection = direction
		root.AssemblyLinearVelocity = direction * speed + v(0,vertical or 0,0)
	end
	local function base()
		hstate.state = running
		steer(zero,0)
		root.CFrame = cf(root.Position)
		live.ViewportSize = r.Vector2.new(320,568)
		aim(0,9)
		engage()
	end
	local function advance(dt)
		local prior = root.CFrame:VectorToWorldSpace(h.CameraOffset)
		local frame, velocity, direction = root.CFrame, root.AssemblyLinearVelocity, h.MoveDirection
		aim(0,9)
		live.CFrame, live.Focus = live.CFrame + prior, live.Focus + prior
		local count = casts
		beat:fire(dt)
		assert(casts-count <= 3 and live.FieldOfView == 70)
		assert(frame == root.CFrame and velocity == root.AssemblyLinearVelocity and direction == h.MoveDirection)
		return frame:VectorToWorldSpace(h.CameraOffset)
	end
	local left, right = v(-1,0,0), v(1,0,0)
	local half = 9*math.tan(math.rad(35))*320/568
	local function ahead(x) return 160*(1-x/half) end
	local atTime
	for _, hz in {30,60,120} do
		base()
		local start = h.CameraOffset.X
		steer(left,16)
		local before = start
		for frame = 1,hz do
			local shift = advance(1/hz)
			assert(shift.Y == 0 and shift.Z == 0 and shift.X > 0 and shift.X <= before)
			before = shift.X
			if frame == hz/5 then
				if atTime then assert(math.abs(atTime-shift.X)<0.0001, "Walk timing varied with frame rate") end
				atTime = shift.X
			end
		end
		assert(ahead(before)-ahead(start)>18, string.format("Left walk revealed %.2fpx of path",ahead(before)-ahead(start)))
		assert(start <= half*0.22001 and before > start*0.4)
		print(string.format("PASS  %d Hz, 320x568 leftward sightline %.1f to %.1fpx",hz,ahead(start),ahead(before)))
		-- Input turns first. A skidding foot must not drag the shot on.
		hstate.MoveDirection = right
		assert(advance(1/hz).X > before, "No response on first frame of reversal")
		steer(right,16)
		for _ = 1,hz/5 do advance(1/hz) end
		assert(h.CameraOffset.X > start*0.99 and h.CameraOffset.X <= start)
		steer((left+v(0,0,-1)).Unit,16)
		for _ = 1,hz do advance(1/hz) end
		assert(h.CameraOffset.X > before and h.CameraOffset.X < start, "Diagonal used a full sideways lead")
		steer(left,0)
		for _ = 1,hz do advance(1/hz) end
		assert(h.CameraOffset.X == start, "Pushing against a wall drifted the view")
		local prior = writes
		steer(zero,0)
		for _ = 1,hz do advance(1/hz) end
		assert(prior == writes, "Idle camera continued to move")
		press()
		centered()
	end
	-- A shallow lip can briefly report Freefall while the player keeps
	-- striding. Measure the sideways frame excursion at phone width.
	for _, hz in {30,60,120} do
		base()
		local start = h.CameraOffset.X
		hstate.state = falling
		steer(left,16,-3)
		assert(advance(1/hz).X == start, "Air input started a walking lead")
		hstate.state = running
		steer(left,16)
		for _ = 1,hz do advance(1/hz) end
		local stride = h.CameraOffset.X
		assert(ahead(stride)-ahead(start)>18)
		local peak = 0
		for _ = 1,3 do
			hstate.state = falling
			-- A 67 ms drop, with velocity increasing to 13 studs/sec.
			for i = 1,hz/15 do
				steer(left,16,-13*i/(hz/15))
				local offset = advance(1/hz)
				peak = math.max(peak, math.abs(ahead(offset.X)-ahead(stride)))
				assert(offset.Y == 0 and offset.Z == 0)
			end
			hstate.state = e.HumanoidStateType.Landed
			steer(left,16)
			for _ = 1,hz/5 do
				local offset = advance(1/hz)
				assert(offset.Y == 0)
				peak = math.max(peak, math.abs(ahead(offset.X)-ahead(stride)))
				hstate.state = running
			end
		end
		print(string.format("%d Hz, phone strafe across three low steps, peak lateral shift %.2fpx", hz, peak))
		assert(peak < 0.5, "A low step pulled the shot sideways")
		for _, event in {"turn","wall","jump","drop","hitch","long"} do
			hstate.state = running
			steer(left,16)
			for _ = 1,hz do advance(1/hz) end
			hstate.state = if event=="jump" then e.HumanoidStateType.Jumping else falling
			steer(left, if event=="wall" then 0 else 16, if event=="jump" then 40 elseif event=="drop" then -34 else -5)
			if event=="turn" then hstate.MoveDirection = right end
			if event=="long" then for _ = 1,hz/5 do advance(1/hz) end end
			assert(advance(if event=="hitch" then 0.25 else 1/hz).X > stride, "Step carried across "..event)
		end
		press()
		centered()
	end
	print("PASS  low steps preserve stride, immediate yield on turn, wall, jump, fast descent and hitch")
	local function drop(speed, ticks)
		hstate.state = e.HumanoidStateType.Jumping
		steer(zero,0,38)
		assert(advance(1/60).Y==0)
		hstate.state = falling
		steer(zero,0,-speed)
		for _ = 1,ticks do assert(advance(1/60).Y==0) end
		hstate.state = e.HumanoidStateType.Landed
		steer(zero,0)
	end
	base()
	for _, fall in {{12,15},{35,3}} do
		drop(fall[1],fall[2])
		for _ = 1,20 do assert(advance(1/60).Y==0,"Stair or soft step moved the view") end
	end
	drop(46,16)
	local lowest, previous, rising = 0, 0, false
	for i = 1,30 do
		local y = advance(1/60).Y
		hstate.state = running
		if y > previous then rising = true end
		if rising then assert(y >= previous, "A second bounce followed touchdown") end
		assert(y <= 0 and math.abs(y-previous)<0.04)
		previous, lowest = y, math.min(lowest,y)
	end
	assert(lowest < -0.06 and lowest >= -0.09 and previous == 0)
	print(string.format("PASS  one firm landing, %.2fpx peak at phone scale, steps and air unchanged", -lowest*284/(9*math.tan(math.rad(35)))))
	drop(50,15)
	assert(advance(0.55).Y == 0 and advance(1/60).Y == 0, "A hitch replayed an old landing")
	drop(45,16)
	assert(advance(1/60).Y < 0)
	press()
	centered()
	base()
	assert(h.CameraOffset.Y == 0)
	drop(45,16)
	blocked = "side"
	advance(1/30)
	centered()
	blocked = ""
	base()
	steer(left,16)
	for _ = 1,15 do advance(1/60) end
	local notice = {Parent={}}
	prompts.PromptShown:fire(notice)
	centered()
	prompts.PromptHidden:fire(notice)
	base()
	assert(h.CameraOffset.Y==0 and math.abs(h.CameraOffset.X-half*0.22)<0.001)
	character.tool = {}
	advance(1/60)
	centered()
	character.tool = nil
	base()
	drop(42,15)
	allowed = false
	advance(1/60)
	centered()
	allowed = true
	base()
	drop(42,15)
	gui.ReducedMotionEnabled = true
	advance(1/60)
	centered()
	gui.ReducedMotionEnabled = false
	aim(0,9)
	live.ViewportSize = r.Vector2.new(1280,720)
	hstate.state = running
	print("PASS  diagonal, immediate reversal, standstill, cancelled landing, tool, prompt, alert, reduced motion, clearance and release")
end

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
assert(not button.InputBegan.fn and not button.Activated.fn)
assert(not prompts.PromptShown.fn and not prompts.PromptHidden.fn)
print("PASS  focus, respawn, camera replacement, another controller's offset and teardown")
