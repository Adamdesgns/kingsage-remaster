--!strict
-- Run the real settlement, owner replication and table builders against Lune
-- instances. Stub only the game services, player record and event dispatch.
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
	print = noop, task = { spawn = noop, defer = function(callback, ...) callback(...) end },
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "home", name = "Keep", kingdomId = "ours", x = 19, y = 33, isCapital = true, buildings = {}, stateVersion = 1 }
local other = { id = "away", name = "Coast", kingdomId = "theirs", x = 18, y = 44 }
local snapshot = { world = { villages = { other, home } } }
local function refresh()
	modules.SettlementBuilder.onState(player, snapshot, "ours")
	stateChanged(player)
end

local Bell = luau.load(fs.readFile("roblox/src/client/BakerBell.luau"),{environment=env})()
local Memory = require("../src/client/BakerMemory")
local E = r.Enum
local localScene = r.Instance.new("Folder")
local names = {"RackLoafOne", "RackLoafTwo", "RackLoafThree"}
local marks = {{"","Cut1","Cut2"},{"","Cut1","Cut2"},{"","Band1","Band2"}}
local minGap, maxReach, rows = math.huge, 0, 0

-- Project each part's oriented bounds on world axes. Conservative for
-- rounded goods and the sloped canopy. The market faces world +X.
local function abs(a) return v(math.abs(a.X), math.abs(a.Y), math.abs(a.Z)) end
local function box(part)
	local cf,h = part.CFrame,part.Size/2
	local extent = abs(cf.XVector)*h.X + abs(cf.YVector)*h.Y + abs(cf.ZVector)*h.Z
	return {lo=cf.Position-extent, hi=cf.Position+extent, name=part.Name}
end
local function overlaps(a,b)
	return a.lo.X < b.hi.X and a.hi.X > b.lo.X and a.lo.Y < b.hi.Y and a.hi.Y > b.lo.Y
		and a.lo.Z < b.hi.Z and a.hi.Z > b.lo.Z
end
local function lineHits(a,b,part)
	local lo,hi = 0,1
	for _,axis in {"X","Y","Z"} do
		local d = b[axis]-a[axis]
		if math.abs(d)<0.0001 then
			if a[axis]<part.lo[axis] or a[axis]>part.hi[axis] then return false end
		else
			local u,w = (part.lo[axis]-a[axis])/d,(part.hi[axis]-a[axis])/d
			lo,hi = math.max(lo,math.min(u,w)),math.min(hi,math.max(u,w))
			if lo>hi then return false end
		end
	end
	return true
end
local function radius(part,p)
	local q=part.CFrame:PointToObjectSpace(p)
	return v(q.X/part.Size.X,q.Y/part.Size.Y,q.Z/part.Size.Z).Magnitude*2
