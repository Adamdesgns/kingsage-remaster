--!strict
-- Check the local Toma and kestrel envelope against the real owner settlement.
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

local access = {ReducedMotionEnabled=false}
services.GuiService = access
container.TomaSculpt = "TomaSculpt"
function container:FindFirstChild(key) return key end
for _,name in {"TomaSculpt","TomaHanging","TomaWatch"} do
	local path = "roblox/src/client/"..name..".luau"
	modules[name] = luau.load(fs.readFile(path), { debugName=path, environment=env })()
end

-- Conservative extents, including the rotated bird and outstretched arm.
local function bounds(part)
	local at, half = part.CFrame, part.Size * 0.5
	local radius = at.XVector:Abs() * half.X + at.YVector:Abs() * half.Y + at.ZVector:Abs() * half.Z
	return at.Position - radius, at.Position + radius
end

-- Exercise the usual table prompt. Approach through the middle of the doorway,
-- turn west in front of the map, then stand in reach of the TablePrompt.
local smallestGap, tableReach, promptGap = math.huge, 0, math.huge
local function check()
	local detail = assert(gui:FindFirstChild("SettlementDetail_home", true))
	assert(detail:GetAttribute("OwnerUserId") == player.UserId and detail:GetAttribute("VisibilityLayer") == "OwnerDetail")
	local center = v(detail:GetAttribute("CenterX"), 0, detail:GetAttribute("CenterZ"))
	local origin = modules.TomaWatch.feet(center)
	local lo, hi = bounds({ CFrame = origin * r.CFrame.new(0, 3.05, 0), Size = v(5, 6.1, 2.9) })
	local spot = center + v(-7.25, 4, 24.5)
	local eye = center + v(0, 5.5, 36)
	local look = origin.Position + v(0, 4.9, 0) - eye
	assert(origin.ZVector:Dot(-look.Unit) > .9, "Scout faces away from arrivals")
	assert((detail.GateSpawn.CFrame.Position - origin.Position).Magnitude > 100)
	local support = assert(detail.B_hq:FindFirstChild("Floor") or detail.B_hq:FindFirstChild("BuildPlot"))
	local floorA, floorB = bounds(support)
	assert(support.CanCollide and math.abs(floorB.Y - lo.Y) < .01 and floorA.X <= lo.X and floorA.Z <= lo.Z
		and floorB.X >= hi.X and floorB.Z >= hi.Z, "Scout leaves HQ floor")
	assert(hi.X < spot.X - 1.5 and lo.Z > center.Z + 23, "Scout obstructs the map approach")
	local prompts = 0
	for _, item in detail:GetDescendants() do
		if item:IsA("ProximityPrompt") then
			local anchor = if item.Parent:IsA("Model") then item.Parent.PrimaryPart else item.Parent
			local distance = (anchor.CFrame.Position - spot).Magnitude
			if item.Name == "TablePrompt" then
				prompts += 1
				assert(item.Parent == detail.WarTable and item.ClickablePrompt and not item.RequiresLineOfSight)
				assert(distance < item.MaxActivationDistance - .5, "Table prompt out of reach")
				tableReach = math.max(tableReach, distance)
			else
				promptGap = math.min(promptGap, distance - item.MaxActivationDistance)
				assert(distance > item.MaxActivationDistance + .5, "Table competes with " .. item.Name)
			end
		elseif item:IsA("BasePart") then
			local a, b = bounds(item)
			if b.Y <= lo.Y + .01 then continue end
			local gap = math.max(a.X-hi.X, lo.X-b.X, a.Y-hi.Y, lo.Y-b.Y, a.Z-hi.Z, lo.Z-b.Z)
			assert(gap > .5, "Scout crowds " .. item.Name .. " by " .. tostring(gap))
			smallestGap = math.min(smallestGap, gap)
			if item.CanCollide and a.Y < spot.Y + 2.5 then
				assert(b.X < center.X-1.5 or a.X > center.X+1.5 or b.Z < spot.Z-1.5 or a.Z > center.Z+45,
					"Entrance blocked by " .. item.Name)
				assert(b.X < spot.X-1.5 or a.X > center.X+1.5 or b.Z < spot.Z-1.5 or a.Z > spot.Z+1.5,
					"West aisle blocked by " .. item.Name)
			end
			if item.Transparency < 1 then
				local first, last = (a - eye) / look, (b - eye) / look
				local enter, leave = first:Min(last), first:Max(last)
				assert(math.max(0, enter.X, enter.Y, enter.Z) > math.min(1, leave.X, leave.Y, leave.Z),
					item.Name .. " obscures the scout from inside the doorway")
			end
		end
	end
	assert(prompts == 1)
	-- All four villagers share this route. A lower bound on each endpoint
	-- also bounds the entire intervening straight segment.
	for _, point in villagers.route(1) do
		assert(center.Z + point.z > hi.Z + 6, "Market crowd enters the keep")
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
	check()
end
print(string.format("PASS  Toma site, levels 0–%d, %.2f clearance, table %.2f away and other prompts %.2f beyond activation",
	maximum, smallestGap, tableReach, promptGap))
