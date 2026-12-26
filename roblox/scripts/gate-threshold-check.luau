--!strict
-- Check the real shell and owner entrance on the two ends of the
-- public causeway. Projection only. No Studio or player claim.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local v = r.Vector3.new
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
local gui = r.Instance.new("PlayerGui")
local player = { Parent = players, UserId = 100, Name = "Home", FindFirstChildOfClass = function(_, key)
	return if key == "PlayerGui" then gui else nil
end }
local world = r.Instance.new("Folder")
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = world, game = { GetService = function(_, key) return services[key] end },
	script = { Parent = container }, require = function(key) return assert(modules[key], key) end,
	task = { spawn = noop, defer = function(callback, ...) callback(...) end },
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SaltmarshBanks", "SaltmarshHills", "SaltmarshWoodland", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "village-1-capital", name = "Emberfall", kingdomId = "ours", x = 19, y = 33,
	isCapital = true, buildings = {}, stateVersion = 1 }
local other = { id = "village-freehold-3", name = "Dun", kingdomId = "theirs", x = 18, y = 44 }
local function close(actual,expected)
	assert(math.abs(actual-expected)<0.004,tostring(actual).." instead of "..expected)
end
local function covers(p,point)
	local delta=p.CFrame:PointToObjectSpace(point)
	local h=p.Size/2
	return math.abs(delta.X)<=h.X+0.001 and math.abs(delta.Y)<=h.Y+0.001 and math.abs(delta.Z)<=h.Z+0.001