end
local function stalls(market,ground,street)
	-- A sloping roof's world bounds can enclose the tip of a post
	-- while the cloth itself floats above it. Use cloth-local space.
	local function fastened(roof,part)
		local top=part.CFrame:PointToWorldSpace(v(0,part.Size.Y/2,0))
		local p=abs(roof.CFrame:PointToObjectSpace(top))
		local h=roof.Size/2
		assert(p.X<h.X and p.Y<h.Y and p.Z<h.Z,
			string.format("%s missed canopy by %.3f studs",part.Name,math.max(p.X-h.X,p.Y-h.Y,p.Z-h.Z)))
	end
	-- Primitive cylinders have a circular YZ cross-section.
	local function cylinder(part)
		assert(part.Shape==E.PartType.Cylinder and part.Size.Y==part.Size.Z,"noncircular "..part.Name)
	end
	local hall=box(market.MarketAwning)
	local views={}
	local shapes={}
	for i=1,3 do
		local prefix="Stall"..i
		local roof=market[prefix.."Awning"]
		local counter=box(market[prefix.."Table"])
		local posts={market[prefix.."PostLeft"],market[prefix.."PostRight"]}
		for _,post in posts do
			fastened(roof,post)
			local b=box(post)
			assert(math.abs(b.lo.Y-ground)<0.01 and overlaps(counter,b),"unsupported "..post.Name)
		end
		assert(roof.CFrame.ZVector.Y<0 and box(roof).lo.Y>hall.hi.Y,"canopy cuts into hall cloth")
		local hem=market[prefix.."Valance"]
		fastened(roof,hem)
		assert(not overlaps(box(hem),hall) and hem.Color~=roof.Color,"lost street-facing trim")
		assert(overlaps(counter,box(market[prefix.."TableSkirt"])))
		local heap=market[prefix.."ProduceHeap"]
		local basket=market[prefix.."ProduceBasket"]
		local profile=heap.Size.X/heap.Size.Y
		for _,other in shapes do assert(math.abs(profile-other)>1,"indistinct trade silhouettes") end
		table.insert(shapes,profile)
		for _,thing in {heap,basket} do
			local b=box(thing)
			assert(overlaps(counter,b) and b.lo.X>=counter.lo.X and b.hi.X<=counter.hi.X
				and b.lo.Z>=counter.lo.Z and b.hi.Z<=counter.hi.Z and counter.hi.Y-b.lo.Y<0.06,"unsupported "..thing.Name)
			for _,post in posts do assert(not overlaps(box(post),b),"buried "..thing.Name) end
		end
		cylinder(heap)
		cylinder(basket)
		assert(math.abs(heap.CFrame.XVector.Y)<0.001 and not overlaps(box(heap),box(basket)))
		assert(basket.CFrame.XVector.Y>0.999)
		local goods=market[prefix.."BasketGoods"]
		local fill=basket.CFrame:PointToObjectSpace(goods.CFrame.Position)
		assert(goods.Shape==E.PartType.Ball and goods.Size.X==goods.Size.Y and goods.Size.Y==goods.Size.Z)
		assert(goods.Size.Y<basket.Size.Y and box(goods).lo.Y>counter.hi.Y,"oversized "..goods.Name)
		assert(math.abs(fill.Y)+math.abs(fill.Z)<0.01
			and overlaps(box(basket),box(goods)) and box(goods).hi.Y>box(basket).hi.Y+0.25,"unseated "..goods.Name)
		-- At eye level opposite each stall, aim at the loose goods
		-- and the visible crown above the rim of its hamper.
		local eye=v(street.CFrame.X,box(street).hi.Y+4.7,roof.CFrame.Z)
		views[heap]={eye=eye,aim=heap.CFrame.Position}
		views[goods]={eye=eye,aim=goods.CFrame.Position+v(0,goods.Size.Y/3,0)}
	end
	for _,part in market:GetChildren() do
		if not part:IsA("BasePart") or part.Transparency==1 then continue end
		local bounds=box(part)
		for target,view in views do
			assert(part==target or not lineHits(view.eye,view.aim,bounds),part.Name.." hides "..target.Name)
		end
	end
	local bar=box(market.HangingBar)
	assert(not overlaps(bar,hall),"bar swallowed by the upgraded market")
	local supports={box(market.Stall1PostRight),box(market.Stall2PostLeft)}
	for _,post in supports do assert(overlaps(post,bar),"unbraced hanging bar") end
	local display={}
	for _,item in {market.HangingSausages,market.HangingCloth,market.HangingFish} do
		if item~=market.HangingCloth then
			cylinder(item)
			assert(item.CFrame.XVector.Y>0.999)
		end
		local b=box(item)
		assert(overlaps(b,bar) and b.hi.Y<=bar.hi.Y and not overlaps(b,hall),"detached "..item.Name)
		for _,post in supports do assert(not overlaps(post,b),"buried "..item.Name) end
		for _,other in display do assert(not overlaps(other,b),"tangled "..item.Name) end
		table.insert(display,b)
	end