-- Drive the same local clone the player sees. All prompt checks run
-- against the actual WarTable and hall geometry at this level.
local source = assert(gui:FindFirstChild("SettlementDetail_home",true))
local folder = assert(world:FindFirstChild("Settlements"))
local center = v(source:GetAttribute("CenterX"),0,source:GetAttribute("CenterZ"))
local function copy()
	local item = source:Clone()
	item:SetAttribute("PrivatePlayerGuiSource",nil)
	item:SetAttribute("VisibilityLayer","OwnerDetail")
	item.Parent = folder
	return item
end
local details = {home=copy()}
local eye = {CameraType=r.Enum.CameraType.Custom}
local view = {CurrentCamera=eye, FindFirstChild=function(_,key) return world:FindFirstChild(key) end}
local tick
local run = {Heartbeat={Connect=function(_,fn)
	assert(not tick)
	tick=fn
	return {Disconnect=function() tick=nil end}
end}}
local character = r.Instance.new("Model")
character.Parent,player.Character = world,character
local root = r.Instance.new("Part")
root.Name,root.Parent = "HumanoidRootPart", character
local function walk(point)
	root.CFrame = r.CFrame.new(center+point)
	tick(0.075)
end
local available, paused, alert = true,false,false
snapshot.kingdom = {id="ours"}
local stop,stitch = modules.TomaWatch.start(run,view,details,player,
	function() return snapshot,available,paused end,
	function(_,id) assert(id=="home"); return alert end)
local near = v(-11.5,4,27.5)
local function active()
	local actor = assert(details.home:FindFirstChild("ScoutToma"),"Toma absent")
	local prompt = actor.Torso.FlyKestrel
	assert(prompt:IsA("ProximityPrompt") and prompt.ClickablePrompt and prompt.MaxActivationDistance>=4)
	return actor,prompt
end
local function gone()
	assert(not details.home:FindFirstChild("ScoutToma"))
	assert(not source:FindFirstChild("ScoutToma"))
end
for _=1,10 do
	walk(v(0,4,140)); gone()
	walk(near)
	local actor, action = active()
	assert(action.Enabled and (root.CFrame.Position-actor.Torso.CFrame.Position).Magnitude < action.MaxActivationDistance)
	assert(stitch(details.home,nil) and not stitch(source,nil))
	local cloth = actor.FieldCloth
	assert(#cloth:GetChildren()<=46 and not cloth:FindFirstChild("SafePassage"))
	local route = {{x=50,y=5},{x=90,y=14},{x=50,y=34}}
	local function trace()
		assert(stitch(details.home,route))
		assert(#cloth.SafePassage:GetChildren()==3 and #cloth:GetChildren()<=47)
		return cloth.Green.CFrame:PointToObjectSpace(cloth.SafePassage.Turn.CFrame.Position)
	end
	local here=trace()
	assert(here.X>1.8 and here.Y< -1)
	route[2].x=6
	assert(trace().X< -1.9)
	assert(#cloth:GetDescendants()<=50)
	for _,part in cloth:GetDescendants() do
		if part:IsA("BasePart") then
			assert(part.Anchored and not part.CanTouch and not part.CanCollide and not part.CanQuery)
		end
	end
	local rest=actor.Kestrel.CFrame
	walk(near)
	assert(actor.Kestrel.CFrame~=rest and actor==active())
	walk(v(-8.8,4,24))
	assert(not action.Enabled,"Table lost priority")
	local hall = details.home.B_hq.Structure
	local doorway = hall.PrimaryPart.CFrame.Position-center
	local chest = actor.Torso.CFrame.Position-center
	walk(doorway+(chest-doorway).Unit*(hall.InteractPrompt.MaxActivationDistance-0.1))
	assert(not action.Enabled,"Hall lost priority")
	walk(near)
	assert(action.Enabled)
	available, paused = false,true
	walk(near)
	assert(not action.Enabled and action.Parent,"Paused study lost its anchor")
	available, paused = true,false
	access.ReducedMotionEnabled = true
	walk(near)
	local still=actor.Kestrel.CFrame
	walk(near)
	assert(action.Enabled and still==actor.Kestrel.CFrame)
	alert=true
	walk(near)
	assert(not action.Enabled and actor.Kestrel.CFrame.Y < still.Y - 0.3)
	access.ReducedMotionEnabled,alert = false,false
	local y = actor.Glove.CFrame.Y
	for step=1,12 do
		walk(near)
		assert(math.abs(y-actor.Glove.CFrame.Y) < .26, "Toma snapped out of the warning")
		y=actor.Glove.CFrame.Y
	end
	alert=true
	for step=1,8 do
		walk(near)
		assert(not action.Enabled and math.abs(y-actor.Glove.CFrame.Y) < .26)
		y=actor.Glove.CFrame.Y
	end
	alert=false
	home.kingdomId="other"
	walk(near); gone();assert(not stitch(details.home,route))
	home.kingdomId="ours"
	walk(near)
	local old = details.home
	details.home = copy()
	walk(near)
	assert(active()~=actor and not old:FindFirstChild("ScoutToma"))
	old:Destroy()
end
for _,attr in {"Foreign","OwnerUserId","PrivatePlayerGuiSource"} do
	local previous=details.home:GetAttribute(attr)
	details.home:SetAttribute(attr,true)
	walk(near); gone()
	details.home:SetAttribute(attr,previous)
	walk(near); active()
end
player.Character=nil
tick(.1); gone()
player.Character=character
walk(near)
active()
stop(); gone(); assert(not tick)
print("PASS  ten approaches, independent prompt, table and hall priority, alarm, still pose, respawn and owner replacement")
