--!strict
-- Actual Wayfarer at Emberfall scale, simulated owner transport, heartbeat
-- and camera. This exercises geometry and lifetime, not Studio rendering.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v = r.CFrame.new, r.Vector3.new
local modules, settings = {}, {ReducedMotionEnabled=false}
local container = {WaitForChild=function(_, key) return key end}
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
local builder = load("server/MerlinWayfarer")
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
local base = detail.Merlin.Mantle.CFrame
local function stand(x, z)
	head.CFrame = base * cf(x,0.76,z)
	root.CFrame = head.CFrame * cf(0,-1.5,0)
end
stand(0,24)
local clock, moves = 1.2, 0
local camera = {CFrame=base * cf(0,1,15)}
local world = {
	CurrentCamera=camera, GetServerTimeNow=function() return clock end,
	FindFirstChild=function(_, key) return scene:FindFirstChild(key) end,
	BulkMoveTo=function(_, parts, poses, mode)
		assert(mode == r.Enum.BulkMoveMode.FireCFrameChanged and #parts == 23 and #poses == 23)
		for i, part in parts do
			assert(part.Parent == details.home.Merlin and part.Parent.Parent.Parent == folder)
			part.CFrame = poses[i]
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
-- All 32 originals stay in place. Allow a bounded set of local props,
-- including a fault halfway through their construction.
local made, failOn = {}, 0
env.Instance = {new=function(kind)
	assert(kind == "Part")
	if #made+1 == failOn then error("test failure opening book") end
	local part = r.Instance.new(kind)
	table.insert(made,part)
	return part
end}
local acting = load("client/MerlinActing")
local stop = acting.start(run, world, details, player, current)
local function advance(dt)
	clock += dt
	tick(dt)
	assert(tick and warnings == 0)
end
local function frames(n)
	for _ = 1, n do advance(1/15) end
end
local function record(model)
	local poses = {}
	for _, part in model.Merlin:GetChildren() do poses[part] = part.CFrame end
	return poses
end
local function untouched(poses)
	for part, frame in poses do assert(part.CFrame == frame, "changed "..part.Name) end
end
local sourceRest, awayRest, rest = record(source), record(away), record(detail)
local actor = detail.Merlin
local prompt = actor.Mantle.MeetMerlin
local axis = rest[actor.RowanStaff]
local function endAt(part, sign) return part.CFrame:PointToWorldSpace(v(0,0,part.Size.Z*0.5*sign)) end
local left, right
for part, pose in rest do
	if part.Name == "Sleeve" then
		if base:ToObjectSpace(pose).X < 0 then left = part else right = part end
	end
end
local function near(a,b, label)
	assert((a-b).Magnitude < 0.005, label .. " gap " .. (a-b).Magnitude)
end
-- Separating axis test on the actual oriented boxes. A mathematically
-- fixed wrist can still leave daylight between the hand and sleeve.
local function touches(a,b)
	local function axes(p) return {p.CFrame.XVector,p.CFrame.YVector,p.CFrame.ZVector} end
	local function radius(p,axis)
		local d = p.CFrame:VectorToObjectSpace(axis)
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
-- Lune raises on Parent access after Destroy.
local function live(part)
	local ok, parent = pcall(function() return part.Parent end)
	if not ok then assert(tostring(parent):find("destroyed",1,true)) end
	return ok and parent
end
local function attached()
	local paper = actor.Pages
	local n = 0
	for _, part in made do
		if not live(part) then continue end
		assert(part.Parent == paper and part.Anchored and not part.Archivable and not part.CastShadow)
		assert(not part.CanQuery and not part.CanTouch and not part.CanCollide)
		n += 1
	end
	assert(n == #paper:GetChildren() and (n == 0 or n == 1 or n == 12))
	local cuff = paper:FindFirstChild("Cuff")
	assert(touches(actor.BookHand,right) or (cuff and touches(right,cuff) and touches(cuff,actor.BookHand)), "visible wrist gap")
	if n == 0 then return 0 end
	assert(cuff and touches(right,cuff))
	if n == 1 then return 0 end
	local leaf, seam = paper.FacingPage, paper.Binding
	assert(touches(seam,paper) and touches(seam,leaf) and touches(leaf,paper.FacingBoard))
	local hinge = leaf.CFrame * cf(-0.385,0,0.078)
	near(hinge.Position, seam.CFrame.Position, "spine")
	near(hinge.YVector, seam.CFrame.YVector, "binding axis")
	for _, mark in paper:GetChildren() do
		if mark == cuff then continue end
		assert(touches(mark,leaf) or touches(mark,paper), "floating "..mark.Name)
		assert(not touches(mark,actor.BookHand), "hand clips "..mark.Name)
	end
	return math.acos(math.clamp(leaf.CFrame.XVector:Dot(paper.CFrame.XVector),-1,1))
end
local function closed()
	for _,part in made do assert(not live(part), "stale prop") end
end
local function contact()
	assert(actor.Mantle.CFrame == base and prompt.Parent == actor.Mantle and prompt.MaxActivationDistance == 11.5)
	for part, pose in rest do
		if part.Name == "Boot" or part.Name == "Robe" then assert(part.CFrame == pose) end
	end
	local shaft = actor.RowanStaff.CFrame
	near(shaft:PointToWorldSpace(v(0,-2.75,0)), axis:PointToWorldSpace(v(0,-2.75,0)), "staff foot")
	local hand = shaft:PointToObjectSpace(actor.Grip.CFrame.Position)
	assert(math.abs(hand.X) + math.abs(hand.Z) < 0.004 and math.abs(hand.Y)<2.75)
	near(endAt(left,-1),endAt(actor.Forearm,1),"elbow")
	near(endAt(actor.Forearm,-1),actor.Grip.CFrame.Position,"staff hand")
	for _, sleeve in {left,right} do
		near(endAt(sleeve,1),rest[sleeve]:PointToWorldSpace(v(0,0,sleeve.Size.Z/2)),"shoulder")
	end
	near(endAt(right,-1),actor.BookHand.CFrame.Position + actor.Pages.CFrame:VectorToWorldSpace(
		rest[actor.Pages]:VectorToObjectSpace(rest[right]:PointToWorldSpace(v(0,0,-right.Size.Z/2))-rest[actor.BookHand].Position)), "book wrist")
	for _, part in {actor.BookHand,actor.LeatherCover} do
		near(actor.Pages.CFrame:PointToObjectSpace(part.CFrame.Position),rest[actor.Pages]:PointToObjectSpace(rest[part].Position),"book "..part.Name)
	end
	assert(#actor:GetChildren() == 32)
end
local function facing() return base:ToObjectSpace(actor.Face.CFrame).ZVector end
local function reading()
	local paper = actor.Pages
	assert(math.abs(attached() - 2.72) < 0.001)
	local eye = v(0,0,0)
	for _, part in actor:GetChildren() do if part.Name == "Eye" then eye += part.CFrame.Position/2 end end
	local origin = paper.CFrame:PointToObjectSpace(eye)
	local ray = paper.CFrame:VectorToObjectSpace(actor.Face.CFrame.ZVector)
	assert(origin.Z < -0.125 and ray.Z > 0.20)
	local hit = origin + ray * ((-0.125-origin.Z)/ray.Z)
	assert(math.abs(hit.X) < 0.18 and math.abs(hit.Y) < 0.24, "gaze misses the writing")
	local other = paper.FacingPage.CFrame
	assert(other.ZVector:Dot((eye-other.Position).Unit) > 0.20, "back of leaf facing reader")
	for _, normal in {-paper.CFrame.ZVector,other.ZVector} do
		assert(normal:Dot(base.ZVector)>0.10 and normal.Y>0.80, "page hidden from the lane")
	end
end
advance(0.4)
local last, middle = 0, 0
for _ = 1,14 do
	advance(1/15)
	contact()
	local angle = attached()
	assert(angle >= last and angle-last < 0.8, "leaf jumped while opening")
	if angle>0.2 and angle<2.5 then middle += 1 end
	last = angle
end
assert(middle>=3 and #made==12, "must open progressively and reuse pieces")
assert(moves == 15, "not initialized")
reading()
assert(facing().X > 0.34 and facing().Y < -0.24, "must read beside the lane")
assert(actor.Pages.CFrame.Y > rest[actor.Pages].Y + 0.13)
contact()
stand(-5,6)
for _ = 1,22 do
	advance(1/15)
	contact()
	local angle = attached()
	assert(angle <= last and last-angle < 0.91, "leaf jumped while closing")
	last = angle
end
closed()
assert(facing().X < -0.57 and math.abs(facing().Y)<0.08, "should glance at the visitor")
stand(4,7)
frames(22)
assert(facing().X > 0.43 and math.abs(facing().Y)<0.08)
-- Hold a quiet clock while real heartbeat steps exercise the partial lift.
stand(0,24)
local function sample()
	clock = 2.4
	advance(1/15)
	contact()
	return attached()
end
for _, status in {"approaching","at_walls","battle"} do
	local angle
	for _ = 1,8 do angle = sample() end
	assert(angle > 0.5 and angle < 2.5)
	snapshot = state(if status == "battle" then nil else status,"home")
	if status == "battle" then snapshot.battleSessions={{status="open",defenderVillageId="home"}} end
	assert(sample() < angle, "interrupt did not reverse the leaf")
	for _ = 1,10 do sample() end
	closed()
	snapshot = state()
end
for _ = 1,45 do sample() end
reading()
settings.ReducedMotionEnabled = true
advance(0.1)
closed()
untouched(rest)
settings.ReducedMotionEnabled = false
advance(0.5)
for _ = 1,20 do sample() end
reading()
local torn = actor.Pages.FacingPage
torn.Parent = nil
advance(0.1)
closed()
untouched(rest)
stand(4,7)
advance(0.5)
print("PASS  two visible pages, 12 temporary parts, writing in gaze, wrist contact, folding, mid-turn alerts and torn leaf cleanup")
snapshot = state("approaching","away")
frames(25)
near(actor.Amber.CFrame.Position,rest[actor.Amber].Position,"other village")
stand(-6,5)
for _, status in {"approaching","at_walls","battle"} do
	snapshot = state(status,"home")
	if status == "battle" then snapshot.battleSessions = {{status="open", defenderVillageId="home"}} end
	for i = 1, 50 do
		advance(1/15)
		contact()
	end
	assert(actor.Face.CFrame.ZVector.Z > 0.99, "must face the gate")
	assert(actor.Amber.CFrame.Y < rest[actor.Amber].Y - 0.08)
	assert(actor.Amber.CFrame.Z > rest[actor.Amber].Z + 0.9)
	snapshot = state()
	frames(70)
	near(actor.Amber.CFrame.Position,rest[actor.Amber].Position,"recovery")
	assert(facing().X < -0.6)
end
print("PASS  reading, visitor on both sides, targeted watch and battle, 150 staff plants, connected arms and supported book")
local function off()
	local previous = moves
	advance(0.5)
	assert(moves == previous)
	untouched(rest)
	closed()
end
local function on()
	local previous = moves
	advance(0.5)
	assert(moves == previous+1)
	assert(actor.Face.CFrame ~= rest[actor.Face])
end
local nominal = state("approaching","home")
snapshot = nominal
on()
local character = player.Character
player.Character = nil
off()
player.Character = character
on()
stand(0,58)
off()
stand(-4,6)
on()
camera.CFrame = base * cf(0,0,110)
off()
camera.CFrame = base
on()
world.CurrentCamera = nil
off()
world.CurrentCamera = camera
on()
settings.ReducedMotionEnabled = true
off()
off()
settings.ReducedMotionEnabled = false
on()
snapshot = nil
off()
snapshot = nominal
on()
snapshot = {world=nominal.world, kingdom={id="other"}}
off()
snapshot = nominal
on()
nominal.world.villages[1].kingdomId = "changed"
off()
nominal.world.villages[1].kingdomId = "ours"
on()
for key, value in {OwnerUserId=99, Foreign=true, VisibilityLayer="Shell", PrivatePlayerGuiSource=true, VillageId="away"} do
	local expected = detail:GetAttribute(key)
	detail:SetAttribute(key,value)
	off()
	detail:SetAttribute(key,expected)
	on()
end
detail.Parent = nil
off()
detail.Parent = folder
on()
details.home = source
off()
details.home = detail
on()
local bookHand = actor.BookHand
bookHand.Parent = nil
off()
off()
bookHand.Parent = actor
on()
prompt.Parent = nil
off()
off()
prompt.Parent = actor.Mantle
on()
details.home = nil
off()
local extra = actor.Brow:Clone()
extra.Parent = actor
details.home = detail
off()
extra:Destroy()
on()
local before = moves
for _ = 1, 60 do advance(1/60) end
assert(moves - before <= 16 and moves - before >= 14, "unexpected update rate")
print("PASS  far visitor, camera loss, reduced motion, stale state, owner and role loss, partial model, duplicate brow and 15 Hz cap")
stand(0,24)
snapshot = state()
clock = 1.2
frames(24)
assert(actor.Pages:FindFirstChild("FacingPage"))
local oldPage = actor.Pages
for index = 1, 10 do
	local old, previousDetail = rest, detail
	detail = copy()
	details.home = detail
	actor, rest = detail.Merlin, record(detail)
	if index % 2 == 0 then previousDetail:Destroy() end
	on()
	if index == 1 then
		assert(#oldPage:GetChildren() == 0)
		stand(-4,6)
		snapshot = nominal
	end
	if index % 2 == 1 then untouched(old) end
end
character.Parent = nil
off()
character.Parent = scene
on()
local coat = actor.Coat
coat.Parent = nil
off()
off()
coat.Parent = actor
on()
local nose = actor.Nose
local replacement = nose:Clone()
replacement.CFrame = rest[nose]
rest[nose] = nil
nose:Destroy()
off()
replacement.Parent = actor
rest[replacement] = replacement.CFrame
on()
stop()
stop()
closed()
assert(not tick)
untouched(rest)
untouched(awayRest)
untouched(sourceRest)
stop = acting.start(run, world, details, player, current)
stand(0,24)
snapshot = state()
clock = 1.2
failOn = #made + 6
on()
for _ = 1,12 do
	if not tick then break end
	clock = 2.4
	tick(1/15)
end
assert(not tick and warnings == 1)
closed()
untouched(rest)
failOn = 0
stop = acting.start(run, world, details, player, current)
clock = 1.2
tick(0.5)
for _ = 1,14 do tick(1/15) end
assert(actor.Pages:FindFirstChild("FacingPage"))
world.BulkMoveTo = function() error("test failure") end
tick(0.1)
assert(not tick and warnings == 2)
closed()
untouched(rest)
stop()
print("PASS  ten publications, no source or bystander change, teardown, fresh start and isolated animation failure")
