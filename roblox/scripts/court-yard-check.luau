--!strict
-- Real owner geometry at two lot sizes. Sample the resident rigs as
-- they queue, turn, carry bread, take cover and return to the two courts.
-- Lune checks placement and clearance, not rendering or device speed.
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
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "village-1-capital", name = "Emberfall", kingdomId = "ours", x = 19, y = 33,
	isCapital = true, buildings = {}, stateVersion = 1 }
local other = { id = "village-freehold-3", name = "Dun", kingdomId = "theirs", x = 18, y = 44 }
local v,cf,e = r.Vector3.new,r.CFrame.new,r.Enum
local origin = cf(home.x*modules.Config.TILE_STUDS,0,home.y*modules.Config.TILE_STUDS)
local snapshot:any = {world={id="Emberfall",villages={home,other}}, kingdom={id="ours"}}

-- A conservative street envelope includes shoes, headwear, the carried
-- goods and both sleeves. Reuse real Villagers, including its watch logic.
local workspace = r.Instance.new("Workspace")
workspace.CurrentCamera.CFrame = origin*cf(0,5,88)
local step:any
services.GuiService = {ReducedMotionEnabled=false}
services.RunService = {Heartbeat={Connect=function(_,fn)
	assert(step==nil)
	step=fn
	return {Disconnect=function() step=nil end}
end}}
local localEnv:any = table.clone(env)
localEnv.workspace = workspace
local function client(path)
	local file = "roblox/src/"..path..".luau"
	return luau.load(fs.readFile(file), {debugName=file,environment=localEnv})()
