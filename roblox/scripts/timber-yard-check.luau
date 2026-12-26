--!strict
-- Measure the Timber Camp and approach in the actual private settlement.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local v = r.Vector3.new
local modules: any = {
	Buildings = require("../src/shared/Buildings"), Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"), MarchPath = require("../src/shared/MarchPath"),
}
local villagers = require("../src/shared/VillagerSpec")
local function noop() end
local changed: any
modules.WorldSession = { StateChanged = { Event = { Connect = function(_, fn) changed = fn end } } }
local container: any = { MerlinWayfarer = "MerlinWayfarer", CaptainElin = "CaptainElin" }
function container:WaitForChild(key) return if key == "WorldShared" then self else key end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local services = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"), Players = players }
local world, gui = r.Instance.new("Folder"), r.Instance.new("PlayerGui")
local player = { Parent = players, UserId = 102, Name = "Guard", FindFirstChildOfClass = function(_, key)
	return if key == "PlayerGui" then gui else nil
end }
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = world, game = { GetService = function(_, key) return services[key] end },
	script = { Parent = container }, require = function(key) return assert(modules[key], key) end, print = noop,
	task = { spawn = noop, defer = function(fn, ...) fn(...) end },
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "home", name = "Court", kingdomId = "ours", x = 19, y = 33, isCapital = true, buildings = {}, stateVersion = 1 }
local away = { id = "away", name = "Hill", kingdomId = "theirs", x = 17, y = 45 }
local snapshot = { world = { villages = { away, home } } }
local function refresh()
	modules.SettlementBuilder.onState(player, snapshot, "ours")
	changed(player)
end

-- Conservative extents, including rotated props and pitched roofs.
local function bounds(part)
	local at, half = part.CFrame, part.Size * 0.5
	local radius = at.XVector:Abs() * half.X + at.YVector:Abs() * half.Y + at.ZVector:Abs() * half.Z
	return at.Position - radius, at.Position + radius
end

services.GuiService = { ReducedMotionEnabled = false }
for _, name in { "TimberWork", "TimberCraft", "RowanWaymarks" } do
	local file = "roblox/src/client/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local function gap(a, b, lo, hi)
	return math.max(a.X-hi.X, lo.X-b.X, a.Y-hi.Y, lo.Y-b.Y, a.Z-hi.Z, lo.Z-b.Z)
end

