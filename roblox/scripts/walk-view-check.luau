--!strict
-- Simulated Custom camera, real settlement, street and bridge. Model a
-- native translation of eye AND focus. No Studio or device claim.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local modules: any = {
	Buildings = require("../src/shared/Buildings"),
	Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"),
	MarchPath = require("../src/shared/MarchPath"),
}
local function noop() end
local stateChanged: any
modules.WorldSession = { StateChanged = { Event = { Connect = function(_, callback) stateChanged = callback end } } }
local container: any = { MerlinWayfarer = "MerlinWayfarer", CaptainElin = "CaptainElin" }
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
function container:FindFirstChild(name) return if modules[name] then name else nil end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local services: any = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"), Players = players }
local playerGui = r.Instance.new("PlayerGui")
local founder = { Parent = players, UserId = 100, Name = "Home", FindFirstChildOfClass = function(_, key)
	return if key == "PlayerGui" then playerGui else nil
end }
local scene = r.Instance.new("Folder")
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = scene, game = { GetService = function(_, key) return services[key] end },
	script = { Parent = container }, require = function(key) return assert(modules[key], key) end,
	task = { spawn = noop, defer = function(callback, ...) callback(...) end }, print=noop,
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SaltmarshBanks", "SaltmarshHills", "SaltmarshWoodland", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "village-1-capital", name = "Emberfall", kingdomId = "ours", x = 19, y = 33,
	isCapital = true, buildings = {}, stateVersion = 1 }