end
modules.SoldierBuild = client("shared/SoldierBuild")
modules.VillagerSpec = client("shared/VillagerSpec")
local villagers = client("client/Villagers")
local movingEdge,boardZ,ticks = 0,0,0
local sizes,boardIndex = {},nil
r.implementMethod("Workspace","BulkMoveTo",function(_,parts,poses,mode)
	assert(mode==e.BulkMoveMode.FireCFrameChanged and #parts==#poses and #parts==56)
	ticks+=1
	if not boardIndex then
		for i,p in parts do
			sizes[i] = p.Size/2
			if p.Name=="BreadBoard" then boardIndex=i end
		end
	end
	for i,pose in poses do
		local h=sizes[i]
		local x=math.abs(pose.X-origin.X)+math.abs(pose.XVector.X)*h.X
			+math.abs(pose.YVector.X)*h.Y+math.abs(pose.ZVector.X)*h.Z
		movingEdge=math.max(movingEdge,x)
	end
	boardZ=poses[assert(boardIndex)].Z-origin.Z
end)
local function walk()
	local prior,low,high=ticks,999,0
	villagers.update(snapshot,0)
	for _=1,84 do
		step(0.5)
		low,high=math.min(low,boardZ),math.max(high,boardZ)
	end
	assert(low<65 and high>126,"baker did not visit both courts")
	snapshot.watchReports={{status="approaching",targetVillageId=home.id}}
	villagers.update(snapshot,42)
	for _=1,28 do step(0.5) end
	assert(boardZ<62,"baker did not take shelter")
	snapshot.watchReports=nil
	villagers.update(snapshot,56)
	for _=1,32 do step(0.5) end
	assert(ticks==prior+144 and boardZ>61)
	villagers.update(nil,72)
	assert(step==nil)
end

local function top(p) return p.CFrame.Y+p.Size.Y/2 end
local function above(p,x,z)
	return math.abs(p.CFrame.X-x)<=p.Size.X/2 and math.abs(p.CFrame.Z-z)<=p.Size.Z/2
end
local bounds={}
local function envelope(p)
	if bounds[p] then return bounds[p] end
	local pose=p.CFrame
	local a,b,c=pose.XVector,pose.YVector,pose.ZVector
	local h=p.Size/2
	local function reach(axis)
		return math.abs(a[axis])*h.X+math.abs(b[axis])*h.Y+math.abs(c[axis])*h.Z
	end
	bounds[p]=v(reach("X"),reach("Y"),reach("Z"))
	return bounds[p]
end
local positions={}
local function center(p)
	if not positions[p] then positions[p]=p.CFrame.Position end
	return positions[p]
end
local function contact(a,b)
	local d=center(a)-center(b)
	local h=envelope(a)+envelope(b)
	return math.abs(d.X)<h.X and math.abs(d.Y)<h.Y and math.abs(d.Z)<h.Z
end
local nearest=math.huge
local function inspect(detail)
	local street,gate,keep=detail.StreetMain,detail.GateCourt,detail.KeepPlaza
	assert(gate.Color.R>keep.Color.R+0.05 and gate.Color.R-gate.Color.B>keep.Color.R-keep.Color.B+0.05,
		"market and keep paving lost their contrast")
	assert((gate.Size-v(74,0.55,50)).Magnitude<0.0001 and (keep.Size-v(82,0.55,44)).Magnitude<0.0001 and street.Size.X==24)
	assert((origin:ToObjectSpace(gate.CFrame).Position-v(0,0.32,147)).Magnitude<0.002 and (origin:ToObjectSpace(keep.CFrame).Position-v(0,0.32,61)).Magnitude<0.002)
	for _,p in {gate,keep,street} do
		assert(p.Material==e.Material.Cobblestone and p.CanCollide and math.abs(0.6-top(p))<0.006)
	end
	local count,ruts,obstacles,plants,leaves,seats,wood=0,{},{},{},{},{},{}
	for _,p in detail:GetChildren() do
		if not p:GetAttribute("StreetscapeDetail") then continue end
		count+=1
		assert(p:GetAttribute("Decorative") and p.Anchored and not p.CanCollide
			and not p.CanTouch and not p.CanQuery and not p.CastShadow,p.Name.." gained physics")
		if p.Name:match("^WheelRut%d$") then table.insert(ruts,p) end
		if p.Name=="StreetPlanter" then table.insert(plants,p) end
		if p.Name:match("^StreetShrub") then table.insert(leaves,p) end
		if p.Name=="CourtBenchSeat" then table.insert(seats,p) end
		if p.Name:match("^CourtBench") then table.insert(wood,p) end
		if p.Name:match("^CourtBench") or p.Name=="StreetPlanter" or p.Name:match("^StreetShrub") then table.insert(obstacles,p) end
	end
	assert(count==80 and detail:GetAttribute("StreetscapePartCount")==count
		and detail:GetAttribute("StreetscapePartBudget")==80)
	assert(#plants==6 and #leaves==12 and #seats==2 and #wood==8 and #obstacles==26 and #ruts==8)
	local entry={}
	for _,p in ruts do
		-- The thin local X axis is vertical. Check both edges of the
		-- entire enclosing strip, further out than the actual oval.
		assert(p.Shape==e.PartType.Cylinder and p.CFrame.XVector.Y>0.9999)
		local peak=p.CFrame.Y+p.Size.X/2
		for i=-20,20 do
			for _,side in {-1,1} do
				local q=p.CFrame:PointToWorldSpace(v(0,side*p.Size.Y/2,i*p.Size.Z/40))
				local floor=if above(street,q.X,q.Z) then street elseif above(gate,q.X,q.Z) then gate else nil
				assert(floor and peak>top(floor)+0.004 and peak<top(floor)+0.016 and peak-p.Size.X<top(floor),
					p.Name.." buried or floating")
			end
		end
		if p.Name~="WheelRut1" then continue end
		local pose=origin:ToObjectSpace(p.CFrame)
		local inwards=pose:PointToWorldSpace(v(0,0,-p.Size.Z/2))
		local arrival=pose:PointToWorldSpace(v(0,0,p.Size.Z/2))
		assert(math.abs(arrival.X)<3 and arrival.Z>172 and inwards.X < -9 and inwards.Z<137,
			"gate rut fails to turn toward market")
		local cross=p.CFrame:PointToObjectSpace(detail.CaptainElin.PrimaryPart.CFrame.Position)
		assert(math.abs(cross.Y)>2 and math.abs(cross.Y)<3,"wheel crosses Elin's post")
		table.insert(entry,pose)
	end
	assert(#entry==2 and (entry[1].ZVector-entry[2].ZVector).Magnitude<0.001)
	local spacing=entry[1]:ToObjectSpace(entry[2])
	assert(math.abs(math.abs(spacing.Y)-4.9)<0.003 and math.abs(spacing.Z)<0.003)
	for _,leaf in leaves do
		assert(leaf.Shape==e.PartType.Ball)
		-- The top of the planter must enter the tilted ellipsoid.
		local rooted=false
		for _,p in plants do
			local q=leaf.CFrame.Position
			if not above(p,q.X,q.Z) then continue end
			local at=leaf.CFrame:PointToObjectSpace(v(q.X,top(p)-0.03,q.Z))
			rooted=(at/(leaf.Size/2)).Magnitude<0.99
		end
		assert(rooted,"floating shrub")
		if leaf.CFrame.Z-origin.Z<70 then
			assert(leaf.CFrame.Y+envelope(leaf).Y<3.75,"court shrub blocks the seated view")
		end
	end
	for _,seat in seats do
		local side=math.sign(seat.CFrame.X-origin.X)
		local leg,back=0,0
		for _,p in wood do
			if math.sign(p.CFrame.X-origin.X)~=side then continue end
			local relative=seat.CFrame:ToObjectSpace(p.CFrame)
			assert(relative.XVector.X>0.99999 and contact(p,seat))
			if p.Name=="CourtBenchLeg" then
				assert(math.abs(math.abs(relative.Z)-3.2)<0.003 and math.abs(relative.X)<0.003)
				assert(above(keep,p.CFrame.X,p.CFrame.Z) and p.CFrame.Y-p.Size.Y/2<=top(keep))
				leg+=1
			elseif p.Name=="CourtBenchBack" then
				assert(relative.X*side>1 and math.abs(relative.Z)<0.003)
				back+=1
			end
		end
		assert(leg==2 and back==1)
		if side==1 then
			local gaze=detail.Merlin.Mantle.CFrame.Position-seat.CFrame.Position
			assert(seat.CFrame.Z-origin.Z<67 and -seat.CFrame.XVector:Dot(v(gaze.X,0,gaze.Z).Unit)>0.999,
				"bench no longer faces Merlin")
		end
	end
	local prompts=0
	for _,p in detail:GetDescendants() do
		if p:IsA("ProximityPrompt") then
			prompts+=1
			local anchor=if p.Parent:IsA("Model") then p.Parent.PrimaryPart else p.Parent
			for _,obstacle in obstacles do
				local q=obstacle.CFrame:PointToObjectSpace(anchor.CFrame.Position)
				assert(math.abs(q.X)>obstacle.Size.X/2+3 or math.abs(q.Z)>obstacle.Size.Z/2+3,"blocked "..p.Name)
			end
		elseif p:IsA("BasePart") and p.Parent~=detail and math.abs(p.CFrame.X-origin.X)<45
			and p.CFrame.Z-origin.Z>35 and p.CFrame.Z-origin.Z<150 then
			for _,obstacle in obstacles do assert(not contact(p,obstacle),p.Name.." crosses "..obstacle.Name) end
		end
	end
	assert(prompts==#modules.Buildings.ORDER+4 and detail.B_barracks.Structure.RecruitPrompt.MaxActivationDistance==16
		and detail.WarTable.TablePrompt.MaxActivationDistance==12 and detail.Merlin.Mantle.MeetMerlin.MaxActivationDistance==11.5
		and detail.CaptainElin.PrimaryPart.TrainDefense.MaxActivationDistance==10)
	for _,p in obstacles do
		nearest=math.min(nearest,math.abs(p.CFrame.X-origin.X)-envelope(p).X)
		assert(nearest>movingEdge+1,"reduced passing room for villagers")
	end
end
for _,level in {1,20} do
	for _,building in modules.Buildings.ORDER do home.buildings[building]=level end
	home.stateVersion=level
	modules.SettlementBuilder.onState(founder,snapshot,"ours")
	stateChanged(founder)
	local detail=assert(playerGui:FindFirstChild("SettlementDetail_"..home.id,true))
	assert(detail:GetAttribute("OwnerUserId")==founder.UserId and detail:GetAttribute("PrivatePlayerGuiSource"))
	assert(not playerGui:FindFirstChild("SettlementDetail_"..other.id,true))
	assert(not scene:FindFirstChild("GateCourt",true) and not scene:FindFirstChild("CourtBenchSeat",true))
	for _,building in modules.Buildings.ORDER do assert(detail["B_"..building]:GetAttribute("Level")==level) end
	walk()
	inspect(detail)
end
print(("PASS  courts at levels 1 and 20, 80 details, wheel tracks, support, prompts and %d resident frames, %.2f studs minimum lane margin"):format(ticks,nearest-movingEdge))
