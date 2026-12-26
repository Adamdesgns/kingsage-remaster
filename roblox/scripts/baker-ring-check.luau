--!strict
-- Local market from the real row. A manual heartbeat and a simulated
-- reader drive actual bell poses, cast actions and range checks.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local spec=require("../src/shared/MarketRowSpec")
local memory=require("../src/client/BakerMemory")
local cf,v,new=r.CFrame.new,r.Vector3.new,r.Instance.new
local scene,gui,beat=new("Folder"),{ReducedMotionEnabled=false},{}
local player={UserId=100}
local services={Players={LocalPlayer=player},GuiService=gui,RunService={Heartbeat=beat},UserInputService={}}
local function signal()
	local s:any={}
	function s:Connect(fn)
		assert(not self.fn,"leaked listener")
		self.fn=fn
		return {Disconnect=function() self.fn=nil end}
	end
	return s
end
services.RunService.Heartbeat=signal()
beat=services.RunService.Heartbeat
local modules={}
local env:any={
	workspace=scene, game={GetService=function(_,k) return assert(services[k],k) end},
	script={Parent={WaitForChild=function(_,k) return k end, FindFirstChild=function(_,k) return k end}},
	require=function(k) return modules[k] or {} end,
	CFrame=r.CFrame, Vector3=r.Vector3, Vector2=r.Vector2, Enum=r.Enum, Color3=r.Color3, ColorSequence=r.ColorSequence,
	UDim=r.UDim, UDim2=r.UDim2, Instance=r.Instance,
}
local function source(file) return fs.readFile("roblox/src/client/"..file..".luau") end
local function module(file) return luau.load(source(file),{environment=env,debugName=file})() end
local Bell=module("BakerBell")
modules.BakerBell=Bell
local model=cf(4180,0,7260)*cf(-60,0,144)*r.CFrame.Angles(0,math.pi/2,0)
local detail=new("Model")
detail.Name,detail.Parent="SettlementDetail_home",scene
detail:SetAttribute("OwnerUserId",player.UserId)
detail:SetAttribute("Foreign",false)
detail:SetAttribute("VisibilityLayer","OwnerDetail")
detail:SetAttribute("VillageId","home")
local market=new("Model")
market.Name,market.Parent="B_market",detail
market:SetAttribute("Building","market")
market:SetAttribute("VillageId","home")
local rest={}
for _,s in spec.parts() do
	local p=new("Part")
	p.Name=s.name
	p.Size=v(s.sx,s.sy,s.sz)
	p.Shape=r.Enum.PartType[s.shape]
	p.CFrame=model*cf(s.ox,s.oy,s.oz)*r.CFrame.Angles(s.rx,s.ry,s.rz)
	p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery=true,false,false,false
	p:SetAttribute("MarketRow",true)
	p.Parent=market
	rest[p]=p.CFrame
end
Bell.install(detail)
local lip=market.BellLip
local prompt=lip.ReadBell
local center=lip.CFrame.Position
local names={"BellLip","BellWaist","BellCrown","BellClapper"}
local root=new("Part")
root.Name,root.Parent="HumanoidRootPart",new("Model")
player.Character=root.Parent
-- Use the real close path. The fixture supplies a selected prompt and
-- an empty page so no native input, display or Roblox camera is needed.
local council=source("MerlinCouncil")
local setup=council:sub(1,assert(council:find("function Council.open(",1,true))-1)
local Council=luau.load(setup..[[
function Council.read(p) selected=p; container=Instance.new("Frame"); p.Enabled=false end
return Council]],{environment=env})()
env.MerlinCouncil,env.player,env.localDetails=Council,player,{home=detail}
env.ownerDetailRoot=function() return detail end
env.myVillage=function() return {} end
local client=source("init.client")
local body=client:sub(assert(client:find("local function ownsStoryPrompt(",1,true)),
	assert(client:find("local function openTableTraining(",1,true))-1)
local inRange=luau.load(body.."return inStoryRange",{environment=env})()
local function still()
	assert(not beat.fn and Bell.center(prompt)==nil)
	for part,home in rest do assert(part.CFrame==home,part.Name.." did not return to rest") end
end
local function shelf(n)
	assert(prompt:GetAttribute("FlourAtBell")==n)
	for _,suffix in {"","Cut1","Cut2"} do
		assert(market["RackLoafTwo"..suffix].LocalTransparencyModifier==(if n==1 then 1 else 0))
	end
end
local function inside(part,p)
	local localPoint=part.CFrame:PointToObjectSpace(p)
	local size=part.Size
	return 2*v(localPoint.X/size.X,localPoint.Y/size.Y,localPoint.Z/size.Z).Magnitude<=1
