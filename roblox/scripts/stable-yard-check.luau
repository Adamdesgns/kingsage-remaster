--!strict
-- Inspect the real owner publication and original yard bounds at every
-- level. The herd movement and courser checks cover animated clearance.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v = r.CFrame.new, r.Vector3.new
local function noop() end
local modules: any = {
	Buildings = require("../src/shared/Buildings"), Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"), MarchPath = require("../src/shared/MarchPath"),
}
local container: any = {}
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local gui = r.Instance.new("PlayerGui")
local person = { Parent = players, UserId = 88, FindFirstChildOfClass = function(_, name)
	return if name == "PlayerGui" then gui else nil
end }
local services: any = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"),
	Players = players }
local env: any = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = r.Instance.new("Folder"), game = { GetService = function(_, name) return services[name] end },
	script = { Parent = container }, require = function(name) return assert(modules[name], name) end,
	task = { spawn = noop, defer = function(fn, ...) fn(...) end }, print = noop,
}
local function load(path)
	local file = "roblox/src/" .. path .. ".luau"
	return luau.load(fs.readFile(file), {debugName = file, environment = env})()
end
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder" } do
	modules[name] = load("server/" .. name)
end
local home: any = { id = "home", name = "Court", isCapital = true, x = 19, y = 33, buildings = {},
	kingdomId = "ours", horses = 96, stateVersion = 1 }
local away = { id = "away", kingdomId = "other", isCapital = true, x = 17, y = 45, horses = 96 }
local snapshot: any = {world={id="valley", villages={away, home}}, kingdom={id="ours"}}
local stable = cf(home.x * modules.Config.TILE_STUDS + 115, 0, home.y * modules.Config.TILE_STUDS - 60)
	* r.CFrame.Angles(0, -math.pi/2, 0)
local function box(pose, size)
	local half = size/2
	local a, b, c = pose.XVector * half.X, pose.YVector * half.Y, pose.ZVector * half.Z
	local extent = v(math.abs(a.X)+math.abs(b.X)+math.abs(c.X), math.abs(a.Y)+math.abs(b.Y)+math.abs(c.Y),
		math.abs(a.Z)+math.abs(b.Z)+math.abs(c.Z))
	return pose.Position - extent, pose.Position + extent
end
local props = {WaterTrough=true, TroughWater=true, TroughHoop=true, HayBale=true, HayTwine=true}
local high = 0
for level=0,20 do
	home.buildings.stable,home.stateVersion = level,level+1
	modules.SettlementBuilder.onState(person,snapshot,"ours")
	local detail = assert(gui:FindFirstChild("SettlementDetail_home",true))
	assert(detail:GetAttribute("OwnerUserId")==person.UserId and detail:GetAttribute("VisibilityLayer")=="OwnerDetail")
	assert(detail:GetAttribute("Foreign")==false and detail:GetAttribute("PrivatePlayerGuiSource")==true)
	assert(detail:GetAttribute("PublishedDescendants")==#detail:GetDescendants())
	assert(not gui:FindFirstChild("SettlementDetail_away",true))
	local lot = detail.B_stable
	local anchor = lot.Structure.PrimaryPart
	local prompt = lot.Structure.InteractPrompt
	local depth = 13*(1+level/100)
	local post = stable:ToObjectSpace(anchor.CFrame)
	assert(lot:GetAttribute("Level")==level and lot:GetAttribute("VillageId")=="home")
	assert((post.Position-v(0,4.5,depth+2.4)).Magnitude<0.003)
	assert(prompt.MaxActivationDistance==16 and prompt.RequiresLineOfSight==false)
	local parts,semantic,decorated,prompts = 0,0,0,0
	for _,p in lot:GetDescendants() do
		if p:IsA("ProximityPrompt") then prompts+=1 end
		if not p:IsA("BasePart") then continue end
		parts += 1
		if p:GetAttribute("SemanticProp") then semantic+=1 end
		if not props[p.Name] then continue end
		decorated+=1
		assert(p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery and not p.CastShadow)
		-- These are the two original part envelopes. Descending hooves
		-- and the walk-up area have exactly the same available room.
		local hay = p.Name=="HayBale" or p.Name=="HayTwine"
		local centre = if hay then v(58*(1+level/100)*0.3,2,depth+9) else v(0,1.25,depth+10)
		local half = if hay then v(3,2,2) else v(6,1.25,2.5)
		local a,b = box(stable:ToObjectSpace(p.CFrame),p.Size)
		for _,axis in {"X","Y","Z"} do
			assert(a[axis]>=centre[axis]-half[axis]-0.002 and b[axis]<=centre[axis]+half[axis]+0.002,p.Name.." outside footprint")
		end
		assert(a.Z>post.Z+4.5,"stable prompt approach narrowed")
	end
	assert(prompts==1 and semantic==lot:GetAttribute("SemanticPartCount") and semantic<=8)
	assert(parts==lot:GetAttribute("ArchitecturePartCount") and parts<=170 and lot:GetAttribute("ArchitecturePartBudget")==170)
	high=math.max(parts,high)
	if level==0 then assert(decorated==0 and lot.BuildPlot); continue end
	assert(decorated==6 and semantic==8 and #lot.WaterTrough:GetChildren()==2)
	local trough, water = lot.WaterTrough,lot.TroughWater
	local bale,cord = lot.HayBale,lot.HayTwine
	local function bottom(p) return p.CFrame.Y-p.Size.Y/2 end
	local function top(p) return p.CFrame.Y+p.Size.Y/2 end
	assert(math.abs(bottom(trough))<0.002 and math.abs(bottom(bale))<0.002 and math.abs(bottom(cord))<0.002)
	assert(water.Material==r.Enum.Material.Glass and water.Reflectance>0)
	assert(bottom(water)<top(trough) and top(water)>top(trough)+0.01 and top(water)<top(trough)+0.04)
	local inset = trough.CFrame:ToObjectSpace(water.CFrame)
	assert(math.abs(inset.X)+water.Size.X/2 < trough.Size.X/2-0.35)
	assert(math.abs(inset.Z)+water.Size.Z/2 < trough.Size.Z/2-0.35)
	for _,band in trough:GetChildren() do
		assert(band.Name=="TroughHoop" and band.Material==r.Enum.Material.Metal)
		local localBand = trough.CFrame:ToObjectSpace(band.CFrame)
		assert(math.abs(localBand.X)<0.002 and math.abs(localBand.Z)<0.002)
		assert(band.Size.X>trough.Size.X and band.Size.Z>trough.Size.Z)
		assert(bottom(band)>0 and top(band)<top(trough))
	end
	assert(bale.Shape==r.Enum.PartType.Cylinder and cord.Shape==bale.Shape and cord.Material==r.Enum.Material.Fabric)
	local winding = bale.CFrame:ToObjectSpace(cord.CFrame)
	assert(math.abs(winding.X)+cord.Size.X/2<bale.Size.X/2 and math.abs(winding.Z)<0.002)
	assert(cord.Size.Y>bale.Size.Y and cord.Size.Z>bale.Size.Z and winding.XVector.X>0.999)
end
assert(not env.workspace:FindFirstChild("B_stable",true))
for name in props do assert(not env.workspace:FindFirstChild(name,true),"prop in public shell") end
home.kingdomId = "other"
modules.SettlementBuilder.onState(person,snapshot,"ours")
assert(not gui:FindFirstChild("SettlementDetail_home",true))
print(string.format("PASS  stable levels 0-20, peak %d/170 parts, two hoops, water inset, bound hay, original footprints and prompt, owner revocation",high))
