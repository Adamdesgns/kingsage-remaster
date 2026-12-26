--!strict
-- Real Captain Elin at Emberfall scale, simulated owner transport, heartbeat
-- and camera. This exercises geometry and lifetime, not Studio rendering.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v = r.CFrame.new, r.Vector3.new
local modules, settings = {}, {ReducedMotionEnabled=false}
local container = {WaitForChild=function(_, key) return key end, FindFirstChild=function(_, key) return if modules[key] then key else nil end}
local warnings = 0
local env: any = {
	game={GetService=function(_, name) return if name == "GuiService" then settings else container end},
	script={Parent=container}, require=function(name) return assert(modules[name]) end,
	Vector3=r.Vector3, Color3=r.Color3, CFrame=r.CFrame, Instance=r.Instance, Enum=r.Enum,
	warn=function(message) warnings += 1; assert(message:find("test failure",1,true),message) end,
}
local function load(path)
	local file = "roblox/src/"..path..".luau"
	return luau.load(fs.readFile(file), {environment=env, debugName=file})()
end
modules.WorldStyle = load("server/WorldStyle")
local builder = load("server/CaptainElin")
local function add(kind, name, parent)
	local part = r.Instance.new(kind)
	part.Name, part.Parent = name, parent
	return part
end
local scene = add("Folder", "Scene", nil)
local folder = add("Folder", "Settlements", scene)
local gui = add("PlayerGui", "PlayerGui", nil)
local source = add("Model", "SettlementDetail_home", gui)
local player = {UserId=88, Character=add("Model","Character",scene)}
local root = add("Part","HumanoidRootPart",player.Character)
local head = add("Part","Head",player.Character)
for key, value in {VillageId="home", Foreign=false, OwnerUserId=88, VisibilityLayer="OwnerDetail", PrivatePlayerGuiSource=true} do
	source:SetAttribute(key,value)
end
builder.build(source, cf(19*220,0,33*220))
local function copy()
	local clone = source:Clone()
	clone:SetAttribute("PrivatePlayerGuiSource",nil)
	clone.Parent = folder
	return clone
end
local detail, away = copy(), copy()
away:SetAttribute("VillageId","away")
away:SetAttribute("OwnerUserId",17)
local details = {home=detail, away=away}
local base = detail.CaptainElin.Breastplate.CFrame
local function stand(x,z,y: number?)
	head.CFrame = base * cf(x,y or 1.25,z)
	root.CFrame = head.CFrame * cf(0,-1.5,0)
