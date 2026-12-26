--!strict
-- Owner-only court, ledger reach and the three walks, using actual settlement geometry.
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

-- Conservative extents, including rotation and overhanging scenery.
local function bounds(part)
	local at, half = part.CFrame, part.Size * 0.5
	local radius = at.XVector:Abs() * half.X + at.YVector:Abs() * half.Y + at.ZVector:Abs() * half.Z
	return at.Position - radius, at.Position + radius
end

services.GuiService = { ReducedMotionEnabled = false }
for _, name in {"RowanWalk", "RowanDesk", "RowanWatch", "BakerBell", "TimberWork"} do
	local file = "roblox/src/client/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), {debugName=file, environment=env})()
end
local walk = modules.RowanWalk
-- Slab intersection. Test entire segments, including corners and turns.
local function hits(p, q, lo, hi)
	local first,last = 0,1
	for _, axis in {"X","Y","Z"} do
		local delta = q[axis]-p[axis]
		if math.abs(delta) < .00001 then
			if p[axis] < lo[axis] or p[axis] > hi[axis] then return false end
		else
			local a,b = (lo[axis]-p[axis])/delta, (hi[axis]-p[axis])/delta
			first,last = math.max(first,math.min(a,b)), math.min(last,math.max(a,b))
			if first > last then return false end
		end
	end
	return true
end