end
local function check()
	local hook,waist=market.BellHook,market.BellWaist
	assert(inside(market.BellCrown,hook.CFrame:PointToWorldSpace(v(0,-hook.Size.Y/2,0))),"lost the hook")
	assert(hook.CFrame==rest[hook])
	local high=market.BreadRackShelfHigh
	local floor=high.CFrame.Y+high.Size.Y/2
	local yoke=market.BellYoke
	local ceiling=yoke.CFrame.Y-yoke.Size.Y/2
	for _,name in names do
		local p=market[name]
		local ext=p.Size/2
		for _,x in {-ext.X,ext.X} do for _,y in {-ext.Y,ext.Y} do for _,z in {-ext.Z,ext.Z} do
			local q=model:PointToObjectSpace(p.CFrame:PointToWorldSpace(v(x,y,z)))
			assert(q.Y>floor+0.12 and q.Y<ceiling and q.Z>26.6 and q.X>20.77 and q.X<23.11,
				"bell crossed timber or wrapped reserve: "..name)
		end end end
	end
	local d=(lip.CFrame.Position-center).Magnitude
	-- The full level sweep in baker-bell-check guards the original
	-- prompt gap. No displaced lip may use up even half of 0.30 studs.
	assert(d<0.15)
	lip.Position=lip.CFrame.Position -- Lune does not mirror this from CFrame
	for _,side in {-1,1} do
		root.Position=center+v(0,0,side*6)
		assert(inRange(prompt),"swing dismissed a stationary reader")
		root.Position=center+v(0,0,side*6.01)
		assert(not inRange(prompt),"animation granted extra reach")
	end
	-- The cylinder's local X is vertical. Sample the two inner edges
	-- under the rim against the posed clapper ellipsoid, not its box.
	local function hits(side)
		local at=lip.CFrame:PointToWorldSpace(v(-lip.Size.X/2,side*waist.Size.Y/2,0))
		return inside(market.BellClapper,at)
	end
	return d,hits(1) or hits(-1)
end
for _,hz in {30,60,120} do
	local count,contact,last,changes,peak,tail=0,false,lip.CFrame,0,0,0
	Council.read(prompt)
	Bell.show(prompt,1)
	shelf(1)
	assert(Bell.center(prompt)==center)
	for i=1,math.floor(hz*0.8) do
		local step=assert(beat.fn)
		step(1/hz)
		local d,touching=check()
		peak=math.max(d,peak)
		if i>=0.4*hz then tail=math.max(tail,d) end
		if not contact and touching then count+=1 end
		if lip.CFrame~=last then changes+=1 end
		last,contact=lip.CFrame,touching
	end
	still()
	Council.close()
	assert(count==1 and changes<=24 and changes>=20 and peak>0.08 and tail<peak*0.30)
	print(string.format("PASS  %d Hz, %d poses, one strike, %.4f peak, %.4f tail",hz,changes,peak,tail))
end

-- Closing mid-strike resets the anchor before the prompt can light up.
local oldStop,checked=Bell.stop,false
Bell.stop=function(p)
	assert(not p.Enabled)
	oldStop(p)
	still()
	checked=true
end
Council.read(prompt)
Bell.show(prompt,2)
shelf(2)
local oldFrame=assert(beat.fn)
oldFrame(0.1)
assert(lip.CFrame~=rest[lip])
Council.close()
assert(checked and prompt.Enabled)
Bell.stop=oldStop
Council.read(prompt)
Bell.show(prompt,1)
local fresh=assert(beat.fn)
oldFrame(0.1)
assert(beat.fn==fresh and lip.CFrame==rest[lip])
fresh(0.1)
Bell.show(prompt,2)
shelf(2)
assert(beat.fn~=fresh and lip.CFrame==rest[lip])
beat.fn(0.1)
gui.ReducedMotionEnabled=true
beat.fn(1/120)
still()
Bell.show(prompt,1)
shelf(1)
still()
gui.ReducedMotionEnabled=false
local function suspend(change,restore)
	Bell.show(prompt,2)
	beat.fn(0.07)
	assert(lip.CFrame~=rest[lip])
	change()
	beat.fn(1/60)
	restore()
	still()
end
suspend(function() detail.Parent=nil end,function() detail.Parent=scene end)
suspend(function() detail:SetAttribute("OwnerUserId",99) end,function() detail:SetAttribute("OwnerUserId",player.UserId) end)
local hook=market.BellHook
suspend(function() hook.Parent=nil end,function() hook.Parent=market end)
hook.Parent=nil
Bell.show(prompt,1)
hook.Parent=market
shelf(1)
still()
Bell.show(prompt,2)
beat.fn(1.4)
still()
Council.close()
print("PASS  prompt ordering, interruption, stale frame, replay, reduced motion, replacement, revoked owner, missing hook and hitch")