local clearance, reach, other = math.huge, 0, math.huge
local function check(sequence, cap)
	local detail = assert(gui:FindFirstChild("SettlementDetail_home", true))
	assert(detail:GetAttribute("OwnerUserId") == player.UserId and detail:GetAttribute("VisibilityLayer") == "OwnerDetail")
	local yard = detail.B_timber
	local base = assert(yard:FindFirstChild("Floor") or yard:FindFirstChild("BuildPlot"))
	local ground = detail.Ground
	local basis = base.CFrame * r.CFrame.new(0, -base.Size.Y/2, 0)
	local feet = modules.TimberWork.feet(base)
	local site = basis:ToObjectSpace(feet)
	local function localBounds(part)
		return bounds({ CFrame = basis:ToObjectSpace(part.CFrame), Size = part.Size })
	end
	-- Only the upper work surface can project over LaneWest. All feet
	-- and the bottom of both trestles stand on the dirt behind the paving.
	local lo = site.Position + v(-4.5,0,-1.55)
	local hi = site.Position + v(4.5,6.5,1.55)
	local lower = site.Position + v(4.5,.60,1.10)
	local upper = lo + v(0,.60,0)
	local minGround, maxGround = localBounds(ground)
	assert(ground.CanCollide and math.abs(maxGround.Y-lo.Y) < .001 and minGround.X < lo.X and minGround.Z < lo.Z
		and maxGround.X > hi.X and maxGround.Z > hi.Z, "The camp yard needs solid, level ground")
	local spot = v(-11.4,3.56,25)
	local eye = v(-6,5.5,70)
	local views = { eye, v(-6,4.9,68), v(-6,5.5,72) }
	local targets, contacts = {}, 0
	-- Sample a different point of the real stroke in each settlement.
	-- The complete animation and hand contacts have their own art test.
	local model = r.Instance.new("Model")
	local rig = modules.TimberCraft.build(model, feet)
	local progress = modules.TimberCraft.rack(model, feet)
	progress(sequence/30)
	assert(#model:GetChildren()<=170)
	local level = yard:GetAttribute("Level")
	assert(level == math.min(cap, sequence), "Stale timber geometry")
	rig.pose(sequence * .113, 1, if sequence == cap then 1 else 0)
	for _, part in model:GetChildren() do
		assert(part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery)
		local a, b = localBounds(part)
		assert(a.X >= lo.X and b.X <= hi.X and a.Y >= lo.Y-.001 and b.Y <= hi.Y and a.Z >= lo.Z and b.Z <= hi.Z,
			part.Name .. " outside the reserved yard")
		if a.Y < lower.Y then assert(b.Z <= lower.Z, part.Name .. " in the road") end
		if part.Name == "Sole" or part.Name == "Foot" or part.Name == "PostShoe" then
			assert(math.abs(a.Y - maxGround.Y) < .001, part.Name .. " leaves the ground")
			contacts += 1
		elseif part.Name == "Eye" or part.Name == "Palm" then
			table.insert(targets, basis:PointToObjectSpace(part.CFrame.Position))
		end
	end
	model:Destroy()
	assert(contacts == 6 and #targets == 4)
	assert(site.ZVector.Z > .99999 and site.YVector.Y > .99999, "Wrong yard orientation")
	assert(site.ZVector:Dot((eye-site.Position).Unit) > .95, "Carpenter faces away from the lane")
	local streetA, streetB = localBounds(detail.StreetMain)
	for _, view in views do
		assert(streetA.X < view.X and streetB.X > view.X and streetA.Z < view.Z and streetB.Z > view.Z)
	end

	-- Leave StreetMain, round the end of the rail by the planter,
	-- pass the court bench, turn by the stack, then cross to the door.
	local front = base.Size.Z/2
	local walk = {
		eye, v(-6,0,45.8), v(-17.5,0,45.8), v(-17.5,0,25), spot,
		v(spot.X,0,front + 5.8), v(0,0,front + 5.8), v(0,0,front - 2),
	}
	local aisles = {}
	for i = 2, if level == 0 then 5 else #walk do
		local p, q = walk[i-1], walk[i]
		local start, finish = p:Min(q), p:Max(q)
		table.insert(aisles, { v(start.X-1.5, .62, start.Z-1.5), v(finish.X+1.5, 6.5, finish.Z+1.5) })
	end
	local function passable(name, a, b)
		for i, aisle in aisles do
			if gap(a, b, aisle[1], aisle[2]) <= 0 then
				error(string.format("%s cuts across walking segment %d", name, i))
			end
		end
	end
	passable("Carpenter",lo,hi)
	local prompts = 0
	for _, item in detail:GetDescendants() do
		if item:IsA("ProximityPrompt") then
			local anchor = if item.Parent:IsA("Model") then item.Parent.PrimaryPart else item.Parent
			local d = (basis:PointToObjectSpace(anchor.CFrame.Position) - spot).Magnitude
			if item:IsDescendantOf(yard) then
				prompts += 1
				assert(item.Name == "InteractPrompt" and item.Parent == yard.Structure and not item.RequiresLineOfSight)
				assert(d < item.MaxActivationDistance - 1, "Timber prompt out of reach")
				reach = math.max(reach,d)
			else
				other = math.min(other, d-item.MaxActivationDistance)
				assert(d > item.MaxActivationDistance + 1, "Timber competes with " .. item.Name)
			end
		elseif item:IsA("BasePart") and item ~= ground then
			local a,b = localBounds(item)
			local space = math.min(gap(a,b,lo,lower), gap(a,b,upper,hi))
			assert(space > .025, "Carpenter crowds " .. item.Name .. " by " .. tostring(space))
			clearance = math.min(clearance, space)
			if b.Y <= .62 or a.Y > 6.5 or item.Transparency == 1 and not item.CanCollide then continue end
			-- The existing low noncolliding trim crosses the door at ankle height.
			if not (item == base or item.Name == "FoundationCourse" and item.Parent == yard and not item.CanCollide and b.Y < 1.51) then
				passable(item.Name,a,b)
			end
			if item.Transparency == 1 or b.X < lo.X or a.X > eye.X or b.Z < lo.Z or a.Z > views[3].Z then continue end
			for _, view in views do
				for _, target in targets do
					local first, last = (a-view)/(target-view), (b-view)/(target-view)
					local enter, leave = first:Min(last), first:Max(last)
					assert(math.max(0,enter.X,enter.Y,enter.Z) > math.min(1,leave.X,leave.Y,leave.Z),
						item.Name .. " obscures carpentry from StreetMain")
				end
			end
		end
	end
	assert(prompts == 1)
	-- The four villagers walk line segments between these waypoints.
	for _, point in villagers.route(1) do
		local x = detail:GetAttribute("CenterX") + point.x
		assert(x > feet.X + 8, "Market crowd enters the timber yard")
	end
end

-- Exercise every real level, including the 21–30 states above the visual
-- growth cap. Read each maximum from the economy instead of copying a list.
local caps, maximum = {}, 0
local economy = fs.readFile("packages/game-core/src/economy.ts")
for _, id in modules.Buildings.ORDER do
	local cap = assert(tonumber(economy:match('id: "' .. id .. '"[^\n]-maxLevel: (%d+)')), id)
	caps[id] = cap
	maximum = math.max(maximum, cap)
end
for level = 0, maximum do
	for _, id in modules.Buildings.ORDER do home.buildings[id] = math.min(level, caps[id]) end
	home.stateVersion += 1
	refresh()
	check(level, caps.timber)
end
print(string.format("PASS  timber site L0–%d, minimum separation %.3f, prompt %.2f away, others %.2f beyond activation",
	caps.timber, clearance, reach, other))

-- CLIENT PROBE. Rebuild a first-level plot and drive the actual local
-- animator with a fake clock. No art is added to the replicated source.
home.buildings.timber = 1
home.stateVersion += 1
refresh()
local source = assert(gui:FindFirstChild("SettlementDetail_home",true))
local folder = assert(world:FindFirstChild("Settlements"))
local function copy()
	local item = source:Clone()
	item:SetAttribute("PrivatePlayerGuiSource",nil)
	item.Parent = folder
	return item
end
local details = {home=copy()}
local camera = { CameraType = r.Enum.CameraType.Custom }
local view = {CurrentCamera=camera, FindFirstChild=function(_,key) return world:FindFirstChild(key) end}
local tick
local run = {Heartbeat={Connect=function(_,fn)
	assert(not tick)
	tick=fn
	return {Disconnect=function() tick=nil end}
end}}
local character = r.Instance.new("Model")
local root = r.Instance.new("Part")
root.Name, root.Parent = "HumanoidRootPart", character
player.Character = character
local feet = modules.TimberWork.feet(details.home.B_timber.Floor)
root.CFrame = feet*r.CFrame.new(0,3,6)
local function job(id, building)
	return {villageId=id,building=building,targetLevel=2,startedAt="100",completesAt="150"}
end
local state, paused, time = nil, false, 110
local function sync(paid,warning)
	state = { kingdom={id="ours"}, world=snapshot.world,
		constructionJobs=if paid then {job("home","timber")} else {job("away","timber"),job("home","hq")},
		waitingConstructionJobs={job("home","timber")},
		watchReports=if warning then {{targetVillageId=warning,status="approaching"}} else {} }
end
local keeper = luau.load(fs.readFile("roblox/src/client/MerlinActing.luau"),{environment=env})()
local stop = modules.TimberWork.start(run,view,details,player,function() return state,paused end,
	keeper.warning,function() return time end,tonumber)
local function step(n)
	for _=1,n do tick(1/15) end
	assert(not source:FindFirstChild("CampCarpenter"))
end
local function actor() return assert(details.home:FindFirstChild("CampCarpenter")) end
local function absent()
	step(1)
	assert(not details.home:FindFirstChild("CampCarpenter"))
end
local function span()
	local p = actor().Runner
	local lo,hi = math.huge,-math.huge
	for _=1,43 do
		step(1)
		local x = feet:PointToObjectSpace(p.CFrame.Position).X
		lo,hi = math.min(x,lo),math.max(x,hi)
	end
	return hi-lo
end
absent()
sync(false)
step(1)
assert(span() < .001,"waiting or foreign work moved the plane")
local rough=actor().Stave1.Color
do
	local worker=actor()
	local function glance()
		return worker.Face.CFrame.ZVector:Dot(feet.XVector)
	end
	local function cast()
		return modules.RowanWaymarks.reveal(worker,worker.SawBlade)
	end
	local rest=worker.Runner.CFrame
	local light=cast()
	assert(glance()<0)
	step(1)
	assert(glance()<.1,"Instant turn")
	step(9)
	assert(glance()>.89 and worker.Runner.CFrame==rest,"The resting carpenter ignored True Sight or began work")
	step(30)
	assert(glance()<0,"Waiting for the player left the head turned")
	light:Destroy()
	step(1)
	local again=cast()
	step(9)
	assert(glance()>.89)
	again:Destroy()
	step(1)
	assert(glance()>.5,"Snapped back on early close")
	step(12)
	assert(glance()<0)
	services.GuiService.ReducedMotionEnabled=true
	local quiet=cast()
	step(1)
	local before=worker.Face.CFrame
	step(10)
	assert(before==worker.Face.CFrame and glance()<0)
	services.GuiService.ReducedMotionEnabled=false
	step(10)
	assert(glance()<0,"Replayed a suppressed reaction")
	quiet:Destroy()
	step(1)
	print("PASS  carpenter spots the private spell once, settles, releases early and respects reduced motion")
end
sync(true,"away")
step(10)
assert(actor().Stave1.Color~=rough and actor().Stave2.Color==rough)
time=149
step(1)
assert(actor().Stave4.Color~=rough)
assert(span() > 1.9,"no working stroke")
local body=actor()
paused=true
local at=body.Runner.CFrame
step(20)
assert(body.Runner.CFrame == at)
paused=false
sync(true,"home")
step(12)
local bowed=body.WoolCap.CFrame
assert(span()<.001 and body.WoolCap.CFrame == bowed,"continued through alarm")
sync(true)
step(12)
assert(span()>1.9)
services.GuiService.ReducedMotionEnabled=true
step(1)
local quiet=body.WoolCap.CFrame
assert(span()<.001 and body.WoolCap.CFrame == quiet)
services.GuiService.ReducedMotionEnabled=false
for _,second in {99,150,999} do
	time=second
	step(1)
	assert(span()<.001 and actor().Stave1.Color==rough,"work outside paid interval")
end
time=110
for _,bad in {"bad time","100"} do
	sync(true)
	state.constructionJobs[1].completesAt=bad
	step(1)
	assert(span()<.001)
end
sync(true)
local function returns()
	step(1)
	assert(actor().Parent==details.home)
end
local old=details.home
details.home=copy()
returns()
assert(not old:FindFirstChild("CampCarpenter"))
local detail=details.home
for key,bad in {OwnerUserId=999,PrivatePlayerGuiSource=true,Foreign=true,VillageId="away",VisibilityLayer="Public"} do
	local good=detail:GetAttribute(key)
	detail:SetAttribute(key,bad)
	absent()
	detail:SetAttribute(key,good)
	returns()
end
home.kingdomId="theirs"
absent()
home.kingdomId="ours"
returns()
detail.B_timber:SetAttribute("Level",2)
absent()
detail.B_timber:SetAttribute("Level",1)
returns()
root.CFrame=feet*r.CFrame.new(0,3,60)
absent()
root.CFrame=feet*r.CFrame.new(0,3,6)
returns()
player.Character=nil
absent()
player.Character=character
returns()
state=nil
absent()
sync(true)
returns()
stop()
assert(not tick and not detail:FindFirstChild("CampCarpenter"))
print("PASS  local carpenter follows only paid home work, pauses, warnings, motion setting, time bounds and revocation")