local other = { id = "village-freehold-3", name = "Dun", kingdomId = "theirs", x = 18, y = 44 }
for _, building in modules.Buildings.ORDER do home.buildings[building] = 14 end
modules.SettlementBuilder.onState(founder, { world = { villages = { home, other } } }, "ours")
stateChanged(founder)
local detail = assert(playerGui:FindFirstChild("SettlementDetail_" .. home.id, true)):Clone()
assert(detail:GetAttribute("PublishedDescendants") == #detail:GetDescendants() and detail:GetAttribute("Publication") >= 1)
detail:SetAttribute("PrivatePlayerGuiSource", nil)
detail.Parent = scene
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
local gui, vr = {}, { VREnabled = false }
local prompts = {PromptShown=signal(), PromptHidden=signal()}
local uiServices = { ProximityPromptService = prompts, UserInputService = input, GuiService = gui, VRService = vr }
local beat, replaced, locationLost = signal(), signal(), signal()
local button: any
local cameraEnv = {
	game = { GetService = function(_, name) return assert(uiServices[name]) end },
	Enum = e, Color3 = r.Color3, UDim2 = r.UDim2, UDim = r.UDim, Vector2 = r.Vector2, Vector3 = r.Vector3,
	RaycastParams = { new = function() return {} end },
	Instance = { new = function(kind)
		if kind == "UICorner" then return {} end
		assert(kind == "TextButton" and not button)
		button = { Activated = signal(), InputBegan = signal(), Destroy = function(self) self.Parent = nil end }
		return button
	end },
}
local view = luau.load(fs.readFile("roblox/src/client/ShoulderView.luau"), { environment = cameraEnv })()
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
local road = assert(scene:FindFirstChild("SaltmarshCauseway",true))
local street, crossing = detail.StreetMain, road.StoneCrossing
local tower, wall = nil, detail.WallE
local shapes = {}
for _,part in detail:GetChildren() do
	if part.Name=="GateTower" and part.CFrame.X>street.CFrame.X then tower=part end
	if part:IsA("Part") and part.CanCollide and (part.Name:find("Wall") or part.Name=="Ground"
		or part.Name=="GateTower" or part.Name=="StreetMain" or part.Name=="GateCourt") then table.insert(shapes,part) end
end
for _,part in road:GetChildren() do
	if part:IsA("Part") and part.CanCollide then table.insert(shapes,part) end
end
for _,tile in scene:GetDescendants() do
	if tile.Name:match("^RegionGround%d+$") and tile:IsA("Part") then table.insert(shapes,tile) end
end
assert(tower and tower.CanCollide and wall.CanCollide and not crossing.CanCollide)
local function gap2(p,half)
	local x,y,z=math.max(0,math.abs(p.X)-half.X),math.max(0,math.abs(p.Y)-half.Y),math.max(0,math.abs(p.Z)-half.Z)
	return x*x+y*y+z*z
end
-- Sample the sweep at 1/20 stud intervals against oriented box faces.
-- As with a spherecast, a starting overlap does not count as a hit.
local function obstacle(from,radius,ray)
	local n = math.max(1,math.ceil(ray.Magnitude*20))
	for _,part in shapes do
		local a = part.CFrame:PointToObjectSpace(from)
		local b = part.CFrame:VectorToObjectSpace(ray)
		local h = part.Size/2
		if gap2(a,h)<=radius*radius then continue end
		local x,y,z = a.X,a.Y,a.Z
		local dx,dy,dz = b.X/n,b.Y/n,b.Z/n
		local w,t,d = h.X,h.Y,h.Z
		for j=1,n do
			local u = math.max(0,math.abs(x+j*dx)-w)
			local vgap = math.max(0,math.abs(y+j*dy)-t)
			local q = math.max(0,math.abs(z+j*dz)-d)
			if u*u+vgap*vgap+q*q<=radius*radius then return part end
		end
	end
	return nil
end
local world: any = {CurrentCamera=camera,GetPropertyChangedSignal=function() return replaced end,
	Spherecast=function(_,origin,radius,ray,params)
		assert(params.RespectCanCollide and params.FilterDescendantsInstances[1]==character)
		casts += 1
		return obstacle(origin,radius,ray)
	end}
local stop = view.start(player,world,{Heartbeat=beat},location,function() return true end)
local function pose(where,back,width,height)
	assert(h.CameraOffset==zero, "previous view not restored")
	root.Position,root.CFrame=where,cf(where)
	focus=where+v(0,1.35,0)
	live.Focus,live.CFrame=cf(focus),r.CFrame.lookAt(focus+back,focus)
	live.ViewportSize=r.Vector2.new(width or 1280,height or 720)
	for _=1,4 do beat:fire(0.21) end
	assert(button.Visible and button.Text=="Shoulder view")
end
local function tryView()
	button.Activated:fire()
	beat:fire(0.26)
	return root.CFrame:VectorToWorldSpace(h.CameraOffset)
end
local failures = {}
local function check(at,back,open,name)
	pose(at,back)
	assert(not obstacle(focus,0.4,back),name.." native eye already obstructed")
	local offset = tryView()
	if offset.Magnitude>0 then
		local contact=obstacle(live.CFrame.Position+offset,0.4,-back)
		if contact then table.insert(failures,name.." camera line entered "..contact.Name) end
		button.Activated:fire()
	end
	if (offset.Magnitude>0)~=open then table.insert(failures,name.." unexpected offset "..tostring(offset)) end
end
local roadY = street.CFrame.Y+street.Size.Y/2
check(street.CFrame.Position+v(0,3+street.Size.Y/2,118),v(0,4,9),true,"high street")
check(v(street.CFrame.X,3,tower.CFrame.Z),v(0,1,10),true,"gate centre")
check(crossing.CFrame:PointToWorldSpace(v(0,3,0)),crossing.CFrame.ZVector*10,true,"bridge")
local cap = road.PierCap
local bridgeHead = crossing.CFrame.Y+3+1.35
assert(bridgeHead-0.4>cap.CFrame.Y+cap.Size.Y/2,"bridge camera below pier cap")
check(crossing.CFrame:PointToWorldSpace(v(6,3,-5)),crossing.CFrame.ZVector*10,true,"beside parapet")
check(v(wall.CFrame.X-wall.Size.X/2-1.2,3,wall.CFrame.Z),v(0,0,10),false,"east wall")
-- The eye finishes past the outside of the tower. The diagonal
-- from the avatar clears it, but the parallel line from the camera
-- to its new focus cuts the masonry.
local edge = tower.CFrame.X-tower.Size.X/2
local corner = v(edge-1.2,3,tower.CFrame.Z+tower.Size.Z/2-4)
local shoulder=v(1.35,0,0)
local back=v(0,0,10)
local pivot=corner+v(0,1.35,0)
assert(not obstacle(pivot,0.4,back+shoulder) and not obstacle(pivot+back,0.4,shoulder))
assert(obstacle(pivot+back+shoulder,0.4,-back)==tower)
assert(gap2(tower.CFrame:PointToObjectSpace(pivot+shoulder),tower.Size/2)==0)
check(corner,back,false,"gate corner")

-- Turning the root changes the world direction of its local CameraOffset
-- before the shoulder controller can correct it. Probe the corrected eye.
for _, hz in {30,60} do
	local start = corner-v(0.70,0,0)
	pose(start,back)
	assert(tryView().Magnitude>1)
	root.CFrame = cf(root.Position)*r.CFrame.Angles(0,-math.pi/2,0)
	-- If the native eye still shows the old pose, adding a second
	-- 1.35-stud shift would incorrectly cancel in this safe position.
	live.Focus,live.CFrame=cf(focus+shoulder),cf(focus+shoulder+back)
	beat:fire(1/hz)
	assert(h.CameraOffset.Magnitude>1 and button.Visible, "safe turn lost the camera")
	root.AssemblyLinearVelocity,hstate.MoveDirection = v(15,0,0),v(1,0,0)
	root.Position = start+root.AssemblyLinearVelocity/hz
	root.CFrame = cf(root.Position)*r.CFrame.Angles(0,math.pi/2,0)
	local centre = root.Position+v(0,1.35,0)
	local carried = root.CFrame:VectorToWorldSpace(h.CameraOffset)
	live.Focus, live.CFrame = cf(centre+carried),cf(centre+carried+back)
	assert(not obstacle(centre+carried+back,0.4,-back))
	assert(obstacle(centre+shoulder+back,0.4,-back)==tower)
	beat:fire(1/hz)
	local corrected=root.CFrame:VectorToWorldSpace(h.CameraOffset)
	assert(not obstacle(centre+corrected+back,0.4,-back), "reversal swung focus into gate tower")
	assert(h.CameraOffset==zero and not button.Visible)
	root.AssemblyLinearVelocity,hstate.MoveDirection = zero,zero
end
print("PASS  30/60 Hz turns respect the actual gate even when CameraOffset rotates with the avatar")

-- With a low, upward-looking phone camera, the unshifted eye remains
-- 0.44 studs above the actual street. A hard landing would dip a
-- 0.4-stud probe into the road. Cancel before that can happen.
do
	local floor = if street.CanCollide then street else detail.Ground
	local at = v(street.CFrame.X,floor.CFrame.Y + floor.Size.Y/2 + 3,street.CFrame.Z + 97)
	local low = v(0,-3.91,9)
	pose(at,low,320,568)
	assert(not obstacle(focus,0.4,low))
	local offset = tryView()
	assert(offset.Magnitude>0 and not obstacle(focus,0.4,low+offset))
	assert(obstacle(focus,0.4,low+offset-v(0,0.09,0))==floor)
	local function step(y,speed,state)
		root.Position,root.AssemblyLinearVelocity=at+v(0,y,0),v(0,speed,0)
		root.CFrame=cf(root.Position)
		local translated=focus+v(0,y,0)+h.CameraOffset
		live.Focus,live.CFrame=cf(translated),r.CFrame.lookAt(translated+low,translated)
		hstate.state=state
		beat:fire(0.075)
		assert(not obstacle(focus+v(0,y,0),0.4,low+h.CameraOffset),"landing cut into "..floor.Name)
	end
	step(5.2,-16,e.HumanoidStateType.Freefall)
	step(3.4,-31,e.HumanoidStateType.Freefall)
	step(0.5,-46,e.HumanoidStateType.Freefall)
	assert(h.CameraOffset==offset)
	step(0,0,e.HumanoidStateType.Landed)
	assert(h.CameraOffset==zero and not button.Visible,"unsafe landing retained shoulder mode")
	hstate.state=e.HumanoidStateType.Running
	print("PASS  low phone view yields before landing would enter "..floor.Name)
end

-- Execute the game's own HUD layout and project the active prompt
-- anchor using a 70-degree vertical lens in both phone orientations.
local client=fs.readFile("roblox/src/client/init.client.luau")
local first=assert(client:find("applyHudLayout = function()",1,true))
local layout=client:sub(first,assert(client:find("local function refreshViewport()",first,true))-1)
local relayout=luau.load("local "..layout.."return applyHudLayout", {environment={
	camera=camera,locationLabel=location,resourceBar={},resourceList={},resourceChips={},queuePanel={},
	GuiService={GetGuiInset=function() return r.Vector2.new(0,36),r.Vector2.new(0,0) end},
	gui={FindFirstChild=noop},banner={},herald={layout=noop},toastFrame={},UDim2=r.UDim2,UDim=r.UDim
}})()
local function overlap(prompt,width,height)
	local anchor=prompt.Parent.CFrame.Position
	local at=v(anchor.X,roadY+3,anchor.Z-5)
	pose(at,v(0,6,8),width,height)
	relayout()
	assert(prompt.ClickablePrompt and not prompt.RequiresLineOfSight and (at-anchor).Magnitude<prompt.MaxActivationDistance)
	local p=live.CFrame:PointToObjectSpace(anchor)
	local ratio=height/(-2*p.Z*math.tan(math.rad(live.FieldOfView/2)))
	local x,y=width/2+p.X*ratio,height/2-p.Y*ratio
	local left=location.Position.X.Offset+location.Size.X.Offset*button.Position.X.Scale+button.Position.X.Offset-button.Size.X.Offset*button.AnchorPoint.X
	local top=location.Position.Y.Offset+location.Size.Y.Offset*button.Position.Y.Scale+button.Position.Y.Offset-button.Size.Y.Offset*button.AnchorPoint.Y
	print(string.format("%dx%d %s at %.1f, %.1f; shoulder target %.1f..%.1f, %.1f..%.1f",width,height,prompt.Name,x,y,left,left+button.Size.X.Offset,top,top+button.Size.Y.Offset))
	assert(x>left and x<left+button.Size.X.Offset and y>top and y<top+button.Size.Y.Offset)
	prompts.PromptShown:fire(prompt)
	button.Activated:fire() -- queued before the prompt appeared
	beat:fire(0.21)
	assert(not button.Visible and h.CameraOffset==zero,"button covers "..prompt.Name)
	prompts.PromptHidden:fire(prompt)
end
local merlin=assert(detail:FindFirstChild("MeetMerlin",true))
overlap(merlin,320,568)
overlap(merlin,568,320)
-- The barracks has both Upgrade and Recruit on the same doorway.
-- Closing one must never let the opt-in compete with the remaining tap.
local barracks = detail.B_barracks.Structure
pose(street.CFrame.Position+v(0,3+street.Size.Y/2,118),v(0,3,9))
assert(tryView().Magnitude>1)
prompts.PromptShown:fire(barracks.InteractPrompt)
assert(h.CameraOffset==zero and not button.Visible)
prompts.PromptShown:fire(barracks.RecruitPrompt)
prompts.PromptHidden:fire(barracks.InteractPrompt)
local prior = casts
for _=1,5 do beat:fire(0.25) end
assert(not button.Visible and h.CameraOffset==zero and casts==prior)
prompts.PromptHidden:fire(barracks.RecruitPrompt)
for _=1,4 do beat:fire(0.21) end
assert(button.Visible and button.Text=="Shoulder view" and h.CameraOffset==zero)
prompts.PromptShown:fire(merlin)
merlin:Destroy()
for _=1,4 do beat:fire(0.21) end
assert(button.Visible, "orphan prompt blocked walking view")
stop()
assert(not prompts.PromptShown.fn and not prompts.PromptHidden.fn)
assert(#failures==0,table.concat(failures,", "))
print("PASS  high street, open gate, bridge, wall, translated focus and native prompt priority")