end
local function inert(p)
	assert(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow
		and p:GetAttribute("Decorative") and #p:GetChildren()==0,p.Name.." must remain scenery")
end
local function inspect(town,owner)
	local center=town.Ground.CFrame.Position*v(1,0,1)
	local wall=modules.Config.WALL_HALF
	local pivot=center+v(0,0,wall)
	-- Test the original failure independently of the name of the
	-- new sill. Is there a visible paving surface over the turf?
	local floors={}
	for _,p in town:GetChildren() do
		if p:IsA("Part") and p.CFrame.Y<1 and p.Material==modules.WorldStyle.MATERIAL.road then
			table.insert(floors,p)
		end
	end
	for z=if owner then -9.75 else -7.75,19.75,0.5 do
		for _,x in {-7,0,7} do
			local paved=false
			for _,p in floors do
				if covers(p,pivot+v(x,0.019,z)) then paved=true; break end
			end
			assert(paved,"grass across the entrance at gate offset "..z)
		end
	end
	local sill,sun=town:FindFirstChild("GateSill"),town:FindFirstChild("GateSun")
	assert(sill and sun,"missing gate paving and sun")
	inert(sill)
	inert(sun)
	assert(town.Ground.CanCollide and town:GetAttribute("Detailed")==owner)
	local begin=sill.CFrame.Z-sill.Size.Z/2
	local lip=sill.CFrame.Z+sill.Size.Z/2
	close(sill.CFrame.X,pivot.X)
	close(sill.Size.X,16)
	close(lip,center.Z+town.Ground.Size.Z/2+0.06)
	assert(sill.CFrame.Y-sill.Size.Y/2< -1.05 and sill.CFrame.Y+sill.Size.Y/2<0.05)
	assert(sill.CFrame.Y+sill.Size.Y/2>0.02)
	if owner then
		local edge=town.StreetMain.CFrame.Z+town.StreetMain.Size.Z/2
		assert(edge>=begin and edge-begin<0.11,"grass gap before inner road")
		assert(town:GetAttribute("StreetscapePartCount")==80)
		assert(town.GateLantern.FocalLight and town.GateLantern.CFrame.Y==14)
		assert(town.GateSpawn.CFrame.Z+town.GateSpawn.Size.Z/2<begin)
	else
		close(begin,pivot.Z-8)
		assert(not town:FindFirstChild("StreetMain") and not town:FindFirstChild("GateLantern") and not town:FindFirstChild("GateSpawn"))
		local count=0
		for _,p in town:GetDescendants() do
			if p:IsA("BasePart") then count+=1 end
			assert(not p:IsA("ProximityPrompt") and not p:IsA("Light"))
		end
		assert(count==town:GetAttribute("VisualPartCount") and count<=120)
	end
	-- At the town lip the paving steps up. Each scrape must pick up a
	-- causeway groove, climb that edge and meet the oval turn by Elin.
	local trails,turns={},{}
	for _,part in town:GetChildren() do
		if part.Name=="CourtTrack" then
			inert(part)
			assert(part:GetAttribute("StreetscapeDetail") and part.Material==modules.WorldStyle.MATERIAL.road)
			table.insert(trails,part)
		elseif part.Name=="WheelRut1" then
			table.insert(turns,part)
		end
	end
	if owner then
		assert(#trails==2 and #turns==2,"tracks end at the town lip before the turn into the market")
	else
		assert(#trails==0 and #turns==0,"private court visible from a foreign shell")
	end
	local arch,grooves={},{}
	local towerCount=0
	for _,p in town:GetChildren() do
		if p.Name=="GateArchSegment" then
			inert(p)
			table.insert(arch,p)
		elseif p.Name=="GateTower" then
			towerCount+=1
			local side=math.sign(p.CFrame.X-center.X)
			close(math.abs(p.CFrame.X-center.X)-p.Size.X/2,11)
			assert(p.CanCollide and p.Size==v(16,29,16))
			local segment=if side<0 then town.WallS1 else town.WallS2
			local inner=math.abs(segment.CFrame.X-center.X)-segment.Size.X/2
			local outer=inner+segment.Size.X
			assert(inner>11.05 and inner<12 and outer<wall and outer>wall-1)
			local corner
			for _,q in town:GetChildren() do
				if q.Name=="SquareTower" and side*(q.CFrame.X-center.X)>0 and q.CFrame.Z>center.Z then corner=q end
			end
			assert(corner and corner.CanCollide and segment.CanCollide)
			-- All eight corners of each shortened end box remain
			-- inside its original solid tower. The union is unchanged.
			for _,y in {0,15} do for _,z in {-2.5,2.5} do
				for _,x in {11,inner} do assert(covers(p,pivot+v(side*x,y,z))) end
				for _,x in {outer,wall} do assert(covers(corner,pivot+v(side*x,y,z))) end
			end end
			close(segment.Size.Y,15)
			close(segment.Size.Z,5)
			close(segment.CFrame.Y,7.5)
			close(segment.CFrame.Z,pivot.Z)
		elseif p.Name=="GateSkirt" or p.Name=="GateStringCourse" then
			local edge=math.abs(p.CFrame.X-center.X)-p.Size.X/2
			assert(edge>11.05 and edge<11.3,"flush inner jamb")
		elseif p.Name=="CartGroove" then
			inert(p)
			local side=math.sign(p.CFrame.X-center.X)
			assert(not grooves[side])
			grooves[side]=p
			local y=p.CFrame.Y+p.Size.Y/2
			assert(y>0.055 and y<0.08 and p.CFrame.Y-p.Size.Y/2<0.04)
			local exit=p.CFrame.Position+v(0,0,p.Size.Z/2)
			close(exit.Z,lip-0.06)
			local joined=false
			for _,road in world.Wilderness.SaltmarshCauseway:GetChildren() do
				if road.Name=="WheelTrack" and math.abs(road.CFrame.X-exit.X)<0.005 and covers(road,v(exit.X,road.CFrame.Y,exit.Z+0.25)) then
					close(road.Size.X,p.Size.X)
					joined=true
				end
			end
			assert(joined,"wheel track misses public causeway")
		end
	end
	assert(#arch==7 and towerCount==2 and grooves[-1] and grooves[1])
	local picked={}
	for _,track in trails do
		local street=town.StreetMain
		local height=street.CFrame.Y+street.Size.Y/2
		local top=track.CFrame.Y+track.Size.Y/2
		assert(top>height+0.01 and top<height+0.025,"track buried or floating")
		local half=v(0,0,track.Size.Z/2)
		local a=track.CFrame:PointToWorldSpace(half)
		local b=track.CFrame:PointToWorldSpace(-half)
		local side=math.sign(a.X-center.X)
		assert(not picked[side] and math.sign(b.X-center.X)==side)
		picked[side]=true
		local groove=grooves[side]
		close(a.X,groove.CFrame.X)
		assert(a.Z>begin+0.1 and a.Z<begin+0.25)
		assert(covers(track,v(a.X,0.055,a.Z-0.01)) and covers(groove,v(a.X,0.055,a.Z)))
		for sample=1,20 do
			local q=a:Lerp(b,sample/20)
			assert(covers(street,q) and side*(q.X-center.X)>1.5,"broken approach or crossed wheels")
		end
		local matched=false
		for _,turn in turns do
			local localEnd=turn.CFrame:PointToObjectSpace(v(b.X,turn.CFrame.Y,b.Z))
			if (localEnd/(turn.Size/2)).Magnitude<0.95 and localEnd.Z>0.4*turn.Size.Z then
				assert(top>turn.CFrame.Y+turn.Size.X/2+0.005,"coplanar tracks")
				matched=true
			end
		end
		assert(matched,"track stops before the market turn")
	end
	table.sort(arch,function(a,b) return a.CFrame.X<b.CFrame.X end)
	for i=2,#arch do
		assert(math.abs(arch[i-1].Size.Z-arch[i].Size.Z)>0.12,"coplanar arch faces")
	end
	for i=-110,110 do
		local point=pivot+v(i/10,20.17,0)
		local seated=false
		for _,p in arch do
			if covers(p,point) then seated=true end
			assert(not covers(p,pivot+v(i/10,12,0)),"low arch")
		end
		assert(seated and covers(town.GateWalk,point+v(0,0.05,0)),"daylight under covered walk")
	end
	-- Player-height lines to the metal sun from both sides. Keep
	-- the walk, keystone and hem behind the near face of the pin.
	for _,side in {-1,1} do
		local eye=pivot+v(4,5.65,32*side)
		local face=sun.CFrame.Position+v(0,0,sun.Size.X/2*side)
		for sample=0,100 do
			local point=eye:Lerp(face,sample/100)
			assert(not covers(town.GateBanner,point) and not covers(town.GateWalk,point))
			for _,stone in arch do assert(not covers(stone,point)) end
		end
	end
	assert(covers(arch[4],sun.CFrame.Position))
	assert(math.abs(sun.CFrame.XVector.Z)>0.999 and sun.Size.X>arch[4].Size.Z+0.3)
	assert(sun.CFrame.Y+sun.Size.Y/2+0.24<town.GateBanner.CFrame.Y-town.GateBanner.Size.Y/2)
	assert(sun.CFrame.Y-sun.Size.Y/2>arch[4].CFrame.Y-arch[4].Size.Y/2)
end
for _,level in {1,20} do
	for _,building in modules.Buildings.ORDER do home.buildings[building]=level end
	home.stateVersion=level
	modules.SettlementBuilder.onState(player,{world={villages={home,other}}},"ours")
	stateChanged(player)
	local detail=assert(gui:FindFirstChild("SettlementDetail_"..home.id,true))
	assert(detail.B_hq:GetAttribute("Level")==level)
	inspect(detail,true)
	for _,town in {home,other} do inspect(world.Settlements["Settlement_"..town.id],false) end
end
print("PASS  both causeway gates, 22-stud solid opening, fitted arch, banner clearance, private lamps and continuous cart tracks at levels 1 and 20")