end
stand(0,22)
local camera = {CFrame=base*cf(0,2.1,14), CameraType=r.Enum.CameraType.Custom}
local clock, moves, broken = 1.25, 0, false
local world = {
	CurrentCamera=camera, GetServerTimeNow=function() return clock end,
	FindFirstChild=function(_, key) assert(key=="Settlements"); return scene:FindFirstChild(key) end,
	BulkMoveTo=function(_, parts, poses, mode)
		assert(mode == r.Enum.BulkMoveMode.FireCFrameChanged and #parts == 17 and #poses == 17)
		for i, part in parts do
			assert(part.Parent == details.home.CaptainElin and part.Parent.Parent.Parent == folder)
			assert(part.Name ~= "Breastplate" and part.Anchored and not part.CanQuery and not part.CanCollide and not part.CanTouch)
			part.CFrame = poses[i]
			if broken and i == 8 then error("test failure during display") end
		end
		moves += 1
	end,
}
local tick: any
local run = {Heartbeat={Connect=function(_, callback)
	assert(not tick)
	tick = callback
	return {Disconnect=function() tick=nil end}
end}}
local function state(status, id)
	local home = {id="home", kingdomId="ours"}
	return {kingdom={id="ours"}, world={villages={home,{id="away",kingdomId="other"}}},
		watchReports=if status then {{status=status,targetVillageId=id}} else {}}
end
local snapshot: any = state()
local function current() return snapshot end
local captain = load("client/ElinActing")
local warning = load("client/MerlinActing").warning
local stop = captain.start(run, world, details, player, current, warning)
local function advance(dt)
	clock += dt
	tick(dt)
	assert(tick and warnings == 0)
end
local function record(model)
	local poses = {}
	for _, part in model.CaptainElin:GetChildren() do poses[part] = part.CFrame end
	return poses
end
local function untouched(poses)
	for part, frame in poses do assert(part.CFrame == frame, "changed "..part.Name) end
end
local sourceRest, awayRest, rest = record(source), record(away), record(detail)
local actor = detail.CaptainElin
local prompt = actor.Breastplate.TrainDefense
local function endAt(part, sign) return part.CFrame:PointToWorldSpace(v(0,0,part.Size.Z*0.5*sign)) end
local function near(a,b, label)
	assert((a-b).Magnitude < 0.005, label .. " gap " .. (a-b).Magnitude)
end
local function touches(a,b)
	local function axes(p) return {p.CFrame.XVector,p.CFrame.YVector,p.CFrame.ZVector} end
	local function radius(p,axis)
		local d = p.CFrame:VectorToObjectSpace(axis)
		if p.Shape == r.Enum.PartType.Cylinder then
			return (math.abs(d.X*p.Size.X) + math.sqrt((d.Y*p.Size.Y)^2+(d.Z*p.Size.Z)^2))/2
		end
		if p.Shape == r.Enum.PartType.Ball then
			return ((d*p.Size).Magnitude/2)
		end
		return (math.abs(d.X*p.Size.X) + math.abs(d.Y*p.Size.Y) + math.abs(d.Z*p.Size.Z))/2
	end
	local function gap(axis)
		if axis.Magnitude < 0.0001 then return false end
		local u = axis.Unit
		return math.abs((a.CFrame.Position - b.CFrame.Position):Dot(u)) > radius(a,u) + radius(b,u) + 0.002
	end
	for _,x in axes(a) do
		if gap(x) then return false end
		for _,y in axes(b) do
			if gap(y) or gap(x:Cross(y)) then return false end
		end
	end
	return true
end
local function localPoint(point) return base:PointToObjectSpace(point) end
local function cylinderContains(p, worldPoint)
	local q = p.CFrame:PointToObjectSpace(worldPoint) * 2 / p.Size
	return math.abs(q.X) < 1 and q.Y^2 + q.Z^2 < 1
end
local function boxContains(p, worldPoint)
	local q = (p.CFrame:PointToObjectSpace(worldPoint) * 2 / p.Size):Abs()
	return math.max(q.X,q.Y,q.Z) < 1
end
local previous = {}
local checked = 0
local function connected()
	local a = actor
	checked += 1
	assert(a.Breastplate.CFrame == base and prompt.Parent == a.PrimaryPart and prompt.MaxActivationDistance == 10)
	assert(#a:GetChildren() == 26 and #prompt:GetChildren() == 0)
	near(endAt(a.Sleeve,-1),endAt(a.Vambrace,1),"elbow")
	near(endAt(a.Vambrace,-1),a.Glove.CFrame.Position,"wrist")
	assert(cylinderContains(a.Pauldrons,endAt(a.Sleeve,1)) and cylinderContains(a.Pauldrons,endAt(a.ShieldArm,1)), "separated shoulder")
	assert(cylinderContains(a.ShieldRim,endAt(a.ShieldArm,-1)),"shield grip")
	assert(boxContains(a.Glove,a.HingeLeaf.CFrame.Position))
	for _, leaf in {a.HingeLeaf,a.BentHinge} do
		local q = leaf.CFrame:PointToObjectSpace(a.HingePin.CFrame.Position)
		near(q,v(math.sign(q.X)*leaf.Size.X/2,0,0),"hinge")
	end
	local function rigid(part, owner)
		local at = owner.CFrame * rest[owner]:ToObjectSpace(rest[part])
		near(part.CFrame.Position,at.Position,part.Name)
		near(part.CFrame.XVector,at.XVector,part.Name)
		near(part.CFrame.YVector,at.YVector,part.Name)
	end
	for _, child in {a.Helm, a.Brim, a.Braid, a.Nose} do rigid(child,a.Face) end
	for _, child in {a.ShieldFace, a.ShieldBoss} do rigid(child,a.ShieldRim) end
	for _, child in {a.HingeLeaf, a.HingePin, a.BentHinge} do rigid(child,a.Glove) end
	local collar = a.Face.CFrame:PointToWorldSpace(v(0,-0.54,0))
	assert(cylinderContains(a.Pauldrons,collar), "head left collar")
	assert(cylinderContains(a.Brim,a.Braid.CFrame:PointToWorldSpace(v(0,0.475,0))), "braid detached")
	for _, part in a:GetChildren() do
		if part.Name == "Eye" then rigid(part,a.Face) end
		local last = previous[part]
		if last then
			local change = (last.Position-part.CFrame.Position).Magnitude
			assert(change < 0.43, part.Name.." jumped "..change.." frame "..checked)
		end
		previous[part] = part.CFrame
		local f = part.CFrame
		local size = part.Size
		local r = (f.XVector:Abs()*size.X + f.YVector:Abs()*size.Y + f.ZVector:Abs()*size.Z)/2
		assert(f.X+r.X < 19*220-4 and f.X-r.X > 19*220-10.1, part.Name.." entered the lane")
	end
	for _, piece in {a.HingeLeaf,a.BentHinge,a.Glove,a.HingePin} do
		for _, solid in {a.ShieldRim,a.ShieldFace,a.ShieldBoss,a.Face,a.Braid,a.Breastplate} do
			assert(not touches(piece, solid), piece.Name.." through "..solid.Name.." at "..checked)
		end
	end
end
local function frames(n)
	for _=1,n do advance(1/15);connected() end
end
advance(0.41)
assert(moves==1)
connected()
frames(3)
local idleNose = actor.Nose.CFrame.Position
frames(7)
assert(moves == 11 and (actor.Nose.CFrame.Position - idleNose).Magnitude > .002)
local idle = localPoint(actor.HingePin.CFrame.Position)
local low = localPoint(actor.ShieldRim.CFrame.Position)
stand(-5,6)
frames(18)
local raised = localPoint(actor.HingePin.CFrame.Position)
assert(raised.Y > idle.Y+0.35 and raised.Z > idle.Z+0.32)
assert(base:VectorToObjectSpace(actor.Face.CFrame.ZVector).X < -0.4)
stand(9,2)
frames(16)
assert(base:VectorToObjectSpace(actor.Face.CFrame.ZVector).X > 0.5)
snapshot = state("approaching","away")
frames(5)
assert(localPoint(actor.HingePin.CFrame.Position).Y > idle.Y+0.35)
snapshot = state("approaching","home")
prompt.Enabled = false
frames(16)
local up = localPoint(actor.ShieldRim.CFrame.Position)
local tucked = localPoint(actor.HingePin.CFrame.Position)
assert(up.Y > low.Y+0.45 and up.Z > low.Z+0.35 and tucked.Y < idle.Y-0.44)
assert(actor.Face.CFrame.ZVector:Dot(v(0,0,1)) > .98)
assert(not prompt.Enabled)
snapshot = state()
prompt.Enabled = true
frames(20)
assert(localPoint(actor.HingePin.CFrame.Position).Y > idle.Y+0.35)
for i=1,6 do
	snapshot = state("at_walls","home")
	frames(i+1)
	snapshot = state()
	stand(if i%2 == 0 then 8 else -8,2)
	frames(4)
end
snapshot = state()
snapshot.battleSessions = {{defenderVillageId="home", status="open"}}
frames(12)
near(localPoint(actor.ShieldRim.CFrame.Position),up,"battle")
snapshot = state()
stand(0,-5)
frames(22)
near(localPoint(actor.ShieldRim.CFrame.Position),low,"settled shield")
assert((localPoint(actor.HingePin.CFrame.Position)-idle).Magnitude < .08)
print("PASS  "..checked.." poses, connected shoulders, grip, braid and ironwork, two visitor sides, targeted warning, battle and reversal")

-- The two scouts are already resolved. Only the exact local prompt can
-- consume a short-lived invitation. A delayed callback has no say in poses.
do
	stop()
	local calls = 0
	local outcome: any = true
	local function welcome(from)
		calls += 1
		assert(from == prompt and prompt.Enabled)
		if outcome == "broken" then error("no welcome") end
		return outcome
	end
	local function startVisit()
		table.clear(previous)
		stop = captain.start(run,world,details,player,current,warning,welcome)
		advance(0.41)
		connected()
	end
	local function facing()
		return base:VectorToObjectSpace(actor.Face.CFrame.ZVector)
	end
	local function pin() return localPoint(actor.HingePin.CFrame.Position) end
	stand(-4,6)
	startVisit()
	frames(2)
	assert(calls == 1 and pin().Y < idle.Y+0.06 and facing().Y < -0.17, "lift preceded the glance")
	frames(9)
	local face = actor.Face.CFrame
	assert(face.ZVector:Dot((actor.HingePin.CFrame.Position-face.Position).Unit) > 0.975, "missed the pin")
	assert(pin().Y > idle.Y+0.53 and pin().Z > idle.Z+0.36)
	frames(8)
	assert(facing().X < -0.45 and facing().Y > -0.065, "did not meet the visitor's eye")
	local heldAt = pin()
	frames(5)
	assert(facing().Y < -0.15 and (pin()-heldAt).Magnitude < 0.03, "no nod or hinge released")
	frames(10)
	assert(facing().Y > -0.04 and calls == 1)
	-- Newest input wins, including cancellation a beat into the nod.
	prompt.Enabled = false
	frames(10)
	prompt.Enabled = true
	stand(8,3)
	frames(23)
	assert(calls == 2 and facing().X > .50 and facing().Y < -.11)
	local dipped = facing().Y
	snapshot = state("approaching","home")
	frames(1)
	assert(facing().Y > dipped+0.035 and facing().X < .51, "warning waited for nod")
	frames(10)
	near(localPoint(actor.ShieldRim.CFrame.Position),up,"warning interrupted nod")
	snapshot = state()
	frames(30)
	assert(calls == 2 and math.abs(facing().Y) < .05 and pin().Y > idle.Y+.53)
	stop()
	untouched(rest)

	-- No callback on a disabled prompt, an out-of-sphere visitor, the
	-- back of the post, or during alert. Normal acting survives bad input.
	stand(0,10.5)
	startVisit()
	stand(0,-4)
	frames(1)
	stand(-4,6)
	snapshot = state("at_walls","home")
	frames(2)
	prompt.Enabled = false
	snapshot = state()
	frames(6)
	assert(calls == 2)
	outcome = "broken"
	prompt.Enabled = true
	frames(5)
	assert(calls == 3 and facing().X < -0.3)
	stop()
	outcome = 1
	startVisit()
	frames(6)
	assert(calls == 4 and facing().X < -.4, "truthy value accepted")
	stop()
	outcome = true
	startVisit()
	frames(4)
	stand(-4,10)
	frames(1)
	stand(-4,6)
	frames(19)
	assert(calls == 5 and facing().Y > -.05, "replayed nod after leaving range")
	settings.ReducedMotionEnabled = true
	advance(0.1)
	untouched(rest)
	advance(0.41)
	assert(calls == 5)
	settings.ReducedMotionEnabled = false
	stop()
	untouched(sourceRest)
	untouched(awayRest)
	stop = captain.start(run,world,details,player,current,warning)
	advance(.41)
	print("PASS  guarded greeting, pin gaze, offer and single nod, immediate warning and range cancellation")
end

-- The copy, not its badge, controls the pose. Lose one gate at a time.
local function resume()
	advance(0.41)
	assert(actor.HingePin.CFrame ~= rest[actor.HingePin])
end
local function paused()
	local count = moves
	advance(0.41)
	assert(moves == count)
	untouched(rest)
	untouched(sourceRest)
	untouched(awayRest)
end
stand(4,6)
for _, field in {
	{"OwnerUserId",89}, {"VisibilityLayer","Shell"}, {"Foreign",true},
	{"PrivatePlayerGuiSource",true}, {"VillageId","away"},
} do
	local old = detail:GetAttribute(field[1])
	detail:SetAttribute(field[1], field[2])
	paused()
	detail:SetAttribute(field[1], old)
	resume()
end
for _, pair in {
	{player,"Character",nil}, {settings,"ReducedMotionEnabled",true},
	{camera,"CameraType",r.Enum.CameraType.Scriptable}, {camera,"CFrame",base*cf(0,0,80)},
	{camera,"CFrame",base*cf(0,1,-10)}, {world,"CurrentCamera",nil}, {root,"CFrame",base*cf(0,0,49)},
	{detail,"Parent",gui}, {prompt,"Parent",nil}, {actor.Braid,"Parent",nil}, {actor.Glove,"Anchored",false},
	{actor.ShieldRim,"CanQuery",true}, {actor.Sleeve,"CanTouch",true},
} do
	local object, key = pair[1], pair[2]
	local old = object[key]
	object[key] = pair[3]
	paused()
	object[key] = old
	resume()
end
snapshot = nil
paused()
local duplicate = actor.ShieldBoss:Clone()
duplicate.Parent = actor
snapshot = state()
paused()
duplicate:Destroy()
resume()
snapshot.world.villages[1].kingdomId = "other"
paused()
snapshot = state()
resume()
snapshot = {kingdom={id="ours"},world={villages={}}}
paused()
snapshot = state()
resume()

-- A delayed server packet should not rush through a whole movement.
local before = moves
for _ = 1,60 do advance(1/60) end
assert(moves == before + 15)
snapshot = state("at_walls","home")
local last = actor.HingePin.CFrame.Position
advance(4)
assert((last-actor.HingePin.CFrame.Position).Magnitude < 0.36)
local older, saved = detail,rest
detail = copy()
details.home,actor,rest = detail,detail.CaptainElin,record(detail)
resume()
untouched(saved)
older:Destroy()
actor.Braid:Destroy()
advance(0.1)
assert(actor.HingePin.CFrame == rest[actor.HingePin])
detail:Destroy()
detail = copy()
details.home,actor,rest = detail,detail.CaptainElin,record(detail)
resume()
stop()
stop()
assert(not tick)
untouched(rest)
untouched(sourceRest)
untouched(awayRest)
print("PASS  fixed breastplate, 15 Hz cap, pauses, lost ownership, role and source guards, damaged pose and publication replacement")

-- Mock only the optional asynchronous art exchange. Strip the original
-- pieces from the display and give the replacements nonzero bounds offsets.
local installed, released, ready, reject = 0,0,false,false
local swapped, offsets, shell = {},{},{}
local costume
modules.ElinGallery = {start=function(model)
	assert(model == actor)
	local session: any = {ready=ready}
	costume = session
	local function exchange(part)
		local clone = part:Clone()
		local offset = cf(.08,.14,-.11)
		clone.CFrame = part.CFrame * offset
		part.Parent = nil
		clone.Parent = model
		shell[part], offsets[part] = clone, offset
		table.insert(swapped,part)
		return clone,offset
	end
	function session.install(parts)
		installed += 1
		session.pauldrons = exchange(actor.Pauldrons)
		local draw, delta = {}, {}
		for i, part in parts do
			local key = part.Name
			if key == "Face" or key == "ShieldRim" or key == "Vambrace" or key == "Glove" or key == "Sleeve" then
				draw[i],delta[i] = exchange(part)
			else draw[i] = part end
		end
		if reject then error("partial costume") end
		return draw,delta
	end
	function session.stop()
		released += 1
		for _, item in swapped do
			shell[item]:Destroy()
			item.Parent = model
		end
		table.clear(swapped)
	end
	return session
end}
run.IsStudio = function() return true end
-- Compare equal settled alerts and identical timing, including an
-- interrupted exchange and a viewer revoked before the art is ready.
local function start() return captain.start(run,world,details,player,current,warning) end
stand(1,6)
snapshot = state("approaching","home")
local function settle()
	advance(.41)
	for _=1,24 do advance(1/15) end
end
stop = start()
settle()
local plain = record(detail)
assert(installed == 0)
costume.ready = true
snapshot = nil
paused()
assert(installed == 0 and released == 1)
snapshot = state("approaching","home")
ready = true
settle()
assert(#swapped == 6 and installed == 1 and #actor:GetChildren() == 26)
for part, pose in plain do
	local display = shell[part] or part
	local frame = if shell[part] then pose*offsets[part] else pose
	near(frame.Position,display.CFrame.Position,part.Name)
	near(frame.ZVector,display.CFrame.ZVector,part.Name)
end
local shoulder = costume.pauldrons
local at = shoulder.CFrame
snapshot = state()
settle()
assert(shoulder.CFrame == at and actor.Breastplate.CFrame == base)
stop()
untouched(rest)
assert(released == 2 and #actor:GetChildren() == 26)
reject = true
stop = start()
resume()
assert(installed == 2 and released == 3 and #actor:GetChildren() == 26)
stop()
untouched(rest)
reject = false
stop = start()
broken = true
tick(0.5)
assert(warnings == 1 and not tick and released == 4 and #actor:GetChildren() == 26)
untouched(rest)
untouched(sourceRest)
untouched(awayRest)
print("PASS  delayed costume, five moving offsets, fixed pauldrons, interrupted installation and partial bulk failure")