end
local function contacts(market,ground)
	-- A Ball renders at the smallest dimension. An egg-shaped box can
	-- hide scores inside the crust or make the bands disappear in Studio.
	for _,part in market:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("MarketRow") then
			local size=part.Size
			if part.Shape==E.PartType.Ball then
				assert(size.X==size.Y and size.Y==size.Z,"nonuniform market sphere "..part.Name)
			elseif part.Shape==E.PartType.Cylinder then
				assert(size.Y==size.Z,"noncircular market cylinder "..part.Name)
			end
		end
	end
	local frame = box(market.BreadRackFrame)
	assert(math.abs(frame.lo.Y-ground)<0.01)
	local yoke = box(market.BellYoke)
	for _,post in {market.BreadRackUpright1,market.BreadRackUpright2} do
		local b=box(post)
		assert(math.abs(b.lo.Y-ground)<0.01 and overlaps(frame,b) and overlaps(b,yoke), "unbraced rack")
		for _,plank in {market.BreadRackShelfLow,market.BreadRackShelfHigh} do
			assert(overlaps(b,box(plank)) and overlaps(frame,box(plank)), "unsupported plank")
		end
	end
	local previous=yoke
	for _,part in {market.BellHook,market.BellCrown,market.BellWaist,market.BellLip,market.BellClapper} do
		local shape=box(part)
		assert(part.Material==E.Material.Metal and overlaps(previous,shape), "broken bell at "..part.Name)
		assert(math.abs(part.CFrame.X-market.BellLip.CFrame.X)<0.002 and math.abs(part.CFrame.Z-market.BellLip.CFrame.Z)<0.002)
		if part==market.BellLip or part==market.BellWaist then
			assert(part.Shape==E.PartType.Cylinder and part.CFrame.XVector.Y>0.999, "sideways bell")
		end
		previous=shape
	end
	assert(previous.lo.Y>box(market.BreadRackShelfHigh).hi.Y+0.2)
	for i,name in names do
		local loaf=market[name]
		local plank=box(if i==3 then market.BreadRackShelfHigh else market.BreadRackShelfLow)
		local b=box(loaf)
		local contact=plank.hi.Y-b.lo.Y
		assert(loaf.Shape==E.PartType.Ball and contact>0 and contact<0.06, "unsupported "..name)
		assert(b.lo.X>plank.lo.X and b.hi.X<plank.hi.X and b.lo.Z>plank.lo.Z and b.hi.Z<plank.hi.Z)
		for j=1,2 do
			local cut=market[name..marks[i][j+1]]
			assert(cut.Shape==E.PartType.Cylinder and cut.Size.X>=0.09 and cut.Size.X<=0.18)
			local inside=radius(loaf,cut.CFrame.Position)
			local tip=radius(loaf,cut.CFrame:PointToWorldSpace(v(0,cut.Size.Y/2,0)))
			assert(inside<1 and tip>1 and cut.Color~=loaf.Color,"detached or buried scoring on "..name)
			local front=radius(loaf,cut.CFrame:PointToWorldSpace(v(0,cut.Size.Y*0.30,cut.Size.Z*0.40)))
			assert(front>1.02 and front<1.18,"invisible scoring from the street on "..name)
		end
	end
	assert(market.RackLoafThree.Color~=market.RackLoafOne.Color,"wrapped reserve reads as a third serving")
	assert(not overlaps(box(market.RackLoafOne),box(market.RackLoafTwo)))
	assert(not overlaps(box(market.BellLip),box(market.RackLoafThree)))
end