local radius, promptGap, bodyGap = modules.RowanWatch.range, math.huge, math.huge
local function check(level)
	local source = assert(gui:FindFirstChild("SettlementDetail_" .. home.id, true))
	assert(source:GetAttribute("OwnerUserId")==player.UserId and source:GetAttribute("VisibilityLayer")=="OwnerDetail")
	local detail = source:Clone()
	detail:SetAttribute("PrivatePlayerGuiSource",nil)
	modules.BakerBell.install(detail)
	assert(detail.B_warehouse:GetAttribute("Level")==level)
	local center = v(detail:GetAttribute("CenterX"),0,detail:GetAttribute("CenterZ"))
	assert(center == v(home.x,0,home.y)*modules.Config.TILE_STUDS, "Stale origin")
	local feet = modules.RowanWatch.feet(center)
	local a,b = bounds({CFrame=feet*r.CFrame.new(0,3.25,-.9), Size=v(4,6.5,3.6)})
	local courtA,courtB = bounds(detail.GateCourt)
	local _, streetEdge = bounds(detail.StreetMain)
	assert(detail.GateCourt.CanCollide and math.abs(a.Y-courtB.Y)<.001 and a.Z>courtA.Z and b.Z<courtB.Z
		and a.X>streetEdge.X+4 and b.X<courtB.X, "Desk leaves the paving or enters the lane")
	local rig = modules.RowanDesk.create(detail,feet)
	rig:pose(level/7, math.min(1,level/20),false)
	local desk = rig.anchor.CFrame.Position
	local face = rig.model.Eye.CFrame.Position
	for _, item in rig.model:GetChildren() do
		local lo,hi = bounds({CFrame=feet:ToObjectSpace(item.CFrame),Size=item.Size})
		assert(lo.X>=-2 and hi.X<=2 and lo.Y>=-.002 and hi.Y<=6.5 and lo.Z>=-2.7 and hi.Z<=.9, item.Name .. " outside site")
	end
	rig:destroy()
	local arrival = center + v(0,5.5,modules.Config.WALL_HALF-40)
	local reader = center + walk.stops[1] + v(0,3,0)
	assert(feet.LookVector:Dot((arrival-feet.Position).Unit)>.91, "Rowan turns away from arrivals")
	assert(desk.X-radius>streetEdge.X and (reader-desk).Magnitude<radius-.75 and feet:PointToObjectSpace(reader).Z < -4.7)
	assert((reader-detail.GateSpawn.CFrame.Position).Magnitude>35)
	for _, pt in villagers.route(1) do
		assert(a.X>center.X+pt.x+4.5, "The desk crosses the villagers' route")
		for _, halt in villagers.toShelter(pt.x,pt.z,1) do assert(a.X>center.X+halt.x+4.5) end
	end
	local last = walk.stops[#walk.stops]
	local base = detail.B_timber:FindFirstChild("Floor") or detail.B_timber:FindFirstChild("BuildPlot")
	local work = modules.TimberWork.feet(base)
	local lesson = detail.Merlin:FindFirstChild("MeetMerlin",true)
	assert((walk.home[1]-last).Magnitude<.01 and (center+last-work.Position).Magnitude<8.5)
	for _, path in {walk.home,walk.direct} do
		local endPoint = center + path[#path] + v(0,3,0)
		assert((lesson.Parent.CFrame.Position-endPoint).Magnitude<lesson.MaxActivationDistance-2)
	end
	local legs = {{center+v(0,.64,modules.Config.WALL_HALF-40), center+walk.stops[1]}}
	-- Sample the actual compass look-ahead around each bend in addition
	-- to testing the full width of the straight walk.
	local turns = {}
	for _, route in {walk.stops,walk.home,walk.direct} do
		for i=2,#route do
			local p,q = route[i-1],route[i]
			assert(p.Y>=.60 and q.Y>=.60 and p.Y<.8 and q.Y<.8, "Buried or floating trail")
			assert(not hits(feet:PointToObjectSpace(center+p),feet:PointToObjectSpace(center+q),
				v(-3.9,-6,-4.6),v(3.9,6.5,2.8)), "Walk passes through Rowan")
			table.insert(legs,{center+p,center+q})
			if i < #route then
				for j = 1,5 do
					local here = q - (q-p).Unit * (.5*j)
					local aim = walk.aim(route,here)
					table.insert(turns,{center+here,center+aim})
				end
			end
		end
	end
	local function clear(paths,range,lo,hi,name)
		local min, max = lo - v(range,5.8,range), hi + v(range,0,range)
		for i,leg in paths do
			if hits(leg[1],leg[2],min,max) then
				error(string.format("Rowan walk leg %d brushes %s",i,name))
			end
		end
	end
	local function checkPrompt(item)
		local holder = if item.Parent:IsA("Model") then item.Parent.PrimaryPart else item.Parent
		local gap = (holder.CFrame.Position-desk).Magnitude-item.MaxActivationDistance-radius
		assert(gap>.4, "Ledger competes with " .. item.Name)
		promptGap = math.min(promptGap,gap)
	end
	assert(detail.B_warehouse.Structure.InteractPrompt and detail.CaptainElin and detail.WarTable)
	for _, item in detail:GetDescendants() do
		if item:IsA("ProximityPrompt") then checkPrompt(item); continue end
		if not item:IsA("BasePart") then continue end
		local lo,hi = bounds(item)
		if hi.Y<=.62 or lo.Y>7.2 or hi.X<center.X-51 or lo.X>center.X+26 or hi.Z<center.Z+50
			or lo.Z>center.Z+192 or item.Transparency==1 and not item.CanCollide then continue end
		local gap=math.max(a.X-hi.X,lo.X-b.X,a.Y-hi.Y,lo.Y-b.Y,a.Z-hi.Z,lo.Z-b.Z)
		assert(gap>1, "Desk crowds " .. item.Name)
		bodyGap = math.min(bodyGap,gap)
		clear(legs,1.9,lo,hi,item.Name)
		clear(turns,1.4,lo,hi,item.Name)
		assert(not hits(center+last+v(0,4.8,0),work*v(0,4.7,-.7),lo,hi), item.Name .. " hides the carpenter")
		for _, eye in {arrival, detail.GateSpawn.CFrame.Position+v(0,4.5,0),center+v(0,5.2,143)} do
			assert(not hits(eye,face,lo,hi) and not hits(eye,desk,lo,hi), item.Name .. " hides the steward")
		end
	end
	detail:Destroy()
end

local caps = {}
local economy = fs.readFile("packages/game-core/src/economy.ts")
for _, id in modules.Buildings.ORDER do
	caps[id] = assert(tonumber(economy:match('id: "' .. id .. '"[^\n]-maxLevel: (%d+)')),id)
end
for i, location in {{1,1},{19,33},{49,49}} do
	home.id, home.x, home.y = "home"..i, location[1], location[2]
	for _, level in {0,1,16,20,caps.warehouse} do
		for _, id in modules.Buildings.ORDER do home.buildings[id] = math.min(level,caps[id]) end
		home.stateVersion += 1
		refresh()
		check(level)
	end
end
print(string.format("PASS  Rowan court, three origins, min scenery gap %.2f, prompt gap %.2f, 1.9 either side of the walk, 1.4 on sampled compass turns",bodyGap,promptGap))