-- The reader has to choose before a wagon sets out. Both travel times
-- must be available in the text even if the illustration cannot mount.
for _,rack in {true,false} do
	for _,trip in {"sendNow","waitBridge"} do
		local story=memory.begin(rack)
		assert(story.choose("farSight"))
		local choice=story.page()
		assert(choice.prompt:find("4:40") and choice.line:find("5:11")
			and choice.line:find("2:00") and choice.line:find("2:11"), "no way to compare both routes before setting out")
		assert(choice.actions[1].text == "Take ford" and choice.actions[2].text == "Wait 2:00", "missing time on bridge action")
		assert(not choice.due and not choice.line:find("4:11"),"don't solve the crossing for the reader")
		assert(story.choose(trip) and story.choose("ringBell"))
		local verdict=story.page()
		assert(verdict.note:find(if trip=="sendNow" then "0:31 late" else "0:29 early"))
		assert(story.choose("openStores"))
		local endPage=story.page()
		assert((endPage.line:find("lower shelf")~=nil)==rack and (endPage.line:find("Rhys’s oar")~=nil)==rack)
		assert(story.choose("rewindBell"))
		local retry=story.page()
		assert(retry.note:find(if trip=="sendNow" then "1 loaf" else "2 loaves"))
		if rack then assert(memory.begin(true,verdict.stock).page().note==retry.note) end
	end
end
print("PASS  two travel times before departure, signed margins at the bell, last serving and rack-only directions")

-- Actual illustration layout in the narrow phone and full panel.
-- Clip hills at the sky boundary, never the calls to action.
local items={}
local sceneEnv=table.clone(env)
sceneEnv.Instance={new=function(kind)
	local node:any={kind=kind,Activated=signal()}
	table.insert(items,node)
	return node
end}
local art=luau.load(source("BakerScene"),{environment=sceneEnv})()
local tale=memory.begin(true)
assert(tale.choose("farSight"))
local function compose(width,keys)
	table.clear(items)
	local chosen
	art.mount({},tale.page(),function(id) chosen=id end)
	local sky,targets=items[1],0
	assert(sky.Name=="Valley" and sky.ClipsDescendants and sky.Size.Y.Offset==98)
	local rightEdge=0
	local function bounds(item)
		local x=item.Position.X.Scale*width+item.Position.X.Offset
		local w=item.Size.X.Scale*width+item.Size.X.Offset
		local left=x-item.AnchorPoint.X*w
		return left,left+w
	end
	local wagonLeft,wagonRight,pierRight,millLeft
	local spills=false
	for _,item in items do
		if item.Name=="Hill" then
			local x=item.Position.X.Scale*width
			if x<item.Size.X.Offset/2 or x+item.Size.X.Offset/2>width then spills=true end
		elseif item.Name=="Wagon" then
			wagonLeft,wagonRight=bounds(item)
		elseif item.Name=="Pier" then
			local _,right=bounds(item)
			pierRight=math.max(pierRight or 0,right)
		elseif item.Name=="Mill" then
			millLeft=bounds(item)
		elseif item.kind=="TextButton" then
			targets+=1
			local left,right=bounds(item)
			local w=right-left
			local top=item.Position.Y.Offset
			assert(w>=44,"touch target too narrow")
			if item.Name=="CheckMill" and wagonLeft then
				assert(wagonRight+1<=left,("mill hit area covers %.2f pixels of wagon at %d"):format(wagonRight-left,width))
				assert(wagonLeft>=pierRight+1 and wagonRight+1<=millLeft,"cart crossed the pier or mill")
			end
			assert(item.Parent==sky and left>=rightEdge and left+w<=width)
			assert(top>=0 and top+item.Size.Y.Offset<=sky.Size.Y.Offset and item.Size.Y.Offset>=44)
			rightEdge=left+w
			item.Activated.fn()
			assert(chosen==keys[item.Name])
		elseif item.Name=="Action" then
			if tale.page().canPick then
				local index=if item.Parent.Name=="SendCart" then 1 else 2
				assert(item.Text==tale.page().actions[index].text and #item.Text<=9, "visible choice and fallback disagree")
			end
			assert(item.Position.Y.Offset>=0 and item.Position.Y.Offset+item.Size.Y.Offset<=item.Parent.Size.Y.Offset)
		end
	end
	assert(spills and targets==(if keys.SendCart then 2 else 1))
end
for _,width in {268,432} do compose(width,{SendCart="sendNow",WaitPlanks="waitBridge"}) end
assert(tale.choose("sendNow"))
for _,width in {268,432} do compose(width,{PullRope="ringBell"}) end
assert(tale.choose("ringBell"))
for width=268,432,4 do compose(width,{CheckMill="openStores"}) end
print("PASS  clipped horizon, uncut labels and four distinct taps at 268 and 432 pixels")
print("PASS  late wagon clear of bridge pier, mill and store tap area at 42 panel widths")