local function street(detail,market,prompt)
	local anchor=market.BellLip.CFrame.Position
	local court,street=box(detail.GateCourt),detail.StreetMain
	local root=v(anchor.X+4.4,court.hi.Y+3,market.BreadRackShelfLow.CFrame.Z+0.2)
	local reach=(anchor-root).Magnitude
	assert(reach<prompt.MaxActivationDistance-1 and (anchor-street.CFrame.Position).Magnitude>prompt.MaxActivationDistance)
	maxReach=math.max(maxReach,reach)
	-- Sweep a 2.2-wide, 6-high walker along the actual paving, checking
	-- decorative rails as well as hard obstacles. Leave 0.05 for ruts.
	local lane={lo=root-v(1.1,2.95,1.1),hi=v(street.CFrame.X+1.1,root.Y+3,root.Z+1.1)}
	assert(detail.GateCourt.CanCollide and street.CanCollide and math.abs(box(street).hi.Y-court.hi.Y)<0.05)
	assert(court.lo.X<lane.lo.X and court.hi.X>lane.hi.X and court.lo.Z<lane.lo.Z and court.hi.Z>lane.hi.Z)
	local eye=root+v(0,1.7,0)
	local views={market.BellLip,market.RackLoafOne,market.RackLoafTwo,market.RackLoafThree}
	local rack,nearby,prompts={}, {}, 0
	for _,item in detail:GetDescendants() do
		if item:IsA("ProximityPrompt") then
			if item.Name=="ReadBell" then
				prompts+=1
			else
				local holder=item.Parent
				local part=if holder:IsA("Model") then holder.PrimaryPart else holder
				local gap=(anchor-part.CFrame.Position).Magnitude-item.MaxActivationDistance-prompt.MaxActivationDistance
				-- The pose test keeps the moving lip inside half this clearance.
				assert(gap>0.30,"no swing clearance from "..item.Name)
				minGap=math.min(minGap,gap)
			end
		elseif item:IsA("BasePart") then
			local b=box(item)
			assert(not overlaps(b,lane),"blocked approach at "..item.Name)
			if b.hi.X<anchor.X-3 or b.lo.X>eye.X or b.lo.Z>anchor.Z+5 or b.hi.Z<anchor.Z-3 or b.hi.Y<0.65 then continue end
			local name=item.Name
			if item.Parent==market and (name:match("^BreadRack") or name:match("^RackLoaf") or name:match("^Bell")) then
				table.insert(rack,b)
			else
				table.insert(nearby,b)
			end
			for _,target in views do
				local front=target.CFrame.Position+v(target.Size.Z*0.48,0,0)
				assert(item==target or not lineHits(eye,front,b),name.." obscures "..target.Name)
			end
		end
	end
	assert(prompts==1 and #rack==20)
	for _,b in nearby do
		for _,piece in rack do
			assert(not overlaps(b,piece),b.name.." crosses "..piece.name)
		end
	end
end

-- Use the real memory's clock. Opening stores after a late delivery
-- cannot feed the watch retroactively. Only ringBell changes the rack.
local function rewind(market,prompt)
	local tale=Memory.begin()
	local function check(stock)
		for i,name in names do
			for _,suffix in marks[i] do
				local part=market[name..suffix]
				local hidden=i==2 and stock==1
				assert(part.LocalTransparencyModifier==(if hidden then 1 else 0),part.Name)
			end
		end
	end
	-- Lune does not supply Roblox's local transparency default.
	for i,name in names do
		for _,suffix in marks[i] do market[name..suffix].LocalTransparencyModifier=0 end
	end
	assert(prompt.ActionText=="See a memory")
	Bell.show(prompt,0)
	check(2)
	assert(tale.choose("farSight"))
	for i,route in {"sendNow","waitBridge"} do
		assert(tale.choose(route))
		local trip=tale.page()
		assert(trip.stage=="bridge" and (trip.due>trip.bell)==(i==1))
		check(3-i)
		assert(tale.choose("ringBell"))
		local at=tale.page()
		assert(at.stage=="bell" and at.stock==i)
		Bell.show(prompt,at.stock)
		assert(prompt.ActionText=="Rewind the bell")
		assert(prompt.ObjectText==(if i==1 then "One loaf at the bell" else "Two loaves at the bell"))
		check(i)
		assert(tale.choose("openStores") and tale.page().stock==2)
		Bell.show(prompt,3)
		check(i)
		assert(tale.choose("rewindBell"))
	end
end

local function check(level)
	local source=assert(gui:FindFirstChild("SettlementDetail_home",true))
	assert(source:GetAttribute("OwnerUserId")==player.UserId and source:GetAttribute("PrivatePlayerGuiSource"))
	assert(not gui:FindFirstChild("SettlementDetail_away",true))
	assert(not world:FindFirstChild("BellLip",true) and not world:FindFirstChild("ReadBell",true))
	assert(not services.ServerStorage:FindFirstChild("ReadBell",true))
	Bell.install(source)
	assert(not gui:FindFirstChild("ReadBell",true))
	local detail=source:Clone()
	detail:SetAttribute("PrivatePlayerGuiSource",nil)
	detail.GateSpawn:Destroy()
	local market=detail.B_market
	assert(market:GetAttribute("Level")==level)
	-- The row is outside the architectural allowance. Tagging scenery as
	-- architecture or hiding collisions on another copy must not pass.
	local count,architecture=0,0
	for _,part in market:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		if part:GetAttribute("MarketRow") then
			count+=1
			assert(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch and not part.CastShadow)
		else
			architecture+=1
		end
	end
	assert(architecture==market:GetAttribute("ArchitecturePartCount") and architecture<=170)
	if level==0 then
		Bell.install(detail)
		assert(count==0 and not market:FindFirstChild("BellLip") and not detail:FindFirstChild("ReadBell",true))
		detail:Destroy()
		return
	end
	assert(count==market:GetAttribute("MarketRowPartCount") and count==#modules.MarketRowSpec.parts())
	assert(count==51,"market row inventory changed")
	assert(count<=market:GetAttribute("MarketRowPartBudget") and market:GetAttribute("MarketRowPartBudget")<=120)
	rows=count
	detail:SetAttribute("Foreign",true)
	Bell.install(detail)
	detail:SetAttribute("Foreign",false)
	market:SetAttribute("VillageId",other.id)
	Bell.install(detail)
	assert(not detail:FindFirstChild("ReadBell",true))
	market:SetAttribute("VillageId",home.id)
	local before=#detail:GetDescendants()
	Bell.install(detail)
	Bell.install(detail)
	detail.Parent=localScene
	local prompt=assert(market.BellLip:FindFirstChild("ReadBell"))
	assert(before+1==#detail:GetDescendants() and Bell.here(detail,prompt) and not Bell.here(source,prompt))
	assert(not prompt.Enabled and prompt.ClickablePrompt and prompt.HoldDuration==0 and not prompt.RequiresLineOfSight)
	assert(prompt.KeyboardKeyCode==E.KeyCode.E and prompt.GamepadKeyCode==E.KeyCode.ButtonX and prompt.MaxActivationDistance==6)
	local ground=box(detail.Ground).hi.Y
	stalls(market,ground,detail.StreetMain)
	contacts(market,ground)
	street(detail,market,prompt)
	rewind(market,prompt)
	assert(#source:GetDescendants()==source:GetAttribute("PublishedDescendants") and not gui:FindFirstChild("ReadBell",true))
	detail:Destroy()
end
for level=0,20 do
	for _,name in modules.Buildings.ORDER do home.buildings[name]=level end
	home.stateVersion+=1
	refresh()
	check(level)
end
home.kingdomId=other.kingdomId
refresh()
assert(not gui:FindFirstChild("BellLip",true))
print(string.format("PASS  levels 0..20, %d market pieces, %.3f studs to bell, %.3f minimum prompt gap",rows,maxReach,minGap))
print("PASS  clear street, sightlines and supports, local-only bell, late and early shelves, owner loss")
print("PASS  six canopy supports, three trade silhouettes, hanging clearance and street views of all six displays")
